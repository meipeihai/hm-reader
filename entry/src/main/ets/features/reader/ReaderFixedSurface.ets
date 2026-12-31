import { ReaderOverlay } from '../../core/theme/ReaderOverlay';
import { webview } from '@kit.ArkWeb';
import { TextFixedPage } from '../../core/library/TextDocument';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderViewModel } from './ReaderViewModel';
import { ReaderFixedHtml } from './ReaderFixedHtml';
import { ReaderMode } from '../../core/library/ReaderMode';
import { FixedSelectionBridge, FixedSelectionProxy } from './FixedSelectionBridge';

/**
 * Fixed-layout EPUB surface: each spine page is rendered by the system Web engine with its
 * original absolute positioning and viewport, scaled uniformly into the reading area.
 * Touch handling stays native so chrome, page turns and TOC follow the normal reader model.
 */
@ComponentV2
export struct ReaderFixedSurface {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param tone: string = 'auto';
  @Event onToggleChrome: () => void = () => {};
  @Local pageIndex: number = 0;
  @Local html: string = '';
  @Local loading: boolean = true;
  @Local failure: string = '';
  @Local areaWidth: number = 0;
  @Local areaHeight: number = 0;
  @Local stageWidth: number = 0;
  @Local stageHeight: number = 0;
  @Local pageOpacity: number = 0;
  private controller: webview.WebviewController = new webview.WebviewController();
  private compiled: Map<string, string> = new Map();
  private loadingPage: Map<string, Promise<string>> = new Map();
  private static readonly CACHE_LIMIT: number = 2;
  private attached: boolean = false;
  private token: number = 0;
  private lastWebHtml: string = '';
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
    this.lastWebHtml = '';
    this.pageIndex = -1;
    this.html = '';
    this.pageOpacity = 0;
    this.loading = true;
    this.followOffset();
  }

  @Monitor('vm.seekRevision')
  seekChanged(): void {
    this.followOffset();
  }

  @Monitor('areaWidth', 'areaHeight')
  viewportChanged(): void {
    if (this.pageIndex >= 0 && this.areaWidth > 0 && this.areaHeight > 0) { this.showPage(this.pageIndex, true); }
  }

  @Monitor('html')
  htmlChanged(): void {
    this.pushWeb();
  }

  private pages(): TextFixedPage[] {
    return this.vm.document?.fixedPages ?? [];
  }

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
    const target = this.pageForOffset(this.vm.readOffset);
    if (target !== this.pageIndex || this.html === '') { this.showPage(target, false); }
  }

  private currentPage(): TextFixedPage | undefined {
    const pages = this.pages();
    if (this.pageIndex < 0 || this.pageIndex >= pages.length) { return undefined; }
    return pages[this.pageIndex];
  }

  private showPage(index: number, force: boolean): void {
    const pages = this.pages();
    if (pages.length === 0) { return; }
    const page = pages[Math.max(0, Math.min(pages.length - 1, index))];
    const bounded = pages.indexOf(page);
    if (!force && bounded === this.pageIndex && this.html !== '' && this.loading === false) {
      this.reportPosition(bounded);
      return;
    }
    this.pageIndex = bounded;
    if (this.areaWidth <= 0 || this.areaHeight <= 0) { return; }
    const scale = Math.min(this.areaWidth / page.width, this.areaHeight / page.height);
    if (!(scale > 0)) { return; }
    const token = ++this.token;
    this.loading = true;
    this.failure = '';
    const cached = this.compiled.get(page.path);
    if (cached !== undefined) {
      this.present(page, cached, scale, token);
      return;
    }
    void this.compileAndPresent(page, scale, token);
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
    } finally { this.loadingPage.delete(page.path); }
  }

  private async compileAndPresent(page: TextFixedPage, scale: number, token: number): Promise<void> {
    try {
      const html = await this.compile(page);
      if (token !== this.token) { return; }
      this.present(page, html, scale, token);
    } catch (error) {
      if (token !== this.token) { return; }
      this.loading = false;
      this.pendingLoad = false;
      this.pageOpacity = 0;
      this.failure = (error as Error).message || '固定版式页面加载失败';
      this.html = '';
    }
  }

  private present(page: TextFixedPage, compiled: string, scale: number, token: number): void {
    if (token !== this.token) { return; }
    this.stageWidth = Math.round(page.width * scale * 100) / 100;
    this.stageHeight = Math.round(page.height * scale * 100) / 100;
    this.loading = true;
    this.pendingLoad = true;
    this.failure = '';
    this.html = ReaderFixedHtml.frame(compiled, page.width, page.height, scale);
    this.armWatchdog(this.html);
    this.reportPosition(this.pageIndex);
    this.prefetch(this.pageIndex + 1);
    this.prefetch(this.pageIndex - 1);
  }

  /** LRU bounded page cache shared by direct loads and neighbour prefetch. */
  private remember(path: string, html: string): void {
    if (this.compiled.has(path)) { this.compiled.delete(path); }
    this.compiled.set(path, html);
    while (this.compiled.size > ReaderFixedSurface.CACHE_LIMIT) {
      const oldest = Array.from(this.compiled.keys())[0];
      if (oldest === undefined || oldest === path) { break; }
      this.compiled.delete(oldest);
    }
  }

  /** Web events are reliable; this fallback keeps a dropped callback from freezing the page. */
  private armWatchdog(html: string): void {
    if (this.watchdog !== -1) { clearTimeout(this.watchdog); }
    this.watchdog = setTimeout(() => {
      this.watchdog = -1;
      if (this.pendingLoad && this.html === html) { this.finishLoad(); }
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
    const paragraph = Math.max(0, Math.min(this.vm.document?.paragraphs.length ? this.vm.document!.paragraphs.length - 1 : 0, pages[index].start));
    const offset = this.vm.document?.paragraphs[paragraph]?.offset ?? 0;
    this.vm.seek(offset);
    this.showPage(index, false);
  }

  private reportPosition(index: number): void {
    const document = this.vm.document;
    const pages = this.pages();
    if (!document || index < 0 || index >= pages.length) { return; }
    const page = pages[index];
    const startParagraph = Math.max(0, Math.min(document.paragraphs.length - 1, page.start));
    const lastParagraph = Math.max(startParagraph, Math.min(document.paragraphs.length - 1, page.end - 1));
    const offset = document.paragraphs[startParagraph]?.offset ?? 0;
    this.vm.updatePagedPosition(offset, lastParagraph, index === pages.length - 1, index + 1, pages.length);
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

  private pushWeb(): void {
    if (!this.attached || !this.html || this.html === this.lastWebHtml) { return; }
    try {
      this.lastWebHtml = this.html;
      this.pageOpacity = 0;
      this.controller.loadData(this.html, 'text/html', 'utf-8');
    } catch (error) {
      this.lastWebHtml = '';
      this.pendingLoad = false;
      this.loading = false;
      this.pageOpacity = 1;
      console.warn('[DuskGlow] fixed page load skipped: ' + (error as Error).message);
    }
  }

  private turn(direction: number): void {
    const pages = this.pages();
    const next = this.pageIndex + direction;
    if (next < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是第一页' });
      return;
    }
    if (next >= pages.length) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是最后一页' });
      return;
    }
    this.showPage(next, false);
  }

  private toneOverlay(): string {
    if (this.tone === 'original') { return ''; }
    if (this.tone === 'soft') { return ReaderOverlay.scrimSoft; }
    if (this.tone === 'night') { return ReaderOverlay.scrimStrong; }
    return this.palette.dark ? '#24000000' : '';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.html) {
        Web({ src: 'about:blank', controller: this.controller })
          .javaScriptAccess(true)
          .javaScriptProxy({
            object: this.jsObject, name: 'duskNative',
            methodList: ['onSelection'], controller: this.controller
          })
          .domStorageAccess(false)
          .fileAccess(false)
          .onlineImageAccess(false)
          .blockNetwork(true)
          .zoomAccess(false).metaViewport(true)
          .horizontalScrollBarAccess(false).verticalScrollBarAccess(false)
          .backgroundColor(Color.Transparent).opacity(this.pageOpacity)
          .width(this.stageWidth).height(this.stageHeight)
          .onControllerAttached(() => {
            this.attached = true;
            this.pushWeb();
          })
          .onPageEnd(() => { if (this.pendingLoad) { this.finishLoad(); } })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            const url = event.data.getRequestUrl();
            if (url.startsWith('dglink://')) {
              this.resolveLink(url);
              return true;
            }
            return false;
          })
      }
      if (this.loading) {
        Column({ space: 10 }) {
          LoadingProgress().width(30).height(30)
          Text(this.html ? '正在翻页…' : '正在排版固定版式页面…').fontSize(13).fontColor(this.palette.secondaryText)
        }.justifyContent(FlexAlign.Center).padding({ left: 18, right: 18, top: 12, bottom: 12 })
          .backgroundColor(this.html ? this.palette.controlFill : Color.Transparent).borderRadius(16)
          .hitTestBehavior(HitTestMode.None)
      } else if (this.failure) {
        Column({ space: 12 }) {
          Text(this.failure).fontSize(14).fontColor(this.palette.secondaryText).textAlign(TextAlign.Center)
          Row({ space: 12 }) {
            Button('重试').fontSize(13).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => { this.showPage(this.pageIndex, true); })
            Button('切换为滚动模式').fontSize(13).fontColor(this.palette.text).backgroundColor(this.palette.controlFill)
              .onClick(() => { void this.vm.setTurnMode(ReaderMode.Scroll); })
          }
        }.padding(24).justifyContent(FlexAlign.Center)
      }
      if (this.html && this.toneOverlay() !== '' && !this.loading) {
        Blank().width('100%').height('100%').backgroundColor(this.toneOverlay())
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.html && !this.loading) {
        Column()
          .width('100%').height('100%')
          .backgroundColor(Color.Transparent)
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
