/** Geometry and shading for a real page curl drawn from offscreen page snapshots. */
export interface CurlGeometry {
  readonly foldX: number;
  readonly backLeft: number;
  readonly backWidth: number;
  readonly shadeWidth: number;
  readonly shadeAlpha: number;
}

export class ReaderCurl {
  static progress(delta: number, width: number): number {
    return width > 0 ? Math.max(0, Math.min(1, Math.abs(delta) / width)) : 0;
  }

  /** Fold line moves right-to-left; the flipped sheet mirrors to the left of it. */
  static geometry(progress: number, width: number): CurlGeometry {
    const p = Math.max(0, Math.min(1, progress));
    const foldX = Math.round(width * (1 - p) * 100) / 100;
    const backLeft = Math.max(0, 2 * foldX - width);
    return {
      foldX: foldX,
      backLeft: backLeft,
      backWidth: Math.max(0, foldX - backLeft),
      shadeWidth: Math.round(Math.min(34, 12 + 22 * p) * 100) / 100,
      shadeAlpha: Math.round((0.16 + 0.2 * p) * 100) / 100
    };
  }

  static shadowColor(progress: number): string {
    const alpha = Math.round((0.14 + 0.46 * progress) * 255);
    return `#${alpha.toString(16).padStart(2, '0')}000000`;
  }

  static highlightOpacity(progress: number): number {
    return Math.round(Math.sin(Math.PI * progress) * 0.45 * 100) / 100;
  }

  /** Completion animation inherits the release velocity instead of a fixed duration. */
  static settleDuration(velocity: number, base: number): number {
    const speed = Number.isFinite(velocity) ? Math.abs(velocity) : 0;
    return Math.max(140, Math.min(base, Math.round(base * 420 / (420 + speed))));
  }

  /** Decelerating curve for tap-driven curls, matching the ease-out feel of a released page. */
  static ease(ratio: number): number {
    const t = Math.max(0, Math.min(1, ratio));
    return 1 - Math.pow(1 - t, 3);
  }
}
