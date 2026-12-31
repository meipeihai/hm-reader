import { ReaderMode } from '../../../core/library/ReaderMode';
import { Radius, SheetMetrics, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderLayoutControl } from '../ReaderLayoutControl';
import { ReaderSession } from '../ReaderSession';
import { ReaderSettingsCard } from './ReaderSettingsCard';

class TurnOption {
  readonly value: ReaderMode;
  readonly label: string;
  readonly detail: string;
  constructor(value: ReaderMode, label: string, detail: string) {
    this.value = value; this.label = label; this.detail = detail;
  }
}

const TURN_OPTIONS: TurnOption[] = [
  new TurnOption(ReaderMode.Scroll, '上下滚动', '连续滚动，适合长篇'),
  new TurnOption(ReaderMode.Horizontal, '左右滑动', '分页翻动，跟手流畅'),
  new TurnOption(ReaderMode.Cover, '覆盖翻页', '上一页覆盖下一页'),
  new TurnOption(ReaderMode.Simulation, '仿真翻页', '真实卷页，还原纸书')
];

/** Page-turn tab: 2×2 soft mode cards plus a grouped progress card. */
@ComponentV2
export struct ReaderPagingPanel {
  @Param vm: ReaderSession = new ReaderSession();

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  build() {
    Column({ space: Spacing.sm }) {
      this.sectionMark('翻页方式')
      Grid() {
        ForEach(TURN_OPTIONS, (option: TurnOption) => {
          GridItem() {
            Column({ space: 3 }) {
              Row({ space: Spacing.xs }) {
                Text(option.label).fontSize(Type.body).fontWeight(FontWeight.Medium)
                  .fontColor(this.vm.turnMode === option.value ? Paper.gold : Paper.ink)
                  .layoutWeight(1).maxLines(1)
                if (this.vm.turnMode === option.value) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([Paper.gold])
                }
              }.width('100%').alignItems(VerticalAlign.Center)
              Text(option.detail).fontSize(Type.caption).maxLines(2).lineHeight(16)
                .fontColor(Paper.inkSoft)
            }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start)
              .padding({ left: Spacing.md, right: Spacing.md })
              .borderRadius(Radius.card - 6)
              .backgroundColor(this.vm.turnMode === option.value ? Paper.goldSoft : Paper.card)
              .border({ width: 1, color: this.vm.turnMode === option.value ?
                Paper.gold : Paper.hairline })
              .onClick(() => { this.vm.setTurnMode(option.value); })
          }.height(76)
        }, (option: TurnOption) => `${option.value}:${this.vm.turnMode}`)
      }.columnsTemplate('1fr 1fr').columnsGap(Spacing.sm).rowsGap(Spacing.sm).height(162).width('100%')

      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        ReaderLayoutControl({ label: '整体进度', value: this.vm.percentage,
          maximum: 100, step: 1, suffix: '%',
          onChange: (value: number) => { this.vm.seekPercentage(value); } })
        Divider().color(Paper.hairline)
        Column({ space: 2 }) {
          Text('当前章节').fontSize(Type.caption).fontColor(Paper.inkSoft)
          Text(this.vm.chapterTitle).fontSize(Type.body).fontWeight(FontWeight.Medium)
            .fontColor(Paper.ink).maxLines(2)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
