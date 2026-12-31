/**
 * Reader typography tokens. Heading and body line heights are derived from one
 * source of truth so native measurement and rendering can never disagree.
 */
export class ReaderTypography {
  static headingSize(fontSize: number): number {
    return Math.max(ReaderType.heading, fontSize + 6);
  }

  static lineHeight(fontSize: number, ratio: number, heading: boolean = false): number {
    const base = heading ? ReaderTypography.headingSize(fontSize) : fontSize;
    const effectiveRatio = heading ? Math.min(ratio, ReaderType.headingLineHeightRatio) : ratio;
    return Math.round(base * effectiveRatio * 100) / 100;
  }

  static indent(fontSize: number, chars: number): number {
    return Math.round(fontSize * chars * 100) / 100;
  }
}

export class ReaderType {
  /** Fallback height before an image's intrinsic aspect ratio is known. */
  static readonly imageHeight: number = 220;
  /** Maximum image height as a fraction of the available page height. */
  static readonly imageMaxPageRatio: number = 0.52;
  /** Refined default body size; a 16-character line at 18fp reads like a printed page. */
  static readonly defaultSize: number = 18;
  static readonly title: number = 18;
  static readonly heading: number = 25;
  static readonly headingLineHeightRatio: number = 1.45;
  static readonly paragraphGap: number = 12;
  static readonly min: number = 14;
  static readonly max: number = 32;
  static readonly step: number = 1;
  static readonly lineHeightRatio: number = 1.8;
}

export class ReaderMotion {
  static readonly commitFraction: number = 0.3;
  static readonly flingVelocity: number = 320;
  static readonly rubberFraction: number = 0.07;
  static readonly rubberResistance: number = 2.2;
  static readonly panDistance: number = 8;
  static readonly tapEdgeFraction: number = 0.3;
}

export class ReaderLayoutLimits {
  static readonly defaultLineHeight: number = 1.8;
  static readonly defaultParagraphGap: number = 12;
  static readonly defaultLetterSpacing: number = 0;
  static readonly defaultHorizontalMargin: number = 20;
  static readonly defaultTopMargin: number = 4;
  static readonly defaultBottomMargin: number = 0;
  static readonly defaultFontWeight: number = 400;
  /** Book-like 2-character first-line indent by default. */
  static readonly defaultParagraphIndent: number = 2;
  static readonly defaultTextJustify: number = 1;
  static readonly defaultShowInfoBar: number = 1;
  static readonly infoBarHeight: number = 24;
  static readonly minLineHeight: number = 1.2;
  static readonly maxLineHeight: number = 2.4;
  static readonly lineHeightStep: number = 0.05;
  static readonly maxParagraphGap: number = 32;
  static readonly maxLetterSpacing: number = 4;
  static readonly letterSpacingStep: number = 0.5;
  static readonly maxHorizontalMargin: number = 72;
  static readonly maxVerticalMargin: number = 80;
  static readonly marginStep: number = 2;
}
