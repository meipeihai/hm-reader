import { common } from '@kit.AbilityKit';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { NativeUI } from '../../core/theme/NativeUI';
import { TabPageHeader } from '../../core/widgets/page/TabPageHeader';
import { FontDomain } from '../../core/fonts/FontCatalog';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { LibraryStore } from '../../core/library/LibraryStore';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { PaperThemeStore } from '../../core/theme/PaperThemeStore';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';
import { GlowBackdrop } from '../../core/widgets/glass/GlowBackdrop';
import { ThemeBackdrop } from '../../core/widgets/glass/ThemeBackdrop';
import { AppIdentityIcon } from '../../core/widgets/AppIdentityIcon';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { SettingsRow } from '../../core/widgets/list/SettingsRow';
import { AppInfo } from '../../app/AppInfo';
import { AppEnv } from '../../app/AppEnv';

@ComponentV2
struct MineQuickTile {
  @Param icon: Resource = $r('sys.symbol.cloud');
  @Param iconColor: string = '';
  @Param iconBg: string = '';
  @Param title: string = '';
  @Param detail: string = '';
  @Param tileId: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.sm }) {
        Stack() {
          SymbolGlyph(this.icon).fontSize(Type.body).fontColor([this.iconColor.length > 0 ? this.iconColor : Palette.accent])
        }
        .width(32).height(32).borderRadius(Radius.iconBadge)
          .backgroundColor(this.iconBg.length > 0 ? this.iconBg : Palette.accentSoft)

        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(Type.body)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.detail)
            .fontSize(Type.caption)
            .fontColor(Palette.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.md, bottom: Spacing.md })
    }
    .width('100%')
    .backgroundColor(Palette.surface)
    .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.card })
    .borderRadius(Radius.card)
    .id(this.tileId)
    .onClick(() => this.onTap())
  }
}

@ComponentV2
struct MineStat {
  @Param value: string = '';
  @Param label: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.value)
        .fontSize(Type.headline)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.label)
        .fontSize(Type.caption)
        .fontColor(Palette.textSecondary)
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}

@ComponentV2
export struct MinePage {
  @Param topInset: number = 0;
  @Param contentInset: number = Spacing.lg;
  @Param windowWidth: number = 0;
  @Param scroller: Scroller = new Scroller();
  @Local showAbout: boolean = false;
  @Local appearance: AppearanceStore = AppearanceStore.shared;
  @Local paper: PaperThemeStore = PaperThemeStore.shared;
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local noteStore: ReadingNoteStore = ReadingNoteStore.shared;
  @Local library: LibraryStore = LibraryStore.shared;

  private notesTileDetail(): string {
    const count = this.noteStore.notes.length;
    return count > 0 ? `${count} 条记录` : '暂无记录';
  }

  private async openOpenSourceRepo(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      await context?.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: AppInfo.openSourceRepoUrl
      });
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '未能打开系统浏览器，请稍后重试' });
    }
  }

  @Builder
  brandCard() {
    Column({ space: Spacing.md }) {
      Row({ space: Spacing.md }) {
        AppIdentityIcon({ iconSize: 52, corner: Radius.card })
        Column({ space: 3 }) {
          Text(this.studio.displayName)
            .fontSize(Type.title)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`版本 ${AppInfo.versionName} · 个人自用修改版`)
            .fontSize(Type.caption)
            .fontColor(Palette.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.gearshape')).fontSize(Type.body).fontColor([Palette.accent])
        }
        .width(40).height(40)
        .backgroundColor(Palette.accentSoft)
        .id('mineAppearanceShortcut')
        .accessibilityText('外观与主题')
        .onClick(() => AppRouter.push(RouteName.appearance))
      }.width('100%')

      Divider().color(Palette.hairline).strokeWidth(0.5)

      Row() {
        MineStat({ value: `${this.library.books.length}`, label: '藏书' })
        Divider().vertical(true).height(26).color(Palette.hairline).strokeWidth(0.5)
        MineStat({ value: `${this.noteStore.notes.length}`, label: '笔记' })
        Divider().vertical(true).height(26).color(Palette.hairline).strokeWidth(0.5)
        MineStat({ value: this.paper.themeLabel(), label: '界面主题' })
      }.width('100%').alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.lg, bottom: Spacing.md })
    .backgroundColor(Palette.surface)
    .border({ width: 0.5, color: Palette.cardBorder, radius: Radius.card })
    .borderRadius(Radius.card)
  }

  @Builder
  aboutSheet() {
    Column({ space: Spacing.lg }) {
      AppIdentityIcon({ iconSize: Size.avatar + Spacing.md, corner: Radius.card })
      Column({ space: Spacing.xs }) {
        Text(this.studio.displayName).fontSize(Type.title).fontWeight(FontWeight.Bold).fontColor(Palette.textPrimary)
        Text('把好书留在身边').fontSize(Type.body).fontColor(Palette.textSecondary)
      }
      Text(`版本 ${AppInfo.versionName}`)
        .fontSize(Type.caption).fontWeight(FontWeight.Medium).fontColor(Palette.accent)
        .backgroundColor(Palette.accentSoft).borderRadius(Radius.pill)
        .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.xs, bottom: Spacing.xs })
      Text(`支持 TXT、EPUB、PDF 阅读，提供书签、划线笔记、阅读统计与本地备份，完全离线运行。\n本应用为个人自用修改版，非官方发行版。\n基于 GNU AGPLv3 开源：${AppInfo.developerName}`)
        .fontSize(Type.label).fontColor(Palette.textSecondary).textAlign(TextAlign.Center)
        .lineHeight(Type.headline + Spacing.xs)
      Row({ space: Spacing.sm }) {
        Button('GitHub 开源仓库').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(Palette.accent)
          .id('mineOpenSourceRepo')
          .onClick(() => { this.showAbout = false; void this.openOpenSourceRepo(); })
      }
      Button('免责声明与开源说明').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(Palette.accent)
        .onClick(() => { this.showAbout = false; AppRouter.push(RouteName.legalDocument, 'disclaimer'); })
      Button('知道了').buttonStyle(ButtonStyleMode.NORMAL).width('100%').height(Size.minimumTouch)
        .backgroundColor(Palette.accent).fontColor(Palette.onAccent).fontSize(Type.body).fontWeight(FontWeight.Medium)
        .onClick(() => { this.showAbout = false; })
    }
    .padding({ left: Spacing.xl, right: Spacing.xl, top: Spacing.md, bottom: AppEnv.safeBottomVp + Spacing.lg }).width('100%')
    .backgroundColor(Palette.bg)
  }

  private isWide(): boolean {
    return this.windowWidth >= 840 && ResponsiveLayout.isWideLayout(this.windowWidth, ResponsiveLayout.windowHeight);
  }

  @Builder
  private quickTiles() {
    Column({ space: Spacing.sm }) {
      Row({ space: Spacing.sm }) {
        MineQuickTile({
          icon: $r('sys.symbol.paintpalette'), iconColor: Palette.tintPurple, iconBg: Palette.tintPurpleSoft,
          title: '外观与主题',
          detail: `${AppearanceStore.modeLabel(this.appearance.appMode)} · ${this.paper.themeLabel()}`,
          tileId: 'appearanceSettings',
          onTap: () => AppRouter.push(RouteName.appearance)
        }).layoutWeight(1)
        MineQuickTile({
          icon: $r('sys.symbol.square_and_pencil'), iconColor: Palette.tintAmber, iconBg: Palette.tintAmberSoft,
          title: '划线与笔记', detail: this.notesTileDetail(), tileId: 'mineNotesCenter',
          onTap: () => AppRouter.push(RouteName.notesCenter)
        }).layoutWeight(1)
      }.width('100%')

      Row({ space: Spacing.sm }) {
        MineQuickTile({
          icon: $r('sys.symbol.person'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
          title: '应用形象', detail: '名称、图标与背景', tileId: 'minePersonalization',
          onTap: () => AppRouter.push(RouteName.personalization)
        }).layoutWeight(1)
        MineQuickTile({
          icon: $r('sys.symbol.externaldrive'), iconColor: Palette.accent, iconBg: Palette.accentSoft,
          title: '数据与备份', detail: '备份、导出与缓存', tileId: 'mineData',
          onTap: () => AppRouter.push(RouteName.data)
        }).layoutWeight(1)
      }.width('100%')
    }.width('100%')
  }

  @Builder
  private preferenceGroups() {
    Column({ space: Spacing.sm }) {
      SectionHeader({ title: '偏好与内容' })
      SettingsGroup() {
        SettingsRow({
          icon: $r('sys.symbol.character_square'), iconColor: Palette.accent, iconBg: Palette.accentSoft,
          title: '字体与排版', subtitle: '应用字体、阅读字体与 EPUB 字体', grouped: true, showDivider: true,
          rowId: 'mineFonts', onActivate: () => AppRouter.push(RouteName.fonts, FontDomain.App)
        })
        SettingsRow({
          icon: $r('sys.symbol.slider_horizontal_2'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
          title: '书库与导航', subtitle: '视图模式、网格列数与悬浮导航', grouped: true, showDivider: true,
          rowId: 'mineLibraryLayout', onActivate: () => AppRouter.push(RouteName.libraryLayout)
        })
        SettingsRow({
          icon: $r('sys.symbol.gearshape'), iconColor: Palette.textSecondary, iconBg: Palette.tintNeutralSoft,
          title: '阅读偏好', subtitle: '屏幕常亮、音量键翻页与省电', grouped: true, showDivider: true,
          rowId: 'minePreferences', onActivate: () => AppRouter.push(RouteName.preferences)
        })
        SettingsRow({
          icon: $r('sys.symbol.character_arrow_2_circlepath'), iconColor: Palette.tintAmber, iconBg: Palette.tintAmberSoft,
          title: '替换净化', subtitle: '正文与全局内容替换规则', grouped: true,
          rowId: 'mineReplaceRules', onActivate: () => AppRouter.push(RouteName.replaceRules)
        })
      }
    }.width('100%')
  }

  @Builder
  private privacyGroups() {
    Column({ space: Spacing.sm }) {
      SectionHeader({ title: '数据与隐私' })
      SettingsGroup() {
        SettingsRow({
          icon: $r('sys.symbol.lock_fill'), iconColor: Palette.tintPurple, iconBg: Palette.tintPurpleSoft,
          title: '隐私书架', subtitle: '离线密码锁，启动时需要解锁', grouped: true, showDivider: true,
          rowId: 'minePrivacyLock', onActivate: () => AppRouter.push(RouteName.privacyLock)
        })
        SettingsRow({
          icon: $r('sys.symbol.checkmark_shield'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
          title: '协议与隐私', subtitle: '使用协议、隐私政策与开源许可', grouped: true,
          rowId: 'mineLegal', onActivate: () => AppRouter.push(RouteName.legal)
        })
      }
    }.width('100%')
  }

  @Builder
  private aboutGroups() {
    Column({ space: Spacing.sm }) {
      SectionHeader({ title: '关于' })
      SettingsGroup() {
        SettingsRow({
          icon: $r('sys.symbol.message'), iconColor: Palette.tintGreen, iconBg: Palette.tintGreenSoft,
          title: '关于与支持', subtitle: '新手教程、免责声明与开源说明', grouped: true, showDivider: true,
          rowId: 'mineAboutSupport', onActivate: () => AppRouter.push(RouteName.aboutSupport)
        })
        SettingsRow({
          icon: $r('sys.symbol.info_circle'), iconColor: Palette.textSecondary, iconBg: Palette.tintNeutralSoft,
          title: `关于${this.studio.displayName}`, value: AppInfo.versionName, grouped: true,
          onActivate: () => { this.showAbout = true; }
        })
      }
    }.width('100%')
  }

  @Builder
  private footNote() {
    Text(`个人自用修改版 · 基于 ${AppInfo.upstreamName}\n${AppInfo.openSourceLicense}`)
      .fontSize(Type.caption).fontColor(Palette.textTertiary)
      .width('100%').textAlign(TextAlign.Center).lineHeight(18)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ThemeBackdrop()
      GlowBackdrop({ washHeight: this.topInset + 210, intensity: 0.26 })
      Scroll(this.scroller) {
        Column({ space: Spacing.lg }) {
          if (this.isWide()) {
            Row({ space: Spacing.lg }) {
              Column({ space: Spacing.lg }) {
                this.brandCard()
                this.quickTiles()
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Column({ space: Spacing.lg }) {
                this.preferenceGroups()
                this.privacyGroups()
                this.aboutGroups()
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%').alignItems(VerticalAlign.Top)
            this.footNote()
          } else {
            this.brandCard()
            this.quickTiles()
            this.preferenceGroups()
            this.privacyGroups()
            this.aboutGroups()
            this.footNote()
          }
        }
        .width('100%')
        .padding({ left: this.contentInset, right: this.contentInset, top: this.topInset + Spacing.sm, bottom: AppEnv.safeBottomVp + Spacing.pageBottom })
      }
      .width('100%').height('100%').align(Alignment.TopStart).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .clip(false)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .bindSheet($$this.showAbout, this.aboutSheet(), NativeUI.compactSheetOptions('关于'))

      TabPageHeader({ title: '我的', contentInset: this.contentInset })
    }.width('100%').height('100%')
      .backgroundColor(Palette.bg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
