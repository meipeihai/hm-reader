import { UIContext } from '@kit.ArkUI';
import { ReaderDiagState } from './ReaderDiagState';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderInsets } from './ReaderInsets';
import { ReaderPageTuner } from './ReaderPageTuner';
import { ReaderPagination } from './ReaderPagination';
import { ReaderFontMetrics } from './ReaderFontMetrics';
import { ReaderMeasureSpec, ReaderTextMeasure } from './ReaderTextMeasure';
import { ReaderSession } from './ReaderSession';

/** Inputs shared by the paged and spread surfaces when they build a paginator. */
export interface ReaderPageSetupInput {
  ui: UIContext;
  vm: ReaderSession;
  bookId: string;
  fontFamily: string;
  /** Width of one page column (already halved for spread mode). */
  width: number;
  /** Window height the page insets are measured against. */
  viewportHeight: number;
  /** 'single' or 'spread', recorded for diagnostics. */
  mode?: string;
  /** Diagnostics audit rebuilds can opt out of overwriting the live geometry. */
  remember?: boolean;
}

export interface ReaderPageSetupResult {
  paginator: ReaderPagination;
  baseKey: string;
  adjust: number;
  budget: number;
  contentWidth: number;
}

/**
 * Single place where a reading paginator is constructed: key order, budget and measurement
 * wiring must stay identical between the live surfaces and the diagnostics audit.
 */
export class ReaderPageSetup {
  static create(input: ReaderPageSetupInput): ReaderPageSetupResult {
    const vm = input.vm;
    const layout = vm.layout;
    const fontSize = vm.fontSize;
    const contentWidth = input.width - layout.horizontalMargin * 2;
    const textJustify = layout.textJustify > 0;
    const spec: ReaderMeasureSpec = { contentWidth, fontSize, fontFamily: input.fontFamily,
      lineHeight: layout.lineHeight, letterSpacing: layout.letterSpacing, fontWeight: layout.fontWeight,
      textJustify };
    const baseKey = `${input.bookId}|${vm.documentRevision}|${fontSize}|${input.fontFamily}|${layout.lineHeight}|` +
      `${layout.letterSpacing}|${layout.fontWeight}|${layout.paragraphIndent}|${textJustify ? 1 : 0}|` +
      `${layout.paragraphGap}|${layout.horizontalMargin}|${layout.topMargin}|${layout.bottomMargin}|` +
      `${input.width}x${input.viewportHeight}|${ReaderImageMetrics.revision}`;
    const adjust = Math.min(0, ReaderPageTuner.cached(baseKey));
    const budget = ReaderPageTuner.budget(ReaderInsets.available(layout, input.viewportHeight), adjust);
    const paginator = new ReaderPagination(vm.document!, budget, ReaderTextMeasure.create(input.ui, spec),
      layout.paragraphGap, contentWidth, layout.paragraphIndent,
      (source: string, imageWidth: number, pageHeight: number): number =>
        ReaderImageMetrics.heightFor(source, imageWidth, pageHeight),
      (source: string, imageWidth: number): number => ReaderImageMetrics.widthFor(source, imageWidth),
      fontSize, `${baseKey}|a${adjust}|${budget}`, ReaderTextMeasure.table(input.ui, spec),
      ReaderFontMetrics.widthRatio(input.fontFamily));
    if (input.remember !== false) {
      ReaderDiagState.remember({ baseKey, mode: input.mode ?? 'single', pageWidth: input.width,
        viewportHeight: input.viewportHeight, contentWidth, budget, adjust, fontSize,
        lineHeight: layout.lineHeight, letterSpacing: layout.letterSpacing, fontWeight: layout.fontWeight,
        paragraphIndent: layout.paragraphIndent, paragraphGap: layout.paragraphGap,
        horizontalMargin: layout.horizontalMargin, topMargin: layout.topMargin,
        bottomMargin: layout.bottomMargin, justify: textJustify ? 1 : 0 });
    }
    return { paginator, baseKey, adjust, budget, contentWidth };
  }
}
