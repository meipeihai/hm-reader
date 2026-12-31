/** Non-themed scrims and image overlays shared by reader surfaces. */
export class ReaderOverlay {
  /** Lightened dark-mode veil laid over illustrations. */
  static readonly imageDim: string = '#26FFFFFF';
  /** Neutral scrim behind transient editors. */
  static readonly scrim: string = '#33000000';
  /** Fixed-layout page tone overlays. */
  static readonly scrimSoft: string = '#1F000000';
  static readonly scrimStrong: string = '#66000000';
  static readonly scrimDark: string = '#24000000';
  /** Readable ink for controls drawn over scrims. */
  static readonly scrimInk: string = '#E6FFFFFF';
}
