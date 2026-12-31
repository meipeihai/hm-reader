import { componentSnapshot } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { ReaderMode } from '../../core/library/ReaderMode';
import { Motion, ReaderMotion, ReaderType, ReaderTypography, Size, Spacing, Type } from '../../core/theme/Tokens';
import { NativeUI } from '../../core/theme/NativeUI';
import { ReaderLeaf } from './ReaderModel';
import { ReaderPagination } from './ReaderPagination';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderLeafView } from './ReaderLeafView';
import { ReaderPageMotion } from './ReaderPageMotion';
import { ReaderCurl } from './ReaderCurl';
import { ReaderCurlCanvas } from './ReaderCurlCanvas';
import { ReaderCurlRunner } from './ReaderCurlRunner';
import { CurlSnapshotSet, ReaderCurlSnapshot, ReaderCurlSnapshotter } from './ReaderCurlSnapshot';
import { ReaderInsets } from './ReaderInsets';
import { ReaderSession } from './ReaderSession';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { FontCatalog } from '../../core/fonts/FontCatalog';
import { ReaderBrightness } from './ReaderBrightness';
import { ReaderPageTuner, ReaderPageTuneWatch } from './ReaderPageTuner';
import { ReaderPageSetup } from './ReaderPageSetup';
import { ReaderTapGate } from './ReaderTapGate';

@ComponentV2
export struct ReaderPagedSurface {
  @Param vm: ReaderSession = new ReaderSession();
  @Param fontFamily: string = FontCatalog.systemFamily;
  @Param bookId: string = ''; @Param bookTitle: string = ''; @Param chapter: string = '';
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param transparentBackground: boolean = false;
  @Param contiguousChapters: boolean = false;
  @Param chromeVisible: boolean = false;
  @Event onToggleChrome: () => void = () => {};
  @Event onZoomImage: (source: string) => void = () => {};
  @Event onPreviousChapter: () => void = () => {};
  @Event onNextChapter: () => void = () => {};
  @Local current: ReaderLeaf | undefined = undefined; @Local previous: ReaderLeaf | undefined = undefined;
  @Local next: ReaderLeaf | undefined = undefined; @Local viewportWidth: number = 0; @Local viewportHeight: number = 0;
  @Local delta: number = 0; @Local curlProgress: number = 0; @Local curlActive: boolean = false;
  @Local curlMirrored: boolean = false; @Local snapshotsReady: boolean = false;
  @Local snapCurrent: image.PixelMap | undefined = undefined; @Local snapNext: image.PixelMap | undefined = undefined;
  @Local snapPrevious: image.PixelMap | undefined = undefined; @Local snapshotPage: ReaderLeaf | undefined = undefined;
  @Local dim: ReaderBrightness = ReaderBrightness.shared; @Local busy: boolean = true; @Local failure: string = '';
  private paginator: ReaderPagination | undefined = undefined; private epoch: number = 0;
  private moving: boolean = false; private dragging: boolean = false; private releaseVelocity: number = 0;
  private brightnessStart: number = 0; private curlRunner: ReaderCurlRunner = new ReaderCurlRunner();
  private unsubscribeImages: (() => void) | undefined = undefined; private unsubscribeInsets: (() => void) | undefined = undefined;
  private snapshotter: ReaderCurlSnapshotter | undefined = undefined;
  private tuner: ReaderPageTuneWatch = new ReaderPageTuneWatch();
  private baseKey: string = ''; private chapterPages: number = 1; private lastTap: number = 0;
  private builtAdjust: number = 0;

  aboutToAppear(): void {
    this.snapshotter = new ReaderCurlSnapshotter((page: ReaderLeaf | undefined) => { this.snapshotPage = page; },
      (): image.PixelMap | undefined => this.grabSnapshot(), (maps: CurlSnapshotSet) => this.storeSnapshots(maps));
    this.unsubscribeImages = ReaderImageMetrics.observe(() => {
      if (this.paginator) { this.paginator.invalidate(); }
      this.prepare(true);
    });
    this.unsubscribeInsets = ReaderInsets.observe(() => { this.prepare(true); });
  }

  aboutToDisappear(): void {
    this.epoch++;
    this.curlRunner.stop();
    this.snapshotter?.cancel(); this.snapshotter = undefined;
    this.unsubscribeImages?.(); this.unsubscribeImages = undefined;
    this.unsubscribeInsets?.(); this.unsubscribeInsets = undefined;
    this.paginator?.dispose();
    this.releaseSnapshots();
  }
  private releaseSnapshots(): void {
    for (const map of [this.snapCurrent, this.snapNext, this.snapPrevious]) {
      try { map?.release(); } catch (_) { /* PixelMap already released */ }
    }
    this.snapCurrent = undefined; this.snapNext = undefined; this.snapPrevious = undefined;
  }
  private grabSnapshot(): image.PixelMap | undefined {
    const options: componentSnapshot.SnapshotOptions = { scale: 1, waitUntilRenderFinished: true };
    return this.getUIContext().getComponentSnapshot().getSync('readerCurlSnapshot', options);
  }
  private storeSnapshots(maps: CurlSnapshotSet): void {
    if (this.vm.turnMode !== ReaderMode.Simulation) { return; }
    this.releaseSnapshots();
    this.snapCurrent = maps[0]; this.snapNext = maps[1]; this.snapPrevious = maps[2];
    this.snapshotsReady = maps[0] !== undefined;
  }

  /** Snapshots are rebuilt whenever the settled page or its neighbours change. */
  private captureSnapshots(): void {
    if (this.vm.turnMode !== ReaderMode.Simulation) {
      this.snapshotter?.cancel(); this.snapshotsReady = false; this.releaseSnapshots();
      return;
    }
    this.snapshotter?.capture(this.current, this.next, this.previous);
  }
  private useCurl(): boolean {
    return this.vm.turnMode === ReaderMode.Simulation && this.snapshotsReady;
  }
  @Monitor('vm.fontSize', 'vm.document', 'vm.layoutRevision', 'fontFamily')
  layoutChanged(): void { this.prepare(true); }

  @Monitor('vm.seekRevision')
  locationChanged(): void { this.prepare(false); }

  @Monitor('vm.turnMode')
  modeChanged(): void {
    // Cancel a settling gesture before swapping transition geometry, then re-snapshot.
    this.curlRunner.stop(); this.curlActive = false; this.snapshotsReady = false;
    this.snapshotter?.cancel(); this.prepare(false);
  }

  private topInset(): number { return ReaderInsets.top(this.vm.layout); }
  private bottomInset(): number { return ReaderInsets.bottom(this.vm.layout); }

  private resized(width: number, height: number): void {
    if (width === this.viewportWidth && height === this.viewportHeight) { return; }
    this.viewportWidth = width; this.viewportHeight = height; this.prepare(true);
  }

  private async prepare(reset: boolean): Promise<void> {
    if (!this.vm.document) {
      this.current = undefined; this.previous = undefined; this.next = undefined;
      this.busy = false; this.failure = '';
      return;
    }
    if (this.viewportWidth <= 0 || this.viewportHeight <= 0) { return; }
    const token = ++this.epoch;
    this.curlRunner.stop();
    this.snapshotter?.cancel();
    this.dragging = false;
    this.moving = false;
    this.delta = 0;
    this.curlProgress = 0;
    this.curlActive = false;
    this.snapshotsReady = false;
    this.busy = true;
    this.failure = '';
    if (reset) { this.tuner.forget(); }
    const stale = this.builtAdjust !== ReaderPageTuner.cached(this.baseKey);
    if (reset || !this.paginator || stale) {
      this.paginator?.dispose();
      const setup = ReaderPageSetup.create({ ui: this.getUIContext(), vm: this.vm, bookId: this.bookId,
        fontFamily: this.fontFamily, width: this.viewportWidth, viewportHeight: this.viewportHeight, mode: 'single' });
      this.baseKey = setup.baseKey;
      this.builtAdjust = setup.adjust;
      this.paginator = setup.paginator;
    }
    const paginator = this.paginator;
    try {
      const leaf = await paginator.locate(this.vm.readOffset);
      await this.present(leaf, paginator, token);
    } catch (error) {
      if (token !== this.epoch) { return; }
      this.failure = (error as Error).message || '页面排版失败，请重试';
      this.busy = false;
    }
  }

  /** Swaps the painted leaf synchronously so no stale page or curl frame shows while counting. */
  private showLeaf(leaf: ReaderLeaf, cached: ReaderLeaf[] | undefined): void {
    this.current = leaf;
    this.previous = cached && leaf.pageIndex > 0 ? cached[leaf.pageIndex - 1] : undefined;
    this.next = cached && leaf.pageIndex + 1 < cached.length ? cached[leaf.pageIndex + 1] : undefined;
    this.delta = 0; this.curlProgress = 0; this.curlActive = false;
  }

  private async present(leaf: ReaderLeaf, paginator: ReaderPagination, token: number): Promise<void> {
    // Paint the current page first; neighbours are prefetched after first paint.
    const cached = paginator.cachedChapter(leaf.chapterIndex);
    this.showLeaf(leaf, cached);
    const count = cached ? cached.length : await paginator.count(leaf.chapterIndex);
    if (token !== this.epoch) { return; }
    this.chapterPages = count;
    this.vm.updatePagedPosition(leaf.offset, leaf.lastParagraph, this.next === undefined, leaf.pageIndex + 1, count);
    this.busy = false;
    this.moving = false;
    this.captureSnapshots();
    setTimeout(() => { this.tune(); }, 48);
    setTimeout(() => { void this.prefetchNeighbours(leaf, paginator, token); }, 0);
  }

  private async prefetchNeighbours(leaf: ReaderLeaf, paginator: ReaderPagination, token: number): Promise<void> {
    if (token !== this.epoch) { return; }
    try {
      const previous = this.previous ?? await paginator.neighbour(leaf, -1);
      const next = this.next ?? await paginator.neighbour(leaf, 1);
      if (token !== this.epoch) { return; }
      this.previous = previous;
      this.next = next;
      this.captureSnapshots();
      // Warm the chapter after the next page while the current one settles.
      if (next) { setTimeout(() => { paginator.neighbour(next, 1).catch((): void => {}); }, 0); }
    } catch (error) {
      console.warn('[DuskGlow] neighbour prefetch failed: ' + (error as Error).message);
    }
  }

  private drag(event: GestureEvent): void {
    if (!this.dragging || this.busy || this.moving) { return; }
    const neighbour = event.offsetX < 0 ? this.next : this.previous;
    this.delta = ReaderPageMotion.drag(event.offsetX, this.viewportWidth, neighbour !== undefined);
    const curl = this.useCurl() && neighbour !== undefined;
    this.curlProgress = curl ? ReaderCurl.progress(this.delta, this.viewportWidth) : 0;
    if (curl && this.delta !== 0) {
      // Lock the direction for the whole gesture so a reversed drag cannot swap the paper back.
      if (!this.curlActive) { this.curlMirrored = this.delta > 0; }
      this.curlActive = true;
    } else {
      this.curlActive = false;
    }
  }

  private finish(velocity: number, cancel: boolean = false): void {
    if (!this.dragging) { return; }
    this.dragging = false;
    const direction: -1 | 0 | 1 = this.delta < 0 ? -1 : this.delta > 0 ? 1 : 0;
    const neighbour = direction < 0 ? this.next : this.previous;
    if (!neighbour && this.contiguousChapters && !cancel && direction !== 0 &&
      (velocity * direction >= ReaderMotion.flingVelocity || Math.abs(this.delta) >= ReaderMotion.panDistance * 2.5)) {
      this.delta = 0; this.curlProgress = 0; this.curlActive = false; this.moving = false;
      if (direction < 0) { this.onNextChapter(); } else { this.onPreviousChapter(); }
      return;
    }
    const commit = !cancel && ReaderPageMotion.commits(this.delta, velocity, this.viewportWidth, neighbour !== undefined);
    this.releaseVelocity = velocity;
    this.settle(commit ? neighbour : undefined);
  }

  private finishSettle(target: ReaderLeaf | undefined, token: number): void {
    if (token !== this.epoch) { return; }
    if (target && this.paginator) {
      this.busy = true;
      this.showLeaf(target, this.paginator.cachedChapter(target.chapterIndex));
      this.present(target, this.paginator, token).catch((error: Error) => {
        if (token !== this.epoch) { return; }
        this.delta = 0; this.curlActive = false; this.curlProgress = 0; this.failure = error.message; this.busy = false; this.moving = false;
      });
    } else {
      this.delta = 0; this.curlProgress = 0; this.curlActive = false; this.moving = false;
    }
  }

  private settle(target: ReaderLeaf | undefined): void {
    if (this.moving || this.busy) { return; }
    this.moving = true;
    const token = this.epoch;
    const destination = target ? (target.offset > (this.current?.offset ?? 0) ? -this.viewportWidth : this.viewportWidth) : 0;
    const duration = ReaderCurl.settleDuration(this.releaseVelocity, Motion.pageDuration);
    if (this.useCurl() && (target !== undefined || this.curlActive)) {
      if (!this.curlActive) { this.curlMirrored = destination > 0; this.curlProgress = 0; this.curlActive = true; }
      const startProgress = this.curlProgress; const startDelta = this.delta;
      this.curlRunner.run(startProgress, target ? 1 : 0, startDelta, destination, duration,
        (progress: number, delta: number) => { this.curlProgress = progress; this.delta = delta; },
        () => this.finishSettle(target, token));
      return;
    }
    this.getUIContext().animateTo({ duration, curve: NativeUI.spring(),
      onFinish: () => this.finishSettle(target, token)
    }, () => { this.delta = destination; });
  }

  private tapAt(x: number): void { this.tap(x); }

  private tap(x: number): void {
    if (this.busy || this.moving || this.dragging) { return; }
    const now = Date.now();
    if (now - this.lastTap < 160) { return; }
    this.lastTap = now;
    // Run after child Span/Text handlers so a handled link, note or selection wins.
    setTimeout(() => { this.performTap(x); }, 0);
  }

  private performTap(x: number): void {
    if (this.busy || this.moving || this.dragging || !this.current) { return; }
    if (ReaderTapGate.blocked()) { return; }
    if (ReaderTapGate.hasSelection) { ReaderTapGate.dismissSelection(); return; }
    this.releaseVelocity = 0;
    if (this.chromeVisible) { this.onToggleChrome(); return; }
    if (x < this.viewportWidth * ReaderMotion.tapEdgeFraction) {
      if (this.previous) { this.settle(this.previous); }
      else if (this.contiguousChapters) { this.onPreviousChapter(); }
    } else if (x > this.viewportWidth * (1 - ReaderMotion.tapEdgeFraction)) {
      if (this.next) { this.settle(this.next); }
      else if (this.contiguousChapters) { this.onNextChapter(); }
    } else { this.onToggleChrome(); }
  }

  private onBody(height: number, offset: number): void {
    this.tuner.measure(height, offset);
    setTimeout(() => { this.tune(); }, 48);
  }

  /** True only when the next page keeps splitting the same text paragraph. */
  private continuesParagraph(leaf: ReaderLeaf, next: ReaderLeaf | undefined): boolean {
    if (!next || leaf.fragments.length === 0 || next.fragments.length === 0) { return false; }
    const last = leaf.fragments[leaf.fragments.length - 1];
    const first = next.fragments[0];
    if (first.heading || first.firstLine || first.cells.length > 0 || first.image.length > 0 || first.rule) {
      return false;
    }
    return first.paragraphIndex === last.paragraphIndex;
  }

  /** Compares the painted body height with the page box; only overflow repaints immediately. */
  private tune(): void {
    const leaf = this.current;
    if (!leaf || this.busy || this.moving || this.dragging || !this.paginator) { return; }
    const box = this.viewportHeight - this.topInset() - this.bottomInset();
    const line = ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight);
    const continues = this.continuesParagraph(leaf, this.next);
    const decision = this.tuner.check(this.baseKey, leaf.offset, box, line,
      leaf.pageIndex + 1 < this.chapterPages, continues);
    if (decision && decision.tighten) { this.prepare(true); }
  }

  build() {
    // Outer stack is deliberately unclipped: the offscreen snapshot leaf still renders.
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.vm.turnMode === ReaderMode.Simulation && this.viewportWidth > 0) {
        ReaderCurlSnapshot({ page: this.snapshotPage, pageToken: this.vm.documentRevision,
          fontSize: this.vm.fontSize, fontFamily: this.fontFamily, palette: this.palette,
          surfaceWidth: this.viewportWidth, surfaceHeight: this.viewportHeight,
          topInset: this.topInset(), bottomInset: this.bottomInset(),
          horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight,
          paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing,
          fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent,
          textJustify: this.vm.layout.textJustify > 0, transparent: this.transparentBackground })
      }
      Stack({ alignContent: Alignment.TopStart }) {
      ReaderLeafView({ page: this.previous, pageToken: this.vm.documentRevision, fontSize: this.vm.fontSize, fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparentBackground, topInset: this.topInset(), bottomInset: this.bottomInset(), horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight, paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing, fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent, textJustify: this.vm.layout.textJustify > 0, onZoomImage: (source: string) => this.onZoomImage(source), bookId: this.bookId, bookTitle: this.bookTitle, chapter: this.chapter, aloudStart: this.vm.highlightStart, aloudEnd: this.vm.highlightEnd, onTapAt: (x: number) => this.tapAt(x) })
        .translate({ x: ReaderPageMotion.previous(this.vm.turnMode, this.delta, this.viewportWidth) })
        .visibility(!this.curlActive && this.previous && this.delta > 0 ? Visibility.Visible : Visibility.None)
        .accessibilityLevel('no-hide-descendants')
      ReaderLeafView({ page: this.next, pageToken: this.vm.documentRevision, fontSize: this.vm.fontSize, fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparentBackground, topInset: this.topInset(), bottomInset: this.bottomInset(), horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight, paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing, fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent, textJustify: this.vm.layout.textJustify > 0, onZoomImage: (source: string) => this.onZoomImage(source), bookId: this.bookId, bookTitle: this.bookTitle, chapter: this.chapter, aloudStart: this.vm.highlightStart, aloudEnd: this.vm.highlightEnd, onTapAt: (x: number) => this.tapAt(x) })
        .translate({ x: ReaderPageMotion.next(this.vm.turnMode, this.delta, this.viewportWidth) })
        .visibility(!this.curlActive && this.next && this.delta < 0 ? Visibility.Visible : Visibility.None)
        .accessibilityLevel('no-hide-descendants')
      ReaderLeafView({ page: this.current, pageToken: this.vm.documentRevision, fontSize: this.vm.fontSize, fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparentBackground, topInset: this.topInset(), bottomInset: this.bottomInset(), horizontalMargin: this.vm.layout.horizontalMargin, lineHeight: this.vm.layout.lineHeight, paragraphGap: this.vm.layout.paragraphGap, letterSpacing: this.vm.layout.letterSpacing, fontWeight: this.vm.layout.fontWeight, paragraphIndent: this.vm.layout.paragraphIndent, textJustify: this.vm.layout.textJustify > 0, onZoomImage: (source: string) => this.onZoomImage(source), bookId: this.bookId, bookTitle: this.bookTitle, chapter: this.chapter, aloudStart: this.vm.highlightStart, aloudEnd: this.vm.highlightEnd, reportHeight: true, onTapAt: (x: number) => this.tapAt(x), onContentHeight: (height: number, offset: number) => this.onBody(height, offset) })
        .translate({ x: ReaderPageMotion.current(this.vm.turnMode, this.delta, this.previous !== undefined) })
        .visibility(this.curlActive ? Visibility.None : Visibility.Visible)
      if (this.curlActive) {
        ReaderCurlCanvas({ surfaceWidth: this.viewportWidth, surfaceHeight: this.viewportHeight,
          progress: this.curlProgress, mirrored: this.curlMirrored,
          front: this.snapCurrent,
          back: this.curlMirrored ? this.snapPrevious : this.snapNext,
          palette: this.palette })
      }
      if (this.dim.level < 1) {
        Row().width('100%').height('100%').backgroundColor('#000000').opacity(this.dim.dimOpacity())
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.busy && !this.current) {
        LoadingProgress().width(Size.iconButton).height(Size.iconButton)
          .position({ x: (this.viewportWidth - Size.iconButton) / 2, y: (this.viewportHeight - Size.iconButton) / 2 })
      }
      if (this.failure) {
        Column({ space: Spacing.lg }) {
          Text(this.failure).fontSize(Type.body).fontColor(this.palette.secondaryText)
          Button('重试').backgroundColor(this.palette.accent).fontColor(this.palette.onAccent)
            .onClick(() => this.prepare(true))
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(Spacing.xl)
          .backgroundColor(this.palette.background)
      }
      }.width('100%').height('100%')
        .backgroundColor(this.transparentBackground ? Color.Transparent : this.palette.background).clip(true)
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => this.resized(Number(size.width), Number(size.height)))
        .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: ReaderMotion.panDistance })
          .onActionStart((event: GestureEvent) => {
            if (this.chromeVisible || this.busy || this.moving || this.failure) { return; }
            this.dragging = true;
            this.drag(event);
          })
          .onActionUpdate((event: GestureEvent) => this.drag(event))
          .onActionEnd((event: GestureEvent) => this.finish(event.velocityX))
          .onActionCancel(() => this.finish(0, true)))
        // Parallel taps reach text nodes that consume clicks (copyOption / Span.onClick).
        .parallelGesture(TapGesture()
          .onAction((event: GestureEvent) => {
            const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
            this.tap(finger ? finger.localX : this.viewportWidth / 2);
          }))
        .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 14 })
          .onActionStart((event: GestureEvent) => {
            const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
            this.brightnessStart = finger && finger.localX <= this.viewportWidth * 0.34 && !this.chromeVisible ? ReaderBrightness.shared.level : 0;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (this.brightnessStart <= 0) { return; }
            ReaderBrightness.shared.set(this.brightnessStart - event.offsetY / Math.max(240, this.viewportHeight * 0.55));
          })
          .onActionEnd(() => { this.brightnessStart = 0; }).onActionCancel(() => { this.brightnessStart = 0; }))
    }.width('100%').height('100%')
  }
}
