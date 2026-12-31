import { Radius, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';

/** Label row with a hairline separator: the basic rhythm of the paper-ink settings panels. */
@ComponentV2
export struct PaperRow {
  @Param label: string = '';
  @Param rule: boolean = true;
  @BuilderParam trailing: () => void = this.emptyTrailing;
  @Builder
  emptyTrailing() {}

  build() {
    Column() {
      Row({ space: 8 }) {
        Text(this.label).fontSize(Type.body).fontColor(Paper.ink).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        this.trailing()
      }.width('100%').height(Paper.rowHeight).alignItems(VerticalAlign.Center)
      if (this.rule) { Row().width('100%').height(0.5).backgroundColor(Paper.hairline) }
    }.width('100%')
  }
}

/** Small "更多 >" chip used at the right edge of a row or a card header. */
@ComponentV2
export struct PaperMore {
  @Param text: string = '更多';
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 2 }) {
      Text(this.text).fontSize(Type.caption).fontColor(Paper.inkSoft)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([Paper.inkFaint])
    }.height(28).padding({ left: 12, right: 10 }).borderRadius(Radius.pill)
      .backgroundColor(Paper.cardAlt).onClick(() => this.onTap())
  }
}

/** Segmented capsule group: white active pill on a warm track, separated by a hairline. */
@ComponentV2
export struct PaperCapsule {
  @Param options: string[] = [];
  @Param selected: number = 0;
  /** Compact mode keeps four long tone labels inside a single settings row. */
  @Param compact: boolean = false;
  @Event onSelect: (index: number) => void = () => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.options, (option: string, index: number) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(option).fontSize(this.compact ? Type.caption : Type.label).maxLines(1)
            .fontColor(this.selected === index ? Paper.ink : Paper.inkSoft)
            .fontWeight(this.selected === index ? FontWeight.Medium : FontWeight.Regular)
        }.height(this.compact ? 28 : 34)
          .padding({ left: this.compact ? 6 : 10, right: this.compact ? 6 : 10 })
          .borderRadius(Radius.pill)
          .backgroundColor(this.selected === index ? Paper.white : Color.Transparent)
          .border({ width: this.selected === index ? 0.5 : 0, color: Paper.hairline, radius: Radius.pill })
          .onClick(() => this.onSelect(index))
      }, (option: string, index: number) => `${option}:${index}`)
    }.padding(3).borderRadius(Radius.pill).backgroundColor(Paper.cardAlt)
  }
}

/** Gold switch with a white knob. */
@ComponentV2
export struct PaperToggle {
  @Param checked: boolean = false;
  @Event onChange: (value: boolean) => void = () => {};

  build() {
    Toggle({ type: ToggleType.Switch, isOn: this.checked })
      .selectedColor(Paper.gold).switchPointColor(Paper.white)
      .onChange((isOn: boolean) => this.onChange(isOn))
  }
}

/** Card title with an optional right-hand chip. */
@ComponentV2
export struct PaperCardTitle {
  @Param title: string = '';
  @Param action: string = '';
  @Event onAction: () => void = () => {};

  build() {
    Row() {
      Text(this.title).fontSize(Type.body).fontWeight(FontWeight.Bold).fontColor(Paper.ink)
      Blank()
      if (this.action !== '') {
        Row({ space: 2 }) {
          Text(this.action).fontSize(Type.caption).fontColor(Paper.goldDeep)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([Paper.gold])
        }.height(26).padding({ left: 10, right: 8 }).borderRadius(Radius.pill)
          .backgroundColor(Paper.goldSoft).onClick(() => this.onAction())
      }
    }.width('100%').alignItems(VerticalAlign.Center)
  }
}
