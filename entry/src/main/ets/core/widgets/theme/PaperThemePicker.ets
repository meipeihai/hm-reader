import { Palette, Radius, Size, Spacing, Type } from '../../theme/Tokens';
import {
  PAPER_ACCENTS, PAPER_INKS, PAPER_SURFACES, PAPER_THEME_PRESETS, PaperThemePreset, paperLuminance, paperPreset
} from '../../theme/PaperInk';
import { PaperThemeStore } from '../../theme/PaperThemeStore';

interface SwatchGroup {
  title: string;
  colors: string[];
  which: number;
}

/**
 * Unified app theme editor shared by "外观与主题" and the reading-settings sheet:
 * five paper presets, follow-reading-theme, and three custom swatch rows. Draft swatches
 * preview live across the whole app; only 应用自定义 persists them.
 */
@ComponentV2
export struct PaperThemePicker {
  /** Standalone pages already show a section header, so they can hide the built-in heading. */
  @Param showHeading: boolean = true;
  @Local store: PaperThemeStore = PaperThemeStore.shared;
  @Local draftSurface: string = PaperThemeStore.shared.surface;
  @Local draftAccent: string = PaperThemeStore.shared.accent;
  @Local draftInk: string = PaperThemeStore.shared.inkTone;
  @Local dirty: boolean = false;

  aboutToDisappear(): void {
    if (this.dirty) { this.store.restore(); this.dirty = false; }
  }

  private isActive(id: string): boolean {
    return !this.store.followReader && !this.store.custom && this.store.themeId === id;
  }

  private statusText(): string {
    if (this.store.followReader) { return '当前：跟随阅读主题'; }
    return this.store.custom ? '当前：自定义配色' : `当前：${paperPreset(this.store.themeId).label}`;
  }

  private groups(): SwatchGroup[] {
    return [
      { title: '界面底色', colors: PAPER_SURFACES, which: 0 },
      { title: '强调色', colors: PAPER_ACCENTS, which: 1 },
      { title: '文字色', colors: PAPER_INKS, which: 2 }
    ];
  }

  private selectedFor(which: number): string {
    if (which === 0) { return this.draftSurface; }
    return which === 1 ? this.draftAccent : this.draftInk;
  }

  private rows(colors: string[]): string[][] {
    const result: string[][] = [];
    for (let index = 0; index < colors.length; index += 4) {
      result.push(colors.slice(index, index + 4));
    }
    return result;
  }

  private choose(color: string, which: number): void {
    if (which === 0) {
      this.draftSurface = color;
      // Keep the paired ink readable: dark paper suggests light ink and vice versa.
      if (paperLuminance(color) < 0.22 && paperLuminance(this.draftInk) < 0.35) { this.draftInk = PAPER_INKS[6]; }
      if (paperLuminance(color) >= 0.22 && paperLuminance(this.draftInk) > 0.45) { this.draftInk = PAPER_INKS[0]; }
    } else if (which === 1) { this.draftAccent = color; }
    else { this.draftInk = color; }
    this.dirty = true;
    this.store.preview(this.draftSurface, this.draftAccent, this.draftInk);
  }

  private async usePreset(id: string): Promise<void> {
    const preset = paperPreset(id);
    this.draftSurface = preset.colors.paper;
    this.draftAccent = preset.colors.gold;
    this.draftInk = preset.colors.ink;
    this.dirty = false;
    await this.store.setPreset(id);
  }

  private async toggleFollow(value: boolean): Promise<void> {
    if (this.dirty) { this.store.restore(); this.dirty = false; }
    await this.store.setFollow(value);
  }

  private async apply(): Promise<void> {
    await this.store.applyCustom(this.draftSurface, this.draftAccent, this.draftInk);
    this.dirty = false;
  }

  private async cancel(): Promise<void> {
    this.store.restore();
    this.draftSurface = this.store.surface;
    this.draftAccent = this.store.accent;
    this.draftInk = this.store.inkTone;
    this.dirty = false;
  }

  @Builder
  private presetTile(preset: PaperThemePreset) {
    Column({ space: 6 }) {
      Row({ space: 3 }) {
        Row().width(16).height(24).borderRadius(4).backgroundColor(preset.colors.paper)
          .border({ width: 0.5, color: Palette.cardBorder })
        Row().width(9).height(24).borderRadius(4).backgroundColor(preset.colors.goldDeep)
        Row().width(5).height(24).borderRadius(4).backgroundColor(preset.colors.ink)
      }.height(24).justifyContent(FlexAlign.Center)

      Text(preset.label).fontSize(Type.caption).maxLines(1)
        .fontColor(this.isActive(preset.id) ? Palette.textPrimary : Palette.textSecondary)
        .fontWeight(this.isActive(preset.id) ? FontWeight.Medium : FontWeight.Regular)
    }
    .layoutWeight(1)
    .height(60)
    .justifyContent(FlexAlign.Center)
    .borderRadius(Radius.card - 8)
    .backgroundColor(this.isActive(preset.id) ? Palette.accentSoft : Palette.surfaceAlt)
    .border({ width: this.isActive(preset.id) ? 1.5 : 0.5,
      color: this.isActive(preset.id) ? Palette.accent : Palette.cardBorder })
    .accessibilityText(`主题 ${preset.label}${this.isActive(preset.id) ? '，已选中' : ''}`)
    .onClick(() => { void this.usePreset(preset.id); })
  }

  @Builder
  private swatch(color: string, which: number) {
    Column() {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Row()
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(color)
          .border({ width: 0.5, color: Palette.cardBorder })
      }
      .width(Size.minimumTouch)
      .height(Size.minimumTouch)
      .backgroundColor(Palette.transparent)
      .border({ width: this.selectedFor(which) === color ? 2 : 0, color: Palette.accent })
      .accessibilityText(`色块 ${color}`)
      .onClick(() => this.choose(color, which))
    }
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private swatchGroup(group: SwatchGroup) {
    Column({ space: 2 }) {
      Text(group.title).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
      ForEach(this.rows(group.colors), (row: string[], rowIndex: number) => {
        Row() {
          ForEach(row, (color: string) => {
            this.swatch(color, group.which)
          }, (color: string) => `${group.which}:${color}`)
        }.width('100%')
      }, (row: string[], rowIndex: number) => `${group.which}:${rowIndex}:${row.join('-')}`)
    }.width('100%')
  }

  build() {
    Column({ space: Spacing.md }) {
      if (this.showHeading) {
        Text(this.statusText()).fontSize(Type.caption).fontColor(Palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }

      Row({ space: 6 }) {
        ForEach(PAPER_THEME_PRESETS, (preset: PaperThemePreset) => {
          this.presetTile(preset)
        }, (preset: PaperThemePreset) => preset.id)
      }.width('100%')

      Row({ space: Spacing.md }) {
        Column({ space: 2 }) {
          Text('跟随阅读主题').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
          Text('阅读主题切换时，界面配色自动同步').fontSize(Type.caption).fontColor(Palette.textSecondary)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.store.followReader })
          .selectedColor(Palette.accent)
          .id('paperThemeFollowReader')
          .onChange((isOn: boolean) => {
            if (isOn !== this.store.followReader) { void this.toggleFollow(isOn); }
          })
      }.width('100%').alignItems(VerticalAlign.Center)

      if (!this.store.followReader) {
        Column({ space: Spacing.sm }) {
          ForEach(this.groups(), (group: SwatchGroup) => {
            this.swatchGroup(group)
          }, (group: SwatchGroup) => group.title)
        }.width('100%')

        Row({ space: Spacing.sm }) {
          if (this.dirty) {
            Button('取消', { type: ButtonType.Normal, stateEffect: true })
              .fontSize(Type.label).fontWeight(FontWeight.Medium)
              .fontColor(Palette.textPrimary).backgroundColor(Palette.surfaceAlt)
              .height(Size.minimumTouch).layoutWeight(1).borderRadius(Radius.pill)
              .onClick(() => { void this.cancel(); })
          }
          Button(this.dirty ? '应用自定义' : '恢复纸墨金', { type: ButtonType.Normal, stateEffect: true })
            .fontSize(Type.label).fontWeight(FontWeight.Medium)
            .fontColor(Palette.onAccent).backgroundColor(Palette.accent)
            .height(Size.minimumTouch).layoutWeight(1).borderRadius(Radius.pill)
            .onClick(() => { if (this.dirty) { void this.apply(); } else { void this.store.reset(); } })
        }.width('100%')

        Text('选色即实时预览整个界面；点按预设立即保存，自定义需点「应用自定义」。')
          .fontSize(Type.caption).lineHeight(18).fontColor(Palette.textSecondary).width('100%')
      } else {
        Text('阅读页正文仍使用阅读主题；界面、工具栏与目录会自动同步。')
          .fontSize(Type.caption).lineHeight(18).fontColor(Palette.textSecondary).width('100%')
      }
    }.width('100%')
  }
}
