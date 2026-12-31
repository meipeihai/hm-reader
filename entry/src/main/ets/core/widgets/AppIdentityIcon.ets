import { Radius } from '../theme/Tokens';
import { ThemeStudioStore } from '../theme/ThemeStudioStore';

/** App icon that follows the user's custom icon, falling back to the bundled artwork. */
@ComponentV2
export struct AppIdentityIcon {
  @Param iconSize: number = 56;
  @Param corner: number = -1;
  @Local private studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local private failedPath: string = '';

  private customReady(): boolean {
    return this.studio.appIcon.length > 0 && this.studio.appIcon !== this.failedPath;
  }

  build() {
    if (this.customReady()) {
      Image(this.studio.appIcon)
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Cover)
        .borderRadius(this.corner >= 0 ? this.corner : Radius.card)
        .onError(() => { this.failedPath = this.studio.appIcon; })
    } else {
      Image($r('app.media.app_icon'))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Cover)
        .borderRadius(this.corner >= 0 ? this.corner : Radius.card)
    }
  }
}
