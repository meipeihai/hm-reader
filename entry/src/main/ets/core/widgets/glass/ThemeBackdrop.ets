import { Palette } from '../../theme/Palette';
import { ThemeStudioStore } from '../../theme/ThemeStudioStore';

/**
 * Full-bleed theme background. Draws the user's image at the chosen opacity over the
 * palette background, plus a subtle scrim so chrome text keeps contrast on busy photos.
 */
@ComponentV2
export struct ThemeBackdrop {
  @Local private studio: ThemeStudioStore = ThemeStudioStore.shared;

  build() {
    if (this.studio.backgroundImage) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.studio.backgroundImage)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(this.studio.backgroundOpacity)
          .accessibilityLevel('no')
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Palette.bg)
          .opacity(0.18)
      }
      .width('100%')
      .height('100%')
      .clip(true)
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
