import { common } from '@kit.AbilityKit';
import { AppEnv } from '../../app/AppEnv';
import { AppInfo } from '../../app/AppInfo';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { NativeUI } from '../../core/theme/NativeUI';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';
import { AppIdentityIcon } from '../../core/widgets/AppIdentityIcon';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { SettingsRow } from '../../core/widgets/list/SettingsRow';
import { AppPage } from '../../core/widgets/page/AppPage';

@ComponentV2
export struct AboutSupportPage {
  @Param contentInset: number = Spacing.lg;
  @Local showSheet: boolean = false;
  @Local sheetKind: string = '';
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;

  private async openExternalUrl(uri: string): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      await context?.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri
      });
    } catch (_) {
      AppFeedback.show(this.getUIContext(), '未能打开系统浏览器，请稍后重试');
    }
  }

  private openDetailSheet(kind: string): void {
    this.sheetKind = kind;
    this.showSheet = true;
  }

  @Builder
  detailSheet() {
    Column({ space: Spacing.lg }) {
      if (this.sheetKind === 'performance') {
        Text(`${this.studio.displayName}只在你阅读时进行排版计算，不保留后台进程，日常使用更省电。`)
          .fontSize(Type.label).fontColor(Palette.textSecondary).lineHeight(Type.headline).width('100%')
        Text('如果遇到耗电偏快或翻页卡顿，可以在 GitHub Issues 提交问题，并附上你的机型和书籍格式。')
          .fontSize(Type.label).fontColor(Palette.textSecondary).lineHeight(Type.headline).width('100%')
        Button('前往 GitHub Issues').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent).fontColor(Palette.onAccent).width('100%').height(Size.minimumTouch)
          .onClick(() => { this.showSheet = false; void this.openExternalUrl(AppInfo.openSourceIssuesUrl); })
      } else {
        Text(`本应用为个人自用修改版，基于 ${AppInfo.upstreamName}（${AppInfo.upstreamAuthor}）二次开发，依 ${AppInfo.openSourceLicense} 开源，上游仓库：${AppInfo.openSourceRepoUrl}。`)
          .fontSize(Type.label).fontColor(Palette.textPrimary).lineHeight(Type.headline).width('100%')
        Button('访问 GitHub 开源仓库').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(Palette.accent)
          .onClick(() => { void this.openExternalUrl(AppInfo.openSourceRepoUrl); })
        Text('致谢与使用的开源项目：')
          .fontSize(Type.label).fontColor(Palette.textSecondary).width('100%')
        Text(`· ${AppInfo.upstreamName}（${AppInfo.openSourceLicense}）\n· 内置字体：${AppInfo.bundledFonts}\n· OpenHarmony / HarmonyOS 系统能力`)
          .fontSize(Type.label).fontColor(Palette.textPrimary).lineHeight(Type.headline).width('100%')
        Button('查看完整免责声明与开源说明').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(Palette.accent)
          .onClick(() => { this.showSheet = false; AppRouter.push(RouteName.legalDocument, 'disclaimer'); })
        Button('知道了').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent).fontColor(Palette.onAccent).width('100%').height(Size.minimumTouch)
          .onClick(() => { this.showSheet = false; })
      }
    }.width('100%').padding({ left: Spacing.xl, right: Spacing.xl, top: Spacing.md, bottom: AppEnv.safeBottomVp + Spacing.lg })
  }

  build() {
    AppPage({ title: '关于与支持', contentInsetOverride: this.contentInset, contentPaddingTop: Spacing.md }) {
      Column({ space: Spacing.lg }) {
          Column({ space: Spacing.sm }) {
            AppIdentityIcon({ iconSize: Size.avatar + Spacing.md })
            Text(this.studio.displayName).fontSize(Type.title).fontWeight(FontWeight.Bold).fontColor(Palette.textPrimary)
            Text('把好书留在身边').fontSize(Type.body).fontColor(Palette.textSecondary)
            Text(`版本 ${AppInfo.versionName} (${AppInfo.versionCode}) · 个人自用修改版`)
              .fontSize(Type.caption).fontWeight(FontWeight.Medium).fontColor(Palette.accent)
              .backgroundColor(Palette.accentSoft).borderRadius(Radius.pill)
              .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.xs, bottom: Spacing.xs })
            Text(`${AppInfo.personalEditionNotice}`)
              .fontSize(Type.caption).fontColor(Palette.textSecondary).textAlign(TextAlign.Center).lineHeight(17)
            Text(`基于 ${AppInfo.upstreamName} · ${AppInfo.openSourceLicense}`)
              .fontSize(Type.caption).fontColor(Palette.textSecondary).textAlign(TextAlign.Center)
          }.width('100%').padding({ top: Spacing.md, bottom: Spacing.sm })

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '使用指南' })
            SettingsGroup() {
              SettingsRow({ icon: $r('sys.symbol.book'), iconColor: Palette.accent, iconBg: Palette.accentSoft,
                title: '新手教程', subtitle: '含内置示例书', grouped: true, showDivider: true,
                rowId: 'aboutGettingStarted', onActivate: () => AppRouter.push(RouteName.gettingStarted) })
              SettingsRow({ icon: $r('sys.symbol.book'), iconColor: Palette.tintAmber, iconBg: Palette.tintAmberSoft,
                title: '离线与隐私', subtitle: '阅读数据只保存在本机', grouped: true,
                rowId: 'aboutOfflineNote' })
            }
          }.width('100%')

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '支持与开源' })
            SettingsGroup() {
              SettingsRow({ icon: $r('sys.symbol.link'), iconColor: Palette.tintPurple, iconBg: Palette.tintPurpleSoft,
                title: '上游开源仓库', subtitle: `${AppInfo.upstreamName}，查看源码与许可证`, value: AppInfo.upstreamRepoLabel,
                grouped: true, showDivider: true,
                rowId: 'aboutOpenSourceRepo', onActivate: () => { void this.openExternalUrl(AppInfo.openSourceRepoUrl); } })
              SettingsRow({ icon: $r('sys.symbol.message'), iconColor: Palette.accent, iconBg: Palette.accentSoft,
                title: '问题反馈与建议', subtitle: '前往 GitHub Issues 提交反馈', grouped: true, showDivider: true,
                rowId: 'aboutFeedback', onActivate: () => { void this.openExternalUrl(AppInfo.openSourceIssuesUrl); } })
              SettingsRow({ icon: $r('sys.symbol.bolt'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
                title: '耗电与性能说明', grouped: true,
                rowId: 'aboutPerformance', onActivate: () => this.openDetailSheet('performance') })
            }
          }.width('100%')

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '更多信息' })
            SettingsGroup() {
              SettingsRow({ icon: $r('sys.symbol.checkmark_shield'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
                title: '协议与隐私', grouped: true, showDivider: true,
                rowId: 'aboutLegal', onActivate: () => AppRouter.push(RouteName.legal) })
              SettingsRow({ icon: $r('sys.symbol.info_circle'), iconColor: Palette.textSecondary, iconBg: Palette.tintNeutralSoft,
                title: '开源许可与字体声明', grouped: true, showDivider: true,
                rowId: 'aboutLicenses', onActivate: () => this.openDetailSheet('licenses') })
              SettingsRow({ icon: $r('sys.symbol.doc_text'), iconColor: Palette.tintAmber, iconBg: Palette.tintAmberSoft,
                title: '免责声明与开源说明', subtitle: '个人自用声明、AGPL 条例与用词声明', grouped: true,
                rowId: 'aboutDisclaimer', onActivate: () => AppRouter.push(RouteName.legalDocument, 'disclaimer') })
            }
          }.width('100%')

          Text(`开源许可：${AppInfo.openSourceLicense}\n${AppInfo.developerName}`)
            .fontSize(Type.caption).fontColor(Palette.textTertiary).width('100%').textAlign(TextAlign.Center)
      }.width('100%')
        .bindSheet($$this.showSheet, this.detailSheet(),
          NativeUI.compactSheetOptions(this.sheetKind === 'performance' ? '耗电与性能说明' : '开源许可与声明'))
    }
  }
}
