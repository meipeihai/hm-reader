import { common } from '@kit.AbilityKit';
import { TextParagraph, TextRun } from '../../core/library/TextDocument';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { ReaderType, ReaderTypography, Spacing } from '../../core/theme/Tokens';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { ReaderScrollCallback } from './ReaderScrollCommands';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderImageResolver } from './ReaderImageResolver';
import { ReaderInlineImage } from './ReaderInlineImage';
import { ReaderLinkStore } from './ReaderLinkStore';
import { ReaderInsets } from './ReaderInsets';
import { FontStore } from '../../core/fonts/FontStore';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { ReaderNoteMarks, ReaderTextMark, ReaderTextSlice } from '../../core/reading/ReaderNoteMarks';
import { ReaderSelectionBar } from './ReaderSelectionBar';
import { ReaderNoteEditorState } from './ReaderNoteEditorState';
import { ReaderChapterEnd } from './ReaderChapterEnd';
import { ReaderTapGate } from './ReaderTapGate';
import { ReaderPreBlock } from './ReaderPreBlock';
/** Scroll-mode reading surface; kept separate so ReaderPage stays within its line budget. */
@ComponentV2
export struct ReaderScrollContent {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  @Param fontFamily: string = '';
  @Param windowWidth: number = 0;
  @Param scroller: ListScroller = new ListScroller();
  @Event onZoomImage: (source: string) => void = () => {};
  @Event onToggleChrome: () => void = () => {};
  @Event onReflowAppear: () => void = () => {};
  @Event onUserTouch: () => void = () => {};
  @Event onNextChapter: () => void = () => {};
  @Event onOpenChapters: () => void = () => {};
  @Event onOpenNotes: () => void = () => {};
  @Local noteStore: ReadingNoteStore = ReadingNoteStore.shared;
  @Local imageRevision: number = 0;
  @Local selStart: number = -1;
  @Local selEnd: number = -1;
  @Local selText: string = '';
  private linkTapAt: number = 0;
  private lastTap: number = 0;
  private unsubscribeAspect: (() => void) | undefined = undefined;
  private unsubscribeResolve: (() => void) | undefined = undefined;
  aboutToAppear(): void {
    this.unsubscribeAspect = ReaderImageMetrics.observe(() => { this.imageRevision++; });
    this.unsubscribeResolve = ReaderImageResolver.observe(() => { this.imageRevision++; });
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context && !this.noteStore.ready) { void this.noteStore.initialize(context); }
  }
  aboutToDisappear(): void {
    this.unsubscribeAspect?.(); this.unsubscribeResolve?.();
    this.unsubscribeAspect = undefined; this.unsubscribeResolve = undefined;
  }
  private contentWidth(): number {
    const inset = ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin);
    return Math.max(120, this.windowWidth - inset * 2);
  }
  private imageHeight(source: string, cover: boolean = false): number {
    void this.imageRevision;
    const width = this.contentWidth();
    if (cover) {
      const ratio = ReaderImageMetrics.ratio(source);
      const limit = Math.max(280, ResponsiveLayout.windowHeight > 0 ? ResponsiveLayout.windowHeight - 180 : 640);
      return Math.round(Math.max(240, Math.min(limit, ratio > 0 ? width / ratio : width * 1.45)));
    }
    return ReaderImageMetrics.heightFor(source, width, width / ReaderType.imageMaxPageRatio);
  }
  private imageWidth(source: string, cover: boolean = false): number {
    void this.imageRevision;
    return cover ? this.contentWidth() : ReaderImageMetrics.widthFor(source, this.contentWidth());
  }
  private indentChars(paragraph: TextParagraph): number {
    if (paragraph.heading || paragraph.listLevel !== undefined || paragraph.listMarker) { return 0; }
    return paragraph.indent !== undefined ? paragraph.indent : this.vm.layout.paragraphIndent;
  }
  private leftInset(paragraph: TextParagraph): number {
    const list = (paragraph.listLevel ?? 0) * Math.round(this.vm.fontSize * 1.5);
    const css = Math.round((paragraph.leftInset ?? 0) * this.vm.fontSize);
    return list + (paragraph.quote === true ? 12 : 0) + Math.max(0, css);
  }
  private rightInset(paragraph: TextParagraph): number {
    return Math.max(0, Math.round((paragraph.rightInset ?? 0) * this.vm.fontSize));
  }
  private lineHeightFor(paragraph: TextParagraph): number {
    const scale = (paragraph.lineHeight ?? 0) > 0 ? paragraph.lineHeight as number : 1;
    return Math.round(ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight, paragraph.heading) * scale * 100) / 100;
  }
  private topInset(paragraph: TextParagraph): number {
    const css = Math.round((paragraph.marginTop ?? 0) * this.vm.fontSize);
    return (paragraph.heading ? Spacing.xl : 0) + Math.max(0, css);
  }
  private bottomInset(paragraph: TextParagraph): number {
    const css = Math.round((paragraph.marginBottom ?? 0) * this.vm.fontSize);
    return (paragraph.heading ? Spacing.md : 0) + Math.max(0, css);
  }
  private wordBreakFor(paragraph: TextParagraph): WordBreak {
    if (paragraph.wordBreak === 'break-all') { return WordBreak.BREAK_ALL; }
    if (paragraph.wordBreak === 'normal' || paragraph.wordBreak === 'keep-all') { return WordBreak.NORMAL; }
    return WordBreak.BREAK_WORD;
  }
  private runFamily(run: TextRun): string {
    if (!run.fontFamily) { return this.fontFamily; }
    void FontStore.shared.revision;
    const mapped = FontStore.shared.embeddedFamily(run.fontFamily, run.bold === true, run.italic === true);
    return mapped ? `${mapped},${this.fontFamily}` : this.fontFamily;
  }
  private runLetterSpacing(paragraph: TextParagraph, run: TextRun): number {
    if (run.letterSpacing === undefined) { return this.vm.layout.letterSpacing; }
    const scaled = run.letterSpacing * this.runSize(paragraph, run);
    return Math.round(Math.max(-4, Math.min(16, scaled)) * 100) / 100;
  }
  private baseSize(paragraph: TextParagraph): number {
    return paragraph.heading ? ReaderTypography.headingSize(this.vm.fontSize) : this.vm.fontSize;
  }
  private baseWeight(paragraph: TextParagraph): number {
    return paragraph.heading ? Math.max(FontWeight.Medium, this.vm.layout.fontWeight) : this.vm.layout.fontWeight;
  }

  private runSize(paragraph: TextParagraph, run: TextRun): number {
    const factor = run.sup || run.sub ? 0.72 : (run.scale ?? 1);
    return Math.round(this.baseSize(paragraph) * factor * 100) / 100;
  }

  private displayRuns(paragraph: TextParagraph): TextRun[] {
    const runs = paragraph.runs ?? [];
    if (!paragraph.listMarker) { return runs; }
    const marker: TextRun = { text: `${paragraph.listMarker} ` };
    return [marker].concat(runs);
  }

  private marksCache: ReaderTextMark[] = [];
  private marksKey: string = '';
  private marks(): ReaderTextMark[] {
    const key = `${this.noteStore.revision}|${this.vm.book?.id ?? ''}`;
    if (key !== this.marksKey) {
      this.marksKey = key;
      this.marksCache = ReaderNoteMarks.fromNotes(this.noteStore.notes, this.vm.book?.id ?? '');
    }
    return this.marksCache;
  }

  private runSlices(paragraph: TextParagraph, run: TextRun, index: number): ReaderTextSlice[] {
    const runs = this.displayRuns(paragraph);
    let prefix = 0;
    for (let cursor = 0; cursor < index && cursor < runs.length; cursor++) { prefix += runs[cursor].text.length; }
    const markerLength = paragraph.listMarker ? paragraph.listMarker.length + 1 : 0;
    const start = markerLength > 0 && index === 0 ? paragraph.offset - 100000 : paragraph.offset + prefix - markerLength;
    return ReaderNoteMarks.slices(run.text, start, this.marks(), this.vm.highlightStart, this.vm.highlightEnd);
  }

  private plainSlices(paragraph: TextParagraph): ReaderTextSlice[] {
    const text = paragraph.listMarker ? `${paragraph.listMarker} ${paragraph.text}` : paragraph.text;
    const start = paragraph.listMarker ? paragraph.offset - paragraph.listMarker.length - 1 : paragraph.offset;
    return ReaderNoteMarks.slices(text, start, this.marks(), this.vm.highlightStart, this.vm.highlightEnd);
  }

  private captureSelection(paragraph: TextParagraph, start: number, end: number): void {
    const from = Math.max(0, Math.min(paragraph.text.length, start));
    const to = Math.max(from, Math.min(paragraph.text.length, end));
    if (to <= from) {
      this.dismissSelection();
      return;
    }
    this.selStart = paragraph.offset + from;
    this.selEnd = paragraph.offset + to;
    this.selText = paragraph.text.slice(from, to);
    ReaderTapGate.selectionChanged(true, () => this.dismissSelection());
  }

  private dismissSelection(): void {
    this.selStart = -1;
    this.selEnd = -1;
    this.selText = '';
    if (ReaderTapGate.hasSelection) { ReaderTapGate.selectionChanged(false); }
  }

  private activateLink(link: string): void {
    if (!link) { return; }
    this.linkTapAt = Date.now();
    ReaderTapGate.hold();
    ReaderLinkStore.shared.activate(link);
  }

  private openNote(noteId: string): void {
    if (!noteId) { return; }
    this.linkTapAt = Date.now();
    ReaderTapGate.hold();
    this.dismissSelection();
    ReaderNoteEditorState.shared.open(noteId);
  }

  /** Any tap on body text toggles chrome; a tap while selecting just dismisses the selection. */
  private onTextTap(): void {
    const now = Date.now();
    if (now - this.lastTap < 160) { return; }
    this.lastTap = now;
    setTimeout(() => { this.performBodyTap(); }, 0);
  }

  private performBodyTap(): void {
    if (ReaderTapGate.blocked()) { return; }
    if (this.selEnd > this.selStart) { this.dismissSelection(); return; }
    this.onToggleChrome();
  }

  private textAlignFor(paragraph: TextParagraph): TextAlign {
    if (paragraph.heading) { return TextAlign.Start; }
    if (paragraph.align === 'center') { return TextAlign.Center; }
    if (paragraph.align === 'right') { return TextAlign.End; }
    if (paragraph.align === 'justify') { return TextAlign.JUSTIFY; }
    if (paragraph.align === 'left') { return TextAlign.Start; }
    if (paragraph.centered === true) { return TextAlign.Center; }
    return this.vm.layout.textJustify > 0 ? TextAlign.JUSTIFY : TextAlign.Start;
  }

  private scrollCallback(): (start: number, end: number) => void {
    const callback = new ReaderScrollCallback(
      (start: number, end: number) => this.vm.updatePosition(start, end, this.vm.documentRevision),
      this.vm.documentRevision);
    return (start: number, end: number): void => callback.update(start, end);
  }

  @Builder
  richParagraph(paragraph: TextParagraph) {
    Text() {
      ForEach(this.displayRuns(paragraph), (run: TextRun, index: number) => {
        if (run.image) {
          ImageSpan(ReaderImageResolver.uri(run.image))
            .width(Math.max(14, Math.round(this.vm.fontSize * 1.15)))
            .height(Math.max(14, Math.round(this.vm.fontSize * 1.15)))
            .verticalAlign(ImageSpanAlignment.CENTER).objectFit(ImageFit.Contain)
            .onClick(() => { if (run.link) { this.activateLink(run.link); } })
        } else {
          ForEach(this.runSlices(paragraph, run, index), (slice: ReaderTextSlice, sliceIndex: number) => {
            Span(slice.text)
              .fontWeight(run.bold ? FontWeight.Bold : this.vm.layout.fontWeight)
              .fontStyle(run.italic ? FontStyle.Italic : FontStyle.Normal)
              .fontSize(this.runSize(paragraph, run))
              .fontFamily(this.runFamily(run))
              .letterSpacing(this.runLetterSpacing(paragraph, run))
              .fontColor(run.link ? this.appearance.readerPalette.accent : this.appearance.readerPalette.text)
              .decoration({
                type: run.underline || slice.underline || run.link ? TextDecorationType.Underline : TextDecorationType.None,
                color: run.link ? this.appearance.readerPalette.accent :
                  (slice.underline ? slice.underlineColor : this.appearance.readerPalette.text)
              })
              .textBackgroundStyle({ color: slice.fill.length > 0 ? slice.fill : Color.Transparent, radius: 3 })
              .onClick(() => { if (run.link) { this.activateLink(run.link); } else if (slice.noteId) { this.openNote(slice.noteId); } })
          }, (slice: ReaderTextSlice, sliceIndex: number) =>
            `${sliceIndex}:${slice.text.length}:${slice.fill}:${slice.underline}:${slice.underlineColor}`)
        }
      }, (run: TextRun, index: number) => `${paragraph.offset}:${index}:${run.text.length}:${run.bold}:` +
        `${run.letterSpacing ?? 0}:${run.fontFamily ?? ''}:${run.link ?? ''}:` +
        `${this.vm.highlightStart}:${this.vm.highlightEnd}`)
    }
    .fontFamily(this.fontFamily)
    .fontSize(this.baseSize(paragraph))
    .fontWeight(this.baseWeight(paragraph))
    .lineHeight(this.lineHeightFor(paragraph))
    .letterSpacing(this.vm.layout.letterSpacing)
    .wordBreak(this.wordBreakFor(paragraph))
    .textIndent(ReaderTypography.indent(this.vm.fontSize, this.indentChars(paragraph)))
    .textAlign(this.textAlignFor(paragraph))
    .minFontScale(1).maxFontScale(1)
    .fontColor(this.appearance.readerPalette.text).width('100%')
    .padding({ left: this.leftInset(paragraph), right: this.rightInset(paragraph),
      top: this.topInset(paragraph), bottom: this.bottomInset(paragraph) })
    .copyOption(CopyOptions.LocalDevice)
    .onTextSelectionChange((start: number, end: number) => this.captureSelection(paragraph, start, end))
    .onClick(() => this.onTextTap())
    .border({ width: { left: paragraph.quote === true ? 3 : 0 }, color: this.appearance.readerPalette.accent })
  }

  @Builder
  tableRow(paragraph: TextParagraph) {
    Scroll() {
      Row() {
        ForEach(paragraph.cells ?? [], (cell: string, index: number) => {
          Text(cell.length > 0 ? cell : ' ')
            .fontFamily(this.fontFamily)
            .fontSize(Math.max(12, this.vm.fontSize - 2))
            .fontWeight(paragraph.tableHeader === true ? FontWeight.Medium : this.vm.layout.fontWeight)
            .fontColor(this.appearance.readerPalette.text)
            .lineHeight(Math.round(this.vm.fontSize * 1.5 * 100) / 100)
            .padding(6).layoutWeight(1).constraintSize({ minWidth: 88 })
            .border({ width: 0.5, color: this.appearance.readerPalette.border })
            .backgroundColor(paragraph.tableHeader === true ? this.appearance.readerPalette.controlFill : Color.Transparent)
        }, (cell: string, index: number) => `${paragraph.offset}:${index}:${cell.length}`)
      }.width('100%').alignItems(VerticalAlign.Top)
    }
    .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        List({ space: this.vm.layout.paragraphGap, initialIndex: this.vm.initialIndex, scroller: this.scroller }) {
          LazyForEach(this.vm.paragraphs, (paragraph: TextParagraph) => {
            ListItem() {
              Column() {
                if (paragraph.rule === true) {
                  Divider().width('40%').color(this.appearance.readerPalette.border).strokeWidth(1)
                    .margin({ top: Spacing.md, bottom: Spacing.md })
                } else if (paragraph.cells && paragraph.cells.length > 0) {
                  this.tableRow(paragraph)
                } else if (paragraph.pre === true && !(paragraph.runs && paragraph.runs.length > 0)) {
                  ReaderPreBlock({ text: paragraph.text, fontFamily: this.fontFamily,
                    fontSize: Math.max(12, this.vm.fontSize - 2),
                    lineHeight: Math.round(this.vm.fontSize * this.vm.layout.lineHeight * 100) / 100,
                    palette: this.appearance.readerPalette })
                } else if (paragraph.image) {
                  ReaderInlineImage({ source: paragraph.image, imageHeight: this.imageHeight(paragraph.image, paragraph.cover === true),
                    imageWidth: this.imageWidth(paragraph.image, paragraph.cover === true), darkTone: this.appearance.readerPalette.dark,
                    revision: this.imageRevision, onExpand: (source: string) => this.onZoomImage(source) })
                } else if (paragraph.runs && paragraph.runs.length > 0) {
                  this.richParagraph(paragraph)
                } else {
                  Text() {
                    ForEach(this.plainSlices(paragraph), (slice: ReaderTextSlice, index: number) => {
                      Span(slice.text)
                        .decoration({
                          type: slice.underline ? TextDecorationType.Underline : TextDecorationType.None,
                          color: slice.underline ? slice.underlineColor : this.appearance.readerPalette.text
                        })
                        .textBackgroundStyle({ color: slice.fill.length > 0 ? slice.fill : Color.Transparent, radius: 3 })
                        .onClick(() => { if (slice.noteId) { this.openNote(slice.noteId); } })
                    }, (slice: ReaderTextSlice, index: number) =>
                      `${index}:${slice.text.length}:${slice.fill}:${slice.underline}:${slice.underlineColor}`)
                  }
                  .fontFamily(this.fontFamily)
                  .fontSize(this.baseSize(paragraph))
                  .fontWeight(this.baseWeight(paragraph))
                  .lineHeight(this.lineHeightFor(paragraph))
                  .letterSpacing(this.vm.layout.letterSpacing)
                  .wordBreak(this.wordBreakFor(paragraph))
                  .textIndent(ReaderTypography.indent(this.vm.fontSize, this.indentChars(paragraph)))
                  .textAlign(this.textAlignFor(paragraph))
                  .minFontScale(1).maxFontScale(1)
                  .fontColor(this.appearance.readerPalette.text).width('100%')
                  .padding({ left: this.leftInset(paragraph), right: this.rightInset(paragraph),
                    top: this.topInset(paragraph), bottom: this.bottomInset(paragraph) })
                  .copyOption(CopyOptions.LocalDevice)
                  .onTextSelectionChange((start: number, end: number) => this.captureSelection(paragraph, start, end))
                  .onClick(() => this.onTextTap())
                }
              }.width('100%').alignItems(HorizontalAlign.Start).id(`readerParagraph-${paragraph.offset}`)
            }
          }, (paragraph: TextParagraph) => `${paragraph.offset}`)
          ListItem() {
            ReaderChapterEnd({ vm: this.vm, palette: this.appearance.readerPalette,
              onNextChapter: () => { ReaderTapGate.hold(); this.onNextChapter(); },
              onOpenChapters: () => { ReaderTapGate.hold(); this.onOpenChapters(); },
              onOpenNotes: () => { ReaderTapGate.hold(); this.onOpenNotes(); } })
          }.id('readerChapterEnd')
        }
        .width('100%').layoutWeight(1)
        .padding({ left: ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin),
          right: ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin) })
        .clip(true)
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .onAppear(() => this.onReflowAppear())
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.onUserTouch(); }
        })
        .onScrollIndex(this.scrollCallback())
        // Parallel tap reaches text nodes that consume clicks; deduped by onTextTap.
        .parallelGesture(TapGesture().onAction(() => this.onTextTap()))
      }.width('100%').height('100%')
        // Chrome is an overlay: visibility must never change the reading viewport or its anchor.
        .padding({ top: ReaderInsets.top(this.vm.layout), bottom: ReaderInsets.bottom(this.vm.layout) })
      if (this.selEnd > this.selStart) {
        ReaderSelectionBar({ bookId: this.vm.book?.id ?? '', bookTitle: this.vm.book?.title ?? '',
          chapter: this.vm.chapterTitle, start: this.selStart, end: this.selEnd, excerpt: this.selText,
          palette: this.appearance.readerPalette, onDismiss: () => this.dismissSelection() })
          .margin({ left: Math.max(16, ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin)),
            right: Math.max(16, ResponsiveLayout.readerInset(this.windowWidth, this.vm.layout.horizontalMargin)),
            bottom: ReaderInsets.bottom(this.vm.layout) + 12 })
      }
    }.width('100%').height('100%')
  }
}
