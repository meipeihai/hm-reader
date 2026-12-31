import { AppRouter, RouteName } from '../../core/router/AppRouter';
import {
  AppColorMode, AppearanceStore, GlassStyle, GLASS_OPACITY_MAX, GLASS_OPACITY_MIN, PreferenceToggle
} from '../../core/theme/AppearanceStore';
import { Palette, Radius, Spacing, Type } from '../../core/theme/Tokens';
import { PaperThemeStore } from '../../core/theme/PaperThemeStore';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';
import { ReaderThemePicker } from '../../core/widgets/ReaderThemePicker';
import { PaperThemePicker } from '../../core/widgets/theme/PaperThemePicker';
import { FontStore } from '../../core/fonts/FontStore';
import { FontDomain } from '../../core/fonts/FontCatalog';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { AppPage } from '../../core/widgets/page/AppPage';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SegmentedControl, SegmentedOption } from '../../core/widgets/list/SegmentedControl';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { SettingsRow } from '../../core/widgets/list/SettingsRow';
import { SettingsToggleRow } from '../../core/widgets/list/SettingsToggleRow';

const COLOR_MODE_OPTIONS: SegmentedOption[] = [
  { value: AppColorMode.System, label: '跟随系统' },
  { value: AppColorMode.Light, label: '浅色' },
  { value: AppColorMode.Dark, label: '深色' }
];

const GLASS_STYLE_OPTIONS: SegmentedOption[] = [
  { value: 'thin', label: '纤细' },
  { value: 'regular', label: '标准' },
  { value: 'thick', label: '厚实' }
];

const FONT_SCALE_OPTIONS: SegmentedOption[] = [
  { value: '0.9', label: '小' },
  { value: '1', label: '标准' },
  { value: '1.12', label: '大' },
  { value: '1.25', label: '特大' }
];

@ComponentV2
export struct AppearancePage {
  @Param contentInset: number = Spacing.lg;
  @Local appearance: AppearanceStore = AppearanceStore.shared;
  @Local paper: PaperThemeStore = PaperThemeStore.shared;
  @Local fonts: FontStore = FontStore.shared;
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;

  private async setMode(mode: AppColorMode): Promise<void> {
    try { await this.appearance.setAppMode(mode); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置暂时无法保存'); }
  }
  private async setReaderTheme(id: string): Promise<void> {
    try { await this.appearance.setReaderTheme(id); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置暂时无法保存'); }
  }
  private scaleLabel(): string {
    const scale = this.appearance.uiFontScale;
    if (Math.abs(scale - 0.9) < 0.011) { return '小'; }
    if (Math.abs(scale - 1.12) < 0.011) { return '大'; }
    if (Math.abs(scale - 1.25) < 0.011) { return '特大'; }
    return '标准';
  }
  private scaleValue(): string {
    const scale = this.appearance.uiFontScale;
    if (Math.abs(scale - 0.9) < 0.011) { return '0.9'; }
    if (Math.abs(scale - 1.12) < 0.011) { return '1.12'; }
    if (Math.abs(scale - 1.25) < 0.011) { return '1.25'; }
    return '1';
  }
  private async saved(work: Promise<void>): Promise<void> {
    try { await work; }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置暂时无法保存'); }
  }

  build() {
    AppPage({ title: '外观与主题', contentInsetOverride: this.contentInset, bottomPadding: Spacing.xl }) {
      Column({ space: Spacing.xl }) {
          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '应用形象' })
            SettingsGroup() {
              SettingsRow({
                title: '应用名称、图标与背景图', subtitle: '自定义应用形象与主题背景透明度',
                value: this.studio.hasBackground ? '已设背景' : '默认',
                grouped: true, rowId: 'appearancePersonalization',
                onActivate: () => AppRouter.push(RouteName.personalization)
              })
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '应用外观' })
            SettingsGroup({ cardPadding: Spacing.lg }) {
              Column({ space: Spacing.md }) {
                Text('深浅色').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                SegmentedControl({
                  options: COLOR_MODE_OPTIONS,
                  selected: this.appearance.appMode,
                  controlId: 'appColorMode',
                  onSelect: (value: string) => {
                    const mode = value === AppColorMode.Light ? AppColorMode.Light :
                      value === AppColorMode.Dark ? AppColorMode.Dark : AppColorMode.System;
                    void this.setMode(mode);
                  }
                })
                Text('选择深色或跟随系统时，界面主题会自动切换到对应的深色纸面。')
                  .fontSize(Type.caption).lineHeight(18).fontColor(Palette.textSecondary)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '应用主题', detail: this.paper.themeLabel() })
            SettingsGroup({ cardPadding: Spacing.lg }) {
              Column({ space: Spacing.sm }) {
                PaperThemePicker({ showHeading: false })
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '阅读主题', detail: this.appearance.readerPalette.label })
            SettingsGroup({ cardPadding: Spacing.lg }) {
              Column({ space: Spacing.md }) {
                ReaderThemePicker({ selectedId: this.appearance.readerThemeId, systemDark: this.appearance.systemDark,
                  onSelect: (id: string) => this.setReaderTheme(id) })
                Text('正文配色仅用于阅读页面；上方「应用主题」可设置跟随此处自动同步')
                  .fontSize(Type.caption).lineHeight(18).fontColor(Palette.textSecondary)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '自定义主题', actionLabel: '管理', actionId: 'manageReaderThemes',
              onAction: () => AppRouter.push(RouteName.readerThemes) })
            SettingsGroup() {
              Column() {
                ReaderThemePicker({ selectedId: this.appearance.readerThemeId, themes: this.appearance.customPalettes,
                  usePresets: false, showCreate: true, onSelect: (id: string) => this.setReaderTheme(id),
                  onCreate: () => AppRouter.push(RouteName.themeEditor) })
              }.width('100%').padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.lg, bottom: Spacing.lg })
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '视觉材质' })
            SettingsGroup() {
              SettingsToggleRow({
                title: '液态玻璃',
                subtitle: '导航栏与浮层呈现半透明磨砂效果',
                checked: this.appearance.liquidGlassEnabled,
                showDivider: this.appearance.liquidGlassEnabled,
                onToggle: (isOn: boolean) => {
                  void this.saved(this.appearance.setToggle(PreferenceToggle.LiquidGlass, isOn));
                }
              })
              if (this.appearance.liquidGlassEnabled) {
                Column({ space: Spacing.md }) {
                  Text('玻璃厚度').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                  SegmentedControl({
                    options: GLASS_STYLE_OPTIONS,
                    selected: this.appearance.glassStyle,
                    controlId: 'glassStyle',
                    onSelect: (value: string) => {
                      const style: GlassStyle = value === 'thin' ? 'thin' : value === 'thick' ? 'thick' : 'regular';
                      void this.saved(this.appearance.setGlassStyle(style));
                    }
                  })
                  Divider().color(Palette.hairline)
                  Row() {
                    Text('玻璃不透明度').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
                    Blank()
                    Text(`${Math.round(this.appearance.glassOpacity * 100)}%`)
                      .fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Palette.accent)
                      .backgroundColor(Palette.accentSoft).borderRadius(Radius.pill)
                      .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.xs, bottom: Spacing.xs })
                  }.width('100%').alignItems(VerticalAlign.Center)
                  Slider({
                    value: this.appearance.glassOpacity, min: GLASS_OPACITY_MIN,
                    max: GLASS_OPACITY_MAX, step: 0.02, style: SliderStyle.OutSet
                  })
                    .width('100%')
                    .selectedColor(Palette.accent).trackColor(Palette.segmentTrack).blockColor(Palette.accent)
                    .blockSize({ width: 22, height: 22 })
                    .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
                    .onChange((value: number, mode: SliderChangeMode) => {
                      if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                        void this.saved(this.appearance.setGlassOpacity(value));
                      } else {
                        this.appearance.previewGlassOpacity(value);
                      }
                    })
                  Text('数值越低越通透，越高越接近不透明磨砂；作用于阅读浮层、设置面板与玻璃控件。')
                    .fontSize(Type.caption).lineHeight(17).fontColor(Palette.textSecondary).width('100%')
                }.width('100%').alignItems(HorizontalAlign.Start)
                  .padding({ left: Spacing.lg, right: Spacing.lg, top: 13, bottom: Spacing.lg })
              }
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '字体' })
            SettingsGroup() {
              SettingsRow({
                title: '应用字体', value: this.fonts.option(this.fonts.appFontId).label,
                grouped: true, showDivider: true,
                rowId: 'appFontSettings', onActivate: () => AppRouter.push(RouteName.fonts, FontDomain.App)
              })
              SettingsRow({
                title: '阅读字体', value: this.fonts.option(this.fonts.readerFontId).label,
                grouped: true,
                rowId: 'readerFontSettings', onActivate: () => AppRouter.push(RouteName.fonts, FontDomain.Reader)
              })
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: Spacing.sm }) {
            SectionHeader({ title: '界面字号', detail: this.scaleLabel() })
            SettingsGroup({ cardPadding: Spacing.lg }) {
              Column({ space: Spacing.sm }) {
                SegmentedControl({
                  options: FONT_SCALE_OPTIONS,
                  selected: this.scaleValue(),
                  controlId: 'appFontScale',
                  onSelect: (value: string) => { void this.saved(this.appearance.setUiFontScale(Number(value))); }
                })
                Text('统一调整应用界面文字大小；阅读页正文可在阅读设置中单独调节')
                  .fontSize(Type.caption).lineHeight(18).fontColor(Palette.textSecondary)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)

          if (this.appearance.error) {
            Text(this.appearance.error).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
          }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}
