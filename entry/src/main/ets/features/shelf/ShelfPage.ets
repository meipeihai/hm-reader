import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { AppEnv } from '../../app/AppEnv';
import { FolderScanService } from '../../core/library/FolderScanService';
import { ReadingStatus } from '../../core/library/BookStatusModel';
import { BookStatusStore } from '../../core/library/BookStatusStore';
import { RecycleBinStore } from '../../core/library/RecycleBinStore';
import { ShelfGroupStore } from '../../core/library/ShelfGroupStore';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { AppearanceStore, clampShelfColumns } from '../../core/theme/AppearanceStore';
import { NativeUI } from '../../core/theme/NativeUI';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { Motion, Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { EmptyStateCard } from '../../core/widgets/EmptyStateCard';
import { AppConfirm } from '../../core/widgets/feedback/AppConfirm';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { GlowBackdrop } from '../../core/widgets/glass/GlowBackdrop';
import { ThemeBackdrop } from '../../core/widgets/glass/ThemeBackdrop';
import { GlassIconButton } from '../../core/widgets/glass/GlassIconButton';
import { TabPageHeader } from '../../core/widgets/page/TabPageHeader';
import { FolderScanSheet, FolderSheet } from './FolderSheet';
import { ArrangeCard, BookCard, BookListRow } from './parts/ShelfBookCards';
import { ShelfCategoryBar } from './parts/ShelfCategoryBar';
import { RecycleBinSheet } from './RecycleBinSheet';
import { ShelfArrangeBar } from './ShelfArrangeBar';
import { ShelfBulkActions } from './ShelfBulkActions';
import { LibrarySearchPanel } from './LibrarySearchPanel';
import { ShelfDetailPane } from './ShelfDetailPane';
import { BookItem, ShelfViewModel } from './ShelfViewModel';

/** Books stay visible; collection controls appear only when requested, except for the one-row filter bar. */
@ComponentV2
export struct ShelfPage {
  @Param topInset: number = 0;
  @Param windowWidth: number = 0;
  @Param scroller: Scroller = new Scroller();
  @Local vm: ShelfViewModel = new ShelfViewModel();
  @Local importing: boolean = false;
  @Local showSearch: boolean = false;
  @Local showLibrarySearch: boolean = false;
  @Local splitBookId: string = '';
  @Local groups: ShelfGroupStore = ShelfGroupStore.shared;
  @Local scan: FolderScanService = FolderScanService.shared;
  @Local showSheet: boolean = false;
  @Local scanSheet: boolean = false;
  /** The open sheet shows the recycle bin instead of group controls. */
  @Local recycleSheet: boolean = false;
  /** The open sheet picks a group for the selection instead of only managing groups. */
  @Local picking: boolean = false;
  @Local appearance: AppearanceStore = AppearanceStore.shared;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.groups.load(context).catch((): void => {});
    this.scan.load(context).catch((): void => {});
    this.vm.loadViewPrefs(context).catch((): void => {});
    this.importShared(AppEnv.takeImports()).catch((): void => {});
  }

  private async importShared(uris: string[]): Promise<void> {
    await ShelfBulkActions.importShared(this.getUIContext(), this.vm, uris);
  }

  private async importBooks(): Promise<void> {
    if (this.importing) { return; }
    this.importing = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const uris = await new picker.DocumentViewPicker(context).select({
        fileSuffixFilters: ['电子书|.txt,.epub,.pdf,.md,.html,.htm,.cbz', 'EPUB 书籍|.epub', 'PDF 书籍|.pdf',
          'TXT 书籍|.txt', 'Markdown / HTML|.md,.html,.htm', 'CBZ 漫画包|.cbz'], maxSelectNumber: 500
      });
      let added = 0;
      let duplicates = 0;
      let similar = 0;
      const failures: string[] = [];
      for (const uri of uris) {
        try {
          const result = await this.vm.library.importFile(uri);
          if (result.duplicate) { duplicates++; } else { added++; }
          if (result.warning) { similar++; failures.push(result.warning); }
        } catch (error) { failures.push((error as Error).message || '文件导入失败，请重新选择'); }
      }
      if (uris.length > 0) {
        AppFeedback.show(this.getUIContext(), [added > 0 ? `已导入 ${added} 本` : '',
          duplicates > 0 ? `${duplicates} 本已在书库` : '', ...failures].filter((part: string) => !!part).join(' · '));
      }
    } catch (_) { AppFeedback.show(this.getUIContext(), '无法打开文件列表，请重试'); }
    finally { this.importing = false; }
  }

  private async openSheet(scanSheet: boolean, picking: boolean = false): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await Promise.all([this.groups.load(context), this.scan.load(context)]);
    this.scanSheet = scanSheet;
    this.recycleSheet = false;
    this.picking = picking;
    this.showSheet = true;
  }

  private async openRecycle(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await RecycleBinStore.shared.initialize(context, `${context.filesDir}/books`);
    this.scanSheet = false;
    this.picking = false;
    this.recycleSheet = true;
    this.showSheet = true;
  }

  private async moveSelected(offset: number): Promise<void> {
    try { await this.vm.moveSelected(offset); }
    catch (_) { AppFeedback.show(this.getUIContext(), '排序保存失败，请重试'); }
  }

  private async removeSelected(): Promise<void> {
    const count: number = this.vm.selectedIds.length;
    if (count === 0 || this.vm.busy) { return; }
    const confirmed = await AppConfirm.ask(this.getUIContext(), {
      title: `移除所选的 ${count} 本书？`,
      message: '会清除阅读进度和书签，不会删除设备中的原文件。',
      confirmText: '移除',
      cancelText: '取消',
      destructive: true
    });
    if (!confirmed) { return; }
    try {
      await this.vm.removeSelected();
      if (this.vm.books.length === 0) { this.vm.endArrange(); }
    } catch (_) { AppFeedback.show(this.getUIContext(), '部分书籍移除失败，请重试'); }
  }

  /** Wide windows keep the grid on the left and a detail pane on the right. */
  private wideSplit(): boolean {
    return this.windowWidth >= 840 && ResponsiveLayout.isWideLayout(this.windowWidth, ResponsiveLayout.windowHeight);
  }

  private openBook(bookId: string): void {
    if (this.wideSplit()) { this.splitBookId = bookId; return; }
    AppRouter.push(RouteName.reader, bookId);
  }

  private sheetTitle(): string {
    if (this.scanSheet) { return '从文件夹导入'; }
    if (this.recycleSheet) { return '回收站'; }
    return this.picking ? '移动到分组' : '分组';
  }

  private static columns(count: number): string {
    return new Array<string>(Math.max(1, count)).fill('1fr').join(' ');
  }

  private shelfColumnsCount(): number {
    const preferred = clampShelfColumns(this.appearance.shelfColumns);
    const responsive = ResponsiveLayout.shelfColumns(this.windowWidth);
    return this.windowWidth >= 600 ? Math.max(preferred, responsive) : preferred;
  }

  private sideInset(): number {
    return ResponsiveLayout.inset(this.windowWidth, ResponsiveLayout.shelfMax);
  }

  @Builder
  libraryMenu() {
    Menu() {
      MenuItem({ content: this.importing ? '正在导入…' : '导入书籍' })
        .enabled(!this.importing && this.vm.library.ready).onClick(() => { this.importBooks().catch((): void => {}); })
      MenuItem({ content: '管理分组' }).onClick(() => { this.openSheet(false).catch((): void => {}); })
      MenuItem({ content: '整理书库' }).enabled(this.vm.library.ready && this.vm.books.length > 0)
        .onClick(() => this.vm.beginArrange())
      MenuItem({ content: '回收站' }).enabled(this.vm.library.ready).onClick(() => { this.openRecycle().catch((): void => {}); })
      MenuItem({ content: '清理失效书籍' }).enabled(this.vm.library.ready && this.vm.books.length > 0)
        .onClick(() => { ShelfBulkActions.cleanBroken(this.getUIContext(), this.vm).catch((): void => {}); })
      MenuItem({ content: '从文件夹导入' }).onClick(() => { this.openSheet(true).catch((): void => {}); })
      MenuItemGroup({ header: '排序' }) {
        ForEach(ShelfViewModel.sorts, (label: string, index: number) => {
          MenuItem({ content: label }).selected(this.vm.sortIndex === index)
            .onClick(() => { this.vm.setSort(index).catch((): void => {}); })
        }, (label: string) => label)
        MenuItem({ content: this.vm.sortDescending ? '改为升序' : '改为降序' })
          .onClick(() => { this.vm.toggleSortDirection().catch((): void => {}); })
      }
    }
  }

  @Builder
  private headerActions() {
    if (this.vm.arranging) {
      Button('完成').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
        .height(Size.minimumTouch).onClick(() => this.vm.endArrange())
    } else {
      GlassIconButton({
        icon: $r('sys.symbol.magnifyingglass'),
        label: '搜索书库',
        buttonId: 'shelfSearchButton',
        onActivate: () => {
          this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
          this.getUIContext().animateTo({ duration: Motion.shortDuration, curve: Curve.EaseOut }, () => { this.showSearch = true; });
        }
      })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(Size.icon).fontColor([Palette.textPrimary])
      }
      .width(Size.minimumTouch).height(Size.minimumTouch).backgroundColor(Palette.surface)
      .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.pill })
      .accessibilityText('书库操作').id('shelfMoreButton').bindMenu(this.libraryMenu())
    }
  }

  @Builder
  arrangeBody() {
    Column() {
      Grid() {
        ForEach(this.vm.visibleBooks, (book: BookItem) => {
          GridItem() { ArrangeCard({ vm: this.vm, book: book }) }
        }, (book: BookItem, index: number) => `${book.id}:${index}`)
      }
      .width('100%').layoutWeight(1)
      .columnsTemplate(ShelfPage.columns(this.shelfColumnsCount()))
      .columnsGap(ResponsiveLayout.shelfGap(this.windowWidth)).rowsGap(ResponsiveLayout.shelfGap(this.windowWidth))
      .padding({ left: this.sideInset(), right: this.sideInset(), top: this.topInset + Spacing.sm, bottom: Spacing.md })
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .editMode(true).supportAnimation(this.vm.visibleBooks.length <= 200)
      .onItemDrop((_event: ItemDragInfo, itemIndex: number, insertIndex: number, isSuccess: boolean) => {
        this.vm.drop(itemIndex, insertIndex, isSuccess).catch((): void => {
          AppFeedback.show(this.getUIContext(), '排序保存失败，请重试');
        });
      })
      ShelfArrangeBar({
        selectedCount: this.vm.selectedCount,
        allSelected: this.vm.allSelected,
        canMoveUp: this.vm.canMoveUp,
        canMoveDown: this.vm.canMoveDown,
        busy: this.vm.busy,
        onToggleAll: () => this.vm.toggleAll(),
        onMove: (offset: number) => { this.moveSelected(offset).catch((): void => {}); },
        onMoveToFolder: () => { this.openSheet(false, true).catch((): void => {}); },
        onRemoveFromFolder: () => {
          this.vm.moveSelectedToFolder('').catch((): void => { AppFeedback.show(this.getUIContext(), '移出分组失败，请重试'); });
        },
        onMark: (status: ReadingStatus) => {
          this.vm.markSelected(status).catch((): void => { AppFeedback.show(this.getUIContext(), '标记失败，请重试'); });
        },
        onExport: () => { ShelfBulkActions.exportSelected(this.getUIContext(), this.vm).catch((): void => {}); },
        onRemove: () => { this.removeSelected().catch((): void => {}); }
      }).margin({
        bottom: NativeUI.usesFloatingTabs() && this.appearance.floatingNavEnabled ?
          AppEnv.safeBottomVp + Spacing.pageBottom : Spacing.lg
      })
    }.width('100%').height('100%')
  }

  @Builder
  shelfSheet() {
    if (this.recycleSheet) {
      RecycleBinSheet({ onDone: () => { this.showSheet = false; this.recycleSheet = false; } })
    } else if (this.scanSheet) {
      FolderScanSheet({
        onDone: () => { this.showSheet = false; },
        onImportFiles: () => { this.showSheet = false; this.importBooks().catch((): void => {}); }
      })
    } else {
      FolderSheet({ vm: this.vm, picking: this.picking, onDone: () => { this.showSheet = false; } })
    }
  }

  private listMode(): boolean {
    return this.appearance.shelfLayoutMode === 'list';
  }

  @Builder
  searchRow() {
    Row({ space: Spacing.sm }) {
      Search({ value: this.vm.query, placeholder: '书名或作者' })
        .height(Size.search).textFont({ size: Type.label }).fontColor(Palette.textPrimary)
        .backgroundColor(Palette.surface).borderRadius(Radius.pill)
        .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.pill }).layoutWeight(1)
        .onChange((value: string) => { this.vm.query = value; })
      Button('全库').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
        .height(Size.minimumTouch).onClick(() => { this.showLibrarySearch = true; })
      Button('取消').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
        .height(Size.minimumTouch).onClick(() => {
          this.getUIContext().animateTo({ duration: Motion.shortDuration, curve: Curve.EaseOut }, () => {
            this.showSearch = false; this.vm.query = '';
          });
        })
    }.width('100%').transition(TransitionEffect.OPACITY)
  }

  @Builder
  libraryGrid() {
    Grid(this.scroller) {
      if (this.showSearch) {
        GridItem() { this.searchRow() }
          .columnStart(0).columnEnd(Math.max(0, this.shelfColumnsCount() - 1))
      }
      if (this.vm.library.error || this.vm.library.warning) {
        GridItem() {
          Text(this.vm.library.error || this.vm.library.warning)
            .fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
        }.columnStart(0).columnEnd(Math.max(0, this.shelfColumnsCount() - 1))
      }
      if (this.vm.library.ready && this.vm.books.length > 0) {
        GridItem() {
          ShelfCategoryBar({
            filters: ShelfViewModel.filters,
            filterIndex: this.vm.filterIndex,
            groups: this.groups.groups,
            folderFilter: this.vm.folderFilter,
            tags: BookStatusStore.shared.allTags(),
            tagFilter: this.vm.tagFilter,
            sideInset: 0,
            onSelectFilter: (index: number) => { this.vm.filterIndex = index; },
            onToggleFolder: (groupId: string) => { this.vm.folderFilter = groupId; },
            onToggleTag: (tag: string) => { this.vm.tagFilter = tag; }
          })
        }.columnStart(0).columnEnd(Math.max(0, this.shelfColumnsCount() - 1))
      }
      if (!this.vm.library.ready && !this.vm.library.error) {
        GridItem() {
          Column() { LoadingProgress().width(Size.minimumTouch).height(Size.minimumTouch) }
            .width('100%').alignItems(HorizontalAlign.Center).margin({ top: Spacing.xxl })
        }.columnStart(0).columnEnd(Math.max(0, this.shelfColumnsCount() - 1))
      } else if (this.vm.visibleBooks.length > 0) {
        Repeat<BookItem>(this.vm.visibleBooks)
          .each((repeatItem: RepeatItem<BookItem>) => {
            GridItem() {
              if (this.listMode()) {
                BookListRow({ book: repeatItem.item, onRequestOpen: (bookId: string) => this.openBook(bookId) })
              } else {
                BookCard({ book: repeatItem.item, onRequestOpen: (bookId: string) => this.openBook(bookId) })
              }
            }
          })
          .key((book: BookItem) => book.id)
          .virtualScroll()
      } else if (this.vm.library.ready && this.vm.visibleBooks.length === 0) {
        GridItem() {
          EmptyStateCard({
            icon: $r('sys.symbol.bookshelf'),
            title: this.vm.books.length > 0 ? '没有找到书籍' : '书库还是空的',
            message: this.vm.books.length > 0 ? '换个关键词，或清除筛选条件查看全部书籍。' : '可导入 TXT、EPUB、PDF 电子书，也可以先读示例书。',
            primaryLabel: this.vm.books.length === 0 ? '导入书籍' : '显示全部书籍',
            primaryEnabled: this.vm.books.length > 0 || !this.importing,
            secondaryLabel: this.vm.books.length === 0 ? '试读示例书' : '',
            onPrimary: () => {
              if (this.vm.books.length === 0) { this.importBooks().catch((): void => {}); }
              else { this.vm.query = ''; this.vm.filterIndex = 0; this.vm.folderFilter = ''; }
            },
            onSecondary: () => AppRouter.push(RouteName.gettingStarted)
          }).margin({ top: Spacing.lg })
        }
        .columnStart(0).columnEnd(Math.max(0, this.shelfColumnsCount() - 1))
      }
    }
    .columnsTemplate(this.listMode() ? '1fr' : ShelfPage.columns(this.shelfColumnsCount()))
    .columnsGap(this.listMode() ? 0 : ResponsiveLayout.shelfGap(this.windowWidth))
    .rowsGap(this.listMode() ? Spacing.sm : ResponsiveLayout.shelfGap(this.windowWidth))
    .padding({ left: this.sideInset(), right: this.sideInset(), top: this.topInset + Spacing.sm,
      bottom: AppEnv.safeBottomVp + Spacing.pageBottom })
    .width('100%').height('100%').layoutWeight(1)
    .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ThemeBackdrop()
      GlowBackdrop({ washHeight: this.topInset + 210, intensity: 0.26 })
      if (this.vm.arranging) {
        this.arrangeBody()
      } else {
        Row() {
          this.libraryGrid()
          if (this.wideSplit()) {
            ShelfDetailPane({ bookId: this.splitBookId }).width(300)
              .margin({ left: Spacing.sm, right: this.sideInset(), top: this.topInset + Spacing.sm, bottom: AppEnv.safeBottomVp + Spacing.md })
          }
        }.width('100%').height('100%')
      }

      TabPageHeader({
        title: this.vm.arranging ? '整理书库' : '书库',
        contentInset: this.sideInset(),
        actions: () => { this.headerActions(); }
      })
      if (this.showLibrarySearch) {
        LibrarySearchPanel({
          onClose: () => { this.showLibrarySearch = false; },
          onOpenBook: (bookId: string) => AppRouter.push(RouteName.reader, bookId)
        })
      }
    }.width('100%').height('100%')
      .bindSheet($$this.showSheet, this.shelfSheet(), NativeUI.sheetOptions(this.sheetTitle()))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
