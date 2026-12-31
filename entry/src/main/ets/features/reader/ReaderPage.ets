import { common } from '@kit.AbilityKit';
import { AppEnv } from '../../app/AppEnv';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { ReplaceRulesStore } from '../../core/content/ReplaceRulesStore';
import { EpubAssets } from '../../core/library/EpubAssets';
import { TextDocument } from '../../core/library/TextDocument';
import { ReaderMode } from '../../core/library/ReaderMode';
import { Palette, Radius, ReaderLayoutLimits, Size, Spacing, Type } from '../../core/theme/Tokens';
import { NativeUI } from '../../core/theme/NativeUI';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderScrollCallback, ReaderScrollCommands } from './ReaderScrollCommands';
import { ReaderPagedSurface } from './ReaderPagedSurface';
import { ReaderSpreadSurface } from './ReaderSpreadSurface';
import { ReaderFixedSurface } from './ReaderFixedSurface';
import { ReaderFixedSpreadSurface } from './ReaderFixedSpreadSurface';
import { ReaderLinkOverlay } from './ReaderLinkOverlay';
import { ReaderDocumentTransform } from './ReaderDocumentTransform';
import { ReaderScrollContent } from './ReaderScrollContent';
import { ReaderSettingsSheet } from './ReaderSettingsSheet';
import { ReaderToolsSheet } from './ReaderToolsSheet';
import { ReaderAloud } from './ReaderAloud';
import { LibraryStore } from '../../core/library/LibraryStore';
import { ReadingBookmark } from '../../core/library/ReadingBookmark';
import { ReadingStore } from '../../core/reading/ReadingStore';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { FontStore } from '../../core/fonts/FontStore';
import { FontDomain } from '../../core/fonts/FontCatalog';
import { ReaderAloudPanel, ReaderChapterList, ReaderHeaderBar } from './ReaderChromeParts';
import { ReaderToolDock } from './ReaderToolDock';
import { Paper } from '../../core/theme/PaperInk';
import { PaperThemeStore } from '../../core/theme/PaperThemeStore';
import { ReaderPageListSheet } from './ReaderPageListSheet';
import { ReaderImageViewer } from './ReaderImageViewer';
import { ReaderNoteEditor } from './ReaderNoteEditor';
import { ReaderSpeech } from './ReaderSpeech';
import { ReaderComicContent } from './ReaderComicContent';
import { ReaderBackdrop } from './ReaderBackdrop';
import { ReaderInsets } from './ReaderInsets';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';
@ComponentV2
export struct ReaderPage {
  @Param bookId: string = '';
  @Local vm: ReaderViewModel = new ReaderViewModel();
  @Local appearance: AppearanceStore = AppearanceStore.shared;
  @Local fonts: FontStore = FontStore.shared;
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local showChapters: boolean = false; @Local showSettings: boolean = false;
  @Local showTools: boolean = false; @Local toolsTab: number = 0; @Local settingsTab: number = 0;
  @Local showPageList: boolean = false;
  @Local library: LibraryStore = LibraryStore.shared; @Local reading: ReadingStore = ReadingStore.shared;
  @Local replaceRules: ReplaceRulesStore = ReplaceRulesStore.shared; @Local aloud: ReaderAloud = new ReaderAloud();
  @Local pageVisible: boolean = false; @Local bookmarkBusy: boolean = false;
  @Local chromeVisible: boolean = false; @Local zoomImage: string = '';
  @Local windowWidth: number = 0; @Local windowHeight: number = 0;
  private scroller: ListScroller = new ListScroller();
  private scrollCommands: ReaderScrollCommands = new ReaderScrollCommands();
  private readingOwner: string = `reader-${Date.now()}-${Math.random()}`;
  private aloudParagraph: number = -1;
  aboutToAppear(): void {
    ReaderSpeech.playFrom = (offset: number): void => { if (this.vm.document) { this.startAloud(this.vm.document, offset); } };
    this.prepareSession();
  }
  aboutToDisappear(): void {
    ReaderSpeech.playFrom = () => {}; EpubAssets.detach(); this.scrollCommands.cancel(); this.saveAloudPosition();
    void this.vm.dispose(); this.reading.setBook(this.bookId, false, this.readingOwner);
    void NativeUI.setKeepScreenOn(this.getUIContext().getHostContext(), false); this.aloud.dispose();
  }
  private async prepareSession(): Promise<void> {
    if (!this.replaceRules.ready) {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (context) { await this.replaceRules.initialize(context); }
    }
    this.vm.documentTransform = (doc: TextDocument): TextDocument =>
      ReaderDocumentTransform.apply(doc, this.replaceRules);
    this.vm.onPageTurn = (pages: number): void => {
      if (this.bookId) {
        this.reading.recordPageTurn(this.bookId, pages);
      }
    };
    void this.vm.load(this.bookId);
  }
  @Monitor('appearance.readerThemeId')
  readerThemeChanged(): void {
    PaperThemeStore.shared.publish();
  }

  private progressLabel(): string {
    const original = this.vm.originalPageLabel();
    const page = this.vm.turnMode === ReaderMode.Scroll ? '' :
      `${this.vm.pageNumber}/${this.vm.pageCount} · `;
    return `${original ? `原书 ${original} · ` : ''}${page}${this.vm.percentage}%`;
  }

  @Monitor('vm.book')
  bookAssetsChanged(): void {
    const book = this.vm.book;
    if (book && book.fileName.toLowerCase().endsWith('.epub')) { EpubAssets.attach(this.library.epubFilePath(book), this.library.epubAssetsDirectory(book)); }
    else { EpubAssets.detach(); }
  }
  @Monitor('appearance.keepScreenOn')
  keepScreenOnChanged(): void {
    if (this.pageVisible) { void NativeUI.setKeepScreenOn(this.getUIContext().getHostContext(), this.appearance.keepScreenOn); }
  }
  private activeFontFamily(): string {
    const isEpub = this.vm.book?.fileName.toLowerCase().endsWith('.epub') === true;
    const epubFont = isEpub ? this.appearance.epubFontFamily.trim() : '';
    if (epubFont.length > 0) { return `${epubFont},${this.fonts.familyFor(this.fonts.readerFontId)}`; }
    const embedded = isEpub ? this.vm.document?.embeddedFonts[0] : undefined;
    return embedded ? `${embedded.familyName},${this.fonts.familyFor(this.fonts.readerFontId)}` :
      this.fonts.familyFor(this.fonts.readerFontId);
  }
  @Monitor('showChapters', 'showSettings', 'showTools', 'vm.loading', 'vm.error', 'pageVisible')
  updateReadingActivity(): void {
    this.reading.setBook(this.bookId, this.pageVisible && !this.vm.loading && !this.vm.error &&
      !this.showChapters && !this.showSettings && !this.showTools, this.readingOwner);
    if (!this.pageVisible || this.showChapters || this.showSettings || this.showTools) { this.aloud.pause(); }
  }
  @Monitor('reading.foreground')
  foregroundChanged(): void {
    if (!this.reading.foreground) { this.vm.savePosition(); this.aloud.pause(); }
  }
  private startAloud(document: TextDocument, offset: number): void { this.aloud.play(document, offset, (value: number) => this.followAloud(value)); }
  private saveAloudPosition(): void { if (this.bookId && this.aloud.resumeAt > 0) { void this.library.saveAloudOffset(this.bookId, this.aloud.resumeAt); } }
  /** Resumes the paused sentence or the last saved sentence before falling back to the visible page. */
  private toggleAloud(): void {
    if (this.aloud.playing || this.aloud.starting) { this.aloud.pause(); this.saveAloudPosition(); return; }
    if (!this.vm.document) { return; }
    const saved = this.library.aloudOffset(this.bookId);
    const fallback = saved > 0 && saved < (this.vm.book?.characterCount ?? 0) ? saved : this.vm.readOffset;
    this.startAloud(this.vm.document, this.aloud.visible ? this.aloud.resumeAt : fallback);
  }
  @Monitor('aloud.playing')
  aloudStateChanged(): void {
    if (!this.aloud.playing) { this.vm.setAloudRange(-1, -1); this.aloudParagraph = -1; }
  }
  /** Keeps the spoken sentence highlighted; only seeks when the paragraph changes or pages are off. */
  private followAloud(offset: number): void {
    this.vm.setAloudRange(this.aloud.sentenceStart, this.aloud.sentenceEnd);
    const sameParagraph = this.aloud.paragraphIndex === this.aloudParagraph && this.vm.turnMode === ReaderMode.Scroll;
    this.aloudParagraph = this.aloud.paragraphIndex;
    if (!sameParagraph) { this.goToOffset(offset, true); }
  }
  private currentBookmark(): ReadingBookmark | undefined { return this.library.bookmarksFor(this.bookId).find((bookmark: ReadingBookmark) => bookmark.offset === this.vm.readOffset); }
  private async toggleBookmark(): Promise<void> {
    if (this.bookmarkBusy || !this.vm.document || this.vm.loading) { return; }
    this.bookmarkBusy = true;
    try {
      const existing = this.currentBookmark();
      if (existing) { await this.library.removeBookmark(existing.key); }
      else {
        const paragraph = this.vm.document.paragraphs[this.vm.paragraphIndex];
        const offset = Math.max(0, this.vm.readOffset - paragraph.offset);
        await this.library.addBookmark(new ReadingBookmark(this.bookId, this.vm.readOffset, this.vm.chapterTitle,
          paragraph.text.slice(offset, offset + 120)));
      }
      this.getUIContext().getPromptAction().showToast({ message: existing ? '书签已移除' : '书签已添加' });
    } catch (_) { this.getUIContext().getPromptAction().showToast({ message: '书签保存失败，请重试' }); }
    finally { this.bookmarkBusy = false; }
  }
  @Monitor('vm.documentRevision', 'vm.fontSize', 'vm.layoutRevision', 'fonts.readerFontId', 'appearance.epubFontFamily', 'windowWidth', 'windowHeight')
  reflowScroll(): void {
    this.vm.applyAutoMargins();
    const embedded = this.vm.document?.embeddedFonts ?? [];
    if (embedded.length > 0) { this.fonts.registerEmbedded(embedded); }
    if (this.vm.turnMode !== ReaderMode.Scroll) { return; }
    this.scheduleReflowScroll();
  }
  private scheduleReflowScroll(): void {
    const anchor = this.vm.paragraphIndex;
    this.scrollCommands.schedule(anchor, 150, () => ({
      anchor: this.vm.paragraphIndex,
      documentRevision: this.vm.documentRevision,
      active: this.vm.turnMode === ReaderMode.Scroll
    }), (target: number): void => this.scroller.scrollToIndex(target, false, ScrollAlign.START));
  }
  @Monitor('vm.seekRevision')
  seekPositionChanged(): void {
    if (this.vm.turnMode !== ReaderMode.Scroll) { return; }
    this.scrollCommands.jump(this.vm.paragraphIndex, () => ({
      anchor: this.vm.paragraphIndex,
      documentRevision: this.vm.documentRevision,
      active: this.vm.turnMode === ReaderMode.Scroll
    }), (target: number): void => this.scroller.scrollToIndex(target, false, ScrollAlign.START));
  }
  private goToParagraph(index: number): void { this.goToOffset(this.vm.document?.paragraphs[index]?.offset ?? 0); }
  private goToOffset(offset: number, fromAloud: boolean = false): void {
    if (!fromAloud) { this.aloud.pause(); } this.vm.seek(offset);
  }
  private jumpChapter(delta: number): void {
    const chapters = this.vm.document?.chapters;
    const target = this.vm.chapterIndex + delta;
    if (!chapters || target < 0 || target >= chapters.length) {
      this.getUIContext().getPromptAction().showToast({ message: delta < 0 ? '已经是第一章' : '已经是最后一章' });
      return;
    }
    this.goToParagraph(chapters[target].paragraphIndex);
  }
  /** Speech rates offered in the panel; kept in one place so the label and value agree. */
  static readonly speeds: number[] = [0.75, 1, 1.25, 1.5, 2];
  private sheetHeightVp(): number { return ResponsiveLayout.readerSheetHeightPx(this.windowWidth, this.windowHeight); }

  private async selectTheme(id: string): Promise<void> {
    try { await this.appearance.setReaderTheme(id); }
    catch (error) { this.getUIContext().getPromptAction().showToast({ message: (error as Error).message }); }
  }
  @Builder
  toolsSheet() {
    ReaderToolsSheet({ vm: this.vm, initialTab: this.toolsTab,
      onSeek: (offset: number) => { this.goToOffset(offset); this.showTools = false; },
      onOpenPageList: () => { this.showTools = false; this.showPageList = true; } })
  }
  @Builder
  pageListSheet() {
    ReaderPageListSheet({ document: this.vm.document,
      onSelect: (offset: number) => { this.goToOffset(offset); this.showPageList = false; } })
  }
  @Builder
  chaptersSheet() {
    ReaderChapterList({ vm: this.vm,
      onSelect: (index: number) => { this.goToParagraph(index); this.showChapters = false; },
      onOpenTools: (tab: number) => { this.toolsTab = tab; this.showChapters = false; this.showTools = true; } })
  }
  @Builder
  settingsSheet() {
    ReaderSettingsSheet({ vm: this.vm, appearance: this.appearance, fonts: this.fonts,
      selectedTab: this.settingsTab, maxHeight: this.sheetHeightVp(),
      onTabChange: (index: number) => { this.settingsTab = index; },
      onThemeSelected: (id: string) => this.selectTheme(id),
      onChooseFont: () => { this.showSettings = false; AppRouter.push(RouteName.fonts, FontDomain.Reader); },
      onManageThemes: () => { this.showSettings = false; AppRouter.push(RouteName.readerThemes); },
      onCreateTheme: () => { this.showSettings = false; AppRouter.push(RouteName.themeEditor); },
      onClose: () => { this.showSettings = false; } })
  }
  @Builder
  aloudPanel() {
    ReaderAloudPanel({ aloud: this.aloud,
      onToggle: () => this.toggleAloud(), onStop: () => this.aloud.stop() })
  }
  @Builder
  readerControls() {
    Stack({ alignContent: Alignment.Bottom }) {
      ReaderToolDock({ vm: this.vm, scroller: this.scroller, palette: this.appearance.readerPalette,
        scrollStep: Math.max(160, Math.round(this.windowHeight * 0.55)),
        active: this.pageVisible && !this.showSettings && !this.showTools && !this.showChapters,
        aloudPlaying: this.aloud.playing,
        onChapters: () => { this.showChapters = true; },
        onBookmarks: () => { this.toolsTab = 0; this.showTools = true; },
        onAloud: () => this.toggleAloud(),
        onSettings: () => { this.showSettings = true; },
        onNotes: () => { this.toolsTab = 1; this.showTools = true; },
        onPrevious: () => this.jumpChapter(-1), onNext: () => this.jumpChapter(1) })
      Row().width(1).height(1).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showChapters, this.chaptersSheet(),
          NativeUI.chapterSheetOptions('', Paper.sheet))
      Row().width(1).height(1).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showSettings, this.settingsSheet(),
          NativeUI.readerSheetOptions(Paper.sheet))
      Row().width(1).height(1).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showPageList, this.pageListSheet(),
          NativeUI.sheetOptions('', Paper.sheet))
    }.width('100%')
  }
  @Builder
  readerHeader() {
    ReaderHeaderBar({ vm: this.vm, windowWidth: this.windowWidth,
      chromeVisible: this.chromeVisible, bookmarked: this.currentBookmark() !== undefined,
      bookmarkBusy: this.bookmarkBusy, onBack: () => AppRouter.pop(),
      onToggleBookmark: () => this.toggleBookmark(),
      onOpenTools: (tab: number) => { this.toolsTab = tab; this.showTools = true; } })
      .bindSheet($$this.showTools, this.toolsSheet(),
        NativeUI.sheetOptions('', Paper.sheet))
  }

  build() {
    NavDestination() {
      WithTheme({ theme: this.appearance.readerPalette.theme(),
        colorMode: this.appearance.readerPalette.dark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
        Stack({ alignContent: Alignment.TopStart }) {
          ReaderBackdrop({ palette: this.appearance.readerPalette })
          if (this.vm.loading) {
            Column({ space: Spacing.lg }) {
              LoadingProgress().width(Size.iconButton).height(Size.iconButton)
              Text('正在打开…').fontSize(Type.body).fontColor(this.appearance.readerPalette.secondaryText)
            }.width('100%').height('100%').justifyContent(FlexAlign.Center)
          } else if (this.vm.error) {
            Column({ space: Spacing.lg }) {
              Text(this.vm.error).fontSize(Type.body).fontColor(this.appearance.readerPalette.secondaryText).textAlign(TextAlign.Center)
              Button('返回').backgroundColor(this.appearance.readerPalette.accent)
                .fontColor(this.appearance.readerPalette.onAccent).onClick(() => AppRouter.pop())
            }.padding(Spacing.xl).width('100%').height('100%').justifyContent(FlexAlign.Center)
          } else {
            if (this.vm.turnMode === ReaderMode.Scroll && this.vm.imageBookMode) {
              ReaderComicContent({ vm: this.vm, appearance: this.appearance, windowWidth: this.windowWidth,
                scroller: this.scroller, onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; },
                onUserTouch: () => { this.scrollCommands.cancel(); this.vm.markScrollUserInteraction(); } })
            } else if (this.vm.turnMode === ReaderMode.Scroll) {
              ReaderScrollContent({ vm: this.vm, appearance: this.appearance,
                fontFamily: this.activeFontFamily(), windowWidth: this.windowWidth, scroller: this.scroller,
                onZoomImage: (source: string) => { this.zoomImage = source; },
                onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; },
                onReflowAppear: () => this.scheduleReflowScroll(),
                onNextChapter: () => this.jumpChapter(1), onOpenChapters: () => { this.showChapters = true; },
                onOpenNotes: () => { this.toolsTab = 1; this.showTools = true; },
                onUserTouch: () => { this.scrollCommands.cancel(); this.vm.markScrollUserInteraction(); } })
            } else if (this.vm.fixedLayout() && !this.vm.spreadDisabled() && ResponsiveLayout.spreadEligible(this.windowWidth, this.windowHeight)) {
              ReaderFixedSpreadSurface({ vm: this.vm, palette: this.appearance.readerPalette, tone: this.appearance.fixedLayoutTone, onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; } })
            } else if (this.vm.fixedLayout()) {
              ReaderFixedSurface({ vm: this.vm, palette: this.appearance.readerPalette, tone: this.appearance.fixedLayoutTone, onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; } })
            } else if (ResponsiveLayout.spreadEligible(this.windowWidth, this.windowHeight)) {
              ReaderSpreadSurface({ vm: this.vm, fontFamily: this.activeFontFamily(), palette: this.appearance.readerPalette, bookId: this.vm.book?.id ?? '', bookTitle: this.vm.book?.title ?? '', transparentBackground: this.studio.hasReaderBackground, chromeVisible: this.chromeVisible, onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; }, onZoomImage: (source: string) => { this.zoomImage = source; } })
            } else {
              Row() {
                Column() {
                  ReaderPagedSurface({ vm: this.vm, fontFamily: this.activeFontFamily(), bookId: this.vm.book?.id ?? '',
                    bookTitle: this.vm.book?.title ?? '', chapter: this.vm.chapterTitle, palette: this.appearance.readerPalette,
                    transparentBackground: this.studio.hasReaderBackground, chromeVisible: this.chromeVisible,
                    onToggleChrome: () => { this.chromeVisible = !this.chromeVisible; },
                    onNextChapter: () => this.jumpChapter(1), onPreviousChapter: () => this.jumpChapter(-1),
                    onZoomImage: (source: string) => { this.zoomImage = source; } })
                }.width(ResponsiveLayout.readerWidth(this.windowWidth, this.vm.layout.horizontalMargin)).height('100%')
              }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            }
            if (this.vm.layout.showInfoBar > 0 && !this.chromeVisible) {
              Row({ space: Spacing.md }) {
                Text(this.vm.chapterTitle).fontSize(Type.tab).fontColor(this.appearance.readerPalette.secondaryText)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                Text(this.progressLabel())
                  .fontSize(Type.tab).fontColor(this.appearance.readerPalette.secondaryText)
              }
              .width('100%').height(ReaderLayoutLimits.infoBarHeight)
              .position({ x: 0, y: '100%' }).markAnchor({ x: 0, y: '100%' })
              .margin({ bottom: ReaderInsets.statusBarBottom() })
              .padding({
                left: ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin),
                right: ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin)
              })
              .opacity(0.68).hitTestBehavior(HitTestMode.None)
            }
            Stack({ alignContent: Alignment.BottomStart }) {
              Column({ space: Spacing.md }) {
                if (this.aloud.visible) { this.aloudPanel() }
                this.readerControls()
              }.width('100%')
                .padding({ left: ResponsiveLayout.inset(this.windowWidth, ResponsiveLayout.readerMax),
                  right: ResponsiveLayout.inset(this.windowWidth, ResponsiveLayout.readerMax), bottom: ReaderInsets.safeBottom() + Spacing.md })
                // Opaque chrome plate: page text must never show through the toolbar or its progress rail.
                .backgroundColor(Paper.sheet)
                .border({ width: { top: 0.5 }, color: Paper.hairline })
            }.width('100%').height('100%')
              .opacity(this.chromeVisible ? 1 : 0)
              .translate({ y: this.chromeVisible ? 0 : Size.readerToolbar })
              .animation({ curve: NativeUI.spring() })
              .hitTestBehavior(this.chromeVisible ? HitTestMode.Transparent : HitTestMode.None)
              .accessibilityLevel(this.chromeVisible ? 'auto' : 'no-hide-descendants')
          }
          this.readerHeader()
          if (this.zoomImage !== '') {
            ReaderImageViewer({ source: this.zoomImage, onClose: () => { this.zoomImage = ''; } })
          }
          ReaderLinkOverlay({ vm: this.vm, palette: this.appearance.readerPalette })
          ReaderNoteEditor({ palette: this.appearance.readerPalette })
          if (this.vm.saveError) {
            Text(this.vm.saveError).fontSize(Type.caption).fontColor(this.appearance.readerPalette.accent)
              .padding(Spacing.md).backgroundColor(this.appearance.readerPalette.surface)
              .margin({ top: AppEnv.topAvoidVp + Size.readerToolbar + Spacing.lg }).width('100%')
          }
        }.width('100%').height('100%')
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
          this.windowWidth = Number(size.width); this.windowHeight = Number(size.height);
        })
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
    }
    .hideTitleBar(true).backgroundColor(this.studio.hasReaderBackground ? Color.Transparent : this.appearance.readerPalette.background)
    .onShown(() => {
      // Entering a book always lands on the clean reading surface, never on settings or chrome.
      this.chromeVisible = false; this.showSettings = false;
      this.showChapters = false; this.showTools = false;
      this.pageVisible = true;
      this.appearance.setReaderVisible(true);
      void NativeUI.setKeepScreenOn(this.getUIContext().getHostContext(), this.appearance.keepScreenOn);
    })
    .onHidden(() => {
      this.pageVisible = false;
      this.appearance.setReaderVisible(false);
      void NativeUI.setKeepScreenOn(this.getUIContext().getHostContext(), false);
      this.vm.savePosition(); this.saveAloudPosition();
    })
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
