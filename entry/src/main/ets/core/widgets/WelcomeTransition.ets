import { Palette, Spacing, Type } from '../theme/Tokens';
import { AppIdentityIcon } from './AppIdentityIcon';

/**
 * First-launch "欢迎使用" transition: a short branded fade/scale instead of a letter.
 * Auto-dismisses; the shell persists the seen-version flag through WelcomeLetterStore.
 */
@ComponentV2
export struct WelcomeTransition {
  @Param displayName: string = 'harmony-reader';
  @Event onFinished: () => void = () => {};
  @Local private phase: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.getUIContext().animateTo({ duration: 420, curve: Curve.EaseOut }, () => {
      this.phase = 1;
    });
    this.timer = setTimeout(() => {
      this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseIn,
        onFinish: () => this.onFinished() }, () => {
        this.phase = 2;
      });
    }, 1180);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  build() {
    Column({ space: Spacing.lg }) {
      AppIdentityIcon({ iconSize: 88, corner: 24 })
        .scale({ x: this.phase === 1 ? 1 : 0.86, y: this.phase === 1 ? 1 : 0.86 })
        .animation({ duration: 520, curve: Curve.EaseOut })
      Text('欢迎使用').fontSize(Type.display).fontWeight(FontWeight.Bold)
        .fontColor(Palette.textPrimary)
      Text(this.displayName).fontSize(Type.body).fontColor(Palette.textSecondary)
    }
    .width('100%').height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Palette.bg)
    .opacity(this.phase === 1 ? 1 : 0)
    .scale({ x: this.phase === 2 ? 1.04 : 1, y: this.phase === 2 ? 1.04 : 1 })
    .animation({ duration: 380, curve: Curve.EaseInOut })
    .hitTestBehavior(HitTestMode.None)
  }
}
