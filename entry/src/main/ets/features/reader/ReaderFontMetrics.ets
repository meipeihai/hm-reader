/**
 * Empirical glyph-width ratios for fonts whose metrics `UIContext.measureTextSize`
 * cannot resolve (it always measures the default HarmonyOS Sans). Ratios compensate
 * the first-layout width estimate; ReaderPageTuner still supplies the final height
 * calibration from the real painted page.
 */
export class ReaderFontMetrics {
  private static readonly KNOWN: Record<string, number> = {
    'noto serif sc': 1.02,
    'notoserifsc': 1.02,
    'source han serif': 1.02,
    'lxgw wenkai': 0.98,
    'lxgwwenkailite': 0.98,
    'harmonyos sans': 1,
    'system': 1
  };

  static widthRatio(fontFamily: string): number {
    const key = (fontFamily || '').trim().toLowerCase().replace(/["']/g, '');
    if (!key) { return 1; }
    for (const name of Object.keys(ReaderFontMetrics.KNOWN)) {
      if (key.includes(name)) { return ReaderFontMetrics.KNOWN[name]; }
    }
    return 1;
  }

  /** Splits text into code points (surrogate pairs stay together) without allocating an iterator array. */
  static codePoints(text: string): string[] {
    const points: string[] = [];
    for (let index = 0; index < text.length; index++) {
      const code = text.charCodeAt(index);
      if (code >= 0xD800 && code <= 0xDBFF && index + 1 < text.length) {
        const next = text.charCodeAt(index + 1);
        if (next >= 0xDC00 && next <= 0xDFFF) {
          points.push(text.slice(index, index + 2));
          index++;
          continue;
        }
      }
      points.push(text.charAt(index));
    }
    return points;
  }

  /** Approximate advance width of one character relative to the base font size. */
  static charWidth(ch: string): number {
    const code = ch.charCodeAt(0);
    if (code < 0x0080) { return ch === ' ' ? 0.32 : 0.56; }
    if (code >= 0xFF00 && code <= 0xFFEF) { return 1; }
    return 1;
  }
}
