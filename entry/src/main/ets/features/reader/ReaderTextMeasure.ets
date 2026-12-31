import { UIContext } from '@kit.ArkUI';
import { ReaderTypography } from '../../core/theme/ReaderTokens';
import { ReaderMeasure, ReaderTableMeasure } from './ReaderPagination';

/** Typography inputs shared by native measurement and leaf rendering. */
export interface ReaderMeasureSpec {
  contentWidth: number;
  fontSize: number;
  fontFamily: string;
  lineHeight: number;
  letterSpacing: number;
  fontWeight: number;
  textJustify: boolean;
}

/**
 * Builds the measurement callback used for pagination. Width, line height, indent, letter
 * spacing and word-break mirror ReaderLeafView; font sizes are passed in vp because leaf text
 * disables system font scaling (maxFontScale(1)) while a numeric fp size would scale, and
 * `widthScale` compensates for inline runs rendered at another glyph size.
 */
export class ReaderTextMeasure {
  static wordBreak(value: string): WordBreak {
    if (value === 'break-all') { return WordBreak.BREAK_ALL; }
    if (value === 'normal' || value === 'keep-all') { return WordBreak.NORMAL; }
    return WordBreak.BREAK_WORD;
  }

  static create(ui: UIContext, spec: ReaderMeasureSpec): ReaderMeasure {
    const fontSize = spec.fontSize;
    const baseLine = spec.lineHeight;
    const contentWidth = spec.contentWidth;
    return (text: string, heading: boolean, indentChars: number = 0, insetVp: number = 0,
      lineHeightScale: number = 0, wordBreak: string = '', widthScale: number = 1): number => {
      const lineHeight = Math.round(ReaderTypography.lineHeight(fontSize, baseLine, heading) *
        (lineHeightScale > 0 ? lineHeightScale : 1) * 100) / 100;
      const scale = Math.max(0.5, Math.min(2, widthScale > 0 ? widthScale : 1));
      const measured = ui.getMeasureUtils().measureTextSize({
        textContent: text,
        constraintWidth: `${Math.max(60, (contentWidth - insetVp) / scale)}vp`,
        fontSize: `${heading ? ReaderTypography.headingSize(fontSize) : fontSize}vp`,
        fontWeight: heading ? Math.max(FontWeight.Medium, spec.fontWeight) : spec.fontWeight,
        fontFamily: spec.fontFamily,
        lineHeight: lineHeight,
        letterSpacing: spec.letterSpacing,
        textIndent: heading ? 0 : ReaderTypography.indent(fontSize, indentChars),
        textAlign: heading ? TextAlign.Start : (spec.textJustify ? TextAlign.JUSTIFY : TextAlign.Start),
        wordBreak: ReaderTextMeasure.wordBreak(wordBreak)
      });
      return ui.px2vp(Number(measured.height));
    };
  }

  /** Measures one table row from its cells; mirrors tableRow's cell width, padding and font. */
  static table(ui: UIContext, spec: ReaderMeasureSpec): ReaderTableMeasure {
    const columnsOf = (cells: string[]): number => Math.max(1, cells.length);
    return (cells: string[], header: boolean): number => {
      const columns = columnsOf(cells);
      const cellWidth = Math.max(88, Math.floor(spec.contentWidth / columns));
      const fontSize = Math.max(12, spec.fontSize - 2);
      const lineHeight = Math.round(spec.fontSize * 1.5 * 100) / 100;
      let tallest = 0;
      for (const cell of cells) {
        const measured = ui.getMeasureUtils().measureTextSize({
          textContent: cell.length > 0 ? cell : ' ',
          constraintWidth: `${Math.max(40, cellWidth - 13)}vp`,
          fontSize: `${fontSize}vp`,
          fontWeight: header ? FontWeight.Medium : spec.fontWeight,
          fontFamily: spec.fontFamily,
          lineHeight: lineHeight,
          textAlign: TextAlign.Start,
          wordBreak: WordBreak.BREAK_WORD
        });
        tallest = Math.max(tallest, ui.px2vp(Number(measured.height)));
      }
      return Math.ceil(tallest + 13);
    };
  }
}
