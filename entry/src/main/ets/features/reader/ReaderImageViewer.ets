import { Palette, Size, Spacing } from '../../core/theme/Tokens';
import { ReaderImageResolver } from './ReaderImageResolver';

/** Full-screen image viewer for EPUB illustrations; pinch or double-tap to zoom, tap to close. */
@ComponentV2
export struct ReaderImageViewer {
  @Param source: string = '';
  @Event onClose: () => void = () => {};
  @Local scaleValue: number = 1;
  @Local imageRevision: number = 0;
  private unsubscribeResolve: (() => void) | undefined = undefined;

  aboutToAppear(): void {
    this.unsubscribeResolve = ReaderImageResolver.observe(() => { this.imageRevision++; });
  }

  aboutToDisappear(): void {
    this.unsubscribeResolve?.();
    this.unsubscribeResolve = undefined;
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(ReaderImageResolver.uri(this.source))
        .id(`zoomImage-${this.imageRevision}`)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .scale({ x: this.scaleValue, y: this.scaleValue })
        .gesture(PinchGesture({ fingers: 2 })
          .onActionUpdate((event: GestureEvent) => {
            this.scaleValue = Math.max(1, Math.min(4, Number(event.scale) * this.scaleValue));
          }))
        .gesture(TapGesture({ count: 2 })
          .onAction(() => { this.scaleValue = this.scaleValue > 1 ? 1 : 2; }))
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(20).fontColor([Palette.onCover])
      }
      .width(Size.iconButton).height(Size.iconButton)
      .backgroundColor('#66000000')
      .margin({ top: Spacing.xl, right: Spacing.lg })
      .accessibilityText('关闭图片')
      .onClick(() => this.onClose())
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2000000')
    .onClick(() => this.onClose())
  }
}
