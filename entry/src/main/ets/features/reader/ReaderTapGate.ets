/**
 * Arbitrates taps between body text (links, annotations, selections) and the surface gesture.
 * A link or note handled by a Span marks the gate so the surface neither turns the page nor
 * opens the menu; a visible selection asks the surface to dismiss it before toggling chrome.
 */
export class ReaderTapGate {
  private static interactedAt: number = 0;
  private static selecting: boolean = false;
  private static dismisser: (() => void) | undefined = undefined;

  /** The text itself handled this tap; the surface must ignore it. */
  static hold(): void { ReaderTapGate.interactedAt = Date.now(); }
  static blocked(): boolean { return Date.now() - ReaderTapGate.interactedAt < 320; }
  static get hasSelection(): boolean { return ReaderTapGate.selecting; }
  static selectionChanged(active: boolean, dismiss?: () => void): void {
    ReaderTapGate.selecting = active;
    ReaderTapGate.dismisser = active ? dismiss : undefined;
  }
  static dismissSelection(): boolean {
    const dismiss = ReaderTapGate.dismisser;
    if (!dismiss) { return false; }
    dismiss();
    return true;
  }
  static reset(): void {
    ReaderTapGate.interactedAt = 0;
    ReaderTapGate.selecting = false;
    ReaderTapGate.dismisser = undefined;
  }
}
