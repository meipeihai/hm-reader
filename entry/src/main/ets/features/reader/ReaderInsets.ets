import { AppEnv } from '../../app/AppEnv';
import { ReaderLayout } from '../../core/library/ReaderLayout';
import { ReaderLayoutLimits, ReaderTypography } from '../../core/theme/Tokens';

/**
 * Single source of truth for reading-page insets. Pagination, leaf rendering, scroll
 * mode and the status bar all read the same numbers so the text baseline never jumps.
 */
export class ReaderInsets {
  /** Fixed status-bar slot plus breathing room; toggling the bar is an overlay, not a layout change. */
  static readonly infoBarSlot: number = ReaderLayoutLimits.infoBarHeight + 14;
  /** Gap between the status bar and the gesture area at the window edge. */
  static readonly statusBarGap: number = 2;
  /** Absorbs the difference between native text measurement and Text rendering. */
  static readonly pageBottomSafety: number = 8;
  /** Minimum bottom breathing room when the system reports no gesture bar. */
  static readonly minBottom: number = 16;

  static safeBottom(): number { return Math.max(ReaderInsets.minBottom, AppEnv.safeBottomVp); }
  static statusBarBottom(): number { return ReaderInsets.safeBottom() + ReaderInsets.statusBarGap; }
  static top(layout: ReaderLayout): number { return AppEnv.topAvoidVp + layout.topMargin; }
  static bottom(layout: ReaderLayout): number {
    return ReaderInsets.safeBottom() + layout.bottomMargin + ReaderInsets.infoBarSlot;
  }
  static available(layout: ReaderLayout, viewportHeight: number): number {
    return Math.max(120, viewportHeight - ReaderInsets.top(layout) - ReaderInsets.bottom(layout) -
      ReaderInsets.pageBottomSafety);
  }
  /** Half a body line: the bottom-margin control advances whole/half lines only. */
  static lineStep(layout: ReaderLayout, fontSize: number): number {
    return Math.max(2, Math.round(ReaderTypography.lineHeight(fontSize, layout.lineHeight) / 2));
  }
  static observe(listener: () => void): () => void { return AppEnv.observeInsets(listener); }
}
