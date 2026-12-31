import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderImageResolver } from './ReaderImageResolver';
import { ReaderTapGate } from './ReaderTapGate';
import { ReaderOverlay } from '../../core/theme/ReaderOverlay';
import { Type } from '../../core/theme/Tokens';

/** One illustration inside scrolling text: placeholder while resolving, zoom on tap, retry on failure. */
@ComponentV2
export struct ReaderInlineImage {
  @Param source: string = '';
  @Param imageWidth: number = 0;
  @Param imageHeight: number = 0;
  @Param darkTone: boolean = false;
  /** Bumped by the parent whenever resolved images change, so this block re-checks the resolver. */
  @Param revision: number = 0;
  @Event onExpand: (source: string) => void = () => {};
  @Local failed: boolean = false;

  private retry(): void {
    this.failed = false;
    ReaderImageResolver.retry(this.source);
  }

  private uri(): string {
    void this.revision;
    return ReaderImageResolver.uri(this.source);
  }

  build() {
    Column() {
      if (this.uri() && !this.failed) {
        Stack() {
          Image(this.uri()).width(this.imageWidth > 0 ? this.imageWidth : '100%').height(this.imageHeight)
            .objectFit(ImageFit.Contain)
            .onComplete((event: ImageLoadResult) => {
              const ui = this.getUIContext();
              ReaderImageMetrics.record(this.source, event.width, event.height, ui.px2vp(event.width), ui.px2vp(event.height));
            })
            .onError(() => { this.failed = true; })
            .onClick(() => { ReaderTapGate.hold(); this.onExpand(this.source); })
          if (this.darkTone) {
            Blank().width(this.imageWidth > 0 ? this.imageWidth : '100%').height(this.imageHeight)
              .backgroundColor(ReaderOverlay.imageDim).hitTestBehavior(HitTestMode.None)
          }
        }.width(this.imageWidth > 0 ? this.imageWidth : '100%').height(this.imageHeight)
      } else {
        Column({ space: 6 }) {
          Text('图片加载失败，点按重试').fontSize(Type.caption).fontColor(ReaderOverlay.scrimInk)
        }
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .width(this.imageWidth > 0 ? this.imageWidth : '100%').height(this.imageHeight)
        .backgroundColor(ReaderOverlay.scrim)
        .onClick(() => { this.retry(); })
        .accessibilityText('插图加载失败，点按重试')
      }
    }.width('100%').alignItems(HorizontalAlign.Center)
  }
}
