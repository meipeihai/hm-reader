import { PrivacyLockStore } from '../../core/privacy/PrivacyLockStore';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';

/** Full-screen offline PIN gate shown while the private shelf is locked. */
@ComponentV2
export struct PrivacyLockOverlay {
  @Local privacy: PrivacyLockStore = PrivacyLockStore.shared;
  @Local pin: string = '';
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;

  private async submit(): Promise<void> {
    await this.privacy.unlock(this.pin);
    this.pin = '';
  }

  build() {
    Column({ space: Spacing.lg }) {
      SymbolGlyph($r('sys.symbol.lock_fill')).fontSize(42).fontColor([Palette.accent])
      Text(`${this.studio.displayName} · 隐私书架`).fontSize(Type.title).fontWeight(FontWeight.Bold).fontColor(Palette.textPrimary)
      Text('输入本机密码以继续阅读').fontSize(Type.body).fontColor(Palette.textSecondary)
      TextInput({ placeholder: '4–8 位数字密码', text: this.pin })
        .type(InputType.Password)
        .maxLength(8)
        .width('80%')
        .height(Size.minimumTouch)
        .backgroundColor(Palette.surface)
        .borderRadius(Radius.iconBadge)
        .onChange((value: string) => { this.pin = value.trim(); })
        .onSubmit(() => { void this.submit(); })
      if (this.privacy.error) {
        Text(this.privacy.error).fontSize(Type.caption).fontColor(Palette.danger)
      }
      Button('解锁').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent).fontColor(Palette.onAccent)
        .width('80%').height(Size.minimumTouch)
        .enabled(this.pin.length >= 4)
        .accessibilityText('解锁隐私书架')
        .onClick(() => { void this.submit(); })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Palette.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
