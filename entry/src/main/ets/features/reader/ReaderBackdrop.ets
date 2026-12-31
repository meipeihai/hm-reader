import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';

/**
 * Full-bleed reading-page backdrop: the selected reading theme colour sits underneath the
 * user's custom picture, which is blended at the chosen opacity and washed with the theme
 * colour so body text keeps its contrast on busy photos.
 */
@ComponentV2
export struct ReaderBackdrop {
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Local private studio: ThemeStudioStore = ThemeStudioStore.shared;

  build() {
    if (this.studio.hasReaderBackground) {
      Stack() {
        Column().width('100%').height('100%').backgroundColor(this.palette.background)
        Image(this.studio.readerBackgroundImage)
          .width('100%').height('100%').objectFit(ImageFit.Cover)
          .opacity(this.studio.readerBackgroundOpacity)
          .accessibilityLevel('no')
        Column().width('100%').height('100%').backgroundColor(this.palette.background)
          .opacity(0.16 + 0.20 * this.studio.readerBackgroundOpacity)
      }
      .width('100%').height('100%').clip(true)
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
