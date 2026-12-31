/**
 * Screen- and book-aware default page margins for reflowable books.
 * Pure arithmetic so it can be unit-tested without ArkUI and reused for rotation.
 */
export interface ReaderMarginResult {
  horizontal: number;
  top: number;
  bottom: number;
}

export class ReaderMarginFit {
  static readonly maxHorizontal: number = 72;
  static readonly maxVertical: number = 80;

  private static clamp(value: number, low: number, high: number): number {
    if (!Number.isFinite(value)) { return low; }
    return Math.max(low, Math.min(high, Math.round(value)));
  }

  /**
   * Horizontal margin follows the window width so phones keep a comfortable measure and
   * tablets/large windows do not end up with a cramped or endlessly wide column.
   * Vertical margins balance the fixed status-bar and bottom-info-bar slots, capped on
   * short landscape viewports so the text area never collapses.
   */
  static fit(width: number, height: number, topAvoid: number = 0, safeBottom: number = 0,
    imageHeavy: boolean = false): ReaderMarginResult {
    if (!Number.isFinite(width) || !Number.isFinite(height) || width < 240 || height < 240) {
      return { horizontal: 20, top: 4, bottom: 0 };
    }
    const landscape = width > height;
    let horizontal: number;
    if (width < 320) { horizontal = 14; }
    else if (width < 360) { horizontal = 16; }
    else if (width < 400) { horizontal = 18; }
    else if (width < 480) { horizontal = width * 0.055; }
    else if (width < 600) { horizontal = 26 + (width - 480) * 0.07; }
    else if (width < 720) { horizontal = 36 + (width - 600) * 0.06; }
    else if (width < 840) { horizontal = 44 + (width - 720) * 0.06; }
    else if (width < 1024) { horizontal = 52 + (width - 840) * 0.055; }
    else { horizontal = ReaderMarginFit.maxHorizontal; }
    if (imageHeavy) { horizontal -= 4; }
    if (landscape && height < 520) { horizontal -= 4; }
    const widest = Math.min(ReaderMarginFit.maxHorizontal, Math.floor((width - 180) / 2));
    horizontal = ReaderMarginFit.clamp(horizontal, 12, Math.max(12, widest));

    const fixedTop = Math.max(0, topAvoid);
    const fixedBottom = Math.max(0, safeBottom) + 38 + 8;
    const target = ReaderMarginFit.clamp(Math.min(96, Math.max(40, height * 0.08)), 40, 96);
    let top = ReaderMarginFit.clamp(target - fixedTop, landscape && height < 520 ? 0 : 4, 44);
    let bottom = ReaderMarginFit.clamp(target - fixedBottom, 0, 28);
    if (landscape && height < 520) {
      top = Math.min(top, 16);
      bottom = Math.min(bottom, 12);
    }
    return { horizontal: horizontal, top: top, bottom: bottom };
  }
}
