import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { AppInfo } from '../../app/AppInfo';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import {
  APP_NAME_MAX_LENGTH, BACKGROUND_OPACITY_MAX, BACKGROUND_OPACITY_MIN, DEFAULT_APP_NAME, ThemeStudioStore
} from '../../core/theme/ThemeStudioStore';
import { AppIdentityIcon } from '../../core/widgets/AppIdentityIcon';
import { AppConfirm } from '../../core/widgets/feedback/AppConfirm';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { AppPage } from '../../core/widgets/page/AppPage';

/** One-stop page for the app's name, icon and themed background picture. */
@ComponentV2
export struct PersonalizationPage {
  @Param contentInset: number = Spacing.lg;
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local draftName: string = '';
  @Local picking: boolean = false;

  aboutToAppear(): void {
    this.draftName = this.studio.appName;
  }

  private async choose(kind: 'background' | 'icon'): Promise<void> {
    if (this.picking || this.studio.busy) { return; }
    this.picking = true;
    try {
      const result = await new photoAccessHelper.PhotoViewPicker().select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1
      });
      if (result.photoUris.length === 0) { return; }
      if (kind === 'icon') { await this.studio.setAppIconFromUri(result.photoUris[0]); }
      else { await this.studio.setBackgroundFromUri(result.photoUris[0]); }
      AppFeedback.show(this.getUIContext(), kind === 'icon' ? '应用内图标已更新；桌面图标需重新打包' : '主题背景已更新');
    } catch (error) {
      AppFeedback.show(this.getUIContext(), (error as Error).message || '图片保存失败，请重试');
    } finally { this.picking = false; }
  }

  private async saveName(): Promise<void> {
    try {
      await this.studio.setAppName(this.draftName);
      this.draftName = this.studio.appName;
      AppFeedback.show(this.getUIContext(), this.studio.appName ? '应用名称已更新' : `已使用默认名称「${DEFAULT_APP_NAME}」`);
    } catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '名称保存失败，请重试'); }
  }

  private async resetIcon(): Promise<void> {
    try { await this.studio.clearAppIcon(); AppFeedback.show(this.getUIContext(), '已恢复默认图标'); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '恢复失败，请重试'); }
  }

  private async clearBackground(): Promise<void> {
    try { await this.studio.clearBackground(); AppFeedback.show(this.getUIContext(), '已移除背景图片'); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '移除失败，请重试'); }
  }

  private async changeOpacity(value: number): Promise<void> {
    try { await this.studio.setBackgroundOpacity(value); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置保存失败，请重试'); }
  }

  private async resetAll(): Promise<void> {
    const confirmed = await AppConfirm.ask(this.getUIContext(), {
      title: '恢复默认外观？',
      message: '将清除自定义名称、图标、背景图片与透明度设置。',
      confirmText: '恢复默认', cancelText: '取消'
    });
    if (!confirmed) { return; }
    try {
      await this.studio.resetAll();
      this.draftName = '';
      AppFeedback.show(this.getUIContext(), '已恢复默认外观');
    } catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '恢复失败，请重试'); }
  }

  @Builder
  previewCard() {
    Row({ space: Spacing.md }) {
      AppIdentityIcon({ iconSize: 58, corner: Radius.card })
      Column({ space: 3 }) {
        Text(this.studio.displayName)
          .fontSize(Type.title).fontWeight(FontWeight.Bold).fontColor(Palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`版本 ${AppInfo.versionName} · 个人自用修改版`)
          .fontSize(Type.caption).fontColor(Palette.textSecondary)
        Text('名称与图标在应用内立即生效')
          .fontSize(Type.caption).fontColor(Palette.textTertiary)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(Spacing.lg)
    .backgroundColor(Palette.surface)
    .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.card })
    .borderRadius(Radius.card)
  }

  @Builder
  primaryButton(label: string, action: () => void) {
    Button(label)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .backgroundColor(Palette.accent)
      .fontColor(Palette.onAccent)
      .fontSize(Type.label)
      .fontWeight(FontWeight.Medium)
      .height(Size.minimumTouch)
      .layoutWeight(1)
      .onClick(action)
  }

  @Builder
  secondaryButton(label: string, action: () => void) {
    Button(label)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .backgroundColor(Palette.surfaceAlt)
      .fontColor(Palette.textPrimary)
      .fontSize(Type.label)
      .height(Size.minimumTouch)
      .layoutWeight(1)
      .onClick(action)
  }

  build() {
    AppPage({ title: '应用形象与背景', contentInsetOverride: this.contentInset, bottomPadding: Spacing.xxl }) {
      Column({ space: Spacing.xl }) {
        this.previewCard()

        Column({ space: Spacing.sm }) {
          SectionHeader({ title: '应用名称', detail: `${this.studio.displayName.length}/${APP_NAME_MAX_LENGTH}` })
          SettingsGroup({ cardPadding: Spacing.lg }) {
            Column({ space: Spacing.md }) {
              TextInput({ text: this.draftName, placeholder: `默认：${DEFAULT_APP_NAME}` })
                .maxLength(APP_NAME_MAX_LENGTH)
                .height(Size.minimumTouch)
                .fontSize(Type.body)
                .fontColor(Palette.textPrimary)
                .placeholderColor(Palette.textTertiary)
                .backgroundColor(Palette.surfaceAlt)
                .borderRadius(Radius.iconBadge)
                .onChange((value: string) => { this.draftName = value; })
              Row({ space: Spacing.sm }) {
                this.primaryButton('保存名称', () => { void this.saveName(); })
                this.secondaryButton('恢复默认', () => {
                  this.draftName = '';
                  void this.saveName();
                })
              }.width('100%')
              Text('最多 12 个字符，留空则使用默认名称。')
                .fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
            }.width('100%').alignItems(HorizontalAlign.Start)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)

        Column({ space: Spacing.sm }) {
          SectionHeader({ title: '应用图标' })
          SettingsGroup({ cardPadding: Spacing.lg }) {
            Column({ space: Spacing.md }) {
              Row({ space: Spacing.lg }) {
                AppIdentityIcon({ iconSize: 72, corner: 20 })
                Column({ space: 4 }) {
                  Text(this.studio.hasCustomIcon ? '正在使用自定义图标' : '正在使用默认图标')
                    .fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                  Text('建议选择正方形图片，应用会自动裁切为圆角方形。')
                    .fontSize(Type.caption).fontColor(Palette.textSecondary).lineHeight(17)
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%')
              Row({ space: Spacing.sm }) {
                this.primaryButton(this.picking ? '正在选择…' : '选择图片', () => { void this.choose('icon'); })
                this.secondaryButton('恢复默认', () => { void this.resetIcon(); })
              }.width('100%')
              Column({ space: 4 }) {
                Text('桌面图标与名称为何没有变化？')
                  .fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Palette.tintAmber)
                Text('HarmonyOS 的桌面图标和名称属于安装包资源，系统不允许应用在运行时改写；这里的设置会立即作用于应用内界面、启动页、导出文件名与备份说明。')
                  .fontSize(Type.caption).fontColor(Palette.textSecondary).lineHeight(17)
                Text('需要修改桌面图标时，请在项目根目录运行 python3 scripts/apply-brand.py --icon 图片路径 --name 新名称，再重新构建并安装（详见 README）。')
                  .fontSize(Type.caption).fontColor(Palette.textSecondary).lineHeight(17)
              }.width('100%').alignItems(HorizontalAlign.Start).padding(Spacing.md)
                .backgroundColor(Palette.tintAmberSoft).borderRadius(Radius.iconBadge)
            }.width('100%').alignItems(HorizontalAlign.Start)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)

        Column({ space: Spacing.sm }) {
          SectionHeader({ title: '主题背景', detail: this.studio.hasBackground ? '已设置' : '未设置' })
          SettingsGroup({ cardPadding: Spacing.lg }) {
            Column({ space: Spacing.md }) {
              Stack({ alignContent: Alignment.Center }) {
                if (this.studio.hasBackground) {
                  Image(this.studio.backgroundImage)
                    .width('100%').height(132).objectFit(ImageFit.Cover).borderRadius(Radius.card)
                    .opacity(this.studio.backgroundOpacity)
                  Column({ space: 4 }) {
                    Text('背景预览').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                    Text(`透明度 ${Math.round(this.studio.backgroundOpacity * 100)}%`)
                      .fontSize(Type.caption).fontColor(Palette.textSecondary)
                  }
                  .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.xs, bottom: Spacing.xs })
                  .backgroundColor(Palette.surface).borderRadius(Radius.pill).opacity(0.9)
                } else {
                  Column({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.paintpalette')).fontSize(Type.title).fontColor([Palette.textTertiary])
                    Text('尚未设置背景图片，将使用主题纯色背景')
                      .fontSize(Type.caption).fontColor(Palette.textSecondary)
                  }
                }
              }
              .width('100%').height(132).backgroundColor(Palette.surfaceAlt)
              .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.card }).borderRadius(Radius.card)

              Row({ space: Spacing.sm }) {
                this.primaryButton(this.picking ? '正在选择…' : '选择背景图', () => { void this.choose('background'); })
                this.secondaryButton('移除背景', () => { void this.clearBackground(); })
              }.width('100%')

              Column({ space: Spacing.sm }) {
                Row() {
                  Text('背景不透明度').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                  Blank()
                  Text(`${Math.round(this.studio.backgroundOpacity * 100)}%`)
                    .fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Palette.accent)
                }.width('100%')
                Slider({
                  value: this.studio.backgroundOpacity,
                  min: BACKGROUND_OPACITY_MIN,
                  max: BACKGROUND_OPACITY_MAX,
                  step: 0.02,
                  style: SliderStyle.OutSet
                })
                  .width('100%')
                  .selectedColor(Palette.accent)
                  .trackColor(Palette.segmentTrack)
                  .blockColor(Palette.accent)
                  .onChange((value: number, mode: SliderChangeMode) => {
                    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) { void this.changeOpacity(value); }
                    else { this.studio.previewBackgroundOpacity(value); }
                  })
                Text('数值越低背景越透明，越能透出当前主题的底色；设为 100% 时完整显示图片。')
                  .fontSize(Type.caption).fontColor(Palette.textSecondary).lineHeight(17).width('100%')
              }.width('100%').alignItems(HorizontalAlign.Start)
            }.width('100%').alignItems(HorizontalAlign.Start)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)

        Column({ space: Spacing.sm }) {
          SettingsGroup() {
            Column({ space: Spacing.sm }) {
              Text('恢复全部默认外观').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
              Text('会清除自定义名称、图标、背景图片和透明度，不影响主题配色与阅读设置。')
                .fontSize(Type.caption).fontColor(Palette.textSecondary).lineHeight(17)
              Button('恢复默认')
                .buttonStyle(ButtonStyleMode.NORMAL)
                .backgroundColor(Palette.dangerSoft)
                .fontColor(Palette.danger)
                .fontSize(Type.label)
                .height(Size.minimumTouch)
                .width('100%')
                .onClick(() => { void this.resetAll(); })
            }.width('100%').alignItems(HorizontalAlign.Start).padding(Spacing.lg)
          }
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}
