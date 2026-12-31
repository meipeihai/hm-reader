import { ReaderLayoutField } from '../../../core/library/ReaderLayout';
import { ReaderLayoutLimits } from '../../../core/theme/ReaderTokens';
import { Radius, SheetMetrics, Spacing } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderLayoutControl } from '../ReaderLayoutControl';
import { ReaderSession } from '../ReaderSession';
import { PaperCardTitle, PaperMore, PaperRow, PaperToggle } from './PaperWidgets';
import { ReaderSettingsCard } from './ReaderSettingsCard';

/** Spacing tab: gold-filled rhythm sliders and hairline rows, as in the paper-ink reference. */
@ComponentV2
export struct ReaderSpacingPanel {
  @Param vm: ReaderSession = new ReaderSession();
  @Event onOpenMargins: () => void = () => {};

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  build() {
    Column({ space: Spacing.sm }) {
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperCardTitle({ title: '段落与间距' })
        ReaderLayoutControl({ label: '字间距', value: this.vm.layout.letterSpacing,
          maximum: ReaderLayoutLimits.maxLetterSpacing, step: ReaderLayoutLimits.letterSpacingStep,
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.LetterSpacing, value); } })
        ReaderLayoutControl({ label: '段间距', value: this.vm.layout.paragraphGap,
          maximum: ReaderLayoutLimits.maxParagraphGap, step: ReaderLayoutLimits.marginStep,
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.ParagraphGap, value); } })
        ReaderLayoutControl({ label: '行间距', value: this.vm.layout.lineHeight,
          minimum: ReaderLayoutLimits.minLineHeight, maximum: ReaderLayoutLimits.maxLineHeight,
          step: ReaderLayoutLimits.lineHeightStep, suffix: ' 倍',
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.LineHeight, value); } })
        PaperRow({ label: '首行缩进' }) {
          PaperToggle({ checked: this.vm.layout.paragraphIndent > 0,
            onChange: (on: boolean) => { void this.vm.setLayout(ReaderLayoutField.ParagraphIndent, on ? 2 : 0); } })
        }
        PaperRow({ label: '两端对齐', rule: false }) {
          PaperToggle({ checked: this.vm.layout.textJustify > 0,
            onChange: (on: boolean) => { void this.vm.setLayout(ReaderLayoutField.TextJustify, on ? 1 : 0); } })
        }
      }
      this.sectionMark('页面边距')
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperRow({ label: '正文边距', rule: false }) {
          PaperMore({ onTap: () => this.onOpenMargins() })
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
