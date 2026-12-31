import { common } from '@kit.AbilityKit';
import { AppEnv } from '../../app/AppEnv';
import { FontStore } from '../../core/fonts/FontStore';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { Radius, SheetMetrics, Size, Spacing, Type } from '../../core/theme/Tokens';
import { UIString } from '../../core/theme/Localization';
import { ReaderSession } from './ReaderSession';
import { Paper } from '../../core/theme/PaperInk';
import { ReaderBackgroundPanel } from './settings/ReaderBackgroundPanel';
import { ReaderTypographyPanel } from './settings/ReaderTypographyPanel';
import { ReaderSpacingPanel } from './settings/ReaderSpacingPanel';
import { ReaderPagePanel } from './settings/ReaderPagePanel';
import { ReaderPagingPanel } from './settings/ReaderPagingPanel';
import { ReaderDiagnosticsPanel } from './settings/ReaderDiagnosticsPanel';

/** Two-character labels keep every capsule readable; the panel title carries the full name. */
const SHEET_TABS: string[] = ['页面', '背景', '文字', '段落', '翻页', '诊断'];
const SHEET_HINTS: string[] = [
  '屏幕 · 方向 · 边距', '主题 · 背景 · 面板配色', '字体 · 字号 · 字重', '行距 · 段距 · 字距',
  '翻页方式 · 进度', '导出自检 · 校准'
];
const TAB_GAP: number = 2;
const TAB_PAD: number = 3;

/**
 * Paper-ink reading sheet: a preset/template header, a sliding capsule tab bar and a
 * content-sized scroll viewport. Height follows the active panel, the tab pill slides
 * between tabs and the panel fades in, so switching never leaves an empty glass column.
 */
@ComponentV2
export struct ReaderSettingsSheet {
  @Param vm: ReaderSession = new ReaderSession();
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  @Param fonts: FontStore = FontStore.shared;
  @Param selectedTab: number = 0;
  @Param maxHeight: number = 0;
  @Local trackWidth: number = 0;
  @Local panelHeight: number = 0;
  @Local heightReady: boolean = false;
  @Local tabFade: number = 1;
  @Event onTabChange: (index: number) => void = () => {};
  @Event onThemeSelected: (id: string) => void = () => {};
  @Event onChooseFont: () => void = () => {};
  @Event onManageThemes: () => void = () => {};
  @Event onCreateTheme: () => void = () => {};
  @Event onClose: () => void = () => {};

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) { UIString.install(context.resourceManager); }
  }

  @Monitor('selectedTab')
  tabChanged(): void {
    this.tabFade = 0;
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 120, curve: Curve.EaseOut }, () => { this.tabFade = 1; });
    }, 0);
  }

  private tabLabels(): string[] {
    const keys = ['tab_page', 'tab_background', 'tab_text', 'tab_paragraph', 'tab_turn', 'tab_diag'];
    return keys.map((key: string, index: number) => UIString.get(key, SHEET_TABS[index]));
  }

  private activeHint(): string {
    const index = Math.max(0, Math.min(SHEET_TABS.length - 1, this.selectedTab));
    return SHEET_HINTS[index];
  }

  private contentHeight(): number {
    if (this.maxHeight <= 0) { return 480; }
    return Math.max(220, Math.round(this.maxHeight - 148));
  }

  /** Viewport hugs the measured panel so short tabs never keep a tall empty area. */
  private panelViewport(): number {
    const cap = this.contentHeight();
    if (this.panelHeight <= 0) { return cap; }
    return Math.max(120, Math.min(cap, Math.ceil(this.panelHeight)));
  }

  private tabSlot(): number {
    const gaps = (SHEET_TABS.length - 1) * TAB_GAP;
    return Math.max(0, (this.trackWidth - TAB_PAD * 2 - gaps) / SHEET_TABS.length);
  }

  private pillOffset(): number {
    return TAB_PAD + this.selectedTab * (this.tabSlot() + TAB_GAP);
  }

  private measurePanel(area: Area): void {
    const height = Number(area.height);
    if (!Number.isFinite(height) || height <= 0 || Math.abs(height - this.panelHeight) <= 0.5) { return; }
    this.panelHeight = height;
    if (!this.heightReady) { setTimeout(() => { this.heightReady = true; }, 240); }
  }

  @Builder
  sheetHeader() {
    Row({ space: Spacing.sm }) {
      Row({ space: 5 }) {
        Text(this.fonts.readerFont.label).fontSize(Type.headline).fontWeight(FontWeight.Bold)
          .fontColor(Paper.ink).maxLines(1)
        SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(13).fontColor([Paper.gold])
      }.height(36).padding({ left: Spacing.md, right: Spacing.md })
        .borderRadius(Radius.pill).backgroundColor(Paper.cardAlt)
        .onClick(() => this.onChooseFont())
      Text(`竖屏模板 · ${this.activeHint()}`).fontSize(Type.caption).fontColor(Paper.inkFaint)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Text('↻').fontSize(20).fontColor(Paper.goldDeep)
      }.width(36).height(36).backgroundColor(Paper.cardAlt)
        .responseRegion({ x: -4, y: -4, width: Size.minimumTouch, height: Size.minimumTouch })
        .accessibilityText('恢复默认排版').onClick(() => { this.vm.resetLayout(); })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(Size.smallIcon)
          .fontColor([Paper.inkSoft])
      }.width(30).height(30).backgroundColor(Color.Transparent)
        .responseRegion({ x: -7, y: -7, width: Size.minimumTouch, height: Size.minimumTouch })
        .accessibilityText('关闭阅读设置').onClick(() => this.onClose())
    }.width('100%')
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.xs })
  }

  @Builder
  tabBar() {
    Row() {
      Stack({ alignContent: Alignment.TopStart }) {
        Row()
          .width(this.tabSlot()).height(38).borderRadius(Radius.pill)
          .backgroundColor(Paper.white)
          .border({ width: 0.5, color: Paper.hairline })
          .translate({ x: this.pillOffset(), y: 4 })
          .opacity(this.tabSlot() > 0 ? 1 : 0)
          .animation({ duration: 240, curve: Curve.EaseOut })
        Row({ space: TAB_GAP }) {
          ForEach(this.tabLabels(), (title: string, index: number) => {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text(title).fontSize(Type.label)
                .fontWeight(this.selectedTab === index ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.selectedTab === index ? Paper.ink : Paper.inkSoft)
                .textAlign(TextAlign.Center).maxLines(1)
            }
            .layoutWeight(1).height(38).padding(0).borderRadius(Radius.pill)
            .backgroundColor(Color.Transparent)
            .accessibilityText(`${title}设置${this.selectedTab === index ? '，已选中' : ''}`)
            .onClick(() => { if (this.selectedTab !== index) { this.onTabChange(index); } })
          }, (title: string, index: number) => `${title}:${index}`)
        }.width('100%').height(46).padding(TAB_PAD).alignItems(VerticalAlign.Center)
      }.width('100%').height(46).borderRadius(Radius.pill)
        .backgroundColor(Paper.cardAlt).clip(true)
        .onAreaChange((_old: Area, area: Area) => { this.trackWidth = Number(area.width); })
    }.width('100%').padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, bottom: Spacing.xs })
  }

  @Builder
  panelContent() {
    if (this.selectedTab === 0) {
      ReaderPagePanel({ vm: this.vm, appearance: this.appearance })
    } else if (this.selectedTab === 1) {
      ReaderBackgroundPanel({ appearance: this.appearance, palette: this.appearance.readerPalette,
        onThemeSelected: (id: string) => this.onThemeSelected(id),
        onManageThemes: () => this.onManageThemes(),
        onCreateTheme: () => this.onCreateTheme() })
    } else if (this.selectedTab === 2) {
      ReaderTypographyPanel({ vm: this.vm, fonts: this.fonts, palette: this.appearance.readerPalette,
        onOpenFonts: () => this.onChooseFont() })
    } else if (this.selectedTab === 3) {
      ReaderSpacingPanel({ vm: this.vm, onOpenMargins: () => this.onTabChange(0) })
    } else if (this.selectedTab === 4) {
      ReaderPagingPanel({ vm: this.vm })
    } else {
      ReaderDiagnosticsPanel({ vm: this.vm, appearance: this.appearance, fonts: this.fonts })
    }
  }

  build() {
    Column() {
      this.sheetHeader()
      this.tabBar()
      Scroll() {
        Column() { this.panelContent() }
          .width('100%').opacity(this.tabFade)
          .onAreaChange((_old: Area, area: Area) => this.measurePanel(area))
      }.width('100%').height(this.panelViewport())
        .constraintSize({ maxHeight: this.contentHeight() })
        .align(Alignment.TopStart).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .animation({ duration: this.heightReady ? 220 : 0, curve: Curve.EaseOut })
    }.width('100%')
      // Solid paper: a glass tint here greys the custom theme and reads as a heavy shadow.
      .backgroundColor(Paper.sheet)
      .borderRadius({ topLeft: Radius.sheet, topRight: Radius.sheet })
      .clip(true)
      .border({ width: { top: 0.5 }, color: Paper.hairline })
      .padding({ bottom: Math.max(AppEnv.safeBottomVp, SheetMetrics.bottomInset) })
  }
}
