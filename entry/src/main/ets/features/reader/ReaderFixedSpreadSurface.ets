import { ReaderOverlay } from '../../core/theme/ReaderOverlay';
import { webview } from '@kit.ArkWeb';
import { TextFixedPage } from '../../core/library/TextDocument';
import { FixedSpread } from '../../core/library/FixedSpread';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderFixedHtml } from './ReaderFixedHtml';
import { ReaderMode } from '../../core/library/ReaderMode';
import { FixedSelectionBridge, FixedSelectionProxy } from './FixedSelectionBridge';
/**
 * Wide-screen fixed-layout surface: two consecutive spine pages rendered by separate Web
 * engines beside each other, each scaled into its own half. Scripts, network and storage
 * stay disabled exactly like the single-page surface.
 */
@ComponentV2
export struct ReaderFixedSpreadSurface {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param tone: string = 'auto';
  @Event onToggleChrome: () => void = () => {};
  @Local pageIndex: number = 0;
  @Local leftHtml: string = '';
  @Local rightHtml: string = '';
  @Local loading: boolean = true;
  @Local failure: string = '';
  @Local areaWidth: number = 0;
  @Local areaHeight: number = 0;
  @Local leftStageWidth: number = 0;
  @Local leftStageHeight: number = 0;
  @Local rightStageWidth: number = 0;
  @Local rightStageHeight: number = 0;
  @Local pageOpacity: number = 0;
  private leftController: webview.WebviewController = new webview.WebviewController();
  private rightController: webview.WebviewController = new webview.WebviewController();
  private compiled: Map<string, string> = new Map();
  private loadingPage: Map<string, Promise<string>> = new Map();
  private static readonly CACHE_LIMIT: number = 4;
  private leftAttached: boolean = false;
  private rightAttached: boolean = false;
  private token: number = 0;
  private lastLeftPushed: string = '';
  private lastRightPushed: string = '';
  private pendingLoad: boolean = false;
  private watchdog: number = -1;
  private bridge: FixedSelectionBridge = new FixedSelectionBridge();
  private jsObject: FixedSelectionProxy = {
    onSelection: (text: string): void => { this.bridge.onSelection(text); }
  };
  aboutToAppear(): void {
    this.bridge.bind(this.vm);
    this.pageIndex = -1;
    this.followOffset();
  }
  aboutToDisappear(): void {
    this.token++;
    if (this.watchdog !== -1) { clearTimeout(this.watchdog); this.watchdog = -1; }
  }
  @Monitor('vm.documentRevision')
  documentChanged(): void {
    this.compiled.clear();
    this.loadingPage.clear();
    this.lastLeftPushed = '';
    this.lastRightPushed = '';
    this.pageIndex = -1;
    this.leftHtml = '';
    this.rightHtml = '';
    this.pageOpacity = 0;
    this.loading = true;
    this.followOffset();
  }

  @Monitor('vm.seekRevision')
  seekChanged(): void { this.followOffset(); }

  @Monitor('areaWidth', 'areaHeight')
  viewportChanged(): void {
    if (this.pageIndex >= 0 && this.areaWidth > 0 && this.areaHeight > 0) { this.showSpread(this.pageIndex, true); }
  }

  @Monitor('leftHtml')
  leftHtmlChanged(): void { this.pushLeft(); }

  @Monitor('rightHtml')
  rightHtmlChanged(): void { this.pushRight(); }

  private pages(): TextFixedPage[] { return this.vm.document?.fixedPages ?? []; }

  /** Spreads honour OPF page-spread hints; `pageIndex` below is a spread index, not a page index. */
  private spreads(): number[][] { return FixedSpread.groups(this.pages(), this.vm.document?.spreadMode ?? 'auto'); }
  private spreadAtPage(page: number): number { return FixedSpread.spreadAt(this.spreads(), page); }

  private pageForOffset(offset: number): number {
    const document = this.vm.document;
    const pages = this.pages();
    if (!document || pages.length === 0) { return 0; }
    const paragraph = document.paragraphAt(offset);
    let index = 0;
    for (let cursor = 0; cursor < pages.length; cursor++) {
      if (pages[cursor].start <= paragraph) { index = cursor; }
      if (paragraph >= pages[cursor].start && paragraph < pages[cursor].end) { return cursor; }
    }
    return index;
  }

  private followOffset(): void {
    if (this.pages().length === 0) { return; }
    const target = this.spreadAtPage(this.pageForOffset(this.vm.readOffset));
    if (target !== this.pageIndex || this.leftHtml === '') { this.showSpread(target, false); }
  }

  private paneWidth(): number {
    return Math.max(80, Math.floor(this.areaWidth / 2));
  }

  private async compile(page: TextFixedPage): Promise<string> {
    const cached = this.compiled.get(page.path);
    if (cached !== undefined) { return cached; }
    const pending = this.loadingPage.get(page.path);
    if (pending) { return pending; }
    const task = ReaderFixedHtml.build(page.path);
    this.loadingPage.set(page.path, task);
    try {
      const html = await task;
      this.remember(page.path, html);
      return html;
    } finally {
      this.loadingPage.delete(page.path);
    }
  }

  private remember(path: string, html: string): void {
    if (this.compiled.has(path)) { this.compiled.delete(path); }
    this.compiled.set(path, html);
    while (this.compiled.size > ReaderFixedSpreadSurface.CACHE_LIMIT) {
      const oldest = Array.from(this.compiled.keys())[0];
      if (oldest === undefined || oldest === path) { break; }
      this.compiled.delete(oldest);
    }
  }

  private showSpread(index: number, force: boolean): void {
    const total = this.spreads().length;
    if (total === 0) { return; }
    const bounded = Math.max(0, Math.min(total - 1, index));
    if (!force && bounded === this.pageIndex && this.leftHtml !== '' && !this.loading) {
      this.reportPosition(bounded);
      return;
    }
    this.pageIndex = bounded;
    if (this.areaWidth <= 0 || this.areaHeight <= 0) { return; }
    const token = ++this.token;
    this.loading = true;
    this.failure = '';
    void this.presentSpread(bounded, token);
  }

  private async presentSpread(index: number, token: number): Promise<void> {
    const pages = this.pages();
    const group = this.spreads()[index];
    if (!group || group.length === 0 || pages[group[0]] === undefined) { return; }
    const left = pages[group[0]];
    const right = group.length > 1 ? pages[group[1]] : undefined;
    const width = this.paneWidth();
    const leftScale = Math.min(width / left.width, this.areaHeight / left.height);
    if (!(leftScale > 0)) { return; }
    try {
      const leftCompiled = await this.compile(left);
      if (token !== this.token) { return; }
      const rightCompiled = right ? await this.compile(right) : '';
      if (token !== this.token) { return; }
      this.leftStageWidth = Math.round(left.width * leftScale * 100) / 100;
      this.leftStageHeight = Math.round(left.height * leftScale * 100) / 100;
      this.leftHtml = ReaderFixedHtml.frame(leftCompiled, left.width, left.height, leftScale);
      if (right) {
        const rightScale = Math.min(width / right.width, this.areaHeight / right.height);
        if (rightScale > 0) {
          this.rightStageWidth = Math.round(right.width * rightScale * 100) / 100;
          this.rightStageHeight = Math.round(right.height * rightScale * 100) / 100;
          this.rightHtml = ReaderFixedHtml.frame(rightCompiled, right.width, right.height, rightScale);
        } else {
          this.rightHtml = '';
        }
      } else {
        this.rightHtml = '';
      }
      this.pendingLoad = true;
      this.armWatchdog(token);
      this.pageOpacity = 0;
      this.reportPosition(index);
      this.prefetchSpread(index + 1);
      this.prefetchSpread(index + 2);
    } catch (error) {
      if (token !== this.token) { return; }
      this.loading = false;
      this.pendingLoad = false;
      this.failure = (error as Error).message || '固定版式页面加载失败';
      this.leftHtml = '';
      this.rightHtml = '';
    }
  }

  private armWatchdog(token: number): void {
    if (this.watchdog !== -1) { clearTimeout(this.watchdog); }
    this.watchdog = setTimeout(() => {
      this.watchdog = -1;
      if (this.pendingLoad && token === this.token) { this.finishLoad(); }
    }, 2500);
  }

  private finishLoad(): void {
    if (this.watchdog !== -1) { clearTimeout(this.watchdog); this.watchdog = -1; }
    this.pendingLoad = false;
    this.loading = false;
    this.failure = '';
    if (this.pageOpacity < 1) {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => { this.pageOpacity = 1; });
    }
  }

  private pushLeft(): void {
    if (!this.leftAttached || !this.leftHtml || this.leftHtml === this.lastLeftPushed) { return; }
    try {
      this.lastLeftPushed = this.leftHtml;
      this.leftController.loadData(this.leftHtml, 'text/html', 'utf-8');
    } catch (_) { this.lastLeftPushed = ''; }
  }

  private pushRight(): void {
    if (!this.rightAttached || !this.rightHtml || this.rightHtml === this.lastRightPushed) { return; }
    try {
      this.lastRightPushed = this.rightHtml;
      this.rightController.loadData(this.rightHtml, 'text/html', 'utf-8');
    } catch (_) { this.lastRightPushed = ''; }
  }

  private resolveLink(url: string): void {
    if (url.startsWith('dglink://external')) {
      this.getUIContext().getPromptAction().showToast({ message: '当前为离线阅读模式，不会打开外部链接。' });
      return;
    }
    if (!url.startsWith('dglink://page')) { return; }
    const query = url.indexOf('?') >= 0 ? url.slice(url.indexOf('?') + 1) : '';
    let path = '';
    for (const part of query.split('&')) {
      if (part.startsWith('path=')) {
        try { path = decodeURIComponent(part.slice(5)); } catch (_error) { path = ''; }
      }
    }
    const pages = this.pages();
    const index = pages.findIndex((page: TextFixedPage) => page.path === path);
    if (!path || index < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '未找到跳转位置' });
      return;
    }
    const total = this.vm.document?.paragraphs.length ?? 0;
    const paragraph = Math.max(0, Math.min(total > 0 ? total - 1 : 0, pages[index].start));
    const offset = this.vm.document?.paragraphs[paragraph]?.offset ?? 0;
    this.vm.seek(offset);
    this.showSpread(this.spreadAtPage(index), false);
  }

  private reportPosition(index: number): void {
    const document = this.vm.document;
    const pages = this.pages();
    const group = this.spreads()[index];
    if (!document || !group || group.length === 0) { return; }
    const hasRight = group.length > 1;
    const lastPage = pages[hasRight ? group[1] : group[0]];
    const startParagraph = Math.max(0, Math.min(document.paragraphs.length - 1, pages[group[0]].start));
    const lastParagraph = Math.max(startParagraph, Math.min(document.paragraphs.length - 1, lastPage.end - 1));
    const offset = document.paragraphs[startParagraph]?.offset ?? 0;
    this.vm.updatePagedPosition(offset, lastParagraph, !hasRight, group[0] + 1, pages.length);
  }

  private prefetchSpread(index: number): void {
    const group = this.spreads()[index];
    if (group) { for (const page of group) { this.prefetch(page); } }
  }

  private prefetch(index: number): void {
    const pages = this.pages();
    if (index < 0 || index >= pages.length) { return; }
    const page = pages[index];
    if (this.compiled.has(page.path) || this.loadingPage.has(page.path)) { return; }
    const task = ReaderFixedHtml.build(page.path).then((html: string) => {
      this.remember(page.path, html);
      return html;
    }).catch(() => '');
    this.loadingPage.set(page.path, task);
    task.then(() => { this.loadingPage.delete(page.path); }).catch(() => { this.loadingPage.delete(page.path); });
  }

  private turn(direction: number): void {
    const next = this.pageIndex + direction;
    if (next < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是第一页' });
      return;
    }
    if (next >= this.spreads().length) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是最后一页' });
      return;
    }
    this.showSpread(next, false);
  }

  private toneOverlay(): string {
    if (this.tone === 'original') { return ''; }
    if (this.tone === 'soft') { return ReaderOverlay.scrimSoft; }
    if (this.tone === 'night') { return ReaderOverlay.scrimStrong; }
    return this.palette.dark ? '#24000000' : '';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          if (this.leftHtml) {
            Web({ src: 'about:blank', controller: this.leftController })
              .javaScriptAccess(true)
              .javaScriptProxy({ object: this.jsObject, name: 'duskNative',
                methodList: ['onSelection'], controller: this.leftController })
              .domStorageAccess(false).fileAccess(false).onlineImageAccess(false)
              .blockNetwork(true).zoomAccess(false).metaViewport(true)
              .horizontalScrollBarAccess(false).verticalScrollBarAccess(false)
              .backgroundColor(Color.Transparent).opacity(this.pageOpacity)
              .width(this.leftStageWidth).height(this.leftStageHeight)
              .onControllerAttached(() => { this.leftAttached = true; this.pushLeft(); })
              .onPageEnd(() => { if (this.pendingLoad) { this.finishLoad(); } })
              .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
                const url = event.data.getRequestUrl();
                if (url.startsWith('dglink://')) { this.resolveLink(url); return true; }
                return false;
              })
          }
        }.width(this.paneWidth()).height('100%')
        Stack({ alignContent: Alignment.Center }) {
          if (this.rightHtml) {
            Web({ src: 'about:blank', controller: this.rightController })
              .javaScriptAccess(true)
              .javaScriptProxy({ object: this.jsObject, name: 'duskNative',
                methodList: ['onSelection'], controller: this.rightController })
              .domStorageAccess(false).fileAccess(false).onlineImageAccess(false)
              .blockNetwork(true).zoomAccess(false).metaViewport(true)
              .horizontalScrollBarAccess(false).verticalScrollBarAccess(false)
              .backgroundColor(Color.Transparent).opacity(this.pageOpacity)
              .width(this.rightStageWidth).height(this.rightStageHeight)
              .onControllerAttached(() => { this.rightAttached = true; this.pushRight(); })
              .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
                const url = event.data.getRequestUrl();
                if (url.startsWith('dglink://')) { this.resolveLink(url); return true; }
                return false;
              })
          }
        }.width(this.paneWidth()).height('100%')
      }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
      if (this.leftHtml && this.toneOverlay() !== '' && !this.loading) {
        Blank().width('100%').height('100%').backgroundColor(this.toneOverlay())
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.loading) {
        Column({ space: 10 }) {
          LoadingProgress().width(30).height(30)
          Text(this.leftHtml ? '正在翻页…' : '正在排版固定版式页面…').fontSize(13).fontColor(this.palette.secondaryText)
        }.justifyContent(FlexAlign.Center).padding({ left: 18, right: 18, top: 12, bottom: 12 })
          .backgroundColor(this.leftHtml ? this.palette.controlFill : Color.Transparent).borderRadius(16)
          .hitTestBehavior(HitTestMode.None)
      } else if (this.failure) {
        Column({ space: 12 }) {
          Text(this.failure).fontSize(14).fontColor(this.palette.secondaryText).textAlign(TextAlign.Center)
          Row({ space: 12 }) {
            Button('重试').fontSize(13).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => { this.showSpread(this.pageIndex, true); })
            Button('切换为滚动模式').fontSize(13).fontColor(this.palette.text).backgroundColor(this.palette.controlFill)
              .onClick(() => { void this.vm.setTurnMode(ReaderMode.Scroll); })
          }
        }.padding(24).justifyContent(FlexAlign.Center)
      }
      if (this.leftHtml && !this.loading) {
        Column()
          .width('100%').height('100%').backgroundColor(Color.Transparent)
          .onClick((event: ClickEvent) => {
            const ratio = this.areaWidth > 0 ? event.x / this.areaWidth : 0.5;
            if (ratio < 0.28) { this.turn(-1); }
            else if (ratio > 0.72) { this.turn(1); }
            else { this.onToggleChrome(); }
          })
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetX <= -36) { this.turn(1); }
              else if (event.offsetX >= 36) { this.turn(-1); }
            }))
      }
    }.width('100%').height('100%').backgroundColor(Color.Transparent)
      .onAreaChange((_old: Area, area: Area) => {
        this.areaWidth = Number(area.width);
        this.areaHeight = Number(area.height);
      })
  }
}
