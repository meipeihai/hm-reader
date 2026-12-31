import { Palette, Radius, Size, Spacing, Type } from '../../theme/Tokens';

/**
 * Restrained pill selector/filter chip used in shelf categories, search options, and pickers.
 * Selected chips use the solid paper accent so text stays readable on every theme.
 */
@ComponentV2
export struct GlassPill {
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param icon: Resource | undefined = undefined;
  /** Optional group accent shown as a small dot before the label. */
  @Param accent: string = '';
  @Param pillId: string = '';
  @Event onActivate: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.xs }) {
        if (this.accent !== '' && !this.selected) {
          Circle({ width: 8, height: 8 }).fill(this.accent)
        }
        if (this.icon) {
          SymbolGlyph(this.icon)
            .fontSize(Size.chevron)
            .fontColor([this.selected ? Palette.onAccent : Palette.textSecondary])
        }
        Text(this.label)
          .fontSize(Type.label)
          .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.selected ? Palette.onAccent : Palette.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .padding({ left: Spacing.lg, right: Spacing.lg })
      .alignItems(VerticalAlign.Center)
    }
    .height(Size.minimumTouch)
    .borderRadius(Radius.pill)
    .backgroundColor(this.selected ? Palette.accent : Palette.surface)
    .border({ width: this.selected ? 0 : 0.5, color: this.selected ? Palette.transparent : Palette.cardBorder,
      radius: Radius.pill })
    .id(this.pillId)
    .onClick(() => this.onActivate())
  }
}
