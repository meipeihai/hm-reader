import { Palette, Radius, Size, Spacing, Type } from '../../theme/Tokens';

/**
 * Shared navigation/action row: optional tinted icon badge, title with full-width
 * caption subtitle below, optional short trailing value, and chevron.
 */
@ComponentV2
export struct SettingsRow {
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param value: string = '';
  @Param icon: Resource | undefined = undefined;
  @Param iconColor: string = '';
  @Param iconBg: ResourceColor | undefined = undefined;
  @Param titleColor: string = '';
  @Param grouped: boolean = false;
  @Param showDivider: boolean = false;
  @Param showChevron: boolean = true;
  @Param rowId: string = '';
  @Event onActivate: () => void = () => {};

  private dividerStartInset(): number {
    return this.icon ? Spacing.lg + Size.iconBadge + Spacing.md : Spacing.lg;
  }

  build() {
    Column() {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Row({ space: Spacing.md }) {
          if (this.icon) {
            Stack() {
              SymbolGlyph(this.icon)
                .fontSize(Type.body)
                .fontColor([this.iconColor.length > 0 ? this.iconColor : Palette.accent])
            }
            .width(Size.iconBadge)
            .height(Size.iconBadge)
            .borderRadius(Radius.iconBadge)
            .backgroundColor(this.iconBg !== undefined ? this.iconBg : Palette.accentSoft)
          }
          Column({ space: 3 }) {
            Text(this.title)
              .fontSize(Type.body)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.titleColor.length > 0 ? this.titleColor : Palette.textPrimary)
              .textAlign(TextAlign.Start)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            if (this.subtitle) {
              Text(this.subtitle)
                .fontSize(Type.caption)
                .fontColor(Palette.textSecondary)
                .textAlign(TextAlign.Start)
                .maxLines(2)
                .lineHeight(18)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.value) {
            Text(this.value)
              .fontSize(Type.label)
              .fontColor(Palette.textSecondary)
              .maxLines(1)
              .constraintSize({ maxWidth: '38%' })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.showChevron) {
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(Size.chevron)
              .fontColor([Palette.textTertiary])
          }
        }
        .width('100%')
        .padding({ left: Spacing.lg, right: Spacing.lg, top: 13, bottom: 13 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.minimumTouch + Spacing.sm })
      .backgroundColor(Palette.surface)
      .border(this.grouped ? undefined : { width: 0.5, color: Palette.cardBorder, radius: Radius.card })
      .borderRadius(this.grouped ? 0 : Radius.card)
      .id(this.rowId)
      .onClick(() => this.onActivate())

      if (this.showDivider) {
        Divider()
          .color(Palette.hairline)
          .margin({ left: this.dividerStartInset(), right: Spacing.lg })
      }
    }
    .width('100%')
    .backgroundColor(this.grouped ? Palette.surface : Palette.transparent)
  }
}
