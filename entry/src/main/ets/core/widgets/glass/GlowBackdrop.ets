import { Palette } from '../../theme/Palette';
import { ThemeStudioStore } from '../../theme/ThemeStudioStore';

/**
 * Paper wash behind app chrome: a single soft accent halo in the upper corner.
 * No full-width gradient band, so the page background stays one clean paper tone.
 */
@ComponentV2
export struct GlowBackdrop {
  @Param washHeight: number = 240;
  @Param intensity: number = 0.34;
  @Local private studio: ThemeStudioStore = ThemeStudioStore.shared;

  build() {
    if (!this.studio.hasBackground) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column()
          .width(320)
          .height(320)
          .borderRadius(160)
          .backgroundColor(Palette.glowViolet)
          .opacity(this.intensity * 0.15)
          .blur(96)
          .offset({ x: -20, y: -200 })
      }
      .width('100%')
      .height(this.washHeight)
      .hitTestBehavior(HitTestMode.None)
      .clip(true)
    }
  }
}

/** Gold progress rail used on book cards and reading progress. */
@ComponentV2
export struct NeonProgressRail {
  @Param ratio: number = 0;
  @Param railHeight: number = 3;

  private widthPercent(): string {
    return `${Math.max(0, Math.min(100, Math.round(this.ratio * 100)))}%`;
  }

  build() {
    Row() {
      Row()
        .width(this.widthPercent())
        .height('100%')
        .borderRadius(999)
        .linearGradient({
          angle: 90,
          colors: [[Palette.glowViolet, 0], [Palette.glowMagenta, 0.55], [Palette.glowPink, 1]]
        })
    }
    .width('100%')
    .height(this.railHeight)
    .borderRadius(999)
    .backgroundColor(Palette.segmentTrack)
    .hitTestBehavior(HitTestMode.None)
  }
}
