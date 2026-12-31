import { common } from '@kit.AbilityKit';
import { TextRun } from '../../core/library/TextDocument';
import { ReaderType, ReaderTypography } from '../../core/theme/ReaderTokens';
import { ReaderFragment, ReaderLeaf } from './ReaderModel';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderImageResolver } from './ReaderImageResolver';
import { ReaderLinkStore } from './ReaderLinkStore';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { FontCatalog } from '../../core/fonts/FontCatalog';
import { FontStore } from '../../core/fonts/FontStore';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { ReaderNoteMarks, ReaderTextMark, ReaderTextSlice } from '../../core/reading/ReaderNoteMarks';
import { ReaderSelectionBar } from './ReaderSelectionBar';
import { ReaderNoteEditorState } from './ReaderNoteEditorState';
import { ReaderTapGate } from './ReaderTapGate';
import { ReaderPreBlock } from './ReaderPreBlock';

/** A page is a native component so replacing its @Param also replaces its text nodes. */
@ComponentV2
export struct ReaderLeafView {
  @Param page: ReaderLeaf | undefined = undefined;
  @Param pageToken: number = 0;
  @Param bookId: string = '';
  @Param bookTitle: string = '';
  @Param chapter: string = '';
  @Param aloudStart: number = -1;
  @Param aloudEnd: number = -1;
  @Param fontSize: number = ReaderType.min;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param horizontalMargin: number = 0;
  @Param lineHeight: number = ReaderType.lineHeightRatio;
  @Param paragraphGap: number = ReaderType.paragraphGap;
  @Param letterSpacing: number = 0;
  @Param fontWeight: number = FontWeight.Normal;
  @Param fontFamily: string = FontCatalog.systemFamily;
  @Param paragraphIndent: number = 0;
  @Param textJustify: boolean = false;
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param transparent: boolean = false;
  @Event onZoomImage: (source: string) => void = () => {};
  /** Reports a tap in viewport x coordinates so every text node can toggle chrome / turn pages. */
  @Event onTapAt: (x: number) => void = () => {};
  /** Reports the natural (unclipped) content height so the surface can tune the page budget. */
  @Param reportHeight: boolean = false;
  @Event onContentHeight: (height: number, offset: number) => void = () => {};
  private linkTapAt: number = 0;
  @Local noteStore: ReadingNoteStore = ReadingNoteStore.shared;
  @Local imageRevision: number = 0;
  @Local selStart: number = -1;
  @Local selEnd: number = -1;
  @Local selText: string = '';
  private unsubscribeResolve: (() => void) | undefined = undefined;

  aboutToAppear(): void {
    this.unsubscribeResolve = ReaderImageResolver.observe(() => { this.imageRevision++; });
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context && !this.noteStore.ready) { void this.noteStore.initialize(context); }
  }

  aboutToDisappear(): void {
    this.unsubscribeResolve?.();
    this.unsubscribeResolve = undefined;
  }

  @Builder
  imageBlock(source: string, height: number, width: number = 0) {
    Column() {
      if (ReaderImageResolver.uri(source)) {
        Stack() {
          Image(ReaderImageResolver.uri(source)).width(width > 0 ? width : '100%').height(height)
            .objectFit(ImageFit.Contain)
            .onComplete((event: ImageLoadResult) => {
              const ui = this.getUIContext();
              ReaderImageMetrics.record(source, event.width, event.height, ui.px2vp(event.width), ui.px2vp(event.height));
            })
            .onClick(() => this.onZoomImage(source))
          if (this.palette.dark) {
            Blank().width(width > 0 ? width : '100%').height(height).backgroundColor('#26FFFFFF')
              .hitTestBehavior(HitTestMode.None)
          }
        }.width(width > 0 ? width : '100%').height(height)
      } else {
        Column().width(width > 0 ? width : '100%').height(height).backgroundColor(this.palette.controlFill)
      }
    }.width('100%').alignItems(HorizontalAlign.Center)
  }

  private textAlignFor(fragment: ReaderFragment): TextAlign {
    if (fragment.heading) { return TextAlign.Start; }
    if (fragment.align === 'center') { return TextAlign.Center; }
    if (fragment.align === 'right') { return TextAlign.End; }
    if (fragment.align === 'justify') { return TextAlign.JUSTIFY; }
    if (fragment.align === 'left') { return TextAlign.Start; }
    if (fragment.centered) { return TextAlign.Center; }
    return this.textJustify ? TextAlign.JUSTIFY : TextAlign.Start;
  }

  private baseWeight(fragment: ReaderFragment): number {
    return fragment.heading ? Math.max(FontWeight.Medium, this.fontWeight) : this.fontWeight;
  }

  private baseSize(fragment: ReaderFragment): number {
    return fragment.heading ? ReaderTypography.headingSize(this.fontSize) : this.fontSize;
  }

  private runSize(fragment: ReaderFragment, run: TextRun): number {
    const base = this.baseSize(fragment);
    const factor = run.sup || run.sub ? 0.72 : (run.scale ?? 1);
    return Math.round(base * factor * 100) / 100;
  }

  private inlineSize(): number {
    return Math.max(14, Math.round(this.fontSize * 1.15));
  }

  private leftInset(fragment: ReaderFragment): number {
    const list = fragment.listLevel * Math.round(this.fontSize * 1.5);
    const css = Math.round((fragment.leftInsetEm ?? 0) * this.fontSize);
    return list + (fragment.quote ? 12 : 0) + Math.max(0, css);
  }

  private rightInset(fragment: ReaderFragment): number {
    return Math.max(0, Math.round((fragment.rightInsetEm ?? 0) * this.fontSize));
  }

  private lineHeightFor(fragment: ReaderFragment): number {
    const scale = (fragment.lineHeightScale ?? 0) > 0 ? fragment.lineHeightScale : 1;
    return Math.round(ReaderTypography.lineHeight(this.fontSize, this.lineHeight, fragment.heading) * scale * 100) / 100;
  }

  private wordBreakFor(fragment: ReaderFragment): WordBreak {
    if (fragment.wordBreak === 'break-all') { return WordBreak.BREAK_ALL; }
    if (fragment.wordBreak === 'normal' || fragment.wordBreak === 'keep-all') { return WordBreak.NORMAL; }
    return WordBreak.BREAK_WORD;
  }

  private runFamily(run: TextRun): string {
    if (!run.fontFamily) { return this.fontFamily; }
    void FontStore.shared.revision;
    const mapped = FontStore.shared.embeddedFamily(run.fontFamily, run.bold === true, run.italic === true);
    return mapped ? `${mapped},${this.fontFamily}` : this.fontFamily;
  }

  private runLetterSpacing(fragment: ReaderFragment, run: TextRun): number {
    if (run.letterSpacing === undefined) { return this.letterSpacing; }
    const scaled = run.letterSpacing * this.runSize(fragment, run);
    return Math.round(Math.max(-4, Math.min(16, scaled)) * 100) / 100;
  }

  private indentFor(fragment: ReaderFragment): number {
    if (fragment.listLevel > 0 || fragment.listMarker) { return 0; }
    return ReaderTypography.indent(this.fontSize, fragment.indentChars);
  }

  private displayRuns(fragment: ReaderFragment): TextRun[] {
    if (!fragment.listMarker) { return fragment.runs; }
    const marker: TextRun = { text: `${fragment.listMarker} ` };
    return [marker].concat(fragment.runs);
  }

  private marksFor(fragment: ReaderFragment): ReaderTextMark[] {
    void this.noteStore.revision;
    return ReaderNoteMarks.fromNotes(this.noteStore.notes, this.bookId);
  }

  /** Slices one run at note edges and the sentence being read aloud. */
  private runSlices(fragment: ReaderFragment, run: TextRun, index: number): ReaderTextSlice[] {
    const runs = this.displayRuns(fragment);
    let prefix = 0;
    for (let cursor = 0; cursor < index && cursor < runs.length; cursor++) { prefix += runs[cursor].text.length; }
    const markerLength = fragment.listMarker ? fragment.listMarker.length + 1 : 0;
    const start = markerLength > 0 && index === 0 ? fragment.offset - 100000 : fragment.offset + prefix - markerLength;
    return ReaderNoteMarks.slices(run.text, start, this.marksFor(fragment), this.aloudStart, this.aloudEnd);
  }

  private plainSlices(fragment: ReaderFragment): ReaderTextSlice[] {
    const text = fragment.listMarker ? `${fragment.listMarker} ${fragment.text}` : fragment.text;
    const start = fragment.listMarker ? fragment.offset - fragment.listMarker.length - 1 : fragment.offset;
    return ReaderNoteMarks.slices(text, start, this.marksFor(fragment), this.aloudStart, this.aloudEnd);
  }

  private captureSelection(fragment: ReaderFragment, start: number, end: number): void {
    const from = Math.max(0, Math.min(fragment.text.length, start));
    const to = Math.max(from, Math.min(fragment.text.length, end));
    if (to <= from) {
      this.dismissSelection();
      return;
    }
    this.selStart = fragment.offset + from;
    this.selEnd = fragment.offset + to;
    this.selText = fragment.text.slice(from, to);
    ReaderTapGate.selectionChanged(true, () => this.dismissSelection());
  }

  private dismissSelection(): void {
    this.selStart = -1;
    this.selEnd = -1;
    this.selText = '';
    if (ReaderTapGate.hasSelection) { ReaderTapGate.selectionChanged(false); }
  }

  private reportBody(area: Area): void {
    if (!this.reportHeight || !this.page) { return; }
    const height = Number(area.height);
    if (Number.isFinite(height) && height > 0) { this.onContentHeight(height, this.page.offset); }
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

  /** Text nodes swallow the surface tap when selectable, so forward it explicitly. */
  private textTap(event: ClickEvent): void {
    if (Date.now() - this.linkTapAt < 250) { return; }
    if (this.selEnd > this.selStart) { this.dismissSelection(); return; }
    this.onTapAt(event.x + this.horizontalMargin);
  }

  @Builder
  richText(fragment: ReaderFragment) {
    Text() {
      ForEach(this.displayRuns(fragment), (run: TextRun, index: number) => {
        if (run.image) {
          ImageSpan(ReaderImageResolver.uri(run.image))
            .width(this.inlineSize()).height(this.inlineSize())
            .verticalAlign(ImageSpanAlignment.CENTER).objectFit(ImageFit.Contain)
            .onClick(() => { if (run.link) { this.activateLink(run.link); } })
        } else {
          ForEach(this.runSlices(fragment, run, index), (slice: ReaderTextSlice, sliceIndex: number) => {
            Span(slice.text)
              .fontWeight(run.bold ? FontWeight.Bold : this.fontWeight)
              .fontStyle(run.italic ? FontStyle.Italic : FontStyle.Normal)
              .fontSize(this.runSize(fragment, run))
              .fontFamily(this.runFamily(run))
              .letterSpacing(this.runLetterSpacing(fragment, run))
              .fontColor(run.link ? this.palette.accent : this.palette.text)
              .decoration({
                type: run.underline || slice.underline || run.link ? TextDecorationType.Underline : TextDecorationType.None,
                color: run.link ? this.palette.accent : (slice.underline ? slice.underlineColor : this.palette.text)
              })
              .textBackgroundStyle({ color: slice.fill.length > 0 ? slice.fill : Color.Transparent, radius: 3 })
              .onClick(() => { if (run.link) { this.activateLink(run.link); } else if (slice.noteId) { this.openNote(slice.noteId); } })
          }, (slice: ReaderTextSlice, sliceIndex: number) =>
            `${sliceIndex}:${slice.text.length}:${slice.fill}:${slice.underline}:${slice.underlineColor}`)
        }
      }, (run: TextRun, index: number) => `${this.pageToken}:${fragment.offset}:${index}:${run.text.length}:${run.bold}:` +
        `${run.letterSpacing ?? 0}:${run.fontFamily ?? ''}:${run.link ?? ''}:${this.imageRevision}:${this.noteStore.revision}:` +
        `${this.aloudStart}:${this.aloudEnd}`)
    }
    .fontFamily(this.fontFamily)
    .fontSize(this.baseSize(fragment))
    .fontWeight(this.baseWeight(fragment))
    .lineHeight(this.lineHeightFor(fragment))
    .letterSpacing(this.letterSpacing)
    .wordBreak(this.wordBreakFor(fragment))
    .textIndent(this.indentFor(fragment))
    .textAlign(this.textAlignFor(fragment))
    .minFontScale(1).maxFontScale(1)
    .fontColor(this.palette.text).width('100%')
    .padding({ left: this.leftInset(fragment), right: this.rightInset(fragment), top: fragment.top,
      bottom: fragment.bottom })
    .copyOption(CopyOptions.LocalDevice)
    .onTextSelectionChange((start: number, end: number) => this.captureSelection(fragment, start, end))
    .onClick((event: ClickEvent) => this.textTap(event))
    .border({ width: { left: fragment.quote ? 3 : 0 }, color: this.palette.accent })
  }

  @Builder
  tableRow(fragment: ReaderFragment) {
    Scroll() {
      Row() {
        ForEach(fragment.cells, (cell: string, index: number) => {
          Text(cell.length > 0 ? cell : ' ')
            .fontFamily(this.fontFamily)
            .fontSize(Math.max(12, this.fontSize - 2))
            .fontWeight(fragment.tableHeader ? FontWeight.Medium : this.fontWeight)
            .fontColor(this.palette.text)
            .lineHeight(Math.round(this.fontSize * 1.5 * 100) / 100)
            .padding(6)
            .layoutWeight(1)
            .constraintSize({ minWidth: 88 })
            .border({ width: 0.5, color: this.palette.border })
            .backgroundColor(fragment.tableHeader ? this.palette.controlFill : Color.Transparent)
        }, (cell: string, index: number) => `${this.pageToken}:${fragment.offset}:${index}:${cell.length}`)
      }.width('100%').alignItems(VerticalAlign.Top)
    }
    .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // The scroll container never moves, but it measures the body unconstrained so the
        // surface learns the real painted height instead of a clamped viewport height.
        Scroll() {
          Column({ space: this.paragraphGap }) {
            if (this.page) {
              ForEach(this.page.fragments, (fragment: ReaderFragment) => {
            if (fragment.rule) {
              Column() {
                Divider().width('40%').color(this.palette.border).strokeWidth(1)
              }.width('100%').height(fragment.height).justifyContent(FlexAlign.Center)
            } else if (fragment.cells.length > 0) {
              this.tableRow(fragment)
            } else if (fragment.pre && fragment.runs.length === 0) {
              ReaderPreBlock({ text: fragment.text, fontFamily: this.fontFamily,
                fontSize: Math.max(12, this.fontSize - 2), lineHeight: this.lineHeightFor(fragment),
                palette: this.palette })
            } else if (fragment.image) {
              this.imageBlock(fragment.image, fragment.height, fragment.imageWidth)
            } else if (fragment.runs.length > 0 || fragment.listMarker.length > 0) {
              this.richText(fragment)
            } else {
              Text() {
                ForEach(this.plainSlices(fragment), (slice: ReaderTextSlice, index: number) => {
                  Span(slice.text)
                    .decoration({
                      type: slice.underline ? TextDecorationType.Underline : TextDecorationType.None,
                      color: slice.underline ? slice.underlineColor : this.palette.text
                    })
                    .textBackgroundStyle({ color: slice.fill.length > 0 ? slice.fill : Color.Transparent, radius: 3 })
                    .onClick(() => { if (slice.noteId) { this.openNote(slice.noteId); } })
                }, (slice: ReaderTextSlice, index: number) =>
                  `${index}:${slice.text.length}:${slice.fill}:${slice.underline}:${slice.underlineColor}`)
              }
              .fontFamily(this.fontFamily)
              .fontSize(this.baseSize(fragment))
              .fontWeight(this.baseWeight(fragment))
              .lineHeight(this.lineHeightFor(fragment))
              .letterSpacing(this.letterSpacing)
              .wordBreak(this.wordBreakFor(fragment))
              .textIndent(this.indentFor(fragment))
              .textAlign(this.textAlignFor(fragment))
              .minFontScale(1).maxFontScale(1)
              .fontColor(this.palette.text).width('100%')
              .padding({ left: this.leftInset(fragment), right: this.rightInset(fragment),
                top: fragment.top, bottom: fragment.bottom })
              .copyOption(CopyOptions.LocalDevice)
              .onTextSelectionChange((start: number, end: number) => this.captureSelection(fragment, start, end))
              .onClick((event: ClickEvent) => this.textTap(event))
            }
          }, (fragment: ReaderFragment) =>
            `${this.pageToken}:${fragment.offset}:${fragment.text.length}:${fragment.heading}:${fragment.firstLine}:` +
            `${fragment.indentChars}:${fragment.centered}:${fragment.runs.length}:${fragment.cells.length}:${fragment.rule}:` +
            `${fragment.listMarker}:${fragment.listLevel}:${fragment.quote}:${fragment.align}:${fragment.imageWidth}:` +
            `${fragment.lineHeightScale}:${fragment.leftInsetEm}:${fragment.rightInsetEm}:${fragment.wordBreak}:` +
            `${fragment.cover}:${this.paragraphIndent}:${this.textJustify}:${this.imageRevision}:${this.noteStore.revision}:` +
            `${this.aloudStart}:${this.aloudEnd}`)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
            .onAreaChange((_old: Area, area: Area) => this.reportBody(area))
        }
        .width('100%').height('100%').scrollBar(BarState.Off).edgeEffect(EdgeEffect.None)
        .enableScrollInteraction(false)
      }.width('100%').height('100%')
        .padding({ left: this.horizontalMargin, right: this.horizontalMargin, top: this.topInset, bottom: this.bottomInset })
        .backgroundColor(this.transparent ? Color.Transparent : this.palette.background)
        .clip(true)
        .hitTestBehavior(HitTestMode.Transparent)
      if (this.selEnd > this.selStart) {
        ReaderSelectionBar({ bookId: this.bookId, bookTitle: this.bookTitle, chapter: this.chapter,
          start: this.selStart, end: this.selEnd, excerpt: this.selText, palette: this.palette,
          onDismiss: () => this.dismissSelection() })
          .margin({ left: this.horizontalMargin, right: this.horizontalMargin, bottom: Math.max(12, this.bottomInset + 8) })
      }
    }.width('100%').height('100%')
  }
}
