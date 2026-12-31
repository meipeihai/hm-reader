import { image } from '@kit.ImageKit';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderCurl } from './ReaderCurl';

/**
 * Real page-curl renderer. Two offscreen page snapshots are composited every frame:
 * the sheet behind shows through right of the fold, the current sheet stays left of it,
 * and the flipped part is mirrored, tinted and shaded to look like paper stock.
 */
@ComponentV2
export struct ReaderCurlCanvas {
  @Param surfaceWidth: number = 0;
  @Param surfaceHeight: number = 0;
  @Param progress: number = 0;
  @Param mirrored: boolean = false;
  @Param front: image.PixelMap | undefined = undefined;
  @Param back: image.PixelMap | undefined = undefined;
  @Param palette: ReaderPalette = ReaderThemes.day;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  @Monitor('surfaceWidth', 'surfaceHeight', 'progress', 'mirrored', 'front', 'back')
  paramsChanged(): void { this.draw(); }

  private fillPage(map: image.PixelMap | undefined): void {
    const ctx = this.context;
    if (map) {
      ctx.drawImage(map, 0, 0, this.surfaceWidth, this.surfaceHeight);
    } else {
      ctx.fillStyle = this.palette.background;
      ctx.fillRect(0, 0, this.surfaceWidth, this.surfaceHeight);
    }
  }

  private draw(): void {
    const ctx = this.context;
    const w = this.surfaceWidth;
    const h = this.surfaceHeight;
    if (w <= 0 || h <= 0) { return; }
    ctx.clearRect(0, 0, w, h);
    ctx.save();
    if (this.mirrored) { ctx.transform(-1, 0, 0, 1, w, 0); }
    const geo = ReaderCurl.geometry(this.progress, w);
    const fold = geo.foldX;

    this.fillPage(this.back);

    if (this.front) {
      ctx.save();
      ctx.beginPath();
      ctx.rect(0, 0, fold, h);
      ctx.clip();
      this.fillPage(this.front);
      ctx.restore();

      if (geo.backWidth > 0.5) {
        ctx.save();
        ctx.beginPath();
        ctx.rect(geo.backLeft, 0, geo.backWidth, h);
        ctx.clip();
        ctx.transform(-1, 0, 0, 1, 2 * fold, 0);
        this.fillPage(this.front);
        ctx.restore();

        ctx.save();
        ctx.globalAlpha = 0.68;
        ctx.fillStyle = this.palette.surface;
        ctx.fillRect(geo.backLeft, 0, geo.backWidth, h);
        ctx.globalAlpha = 1;
        const paper = ctx.createLinearGradient(geo.backLeft, 0, fold, 0);
        paper.addColorStop(0, 'rgba(0, 0, 0, 0.26)');
        paper.addColorStop(0.62, 'rgba(0, 0, 0, 0.06)');
        paper.addColorStop(1, 'rgba(255, 255, 255, 0.16)');
        ctx.fillStyle = paper;
        ctx.fillRect(geo.backLeft, 0, geo.backWidth, h);
        ctx.restore();
      }
    }

    const shadow = ctx.createLinearGradient(fold, 0, fold + geo.shadeWidth, 0);
    shadow.addColorStop(0, `rgba(0, 0, 0, ${geo.shadeAlpha.toFixed(2)})`);
    shadow.addColorStop(1, 'rgba(0, 0, 0, 0)');
    ctx.fillStyle = shadow;
    ctx.fillRect(fold, 0, geo.shadeWidth, h);
    ctx.fillStyle = this.palette.dark ? 'rgba(255, 255, 255, 0.12)' : 'rgba(255, 255, 255, 0.42)';
    ctx.fillRect(Math.max(0, fold - 1.5), 0, 1.5, h);
    ctx.restore();
  }

  build() {
    Canvas(this.context)
      .width('100%').height('100%')
      .onReady(() => this.draw())
      .hitTestBehavior(HitTestMode.None)
  }
}
