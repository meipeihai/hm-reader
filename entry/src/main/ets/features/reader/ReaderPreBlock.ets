import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';

/** Code block (`pre`) with preserved newlines and horizontal scrolling for long lines. */
@ComponentV2
export struct ReaderPreBlock {
  @Param text: string = '';
  @Param fontFamily: string = '';
  @Param fontSize: number = 14;
  @Param lineHeight: number = 21;
  @Param palette: ReaderPalette = ReaderThemes.day;

  build() {
    Scroll() {
      Column({ space: 0 }) {
        ForEach(this.text.split('\n'), (line: string, index: number) => {
          Text(line.length > 0 ? line : ' ')
            .fontFamily(this.fontFamily).fontSize(this.fontSize).lineHeight(this.lineHeight)
            .fontColor(this.palette.text)
        }, (line: string, index: number) => `${index}:${line.length}`)
      }.alignItems(HorizontalAlign.Start)
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }
}
