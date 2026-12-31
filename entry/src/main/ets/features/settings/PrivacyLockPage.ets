import { PrivacyLockStore } from '../../core/privacy/PrivacyLockStore';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { AppPage } from '../../core/widgets/page/AppPage';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';

/** Enable, verify or remove the offline PIN lock. All state stays in device preferences. */
@ComponentV2
export struct PrivacyLockPage {
  @Param contentInset: number = Spacing.lg;
  @Local privacy: PrivacyLockStore = PrivacyLockStore.shared;
  @Local pin: string = '';
  @Local message: string = '';

  private async apply(enable: boolean): Promise<void> {
    try {
      if (enable) { await this.privacy.enable(this.pin); this.message = '隐私书架已开启，下次启动需要输入密码'; }
      else { await this.privacy.disable(this.pin); this.message = '隐私书架已关闭'; }
      this.pin = '';
    } catch (error) { this.message = (error as Error).message; }
  }

  build() {
    AppPage({ title: '隐私书架', contentInsetOverride: this.contentInset, bottomPadding: Spacing.xl }) {
      Column({ space: Spacing.lg }) {
        SectionHeader({ title: this.privacy.enabled ? '已开启' : '未开启' })
        SettingsGroup({ cardPadding: Spacing.lg }) {
          Column({ space: Spacing.md }) {
            Text(this.privacy.enabled ?
              '开启后每次启动与从后台返回都需要输入本机密码，并自动开启防截屏；书籍与笔记仍只保存在本机。' :
              '设置 4–8 位数字密码，开启后应用启动或从后台返回时先显示锁定页，并自动开启防截屏。密码只保存加盐的 PBKDF2 摘要，不保存明文。')
              .fontSize(Type.body).fontColor(Palette.textSecondary).width('100%')
            TextInput({ placeholder: '4–8 位数字密码', text: this.pin })
              .type(InputType.Password).maxLength(8).width('100%').height(Size.minimumTouch)
              .backgroundColor(Palette.surfaceAlt).borderRadius(Radius.iconBadge)
              .onChange((value: string) => { this.pin = value.trim(); })
            Row({ space: Spacing.md }) {
              Button(this.privacy.enabled ? '关闭隐私锁' : '开启隐私锁')
                .buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent).fontColor(Palette.onAccent).layoutWeight(1).height(Size.minimumTouch)
                .enabled(this.pin.length >= 4)
                .onClick(() => { void this.apply(!this.privacy.enabled); })
              if (this.privacy.enabled) {
                Button('立即锁定').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary).layoutWeight(1).height(Size.minimumTouch)
                  .onClick(() => this.privacy.lock())
              }
            }.width('100%')
            if (this.message) { Text(this.message).fontSize(Type.caption).fontColor(Palette.accent) }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
      }.width('100%')
    }
  }
}
