/**
 * Session brightness for the reading surface, adjusted with a vertical drag on the left
 * edge. Kept in a tiny reactive singleton so any reading surface can drive the same dimmer.
 */
@ObservedV2
export class ReaderBrightness {
  private static instance: ReaderBrightness | undefined = undefined;
  static get shared(): ReaderBrightness {
    if (!ReaderBrightness.instance) { ReaderBrightness.instance = new ReaderBrightness(); }
    return ReaderBrightness.instance;
  }

  @Trace level: number = 1;

  set(value: number): void {
    const next = Number.isFinite(value) ? Math.max(0.35, Math.min(1, value)) : 1;
    const rounded = Math.round(next * 100) / 100;
    if (rounded !== this.level) { this.level = rounded; }
  }

  restore(): void { this.level = 1; }

  /** Dimming layer opacity: lower brightness adds a soft black veil over the page. */
  dimOpacity(): number { return Math.round((1 - this.level) * 62) / 100; }
}
