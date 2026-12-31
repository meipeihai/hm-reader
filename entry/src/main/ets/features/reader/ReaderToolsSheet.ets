import { common } from '@kit.AbilityKit';
import { LibraryStore } from '../../core/library/LibraryStore';
import { ReadingBookmark } from '../../core/library/ReadingBookmark';
import { TextMatch } from '../../core/library/TextSearch';
import {
  DEFAULT_NOTE_COLOR,
  NOTE_COLOR_PRESETS,
  NoteColorOption,
  noteTypeLabel,
  ReadingNote,
  ReadingNoteType
} from '../../core/reading/ReadingNoteModels';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { Paper, paperReadableOn } from '../../core/theme/PaperInk';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderToolsViewModel } from './ReaderToolsViewModel';

@ComponentV2
export struct ReaderToolsSheet {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param initialTab: number = 0;
  @Local selectedTab: number = 0;
  @Local library: LibraryStore = LibraryStore.shared;
  @Local noteStore: ReadingNoteStore = ReadingNoteStore.shared;
  @Local search: ReaderToolsViewModel = new ReaderToolsViewModel();
  @Local draftNote: string = '';
  @Local draftType: ReadingNoteType = 'highlight';
  @Local draftColor: string = DEFAULT_NOTE_COLOR;
  @Local noteSaving: boolean = false;
  @Event onSeek: (offset: number) => void = () => {};
  @Event onOpenPageList: () => void = () => {};

  aboutToAppear(): void {
    this.selectedTab = this.initialTab;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context && !this.noteStore.ready) {
      void this.noteStore.initialize(context);
    }
    if (context) { void this.search.initialize(context); }
  }
  aboutToDisappear(): void { this.search.dispose(); }

  private tabStyle(title: string): SubTabBarStyle {
    return SubTabBarStyle.of(title).selectedMode(SelectedMode.INDICATOR)
      .indicator({ color: Palette.accent, height: Spacing.xs })
      .padding({ left: Spacing.sm, right: Spacing.sm, top: 0, bottom: 0 })
      .labelStyle({ selectedColor: Palette.accent, unselectedColor: Paper.inkSoft,
        font: { size: Type.body } });
  }

  private async remove(key: string): Promise<void> {
    try { await this.library.removeBookmark(key); }
    catch (_) { this.getUIContext().getPromptAction().showToast({ message: '书签删除失败，请重试' }); }
  }

  private async addCurrentNote(): Promise<void> {
    if (this.noteSaving || !this.vm.document || !this.vm.book) { return; }
    this.noteSaving = true;
    try {
      const paragraph = this.vm.document.paragraphs[this.vm.paragraphIndex];
      const excerpt = paragraph && !paragraph.image ? paragraph.text.trim().slice(0, 240) : '';
      const chapter: string = this.vm.chapterTitle || '正文';
      await this.noteStore.addNote(
        this.vm.book.id,
        this.vm.book.title,
        chapter,
        excerpt,
        this.draftNote,
        this.draftType,
        this.draftColor,
        this.vm.readOffset
      );
      this.draftNote = '';
      this.getUIContext().getPromptAction().showToast({ message: '已保存到划线与笔记' });
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: (error as Error).message || '保存失败，请重试' });
    } finally {
      this.noteSaving = false;
    }
  }

  private async removeNote(id: string): Promise<void> {
    try { await this.noteStore.removeNote(id); }
    catch (_) { this.getUIContext().getPromptAction().showToast({ message: '笔记删除失败，请重试' }); }
  }

  @Builder
  notesPanel() {
    Column({ space: Spacing.md }) {
      Column({ space: Spacing.sm }) {
        Row({ space: Spacing.sm }) {
          Row({ space: 2 }) {
            ForEach(['highlight', 'underline', 'note'] as ReadingNoteType[], (kind: ReadingNoteType) => {
              Text(noteTypeLabel(kind))
                .fontSize(Type.caption)
                .fontWeight(this.draftType === kind ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.draftType === kind ? Paper.ink : Paper.inkSoft)
                .backgroundColor(this.draftType === kind ? Paper.white : Color.Transparent)
                .border({ width: this.draftType === kind ? 0.5 : 0, color: Paper.hairline,
                  radius: Radius.pill })
                .borderRadius(Radius.pill)
                .padding({ left: Spacing.sm + 2, right: Spacing.sm + 2, top: 5, bottom: 5 })
                .onClick(() => { this.draftType = kind; })
            }, (kind: ReadingNoteType) => kind)
          }
          .padding(3)
          .backgroundColor(Paper.cardAlt)
          .borderRadius(Radius.pill)

          Blank()

          Row({ space: 6 }) {
            ForEach(NOTE_COLOR_PRESETS, (option: NoteColorOption) => {
              Button({ type: ButtonType.Circle }) {
                if (this.draftColor === option.hex) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(Type.tab)
                    .fontColor([paperReadableOn(option.hex)])
                }
              }
              .width(22).height(22).backgroundColor(option.hex)
              .accessibilityText(option.label)
              .onClick(() => { this.draftColor = option.hex; })
            }, (option: NoteColorOption) => option.id)
          }
        }.width('100%').alignItems(VerticalAlign.Center)

        Row({ space: Spacing.sm }) {
          TextInput({ text: this.draftNote, placeholder: '写点想法（可留空）' })
            .layoutWeight(1).height(40).backgroundColor(Paper.card)
            .fontColor(Paper.ink).placeholderColor(Paper.inkFaint).borderRadius(Radius.pill)
            .onChange((val: string) => { this.draftNote = val; })
          Button('记录').buttonStyle(ButtonStyleMode.NORMAL)
            .backgroundColor(Palette.accent).fontColor(Palette.onAccent)
            .height(40).borderRadius(Radius.pill).padding({ left: Spacing.lg, right: Spacing.lg })
            .enabled(!this.noteSaving && this.vm.document !== undefined)
            .onClick(() => { void this.addCurrentNote(); })
        }.width('100%')
      }
      .width('100%')
      .padding(Spacing.md)
      .backgroundColor(Paper.cardAlt)
      .borderRadius(Radius.card)

      Row({ space: Spacing.sm }) {
        Text(`${this.noteStore.notesFor(this.vm.book?.id ?? '').length} 条笔记`)
          .fontSize(Type.label).fontColor(Paper.inkSoft).layoutWeight(1)
        Button('笔记中心')
          .buttonStyle(ButtonStyleMode.NORMAL).fontSize(Type.caption).fontWeight(FontWeight.Medium)
          .fontColor(Palette.accent).backgroundColor(Palette.accentSoft)
          .height(30).padding({ left: Spacing.md, right: Spacing.md }).borderRadius(Radius.pill)
          .onClick(() => AppRouter.push(RouteName.notesCenter, this.vm.book?.id ?? ''))
      }.width('100%').alignItems(VerticalAlign.Center)

      if (this.noteStore.error) {
        Text(this.noteStore.error).fontSize(Type.caption).fontColor(Palette.danger).width('100%')
      }

      if (this.noteStore.notesFor(this.vm.book?.id ?? '').length === 0) {
        Column({ space: Spacing.md }) {
          SymbolGlyph($r('sys.symbol.doc_text')).fontSize(Size.avatar).fontColor([Palette.accent])
          Text('把打动你的句子留下来').fontSize(Type.headline).fontColor(Paper.ink)
          Text('点击上方「记录」保存当前段落')
            .fontSize(Type.label).fontColor(Paper.inkSoft).textAlign(TextAlign.Center)
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        List({ space: Spacing.sm }) {
          Repeat<ReadingNote>(this.noteStore.notesFor(this.vm.book?.id ?? ''))
            .each((ri: RepeatItem<ReadingNote>) => {
            ListItem() {
              Row({ space: Spacing.sm }) {
                Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
                  Column().width(4).backgroundColor(ri.item.color)
                  Column({ space: Spacing.xs }) {
                    Text(`${noteTypeLabel(ri.item.type)} · ${ri.item.chapter}`).fontSize(Type.caption)
                      .fontColor(Palette.accent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    if (ri.item.excerpt) {
                      Text(ri.item.excerpt).fontSize(Type.label).fontColor(Paper.ink).maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    if (ri.item.note) {
                      Text(ri.item.note).fontSize(Type.label).fontColor(Paper.inkSoft).maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                  }.flexGrow(1).flexShrink(1).alignItems(HorizontalAlign.Start)
                    .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.sm, bottom: Spacing.sm })
                }
                .layoutWeight(1)
                .backgroundColor(Paper.card)
                .borderRadius(Radius.cover)
                .border({ width: 0.5, color: Paper.hairline })
                .clip(true)
                .onClick(() => this.onSeek(ri.item.offset))

                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.trash')).fontSize(Size.smallIcon).fontColor([Paper.inkSoft])
                }.width(Size.minimumTouch).height(Size.minimumTouch).backgroundColor(Color.Transparent)
                  .accessibilityText('删除笔记').onClick(() => { void this.removeNote(ri.item.id); })
              }.width('100%').alignItems(VerticalAlign.Center)
            }
            })
            .key((item: ReadingNote) => `${item.id}:${item.updatedAt}:${item.type}:${item.color}`)
            .virtualScroll()
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      }
    }.width('100%').height('100%').padding({ top: Spacing.lg })
  }
  @Builder
  bookmarksPanel() {
    Column({ space: Spacing.md }) {
      Text(`${this.library.bookmarksFor(this.vm.book?.id ?? '').length} 个书签`).fontSize(Type.label)
        .fontColor(Paper.inkSoft).width('100%')
      if (this.library.bookmarksFor(this.vm.book?.id ?? '').length === 0) {
        Column({ space: Spacing.lg }) {
          SymbolGlyph($r('sys.symbol.bookmark')).fontSize(Size.avatar).fontColor([Palette.accent])
          Text('留住想再读的一页').fontSize(Type.headline).fontColor(Paper.ink)
          Text('点击阅读页右上角的书签按钮添加书签').fontSize(Type.label).fontColor(Paper.inkSoft)
            .textAlign(TextAlign.Center)
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        List({ space: Spacing.sm }) {
          Repeat<ReadingBookmark>(this.library.bookmarksFor(this.vm.book?.id ?? ''))
            .each((ri: RepeatItem<ReadingBookmark>) => {
            ListItem() {
              Row({ space: Spacing.md }) {
                Button({ type: ButtonType.Normal }) {
                  Column({ space: Spacing.sm }) {
                    Text(ri.item.chapter).fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Paper.ink)
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(ri.item.excerpt).fontSize(Type.label).fontColor(Paper.inkSoft).maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${Math.round(ri.item.offset / Math.max(1, this.vm.book?.characterCount ?? 1) * 100)}%`)
                      .fontSize(Type.caption).fontColor(Palette.accent)
                  }.width('100%').alignItems(HorizontalAlign.Start).padding(Spacing.md)
                    .backgroundColor(Paper.card).borderRadius(Radius.cover)
                    .border({ width: 0.5, color: Paper.hairline })
                }.layoutWeight(1).padding(0).backgroundColor(Color.Transparent)
                  .onClick(() => this.onSeek(ri.item.offset))
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.trash')).fontSize(Size.smallIcon).fontColor([Paper.inkSoft])
                }.width(Size.minimumTouch).height(Size.minimumTouch).backgroundColor(Paper.cardAlt)
                  .accessibilityText('删除书签').onClick(() => this.remove(ri.item.key))
              }.width('100%')
            }
            })
            .key((bookmark: ReadingBookmark) => bookmark.key)
            .virtualScroll()
        }.width('100%').layoutWeight(1).scrollBar(BarState.Auto)
      }
    }.width('100%').height('100%').padding({ top: Spacing.lg })
  }
  @Builder
  searchPanel() {
    Column({ space: Spacing.lg }) {
      Search({ value: this.search.query, placeholder: '搜索这本书的正文' }).maxLength(100).height(Size.search)
        .fontColor(Paper.ink).backgroundColor(Paper.cardAlt).placeholderColor(Paper.inkFaint)
        .onChange((value: string) => this.search.search(this.vm.document, value))
        .onSubmit((value: string) => { this.search.search(this.vm.document, value); this.search.remember(value); })
      if (!this.search.query.trim() && this.search.history.length > 0) {
        Column({ space: Spacing.xs }) {
          Text('最近搜索').fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.search.history, (item: string) => {
              Text(item).fontSize(Type.caption).fontColor(Paper.ink).maxLines(1)
                .padding({ left: Spacing.sm, right: Spacing.sm, top: 5, bottom: 5 })
                .margin({ right: Spacing.xs, bottom: Spacing.xs })
                .backgroundColor(Paper.card).borderRadius(Radius.pill)
                .border({ width: 0.5, color: Paper.hairline })
                .onClick(() => { this.search.search(this.vm.document, item); })
            }, (item: string) => item)
          }.width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      if (this.search.searching) {
        LoadingProgress().width(Size.iconButton).height(Size.iconButton)
      } else if (this.search.query.trim()) {
        Text(this.search.matches.length === 200 ? '仅显示前 200 处结果，可输入更具体的词' : `${this.search.matches.length} 处匹配`)
          .fontSize(Type.label).fontColor(Paper.inkSoft).width('100%')
      }
      List({ space: Spacing.sm }) {
        Repeat<TextMatch>(this.search.matches)
          .each((ri: RepeatItem<TextMatch>) => {
          ListItem() {
            Column({ space: Spacing.xs }) {
              if (ri.index === 0 || this.search.matches[ri.index - 1].chapter !== ri.item.chapter) {
                Text(ri.item.chapter).fontSize(Type.caption).fontColor(Palette.accent).maxLines(1)
                  .padding({ left: Spacing.xs, top: ri.index === 0 ? 0 : Spacing.sm })
              }
              Button({ type: ButtonType.Normal }) {
                Text() {
                  Span(ri.item.before).fontColor(Paper.ink)
                  Span(ri.item.match).fontColor(Palette.accent).fontWeight(FontWeight.Bold)
                  Span(ri.item.after).fontColor(Paper.ink)
                }.fontSize(Type.body).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                .padding(Spacing.md).backgroundColor(Paper.card).borderRadius(Radius.cover)
                .border({ width: 0.5, color: Paper.hairline })
              }.width('100%').padding(0).backgroundColor(Color.Transparent)
                .onClick(() => { this.search.remember(this.search.query); this.onSeek(ri.item.offset); })
            }.width('100%').alignItems(HorizontalAlign.Start)
          }
          })
          .key((match: TextMatch) => `${match.offset}:${match.chapter}`)
          .virtualScroll()
      }.width('100%').layoutWeight(1).scrollBar(BarState.Auto)
    }.width('100%').height('100%').padding({ top: Spacing.lg })
  }
  build() {
    Column() {
      Text('书签与笔记').fontSize(Type.headline).fontWeight(FontWeight.Bold).fontColor(Paper.ink)
        .width('100%').padding({ top: Spacing.md, bottom: Spacing.xs })
      if (this.vm.fixedLayout() && (this.vm.document?.fixedPages.some((page) => Boolean(page.label)) ?? false)) {
        Row() {
          Text('原书页码').fontSize(Type.caption).fontColor(Palette.accent)
          Blank()
          Text('按页码跳转 >').fontSize(Type.caption).fontColor(Paper.inkSoft)
        }.width('100%').height(36).padding({ left: Spacing.sm, right: Spacing.sm })
          .backgroundColor(Paper.cardAlt).borderRadius(Radius.pill)
          .onClick(() => this.onOpenPageList())
      }
      Tabs({ index: this.selectedTab }) {
        TabContent() { this.bookmarksPanel() }.tabBar(this.tabStyle('书签'))
        TabContent() { this.notesPanel() }.tabBar(this.tabStyle('笔记'))
        TabContent() { this.searchPanel() }.tabBar(this.tabStyle('正文搜索'))
      }.width('100%').layoutWeight(1).barMode(BarMode.Fixed).barHeight(Size.search).scrollable(false)
        .onChange((index: number) => { this.selectedTab = index; })
    }.width('100%').height('100%').padding({ left: Spacing.lg, right: Spacing.lg, bottom: Spacing.lg })
  }
}
