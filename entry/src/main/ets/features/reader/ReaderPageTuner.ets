/**
 * Closes the gap between native text measurement and what a leaf really paints. Native
 * measurement ignores custom or embedded fonts and some inline styling, so the first settled
 * page of a layout reports its real content height: an overflowing page tightens the paginator
 * budget, and a mid-paragraph split that leaves more than a line unused at the bottom proves
 * measured lines are too tall and lets the budget recover toward its geometric baseline.
 * Slack before a heading, image or table is normal layout and is ignored, so ordinary page
 * turns never trigger a visible re-layout. Recovery is cached for the next paginator build
 * instead of repainting the current page; only an overflow rebuilds immediately. The budget
 * can never grow past the geometric box: a positive adjustment once packed 730vp of text into
 * a 709vp page and clipped the bottom line in half. Every adjustment decision is kept in a
 * small ring buffer so the reader's diagnostics export can show what the live layout measured.
 */
export class ReaderTuneRecord {
  readonly at: number;
  readonly target: string;
  readonly actual: number;
  readonly box: number;
  readonly line: number;
  readonly overflow: number;
  readonly slack: number;
  readonly tuned: number;
  constructor(at: number, target: string, actual: number, box: number, line: number, tuned: number) {
    const round = (value: number): number => Math.round(value * 10) / 10;
    this.at = at; this.target = target; this.tuned = round(tuned);
    this.actual = round(actual); this.box = round(box); this.line = round(line);
    this.overflow = round(actual - box); this.slack = round(box - actual);
  }
}

export class ReaderPageTuner {
  private static readonly maxPerOffset: number = 2;
  private static readonly maxPerLayout: number = 8;
  /** Overflow is a correctness bug (a clipped bottom line), so it gets more retries than recovery. */
  private static readonly maxUrgentPerOffset: number = 4;
  private static readonly maxUrgentPerLayout: number = 24;
  private static readonly maxRecords: number = 24;
  private static tuned: Map<string, number> = new Map();
  private static attempts: Map<string, number> = new Map();
  private static totals: Map<string, number> = new Map();
  private static records: ReaderTuneRecord[] = [];

  static cached(key: string): number { return ReaderPageTuner.tuned.get(key) ?? 0; }
  static history(): ReaderTuneRecord[] { return ReaderPageTuner.records.slice(); }
  /** The geometric box is a hard ceiling: calibration may shrink a budget, never inflate it. */
  static budget(available: number, adjust: number): number {
    const value = Math.min(available + Math.min(0, adjust), available);
    return Math.round(Math.max(120, value) * 10) / 10;
  }

  private static remember(record: ReaderTuneRecord): void {
    ReaderPageTuner.records.push(record);
    if (ReaderPageTuner.records.length > ReaderPageTuner.maxRecords) {
      ReaderPageTuner.records.shift();
    }
  }

  /**
   * `continues` is true only when the next page keeps splitting the same paragraph. Slack on a
   * page that ends before a heading, image or table is normal layout, so it never loosens the
   * budget; only a mid-paragraph split proves that measured lines are too tall.
   */
  static settle(key: string, target: string, actual: number, box: number, line: number,
    hasNext: boolean, continues: boolean = false): number | undefined {
    if (!(actual > 0) || !(box > 0) || !(line > 0)) { return undefined; }
    const id = `${key}|${target}`;
    const overflow = actual - box;
    const urgent = overflow > 0.5;
    const used = ReaderPageTuner.attempts.get(id) ?? 0;
    const total = ReaderPageTuner.totals.get(key) ?? 0;
    const offsetCap = urgent ? ReaderPageTuner.maxUrgentPerOffset : ReaderPageTuner.maxPerOffset;
    const layoutCap = urgent ? ReaderPageTuner.maxUrgentPerLayout : ReaderPageTuner.maxPerLayout;
    if (used >= offsetCap || total >= layoutCap) { return undefined; }
    const current = ReaderPageTuner.cached(key);
    let next: number;
    if (urgent) {
      next = current - overflow - 3;
    } else if (hasNext && continues && box - actual > line * 1.15) {
      next = current + (box - actual) * 0.9;
    } else {
      return undefined;
    }
    // A positive adjustment packs more measured text than the painted box can hold.
    next = Math.min(0, next);
    if (Math.abs(next - current) < 1.5) {
      ReaderPageTuner.remember(new ReaderTuneRecord(Date.now(), target, actual, box, line, current));
      return undefined;
    }
    next = Math.round(next * 10) / 10;
    ReaderPageTuner.tuned.set(key, next);
    ReaderPageTuner.attempts.set(id, used + 1);
    ReaderPageTuner.totals.set(key, total + 1);
    ReaderPageTuner.remember(new ReaderTuneRecord(Date.now(), target, actual, box, line, next));
    if (ReaderPageTuner.tuned.size > 120) { ReaderPageTuner.clear(); }
    return next;
  }

  static clear(): void {
    ReaderPageTuner.tuned.clear();
    ReaderPageTuner.attempts.clear();
    ReaderPageTuner.totals.clear();
    ReaderPageTuner.records = [];
  }
}

/** How a settled measurement wants the paginator budget to move. */
export interface ReaderTuneDecision {
  adjust: number;
  tighten: boolean;
}

/** Per-surface latch: remembers the last leaf that finished laying out. */
export class ReaderPageTuneWatch {
  private offset: number = -1;
  private height: number = 0;

  measure(height: number, offset: number): void {
    if (height > 0 && offset >= 0) { this.offset = offset; this.height = height; }
  }
  forget(): void { this.offset = -1; this.height = 0; }
  /** Reports a tightening or loosening decision once for the measured leaf. */
  check(key: string, leafOffset: number, box: number, line: number, hasNext: boolean,
    continues: boolean = false): ReaderTuneDecision | undefined {
    if (leafOffset < 0 || this.offset !== leafOffset) { return undefined; }
    const before = ReaderPageTuner.cached(key);
    const next = ReaderPageTuner.settle(key, `${leafOffset}`, this.height, box, line, hasNext, continues);
    if (next === undefined) { return undefined; }
    this.forget();
    return { adjust: next, tighten: next < before };
  }
}
