import { Palette, Radius, Type } from '../../theme/Tokens';

export interface SegmentedOption {
  value: string;
  label: string;
}

/** Restrained pill segmented selector; accepts custom colors for ReaderPalette sheets. */
@ComponentV2
export struct SegmentedControl {
  @Param options: SegmentedOption[] = [];
  @Param selected: string = '';
  @Param trackColor: string = '';
  @Param activeBg: string = '';
  @Param activeText: string = '';
  @Param inactiveText: string = '';
  @Param controlHeight: number = 36;
  @Param controlId: string = '';
  @Event onSelect: (value: string) => void = () => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.options, (option: SegmentedOption) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(option.label)
            .fontSize(Type.label)
            .fontWeight(this.selected === option.value ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selected === option.value ?
              (this.activeText.length > 0 ? this.activeText : Palette.textPrimary) :
              (this.inactiveText.length > 0 ? this.inactiveText : Palette.textSecondary))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .height(this.controlHeight - 6)
        .borderRadius(Radius.pill)
        .backgroundColor(this.selected === option.value ?
          (this.activeBg.length > 0 ? this.activeBg : Palette.surface) : Palette.transparent)
        .border({ width: this.selected === option.value ? 0.5 : 0,
          color: this.selected === option.value ? Palette.cardBorder : Palette.transparent, radius: Radius.pill })
        .onClick(() => {
          if (this.selected !== option.value) {
            this.onSelect(option.value);
          }
        })
      }, (option: SegmentedOption) => option.value)
    }
    .width('100%')
    .height(this.controlHeight)
    .padding(3)
    .borderRadius(Radius.pill)
    .backgroundColor(this.trackColor.length > 0 ? this.trackColor : Palette.segmentTrack)
    .id(this.controlId)
  }
}
