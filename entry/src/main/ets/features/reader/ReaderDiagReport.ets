import { ReaderTuneRecord } from './ReaderPageTuner';

/** Diagnostic export schema: a layout snapshot, never the book text beyond one short anchor. */
export interface ReaderDiagDisplay {
  wPx: number;
  hPx: number;
  density: number;
  wVp: number;
  hVp: number;
}

export interface ReaderDiagSystem {
  os: string;
  api: number;
  model: string;
}

export interface ReaderDiagBook {
  id: string;
  title: string;
  chapter: string;
  chapterIndex: number;
  readOffset: number;
  page: number;
  pageCount: number;
  percentage: number;
  anchor: string;
}

export interface ReaderDiagLayout {
  mode: string;
  fontSize: number;
  fontFamily: string;
  lineHeight: number;
  letterSpacing: number;
  fontWeight: number;
  paragraphIndent: number;
  justify: number;
  paragraphGap: number;
  hMargin: number;
  topMargin: number;
  bottomMargin: number;
  pageWidth: number;
  viewportHeight: number;
  contentWidth: number;
  budget: number;
  adjust: number;
}

export interface ReaderDiagTuner {
  key: string;
  tuned: number;
  history: ReaderTuneRecord[];
}

export interface ReaderDiagReport {
  schema: number;
  at: string;
  mode: string;
  display: ReaderDiagDisplay;
  system: ReaderDiagSystem;
  book: ReaderDiagBook;
  layout: ReaderDiagLayout;
  tuner: ReaderDiagTuner;
}

export class ReaderDiagFormat {
  static readonly schema: number = 1;

  /** Up to `span` characters around `at`, collapsed to one line: enough to recognise the page. */
  static anchor(text: string, at: number, span: number = 24): string {
    const flat = text.replace(/\s+/g, ' ').trim();
    if (flat.length === 0) { return ''; }
    const point = Math.max(0, Math.min(flat.length - 1, Math.round(at)));
    const from = Math.max(0, Math.min(point - Math.floor(span / 2), flat.length - span));
    return flat.slice(Math.max(0, from), Math.max(0, from) + span);
  }

  static serialize(report: ReaderDiagReport): string { return JSON.stringify(report, null, 2); }

  /** One-line confirmation shown after an export or saved-file round trip. */
  static summary(report: ReaderDiagReport): string {
    const book = report.book;
    const layout = report.layout;
    const place = book.chapter.length > 0 ? book.chapter : '正文';
    return `${place} · 第 ${book.page}/${Math.max(1, book.pageCount)} 页 · 页高 ${layout.budget}vp · 校准 ${layout.adjust}`;
  }
}
