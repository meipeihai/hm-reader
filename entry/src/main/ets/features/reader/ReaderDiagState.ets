/**
 * Geometry of the paginator that is currently on screen. Surfaces publish it whenever they
 * build a paginator, so the diagnostics tab can rebuild the exact same layout (audit) and
 * describe it (export) without guessing window size or margins.
 */
export interface ReaderDiagGeometry {
  baseKey: string;
  mode: string;
  pageWidth: number;
  viewportHeight: number;
  contentWidth: number;
  budget: number;
  adjust: number;
  fontSize: number;
  lineHeight: number;
  letterSpacing: number;
  fontWeight: number;
  paragraphIndent: number;
  paragraphGap: number;
  horizontalMargin: number;
  topMargin: number;
  bottomMargin: number;
  justify: number;
}

export class ReaderDiagState {
  private static current: ReaderDiagGeometry | undefined = undefined;

  static remember(geometry: ReaderDiagGeometry): void { ReaderDiagState.current = geometry; }
  static geometry(): ReaderDiagGeometry | undefined { return ReaderDiagState.current; }
  static clear(): void { ReaderDiagState.current = undefined; }
}
