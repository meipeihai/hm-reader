import { Radius, Spacing } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';

/** Paper-ink settings card: flat warm surface, soft 16vp corners and a hairline edge. */
@ComponentV2
export struct ReaderSettingsCard {
  @Param cardPadding: number = Spacing.md;
  @Param radius: number = Radius.card - 4;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {}

  build() {
    Column({ space: Spacing.sm }) {
      this.content()
    }
    .width('100%')
    .padding(this.cardPadding)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Paper.card)
    .borderRadius(this.radius)
    .border({ width: 0.5, color: Paper.hairline })
    .clip(true)
  }
}
