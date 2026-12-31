import { photoAccessHelper } from '@kit.MediaLibraryKit';
import {
  AppearanceStore, GLASS_OPACITY_MAX, GLASS_OPACITY_MIN
} from '../../../core/theme/AppearanceStore';
import { ReaderPalette, ReaderThemes } from '../../../core/theme/ReaderThemes';
import {
  READER_BACKGROUND_OPACITY_MAX, READER_BACKGROUND_OPACITY_MIN, ThemeStudioStore
} from '../../../core/theme/ThemeStudioStore';
import { Palette, Radius, SheetMetrics, Size, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderThemePicker } from '../../../core/widgets/ReaderThemePicker';
import { AppFeedback } from '../../../core/widgets/feedback/AppFeedback';
import { PaperCardTitle } from './PaperWidgets';
import { PaperThemePanel } from './PaperThemePanel';
import { ReaderSettingsCard } from './ReaderSettingsCard';

/** Background tab: reading themes, custom reading picture with opacity, and glass opacity. */
@ComponentV2
export struct ReaderBackgroundPanel {
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Event onThemeSelected: (id: string) => void = () => {};
  @Event onManageThemes: () => void = () => {};
  @Event onCreateTheme: () => void = () => {};
  @Local studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local picking: boolean = false;

  private async chooseBackground(): Promise<void> {
    if (this.picking || this.studio.busy) { return; }
    this.picking = true;
    try {
      const result = await new photoAccessHelper.PhotoViewPicker().select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1
      });
      if (result.photoUris.length === 0) { return; }
      await this.studio.setReaderBackgroundFromUri(result.photoUris[0]);
      AppFeedback.show(this.getUIContext(), '阅读背景图已更新');
    } catch (error) {
      AppFeedback.show(this.getUIContext(), (error as Error).message || '图片保存失败，请重试');
    } finally { this.picking = false; }
  }

  private async removeBackground(): Promise<void> {
    try {
      await this.studio.clearReaderBackground();
      AppFeedback.show(this.getUIContext(), '已移除阅读背景图');
    } catch (error) {
      AppFeedback.show(this.getUIContext(), (error as Error).message || '移除失败，请重试');
    }
  }

  private async changeReaderOpacity(value: number): Promise<void> {
    try { await this.studio.setReaderBackgroundOpacity(value); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置保存失败，请重试'); }
  }

  private async changeGlassOpacity(value: number): Promise<void> {
    try { await this.appearance.setGlassOpacity(value); }
    catch (error) { AppFeedback.show(this.getUIContext(), (error as Error).message || '设置保存失败，请重试'); }
  }

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  @Builder
  pillAction(label: string, action: () => void) {
    Button(label, { type: ButtonType.Normal, stateEffect: true })
      .fontSize(Type.caption).fontWeight(FontWeight.Medium).fontColor(Palette.accent)
      .backgroundColor(Palette.accentSoft)
      .height(30).padding({ left: Spacing.md, right: Spacing.md }).borderRadius(Radius.pill)
      .onClick(action)
  }

  @Builder
  cardTitle(title: string, value: string) {
    Row() {
      Text(title).fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Paper.ink)
        .layoutWeight(1).maxLines(1)
      Text(value).fontSize(Type.caption).fontColor(Paper.gold)
        .backgroundColor(Paper.goldSoft).borderRadius(Radius.pill)
        .padding({ left: Spacing.sm, right: Spacing.sm, top: 3, bottom: 3 })
    }.width('100%').alignItems(VerticalAlign.Center)
  }

  @Builder
  cardContent() {
    ReaderSettingsCard() {
      this.cardTitle('阅读背景图', this.studio.hasReaderBackground ? '已启用' : '未设置')
      Stack({ alignContent: Alignment.BottomStart }) {
        if (this.studio.hasReaderBackground) {
          Column().width('100%').height('100%').backgroundColor(this.palette.background)
          Image(this.studio.readerBackgroundImage)
            .width('100%').height('100%').objectFit(ImageFit.Cover)
            .opacity(this.studio.readerBackgroundOpacity)
          Column().width('100%').height('100%').backgroundColor(this.palette.background).opacity(0.16)
          Text(`透明度 ${Math.round(this.studio.readerBackgroundOpacity * 100)}%`)
            .fontSize(Type.caption).fontWeight(FontWeight.Medium).fontColor(Paper.ink)
            .backgroundColor(Paper.card).opacity(0.94).borderRadius(Radius.pill)
            .padding({ left: Spacing.md, right: Spacing.md, top: 5, bottom: 5 })
            .margin({ left: Spacing.md, bottom: Spacing.md })
        } else {
          Column({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.paintpalette')).fontSize(Type.title)
              .fontColor([Paper.inkFaint])
            Text('尚未选择阅读背景图').fontSize(Type.body).fontWeight(FontWeight.Medium)
              .fontColor(Paper.ink)
            Text('默认使用当前阅读主题的底色').fontSize(Type.caption)
              .fontColor(Paper.inkSoft)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        }
      }
      .width('100%').height(104).borderRadius(Radius.card - 4).clip(true)
      .border({ width: 0.5, color: Paper.hairline })

      Row({ space: Spacing.sm }) {
        Button(this.picking ? '正在选择…' : '选择图片', { type: ButtonType.Normal, stateEffect: true })
          .buttonStyle(ButtonStyleMode.NORMAL)
          .fontColor(Palette.onAccent).backgroundColor(Palette.accent)
          .height(Size.minimumTouch).layoutWeight(1).borderRadius(Radius.pill)
          .enabled(!this.picking && !this.studio.busy)
          .onClick(() => { void this.chooseBackground(); })
        if (this.studio.hasReaderBackground) {
          Button('移除', { type: ButtonType.Normal, stateEffect: true })
            .buttonStyle(ButtonStyleMode.NORMAL)
            .fontColor(Palette.textPrimary).backgroundColor(Palette.surfaceAlt)
            .height(Size.minimumTouch).layoutWeight(1).borderRadius(Radius.pill)
            .onClick(() => { void this.removeBackground(); })
        }
      }.width('100%')

      if (this.studio.hasReaderBackground) {
        Row() {
          Text('背景透明度').fontSize(Type.body).fontColor(Paper.ink)
          Blank()
          Text(`${Math.round(this.studio.readerBackgroundOpacity * 100)}%`)
            .fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.gold)
        }.width('100%').alignItems(VerticalAlign.Center)
        Slider({
          value: this.studio.readerBackgroundOpacity, min: READER_BACKGROUND_OPACITY_MIN,
          max: READER_BACKGROUND_OPACITY_MAX, step: 0.02, style: SliderStyle.OutSet
        })
          .width('100%').height(Size.minimumTouch).trackThickness(3).blockSize({ width: 16, height: 16 })
          .selectedColor(Paper.gold).trackColor(Paper.cardAlt).blockColor(Paper.gold)
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              void this.changeReaderOpacity(value);
            } else {
              this.studio.previewReaderBackgroundOpacity(value);
            }
          })
      }
      Text(this.studio.hasReaderBackground ?
        '数值越低越接近阅读主题底色，正文更清晰；100% 时完整显示图片。文字颜色仍跟随阅读主题。' :
        '选择本机图片作为阅读页背景，可调节透明度；文字颜色仍跟随当前阅读主题。')
        .fontSize(Type.caption).lineHeight(18).fontColor(Paper.inkSoft).width('100%')
    }
  }

  @Builder
  glassCard() {
    ReaderSettingsCard() {
      this.cardTitle('液态玻璃', this.appearance.liquidGlassEnabled ? '已开启' : '已关闭')
      if (this.appearance.liquidGlassEnabled) {
        Row() {
          Text('玻璃不透明度').fontSize(Type.body).fontColor(Paper.ink)
          Blank()
          Text(`${Math.round(this.appearance.glassOpacity * 100)}%`)
            .fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.gold)
            .backgroundColor(Paper.goldSoft).borderRadius(Radius.pill)
            .padding({ left: Spacing.md, right: Spacing.md, top: 3, bottom: 3 })
        }.width('100%').alignItems(VerticalAlign.Center)
        Slider({
          value: this.appearance.glassOpacity, min: GLASS_OPACITY_MIN,
          max: GLASS_OPACITY_MAX, step: 0.02, style: SliderStyle.OutSet
        })
          .width('100%').height(Size.minimumTouch).trackThickness(3).blockSize({ width: 16, height: 16 })
          .selectedColor(Paper.gold).trackColor(Paper.cardAlt).blockColor(Paper.gold)
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              void this.changeGlassOpacity(value);
            } else {
              this.appearance.previewGlassOpacity(value);
            }
          })
        Text('10% 近乎透明，95% 接近实磨砂；拖动即时预览顶栏与工具栏的通透度，设置面板保持实色纸面。')
          .fontSize(Type.caption).lineHeight(18).fontColor(Paper.inkSoft).width('100%')
      } else {
        Text('液态玻璃已关闭，可在 外观与主题 → 视觉材质 中重新开启，再调节不透明度。')
          .fontSize(Type.caption).lineHeight(18).fontColor(Paper.inkSoft).width('100%')
      }
    }
  }

  build() {
    Column({ space: Spacing.sm }) {
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperCardTitle({ title: '背景', action: '背景库', onAction: () => this.onManageThemes() })
        ReaderThemePicker({ selectedId: this.appearance.readerThemeId, systemDark: this.appearance.systemDark,
          onSelect: (id: string) => this.onThemeSelected(id) })
      }
      this.sectionMark('界面主题')
      PaperThemePanel()
      Row() {
        this.sectionMark('自定义阅读主题')
        Blank()
        this.pillAction('管理', () => this.onManageThemes())
      }.width('100%').alignItems(VerticalAlign.Center)
      ReaderThemePicker({ selectedId: this.appearance.readerThemeId, themes: this.appearance.customPalettes,
        usePresets: false, showCreate: true, actionPalette: this.palette,
        onSelect: (id: string) => this.onThemeSelected(id),
        onCreate: () => this.onCreateTheme() })
      this.cardContent()
      this.glassCard()
      Text('界面主题作用于整个应用与阅读工具栏；阅读页正文由上方阅读主题决定；背景图与透明度单独保存。')
        .fontSize(Type.caption).lineHeight(18).fontColor(Paper.inkSoft).width('100%')
        .padding({ left: Spacing.sm, right: Spacing.sm })
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
