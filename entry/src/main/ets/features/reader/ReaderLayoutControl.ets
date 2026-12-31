import { Radius, Size, Type } from '../../core/theme/Tokens';
import { Paper } from '../../core/theme/PaperInk';

/**
 * Paper-ink value control: a warm track filled with olive gold up to the current value,
 * a white value bubble, and inline −/+ ends. A transparent Slider keeps the original
 * SLIDE_ONLY gesture and preview/commit semantics, so a stray tap never changes layout.
 */
@ComponentV2
export struct ReaderLayoutControl {
  @Param label: string = '';
  @Param value: number = 0;
  @Param minimum: number = 0;
  @Param maximum: number = 1;
  @Param step: number = 1;
  @Param suffix: string = '';
  @Event onChange: (value: number) => void = () => {};
  @Event onPreview: (value: number) => void = () => {};
  @Local dragging: boolean = false;
  @Local draft: number = 0;
  @Local railWidth: number = 0;

  aboutToAppear(): void {
    this.draft = this.value;
  }

  @Monitor('value')
  valueChanged(): void {
    if (!this.dragging) { this.draft = this.value; }
  }

  private displayed(): number {
    return this.dragging ? this.draft : this.value;
  }

  private percent(): number {
    const span = this.maximum - this.minimum;
    if (span <= 0) { return 0; }
    return Math.max(0, Math.min(100, (this.displayed() - this.minimum) / span * 100));
  }

  /** Bubble centre stays between the −/+ targets, so 0% and 100% never clip or cover them. */
  private bubbleX(): number {
    const width = this.railWidth > 0 ? this.railWidth : 220;
    const end = Size.minimumTouch;
    const span = Math.max(0, width - 2 * end - Paper.bubble);
    return end + Paper.bubble / 2 + span * this.percent() / 100;
  }

  private format(value: number): string {
    const digits = this.step < 0.1 ? 2 : this.step < 1 ? 1 : 0;
    return `${value.toFixed(digits)}${this.suffix}`;
  }

  private commit(value: number): void {
    const bounded = Math.max(this.minimum, Math.min(this.maximum, Math.round(value * 1000) / 1000));
    this.dragging = false;
    this.draft = bounded;
    this.onChange(bounded);
  }

  private stepBy(direction: number): void {
    this.commit(this.displayed() + direction * this.step);
  }

  private canStep(direction: number): boolean {
    return direction < 0 ? this.displayed() > this.minimum : this.displayed() < this.maximum;
  }

  @Builder
  endButton(label: string, direction: number) {
    Text(label).fontSize(16).fontWeight(FontWeight.Medium)
      .fontColor(this.canStep(direction) ? Paper.goldDeep : Paper.inkFaint)
      .width(Size.minimumTouch).height(Paper.sliderHeight).textAlign(TextAlign.Center)
      .responseRegion({ x: 0, y: -6, width: Size.minimumTouch, height: Size.minimumTouch + 12 })
      .opacity(this.canStep(direction) ? 1 : 0.45)
      .accessibilityText(`${direction < 0 ? '减小' : '增大'}${this.label}`)
      .onClick(() => { if (this.canStep(direction)) { this.stepBy(direction); } })
  }

  build() {
    Row({ space: 8 }) {
      Text(this.label).fontSize(Type.body).fontColor(Paper.ink).width(62)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Stack({ alignContent: Alignment.TopStart }) {
        Row().width('100%').height(Paper.sliderHeight).borderRadius(Radius.pill)
          .backgroundColor(Paper.track).margin({ top: 7 })
        Row().width(this.bubbleX()).height(Paper.sliderHeight).borderRadius(Radius.pill)
          .backgroundColor(Paper.goldFill).margin({ top: 7 })
        // Inset by the −/+ targets: the invisible Slider block now sits exactly under
        // the painted bubble, so dragging starts where the bubble is drawn.
        Row() {
          Slider({ value: this.displayed(), min: this.minimum, max: this.maximum, step: this.step })
            .width('100%').height(Size.minimumTouch)
            .trackThickness(1).blockSize({ width: Paper.bubble, height: Paper.bubble })
            .trackColor(Color.Transparent).selectedColor(Color.Transparent).blockColor(Color.Transparent)
            .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
            .accessibilityText(this.label)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                this.dragging = true;
                this.draft = Math.max(this.minimum, Math.min(this.maximum, value));
                this.onPreview(this.draft);
              } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.commit(value);
              }
            })
            .onTouch((event: TouchEvent) => {
              if ((event.type === TouchType.Up || event.type === TouchType.Cancel) && this.dragging) {
                this.commit(this.draft);
              }
            })
        }.width('100%').height(Size.minimumTouch)
          .padding({ left: Size.minimumTouch, right: Size.minimumTouch })
        Row() {
          this.endButton('−', -1)
          Blank()
          this.endButton('+', 1)
        }.width('100%').height(Paper.sliderHeight).margin({ top: 7 })
          .alignItems(VerticalAlign.Center)
        Row() {
          Text(this.format(this.displayed())).fontSize(Type.label)
            .fontWeight(FontWeight.Medium).fontColor(Paper.ink)
            .textAlign(TextAlign.Center).maxLines(1)
        }.width(Paper.bubble).height(Paper.bubble).borderRadius(Paper.bubble / 2)
          .backgroundColor(Paper.white).alignItems(VerticalAlign.Center)
          .justifyContent(FlexAlign.Center)
          .border({ width: 0.5, color: Paper.hairline })
          .position({ x: this.bubbleX() - Paper.bubble / 2, y: 5 })
          .hitTestBehavior(HitTestMode.Transparent)
      }.layoutWeight(1).height(Size.minimumTouch)
        .onAreaChange((_old: Area, area: Area) => { this.railWidth = Number(area.width); })
    }.width('100%').constraintSize({ minHeight: Size.minimumTouch })
      .alignItems(VerticalAlign.Center)
  }
}
