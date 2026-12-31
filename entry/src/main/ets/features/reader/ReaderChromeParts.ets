/** Extracted reader chrome: progress slider, chapter list and aloud panel. */
import { AppEnv } from '../../app/AppEnv';
import { TextChapter } from '../../core/library/TextDocument';
import { ReaderMode } from '../../core/library/ReaderMode';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { NativeUI } from '../../core/theme/NativeUI';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderChapterDock, ReaderChapterHeader, ReaderChapterTabs } from './ReaderChapterDock';
import { Paper } from '../../core/theme/PaperInk';
import { AloudVoice, ReaderAloud } from './ReaderAloud';
import { ChapterTreeRow, ReaderChapterTree } from './ReaderChapterTree';
import { LibraryStore } from '../../core/library/LibraryStore';

@ComponentV2
export struct ReaderProgressBar {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Local appearance: AppearanceStore = AppearanceStore.shared;
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};

  build() {
    Column({ space: Spacing.xs }) {
      Row({ space: Spacing.sm }) {
        Text(this.vm.chapterTitle).fontSize(Type.caption).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.text).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text(this.vm.turnMode === ReaderMode.Scroll ?
          `${this.vm.chapterIndex + 1} / ${Math.max(1, this.vm.chapters.totalCount())} 章 · ${this.vm.percentage}%` :
          `${this.vm.pageNumber} / ${Math.max(1, this.vm.pageCount)} 页 · ${this.vm.percentage}%`)
          .fontSize(Type.caption).fontColor(this.palette.secondaryText).maxLines(1)
      }.width('100%').padding({ left: Spacing.xs, right: Spacing.xs })
      Row({ space: Spacing.xs }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(Size.chevron)
            .fontColor([this.vm.chapterIndex > 0 ? this.palette.text : this.palette.secondaryText])
        }.width(38).height(38).backgroundColor(Color.Transparent).enabled(this.vm.chapterIndex > 0)
          .responseRegion({ x: -3, y: -3, width: Size.minimumTouch, height: Size.minimumTouch })
          .accessibilityText('上一章').onClick(() => this.onPrevious())
        Slider({ value: this.vm.percentage, min: 0, max: 100, step: 1 })
          .layoutWeight(1).trackColor(this.palette.controlFill).selectedColor(this.palette.accent)
          .blockColor(this.palette.accent).trackThickness(2.5)
          .accessibilityText('阅读进度')
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.vm.seekPercentage(Math.round(value));
            }
          })
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(Size.chevron)
            .fontColor([this.vm.chapterIndex + 1 < this.vm.chapters.totalCount() ? this.palette.text : this.palette.secondaryText])
        }.width(38).height(38).backgroundColor(Color.Transparent)
          .responseRegion({ x: -3, y: -3, width: Size.minimumTouch, height: Size.minimumTouch })
          .enabled(this.vm.chapterIndex + 1 < this.vm.chapters.totalCount())
          .accessibilityText('下一章').onClick(() => this.onNext())
      }.width('100%').alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: Spacing.md, right: Spacing.md, top: 10, bottom: 6 })
    .backgroundEffect({
      radius: this.appearance.liquidGlassEnabled ? Radius.glassBlur : 0,
      saturation: 1.05,
      color: this.palette.glassTint(this.appearance.liquidGlassEnabled ? this.appearance.glassOpacity : 1)
    })
    .borderRadius(Radius.card)
    .border({ width: 0.5, color: this.palette.border })
  }
}

@ComponentV2
export struct ReaderChapterList {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Event onSelect: (index: number) => void = () => {};
  @Event onOpenTools: (tab: number) => void = () => {};
  @Local collapsed: number[] = [];
  @Local filter: string = '';
  @Local reversed: boolean = false;
  @Local searchFocused: boolean = false;

  aboutToAppear(): void {
    this.restoreCollapsed();
  }

  @Monitor('vm.documentRevision')
  documentChanged(): void {
    this.restoreCollapsed();
  }

  @Monitor('vm.chapterIndex')
  chapterChanged(): void {
    this.expandTo(-1);
  }

  private bookId(): string {
    return this.vm.book?.id ?? '';
  }

  private restoreCollapsed(): void {
    const chapters = this.vm.chaptersForList();
    const current = ReaderChapterTree.currentIndex(chapters, this.vm.currentChapterStart());
    const saved = this.bookId() ? LibraryStore.shared.tocState(this.bookId()) : [];
    this.collapsed = saved.length > 0 ? saved.filter((item: number) => item >= 0) :
      ReaderChapterTree.defaultCollapsed(chapters, current);
  }

  /** Expands the ancestor chain of a chapter without disturbing other branches. */
  private expandTo(chapterIndex: number): void {
    const chapters = this.vm.chaptersForList();
    if (chapters.length === 0) { return; }
    const index = chapterIndex >= 0 ? chapterIndex :
      ReaderChapterTree.currentIndex(chapters, this.vm.currentChapterStart());
    const ancestors = ReaderChapterTree.ancestors(chapters, index);
    const next = this.collapsed.filter((item: number) => ancestors.indexOf(item) < 0);
    if (next.length === this.collapsed.length) { return; }
    this.collapsed = next;
    this.persist();
  }

  private persist(): void {
    if (this.bookId()) { void LibraryStore.shared.saveTocState(this.bookId(), this.collapsed); }
  }

  private currentChapterIndex(chapters: TextChapter[]): number {
    const start = this.vm.currentChapterStart();
    for (let index = 0; index < chapters.length; index++) {
      if (chapters[index].paragraphIndex === start) { return index; }
    }
    return -1;
  }

  private initialRow(chapters: TextChapter[], rows: ChapterTreeRow[]): number {
    const current = this.currentChapterIndex(chapters);
    for (let row = 0; row < rows.length; row++) {
      if (rows[row].index === current) { return row; }
    }
    return Math.max(0, Math.min(rows.length - 1, current));
  }

  private toggle(index: number): void {
    this.collapsed = ReaderChapterTree.toggle(this.collapsed, index);
    this.persist();
  }

  private visibleRows(): ChapterTreeRow[] {
    const chapters = this.vm.chaptersForList();
    const keyword = this.filter.trim().toLowerCase();
    const rows = keyword ? ReaderChapterTree.visibleRows(chapters, []).filter((row: ChapterTreeRow) =>
      (chapters[row.index]?.title ?? '').toLowerCase().includes(keyword)) :
      ReaderChapterTree.visibleRows(chapters, this.collapsed);
    return this.reversed ? rows.slice().reverse() : rows;
  }

  private selectChapter(paragraphIndex: number, chapterIndex: number): void {
    this.expandTo(chapterIndex);
    this.onSelect(paragraphIndex);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: Spacing.sm }) {
      Text('目录').fontSize(Type.headline).fontWeight(FontWeight.Bold).fontColor(Paper.ink).width('100%')
        .padding({ top: Spacing.xs })
      ReaderChapterHeader({ vm: this.vm })
      ReaderChapterTabs({ selected: 0,
        onSelect: (index: number) => { if (index > 0) { this.onOpenTools(index === 1 ? 1 : 0); } },
        onSearch: () => { this.searchFocused = true; }, onImages: () => this.onOpenTools(2) })
      if (this.searchFocused || this.vm.chaptersForList().length > 24) {
        TextInput({ text: this.filter, placeholder: '筛选章节标题' })
          .height(36).fontSize(Type.label).fontColor(Paper.ink)
          .backgroundColor(Paper.cardAlt).borderRadius(Radius.pill)
          .width('100%').onChange((value: string) => { this.filter = value; })
      }
      List({ space: Spacing.xs, initialIndex: this.initialRow(this.vm.chaptersForList(), this.visibleRows()) }) {
        Repeat<ChapterTreeRow>(this.visibleRows())
          .each((ri: RepeatItem<ChapterTreeRow>) => {
            ListItem() {
              Row() {
                if (ri.item.hasChildren) {
                  Button({ type: ButtonType.Circle, stateEffect: true }) {
                    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(Size.chevron)
                      .fontColor([Paper.inkSoft])
                      .rotate({ angle: ri.item.expanded ? 90 : 0 })
                  }.width(30).height(30).backgroundColor(Color.Transparent)
                    .accessibilityText(ri.item.expanded ? '收起下级目录' : '展开下级目录')
                    .onClick(() => this.toggle(ri.item.index))
                } else {
                  Row().width(30).height(30)
                }
                Button({ type: ButtonType.Normal }) {
                  Row({ space: Spacing.sm }) {
                    Text(this.vm.chaptersForList()[ri.item.index].title)
                      .fontSize(ri.item.level > 0 ? Type.label : Type.body).lineHeight(21)
                      .fontColor(this.vm.chaptersForList()[ri.item.index].paragraphIndex === this.vm.currentChapterStart() ?
                        Palette.accent : Paper.ink)
                      .fontWeight(this.vm.chaptersForList()[ri.item.index].paragraphIndex === this.vm.currentChapterStart() ?
                        FontWeight.Medium : FontWeight.Regular)
                      .maxLines(2).textAlign(TextAlign.Start).layoutWeight(1)
                    Text(`${ri.item.index + 1}`)
                      .fontSize(Type.caption).fontColor(Paper.inkFaint).maxLines(1)
                    if (this.vm.chaptersForList()[ri.item.index].paragraphIndex === this.vm.currentChapterStart()) {
                      SymbolGlyph($r('sys.symbol.checkmark')).fontSize(Size.chevron)
                        .fontColor([Palette.accent])
                    }
                  }.width('100%').alignItems(VerticalAlign.Center)
                }.layoutWeight(1)
                  .padding({ left: Spacing.xs, right: Spacing.md, top: 8, bottom: 8 })
                  .borderRadius(12)
                  .backgroundColor(this.vm.chaptersForList()[ri.item.index].paragraphIndex === this.vm.currentChapterStart() ?
                    Paper.goldSoft : Color.Transparent)
                  .onClick(() => this.selectChapter(this.vm.chaptersForList()[ri.item.index].paragraphIndex, ri.item.index))
              }.width('100%').alignItems(VerticalAlign.Center)
                .padding({ left: Spacing.md + Math.min(ri.item.level, 6) * 14, right: Spacing.xs })
            }
          })
          .key((row: ChapterTreeRow) => {
            const chapter = this.vm.chaptersForList()[row.index];
            return `${row.index}:${chapter?.paragraphIndex ?? 0}:${row.level}:${chapter?.title ?? ''}:` +
              `${row.expanded}:${row.hasChildren}:${this.vm.currentChapterStart()}:${this.collapsed.length}`;
          
          })
          .virtualScroll()
      }.layoutWeight(1).width('100%').padding({ right: Spacing.sm })
        .scrollBar(BarState.On).scrollBarWidth(Spacing.xs).scrollBarColor(Paper.inkFaint)
      }.width('100%').height('100%')
        .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.md, bottom: Spacing.xl })
      ReaderChapterDock({
        onReverse: () => { this.reversed = !this.reversed; },
        onCollapse: () => {
          const chapters = this.vm.chaptersForList();
          const current = ReaderChapterTree.currentIndex(chapters, this.vm.currentChapterStart());
          this.collapsed = this.collapsed.length > 0 ? [] : ReaderChapterTree.defaultCollapsed(chapters, current);
          this.persist();
        },
        onLocate: () => this.expandTo(-1)
      })
    }.width('100%').height('100%')
  }
}

@ComponentV2
export struct ReaderAloudPanel {
  @Param aloud: ReaderAloud = new ReaderAloud();
  @Event onToggle: () => void = () => {};
  @Event onStop: () => void = () => {};

  build() {
    Column({ space: Spacing.md }) {
      Row({ space: Spacing.md }) {
        Text(this.aloud.starting ? '准备朗读…' : this.aloud.playing ? '正在朗读' : '朗读已暂停')
          .fontSize(Type.label).fontColor(Paper.ink).layoutWeight(1)
        Button(this.aloud.playing ? '暂停' : '继续')
          .enabled(!this.aloud.starting)
          .fontColor(Palette.onAccent).backgroundColor(Palette.accent)
          .borderRadius(Radius.pill).height(34).onClick(() => this.onToggle())
        Button('结束').backgroundColor(Palette.surfaceAlt).borderRadius(Radius.pill)
          .height(34).fontColor(Palette.textPrimary).onClick(() => this.onStop())
      }.width('100%')
      Row({ space: Spacing.sm }) {
        Text('语速').fontSize(Type.caption).fontColor(Paper.inkSoft)
        Select([{ value: '0.75×' }, { value: '1.0×' }, { value: '1.25×' }, { value: '1.5×' }, { value: '2.0×' }])
          .selected(ReaderAloudPanel.speedIndex(this.aloud.options.speed)).value(`${this.aloud.options.speed}×`)
          .font({ size: Type.caption }).fontColor(Paper.ink).backgroundColor(Paper.cardAlt)
          .onSelect((index: number) => { this.aloud.setSpeed(ReaderAloudPanel.speeds[index]); })
        Text('音色').fontSize(Type.caption).fontColor(Paper.inkSoft)
        Select([{ value: '女声' }, { value: '男声' }])
          .selected(this.aloud.options.voice === AloudVoice.male ? 1 : 0)
          .value(this.aloud.options.voice === AloudVoice.male ? '男声' : '女声')
          .font({ size: Type.caption }).fontColor(Paper.ink).backgroundColor(Paper.cardAlt)
          .onSelect((index: number) => { this.aloud.setVoice(index === 1 ? AloudVoice.male : AloudVoice.female); })
      }.width('100%')
      Row({ space: Spacing.sm }) {
        Text('定时停止').fontSize(Type.caption).fontColor(Paper.inkSoft)
        Select([{ value: '关闭' }, { value: '15 分钟' }, { value: '30 分钟' }, { value: '60 分钟' }])
          .selected(ReaderAloudPanel.sleepIndex(this.aloud.sleepMinutes))
          .value(this.aloud.sleepMinutes > 0 ? `${this.aloud.sleepMinutes} 分钟` : '关闭')
          .font({ size: Type.caption }).fontColor(Paper.ink).backgroundColor(Paper.cardAlt)
          .onSelect((index: number) => { this.aloud.setSleepTimer(ReaderAloudPanel.sleepOptions[index]); })
        if (this.aloud.sleepRemaining > 0) {
          Text(`剩余 ${ReaderAloudPanel.countdown(this.aloud.sleepRemaining)}`)
            .fontSize(Type.caption).fontColor(Paper.inkSoft).layoutWeight(1)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.aloud.error) {
        Text(this.aloud.error).fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%')
      }
    }.width('100%').padding(Spacing.lg)
      .backgroundColor(Paper.card)
      .borderRadius(Radius.card - 4)
      .border({ width: 0.5, color: Paper.hairline })
  }

  private static speeds: number[] = [0.75, 1, 1.25, 1.5, 2];
  private static speedIndex(speed: number): number {
    const index = ReaderAloudPanel.speeds.indexOf(speed);
    return index < 0 ? 1 : index;
  }
  private static sleepOptions: number[] = [0, 15, 30, 60];
  private static sleepIndex(minutes: number): number {
    const index = ReaderAloudPanel.sleepOptions.indexOf(minutes);
    return index < 0 ? 0 : index;
  }
  private static countdown(seconds: number): string {
    const whole = Math.max(0, Math.ceil(seconds));
    const minutes = Math.floor(whole / 60);
    const rest = `${whole % 60}`.padStart(2, '0');
    return `${minutes}:${rest}`;
  }
}

@ComponentV2
export struct ReaderHeaderBar {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param windowWidth: number = 0;
  @Param chromeVisible: boolean = true;
  @Param bookmarked: boolean = false;
  @Param bookmarkBusy: boolean = false;
  @Event onBack: () => void = () => {};
  @Event onToggleBookmark: () => void = () => {};
  @Event onOpenTools: (tab: number) => void = () => {};

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row({ space: Spacing.xs }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([Paper.ink])
          }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
            .accessibilityText('返回').id('readerBack').onClick(() => this.onBack())
          Text(this.vm.book?.title ?? '阅读').fontSize(Type.body).fontWeight(FontWeight.Medium)
            .fontColor(Paper.ink).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.bookmark')).fontSize(20)
              .fontColor([this.bookmarked ? Palette.accent : Paper.ink])
          }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
            .enabled(!this.vm.loading && !this.vm.error && !this.bookmarkBusy)
            .accessibilityText(this.bookmarked ? '移除当前书签' : '添加当前书签')
            .id('readerBookmark').onClick(() => this.onToggleBookmark())
            .gesture(LongPressGesture().onAction(() => this.onOpenTools(0)))
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(20).fontColor([Paper.ink])
          }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
            .enabled(!this.vm.loading && !this.vm.error).accessibilityText('书签与笔记').id('readerTools')
            .onClick(() => this.onOpenTools(2))
        }.width('100%').height(Size.readerCapsule)
          .padding({ left: Spacing.sm, right: Spacing.sm })
          .backgroundColor(Paper.sheet)
          .borderRadius(999)
          .border({ width: 0.5, color: Paper.hairline })
      }.width('100%')
        .padding({ left: ResponsiveLayout.inset(this.windowWidth, ResponsiveLayout.readerMax),
          right: ResponsiveLayout.inset(this.windowWidth, ResponsiveLayout.readerMax), top: AppEnv.topAvoidVp + Spacing.sm })
    }.width('100%').height(AppEnv.topAvoidVp + Spacing.sm + Size.readerCapsule)
      .opacity(this.chromeVisible ? 1 : 0)
      .translate({ y: this.chromeVisible ? 0 : -Size.readerToolbar })
      .animation({ curve: NativeUI.spring() })
      .hitTestBehavior(this.chromeVisible ? HitTestMode.Transparent : HitTestMode.None)
      .accessibilityLevel(this.chromeVisible ? 'auto' : 'no-hide-descendants')
  }
}
