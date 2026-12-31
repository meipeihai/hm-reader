import { ReaderType } from '../../core/theme/ReaderTokens';

type AspectListener = () => void;

/**
 * Caches intrinsic image proportions reported by the native Image component so both
 * scroll and paged layouts size illustrations by their real proportions. Natural sizes
 * let small illustrations stay small instead of being stretched to the full column.
 */
export class ReaderImageMetrics {
  private static ratios: Map<string, number> = new Map();
  private static widths: Map<string, number> = new Map();
  private static heights: Map<string, number> = new Map();
  private static listeners: Set<AspectListener> = new Set();
  /** Bumped whenever measured artwork changes, so pagination caches keyed on it refresh. */
  static revision: number = 0;

  static observe(listener: AspectListener): () => void {
    ReaderImageMetrics.listeners.add(listener);
    return (): void => { ReaderImageMetrics.listeners.delete(listener); };
  }

  /** `width`/`height` are pixels; `widthVp`/`heightVp` are the same dimensions converted to vp. */
  static record(source: string, width: number, height: number, widthVp: number = 0, heightVp: number = 0): void {
    if (!source || !Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return; }
    const ratio = width / height;
    const previous = ReaderImageMetrics.ratios.get(source);
    const previousWidth = ReaderImageMetrics.widths.get(source) ?? 0;
    const nextWidth = Number.isFinite(widthVp) && widthVp > 0 ? widthVp : 0;
    if (previous !== undefined && Math.abs(previous - ratio) < 0.001 && Math.abs(previousWidth - nextWidth) < 0.5) {
      return;
    }
    ReaderImageMetrics.ratios.set(source, ratio);
    if (nextWidth > 0) { ReaderImageMetrics.widths.set(source, nextWidth); }
    if (Number.isFinite(heightVp) && heightVp > 0) { ReaderImageMetrics.heights.set(source, heightVp); }
    ReaderImageMetrics.revision++;
    ReaderImageMetrics.listeners.forEach((listener: AspectListener) => listener());
  }

  static ratio(source: string): number {
    return ReaderImageMetrics.ratios.get(source) ?? 0;
  }

  /** Natural display width capped by the column; 0 means the illustration fills the column. */
  static widthFor(source: string, contentWidth: number): number {
    const natural = ReaderImageMetrics.widths.get(source) ?? 0;
    if (natural <= 0 || contentWidth <= 0) { return 0; }
    return Math.round(Math.max(24, Math.min(contentWidth, natural)));
  }

  static heightFor(source: string, contentWidth: number, pageHeight: number): number {
    const maxHeight = Math.max(96, Math.min(ReaderType.imageHeight, pageHeight * ReaderType.imageMaxPageRatio));
    const ratio = ReaderImageMetrics.ratio(source);
    if (ratio <= 0 || contentWidth <= 0) { return Math.min(ReaderType.imageHeight, pageHeight); }
    const naturalWidth = ReaderImageMetrics.widths.get(source) ?? 0;
    const naturalHeight = ReaderImageMetrics.heights.get(source) ?? 0;
    // Small artwork keeps its natural size instead of being upscaled to the column width.
    if (naturalWidth > 0 && naturalHeight > 0 && naturalWidth < contentWidth) {
      return Math.round(Math.max(24, Math.min(maxHeight, naturalHeight)));
    }
    return Math.round(Math.max(64, Math.min(maxHeight, contentWidth / ratio)));
  }

  static clear(): void {
    ReaderImageMetrics.ratios.clear();
    ReaderImageMetrics.widths.clear();
    ReaderImageMetrics.heights.clear();
    ReaderImageMetrics.revision++;
  }
}
