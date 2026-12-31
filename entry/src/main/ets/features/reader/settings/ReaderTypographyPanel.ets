import { FontCatalog, FontDomain, FontOption } from '../../../core/fonts/FontCatalog';
import { FontStore } from '../../../core/fonts/FontStore';
import { ReaderLayoutField } from '../../../core/library/ReaderLayout';
import { ReaderPalette, ReaderThemes } from '../../../core/theme/ReaderThemes';
import { ReaderType, ReaderTypography } from '../../../core/theme/ReaderTokens';
import { Radius, SheetMetrics, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderLayoutControl } from '../ReaderLayoutControl';
import { ReaderSession } from '../ReaderSession';
import { PaperCapsule, PaperCardTitle, PaperMore, PaperRow } from './PaperWidgets';
import { ReaderSettingsCard } from './ReaderSettingsCard';

const WEIGHTS: number[] = [300, 400, 500, 600, 700];
const WEIGHT_LABELS: string[] = ['细体', '常规', '中等', '半粗', '粗体'];

/** Text tab: font chips, weight capsules, a gold-filled size slider and a themed preview. */
@ComponentV2
export struct ReaderTypographyPanel {
  @Param vm: ReaderSession = new ReaderSession();
  @Param fonts: FontStore = FontStore.shared;
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Event onOpenFonts: () => void = () => {};
  @Local draftSize: number = -1;

  private shownSize(): number { return this.draftSize > 0 ? this.draftSize : this.vm.fontSize; }

  private changeSize(next: number): void {
    const size = Math.max(ReaderType.min, Math.min(ReaderType.max, next));
    this.draftSize = -1;
    void this.vm.setFontSize(size);
  }

  private weightIndex(): number {
    let index = 0;
    for (let i = 0; i < WEIGHTS.length; i++) {
      if (this.vm.layout.fontWeight >= WEIGHTS[i]) { index = i; }
    }
    return index;
  }

  private family(): string { return this.fonts.familyFor(this.fonts.readerFontId); }

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  @Builder
  hairline() {
    Row().width('100%').height(0.5).backgroundColor(Paper.hairline)
  }

  @Builder
  fontRow() {
    Row({ space: 8 }) {
      Text('字体').fontSize(Type.body).fontColor(Paper.ink).width(62)
      Scroll() {
        Row({ space: 6 }) {
          ForEach(FontCatalog.forDomain(FontDomain.Reader), (option: FontOption) => {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text(option.label).fontSize(Type.label).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 132 })
                .fontColor(this.fonts.readerFontId === option.id ? Paper.goldDeep : Paper.ink)
            }.height(32).padding({ left: 10, right: 10 }).borderRadius(Radius.pill)
              .backgroundColor(this.fonts.readerFontId === option.id ? Paper.goldSoft : Paper.cardAlt)
              .onClick(() => { void this.fonts.select(option.id, FontDomain.Reader); })
          }, (option: FontOption) => `${option.id}:${this.fonts.readerFontId}`)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).fadingEdge(true).layoutWeight(1)
      PaperMore({ onTap: () => this.onOpenFonts() })
    }.width('100%').height(Paper.rowHeight).alignItems(VerticalAlign.Center)
    this.hairline()
  }

  @Builder
  previewCard() {
    Column({ space: Spacing.sm }) {
      Row() {
        Text('效果预览').fontSize(Type.label).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.secondaryText).layoutWeight(1)
        Text(this.fonts.option(this.fonts.readerFontId).label)
          .fontSize(Type.caption).fontColor(this.palette.secondaryText)
          .backgroundColor(this.palette.controlFill).borderRadius(Radius.pill)
          .padding({ left: Spacing.sm, right: Spacing.sm, top: 3, bottom: 3 }).maxLines(1)
      }.width('100%').alignItems(VerticalAlign.Center)
      Text('把好书留在身边，慢慢读。')
        .fontFamily(this.family()).fontSize(this.shownSize())
        .fontWeight(this.vm.layout.fontWeight)
        .lineHeight(ReaderTypography.lineHeight(this.shownSize(), this.vm.layout.lineHeight))
        .textIndent(ReaderTypography.indent(this.shownSize(), this.vm.layout.paragraphIndent))
        .textAlign(this.vm.layout.textJustify > 0 ? TextAlign.JUSTIFY : TextAlign.Start)
        .fontColor(this.palette.text).width('100%')
      Text('每一页，都有新的风景。')
        .fontFamily(this.family()).fontSize(this.shownSize())
        .fontWeight(this.vm.layout.fontWeight)
        .lineHeight(ReaderTypography.lineHeight(this.shownSize(), this.vm.layout.lineHeight))
        .textIndent(ReaderTypography.indent(this.shownSize(), this.vm.layout.paragraphIndent))
        .textAlign(this.vm.layout.textJustify > 0 ? TextAlign.JUSTIFY : TextAlign.Start)
        .fontColor(this.palette.text).width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).padding(Spacing.md)
      .backgroundColor(this.palette.background).borderRadius(Radius.card - 4)
      .border({ width: 0.5, color: this.palette.border })
  }

  build() {
    Column({ space: Spacing.sm }) {
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperCardTitle({ title: '文字' })
        this.fontRow()
        PaperRow({ label: '字粗' }) {
          PaperCapsule({ options: WEIGHT_LABELS, selected: this.weightIndex(),
            onSelect: (index: number) => {
              void this.vm.setLayout(ReaderLayoutField.FontWeight, WEIGHTS[index]);
            } })
        }
        ReaderLayoutControl({ label: '字号', value: this.vm.fontSize,
          minimum: ReaderType.min, maximum: ReaderType.max, step: ReaderType.step,
          onPreview: (value: number) => { this.draftSize = value; },
          onChange: (value: number) => this.changeSize(value) })
        PaperRow({ label: '效果预览', rule: false }) {
          Text('跟随主题').fontSize(Type.caption).fontColor(Paper.inkSoft)
        }
      }
      this.sectionMark('字体预览')
      this.previewCard()
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
