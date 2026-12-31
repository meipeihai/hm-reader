import { ReaderType, ReaderTypography } from '../../core/theme/Tokens';
import { ReaderPagination } from './ReaderPagination';
import { ReaderLeaf } from './ReaderModel';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderLeafView } from './ReaderLeafView';
import { ReaderInsets } from './ReaderInsets';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderBrightness } from './ReaderBrightness';
import { ReaderPageTuner } from './ReaderPageTuner';
import { ReaderPageSetup } from './ReaderPageSetup';
import { ReaderTapGate } from './ReaderTapGate';

/**
 * Wide-screen two-page spread for reflowed books. It reuses the single-page paginator at
 * half width, paints two consecutive leaves side by side and reports the left page position.
 */
@ComponentV2
export struct ReaderSpreadSurface {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param fontFamily: string = '';
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param bookId: string = '';
  @Param bookTitle: string = '';
  @Param transparentBackground: boolean = false;
  @Param chromeVisible: boolean = false;
  @Local dim: ReaderBrightness = ReaderBrightness.shared;
  @Event onToggleChrome: () => void = () => {};
  @Event onZoomImage: (source: string) => void = () => {};
  @Local left: ReaderLeaf | undefined = undefined;
  @Local right: ReaderLeaf | undefined = undefined;
  @Local viewportWidth: number = 0;
  @Local viewportHeight: number = 0;
  @Local busy: boolean = true;
  @Local moving: boolean = false;
  @Local fade: number = 1;
  @Local failure: string = '';
  private paginator: ReaderPagination | undefined = undefined;
  private epoch: number = 0;
  private pageWidth: number = 0;
  private unsubscribeImages: (() => void) | undefined = undefined;
  private unsubscribeInsets: (() => void) | undefined = undefined;
  private brightnessStart: number = 0;
  private baseKey: string = ''; private lastTap: number = 0;
  private leftHeight: number = 0; private rightHeight: number = 0;
  private leftOffset: number = -1; private rightOffset: number = -1;

  aboutToAppear(): void {
    this.unsubscribeImages = ReaderImageMetrics.observe(() => {
      if (this.paginator) { this.paginator.invalidate(); }
      this.prepare(true);
    });
    this.unsubscribeInsets = ReaderInsets.observe(() => { this.prepare(true); });
  }

  aboutToDisappear(): void {
    this.epoch++;
    this.unsubscribeImages?.();
    this.unsubscribeImages = undefined;
    this.unsubscribeInsets?.();
    this.unsubscribeInsets = undefined;
    this.paginator?.dispose();
  }

  @Monitor('vm.fontSize', 'vm.document', 'vm.layoutRevision', 'fontFamily')
  layoutChanged(): void { this.prepare(true); }

  @Monitor('vm.seekRevision')
  locationChanged(): void { this.prepare(false); }

  private resized(width: number, height: number): void {
    if (width === this.viewportWidth && height === this.viewportHeight) { return; }
    this.viewportWidth = width;
    this.viewportHeight = height;
    this.prepare(true);
  }

  private buildPaginator(width: number): ReaderPagination {
    const setup = ReaderPageSetup.create({ ui: this.getUIContext(), vm: this.vm, bookId: this.vm.book?.id ?? '',
      fontFamily: this.fontFamily, width, viewportHeight: this.viewportHeight, mode: 'spread' });
    this.baseKey = setup.baseKey;
    return setup.paginator;
  }

  private async prepare(reset: boolean): Promise<void> {
    if (!this.vm.document) {
      this.left = undefined;
      this.right = undefined;
      this.busy = false;
      this.failure = '';
      return;
    }
    if (this.viewportWidth <= 0 || this.viewportHeight <= 0) { return; }
    if (reset) { this.leftHeight = 0; this.rightHeight = 0; this.leftOffset = -1; this.rightOffset = -1; }
    const token = ++this.epoch;
    this.busy = true;
    this.failure = '';
    const half = Math.max(160, Math.floor(this.viewportWidth / 2));
    if (reset || !this.paginator || Math.abs(half - this.pageWidth) > 0.5) {
      this.paginator?.dispose();
      this.pageWidth = half;
      this.paginator = this.buildPaginator(half);
    }
    try {
      const paginator = this.paginator as ReaderPagination;
      const leaf = await paginator.locate(this.vm.readOffset);
      if (token !== this.epoch) { return; }
      const neighbour = await paginator.neighbour(leaf, 1);
      if (token !== this.epoch) { return; }
      this.left = leaf;
      this.right = neighbour;
      this.fade = 1;
      await this.report(leaf, neighbour, paginator, token);
      if (token !== this.epoch) { return; }
      this.busy = false;
    } catch (error) {
      if (token !== this.epoch) { return; }
      this.failure = (error as Error).message || '页面排版失败，请重试';
      this.busy = false;
    }
  }

  private async report(leaf: ReaderLeaf, right: ReaderLeaf | undefined,
    paginator: ReaderPagination, token: number): Promise<void> {
    const cached = paginator.cachedChapter(leaf.chapterIndex);
    const count = cached ? cached.length : await paginator.count(leaf.chapterIndex);
    if (token !== this.epoch) { return; }
    const chapters = this.vm.document?.chapters.length ?? 1;
    const lastSpread = right === undefined && leaf.pageIndex + 1 >= count && leaf.chapterIndex >= chapters - 1;
    const endLeaf = right ?? leaf;
    this.vm.updatePagedPosition(leaf.offset, endLeaf.lastParagraph, lastSpread, leaf.pageIndex + 1, count);
  }

  private async turn(direction: number): Promise<void> {
    if (this.moving || this.busy || !this.paginator || !this.left) { return; }
    const paginator = this.paginator;
    const token = this.epoch;
    this.moving = true;
    try {
      let target: ReaderLeaf | undefined = undefined;
      if (direction > 0) {
        target = await paginator.neighbour(this.right ?? (this.left as ReaderLeaf), 1);
      } else {
        const before = await paginator.neighbour(this.left, -1);
        if (before) {
          const back = await paginator.neighbour(before, -1);
          target = back ?? before;
        }
      }
      if (token !== this.epoch) { return; }
      if (!target) { this.moving = false; return; }
      const right = await paginator.neighbour(target, 1);
      if (token !== this.epoch) { return; }
      this.getUIContext().animateTo({ duration: 110, curve: Curve.EaseIn, onFinish: () => {
        if (token !== this.epoch) { return; }
        this.left = target;
        this.right = right;
        this.getUIContext().animateTo({ duration: 140, curve: Curve.EaseOut }, () => { this.fade = 1; });
        void this.report(target as ReaderLeaf, right, paginator, token).then(() => { this.moving = false; });
      } }, () => { this.fade = 0; });
    } catch (error) {
      this.moving = false;
      this.failure = (error as Error).message || '页面排版失败，请重试';
    }
  }

  private tap(x: number): void {
    if (this.busy || this.moving || this.failure) { return; }
    const now = Date.now();
    if (now - this.lastTap < 160) { return; }
    this.lastTap = now;
    setTimeout(() => { this.performTap(x); }, 0);
  }

  private performTap(x: number): void {
    if (this.busy || this.moving || this.failure || !this.left) { return; }
    if (ReaderTapGate.blocked()) { return; }
    if (ReaderTapGate.hasSelection) { ReaderTapGate.dismissSelection(); return; }
    if (this.chromeVisible) { this.onToggleChrome(); return; }
    if (x > this.viewportWidth * 0.72) { void this.turn(1); }
    else if (x < this.viewportWidth * 0.28) { void this.turn(-1); }
    else { this.onToggleChrome(); }
  }

  private onBody(height: number, offset: number, leftPage: boolean): void {
    if (leftPage) { this.leftOffset = offset; this.leftHeight = height; }
    else { this.rightOffset = offset; this.rightHeight = height; }
    setTimeout(() => { this.tune(); }, 48);
  }

  private tune(): void {
    const left = this.left;
    const right = this.right;
    if (this.busy || this.moving || !left || !this.paginator) { return; }
    if (this.leftOffset !== left.offset || this.leftHeight <= 0) { return; }
    if (right && (this.rightOffset !== right.offset || this.rightHeight <= 0)) { return; }
    const actual = Math.max(this.leftHeight, right ? this.rightHeight : 0);
    const box = this.viewportHeight - ReaderInsets.top(this.vm.layout) - ReaderInsets.bottom(this.vm.layout);
    const line = ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight);
    const target = `${left.offset}:${right?.offset ?? -1}`;
    const before = ReaderPageTuner.cached(this.baseKey);
    const next = ReaderPageTuner.settle(this.baseKey, target, actual, box, line, false, false);
    if (next !== undefined && next < before) {
      this.prepare(true);
    }
  }

  private topInset(): number { return ReaderInsets.top(this.vm.layout); }
  private bottomInset(): number { return ReaderInsets.bottom(this.vm.layout); }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.left) {
        Row() {
          Column() {
            ReaderLeafView({ page: this.left, pageToken: this.vm.documentRevision, bookId: this.bookId,
              bookTitle: this.bookTitle, chapter: this.vm.chapterTitle, fontSize: this.vm.fontSize,
              fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparentBackground,
              aloudStart: this.vm.highlightStart, aloudEnd: this.vm.highlightEnd,
              topInset: this.topInset(), bottomInset: this.bottomInset(),
              horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight,
              paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing,
              fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent,
              textJustify: this.vm.layout.textJustify > 0, onTapAt: (x: number) => this.tap(x),
              reportHeight: true, onContentHeight: (height: number, offset: number) => this.onBody(height, offset, true),
              onZoomImage: (source: string) => this.onZoomImage(source) })
          }.width(this.pageWidth > 0 ? this.pageWidth : '50%').height('100%')
          if (this.right) {
            Divider().vertical(true).height('88%').strokeWidth(0.5).color(this.palette.border).opacity(0.6)
          }
          Column() {
            ReaderLeafView({ page: this.right, pageToken: this.vm.documentRevision, bookId: this.bookId,
              bookTitle: this.bookTitle, chapter: this.vm.chapterTitle, fontSize: this.vm.fontSize,
              fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparentBackground,
              aloudStart: this.vm.highlightStart, aloudEnd: this.vm.highlightEnd,
              topInset: this.topInset(), bottomInset: this.bottomInset(),
              horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight,
              paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing,
              fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent,
              textJustify: this.vm.layout.textJustify > 0,
              onTapAt: (x: number) => this.tap(x + this.pageWidth),
              reportHeight: true, onContentHeight: (height: number, offset: number) => this.onBody(height, offset, false),
              onZoomImage: (source: string) => this.onZoomImage(source) })
          }.width(this.pageWidth > 0 ? this.pageWidth : '50%').height('100%')
        }.width('100%').height('100%').opacity(this.fade)
          .backgroundColor(this.transparentBackground ? Color.Transparent : this.palette.background)
      }
      if (this.dim.level < 1) {
        Row().width('100%').height('100%').backgroundColor('#000000').opacity(this.dim.dimOpacity())
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.busy && !this.left) {
        LoadingProgress().width(36).height(36)
          .position({ x: (this.viewportWidth - 36) / 2, y: (this.viewportHeight - 36) / 2 })
      }
      if (this.failure) {
        Column({ space: 16 }) {
          Text(this.failure).fontSize(15).fontColor(this.palette.secondaryText).textAlign(TextAlign.Center)
          Button('重试').backgroundColor(this.palette.accent).fontColor(this.palette.onAccent)
            .onClick(() => this.prepare(true))
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(24)
          .backgroundColor(this.palette.background)
      }
    }.width('100%').height('100%')
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
        this.resized(Number(size.width), Number(size.height));
      })
      .parallelGesture(TapGesture()
        .onAction((event: GestureEvent) => {
          const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
          this.tap(finger ? finger.localX : this.viewportWidth / 2);
        }))
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 36 })
        .onActionEnd((event: GestureEvent) => {
          if (this.chromeVisible) { return; }
          if (event.offsetX <= -48) { void this.turn(1); }
          else if (event.offsetX >= 48) { void this.turn(-1); }
        }))
      .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 14 })
        .onActionStart((event: GestureEvent) => {
          const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
          this.brightnessStart = finger && finger.localX <= this.viewportWidth * 0.2 && !this.chromeVisible ?
            ReaderBrightness.shared.level : 0;
        })
        .onActionUpdate((event: GestureEvent) => {
          if (this.brightnessStart <= 0) { return; }
          ReaderBrightness.shared.set(this.brightnessStart - event.offsetY / Math.max(240, this.viewportHeight * 0.55));
        })
        .onActionEnd(() => { this.brightnessStart = 0; }).onActionCancel(() => { this.brightnessStart = 0; }))
  }
}
