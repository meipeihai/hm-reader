import { TextDocument, TextRun } from '../../core/library/TextDocument';
import { ReaderLayoutLimits, ReaderType, Spacing } from '../../core/theme/Tokens';
import { ReaderFragment, ReaderFragmentExtra, ReaderLeaf } from './ReaderModel';
import { ReaderFontMetrics } from './ReaderFontMetrics';
export type ReaderMeasure = (text: string, heading: boolean, indentChars?: number, insetVp?: number,
  lineHeightScale?: number, wordBreak?: string, widthScale?: number) => number;
export type ReaderTableMeasure = (cells: string[], header: boolean) => number;
export type ReaderImageHeight = (source: string, contentWidth: number, pageHeight: number) => number;
export type ReaderImageWidth = (source: string, contentWidth: number) => number;

/** One page-sized slice of a table row that is taller than a whole page. */
interface TableRowSlice {
  cells: string[];
  text: string;
  height: number;
  header: boolean;
}

/** Native text metrics determine page breaks. Only nearby chapters are retained. */
export class ReaderPagination {
  private static readonly ruleHeight: number = Spacing.xl;
  private static readonly tableRowInset: number = 10;
  private cache: Map<number, ReaderLeaf[]> = new Map();
  private active: boolean = true;
  private document: TextDocument;
  private height: number;
  private measure: ReaderMeasure;
  private paragraphGap: number;
  private contentWidth: number;
  private paragraphIndent: number;
  private imageHeightFor: ReaderImageHeight;
  private imageWidthFor: ReaderImageWidth | undefined;
  private fontSize: number; private signature: string;
  private static shared: Map<string, ReaderLeaf[]> = new Map();
  private static lineUnits: Map<string, number> = new Map();
  private tableHeightFor: ReaderTableMeasure | undefined;
  private fontWidthRatio: number = 1;
  constructor(document: TextDocument, height: number, measure: ReaderMeasure,
    paragraphGap: number = ReaderType.paragraphGap, contentWidth: number = 0,
    paragraphIndent: number = ReaderLayoutLimits.defaultParagraphIndent,
    imageHeightFor?: ReaderImageHeight, imageWidthFor?: ReaderImageWidth, fontSize: number = ReaderType.defaultSize,
    signature: string = '', tableHeightFor?: ReaderTableMeasure, fontWidthRatio: number = 1) {
    this.document = document; this.height = height; this.measure = measure; this.paragraphGap = paragraphGap;
    this.contentWidth = contentWidth; this.paragraphIndent = paragraphIndent; this.signature = signature;
    this.fontWidthRatio = fontWidthRatio > 0 && Number.isFinite(fontWidthRatio) ? fontWidthRatio : 1;
    this.tableHeightFor = tableHeightFor;
    this.imageHeightFor = imageHeightFor ?? ((source: string, width: number, pageHeight: number): number =>
      ReaderImageFallback.height(source, width, pageHeight));
    this.imageWidthFor = imageWidthFor; this.fontSize = fontSize;
  }

  /** Swaps the reusable measurement context without rebuilding the whole paginator. */
  updateContext(height: number, paragraphGap: number, contentWidth: number, paragraphIndent: number,
    imageHeightFor?: ReaderImageHeight): void {
    if (this.height === height && this.paragraphGap === paragraphGap && this.contentWidth === contentWidth &&
      this.paragraphIndent === paragraphIndent && !imageHeightFor) { return; }
    this.height = height; this.paragraphGap = paragraphGap; this.contentWidth = contentWidth;
    this.paragraphIndent = paragraphIndent;
    if (imageHeightFor) { this.imageHeightFor = imageHeightFor; }
    this.cache.clear();
  }

  dispose(): void { this.active = false; this.cache.clear(); }
  /** Drops cached chapter pagination for every reader (for example after tests or a reset). */
  static clearShared(): void { ReaderPagination.shared.clear(); }

  invalidate(): void { this.cache.clear(); }

  async locate(offset: number): Promise<ReaderLeaf> {
    const paragraph = this.document.paragraphAt(offset);
    let chapter: number = 0;
    for (let index = 1; index < this.document.chapters.length; index++) {
      if (this.document.chapters[index].paragraphIndex > paragraph) { break; }
      chapter = index;
    }
    let pages = await this.chapter(chapter);
    if (pages.length === 0) {
      for (let step: number = 1; step < this.document.chapters.length; step++) {
        const forward = chapter + step;
        if (forward < this.document.chapters.length) {
          pages = await this.chapter(forward);
          if (pages.length > 0) { break; }
        }
        const backward = chapter - step;
        if (backward >= 0) {
          pages = await this.chapter(backward);
          if (pages.length > 0) { break; }
        }
      }
    }
    if (pages.length === 0) { throw new Error('这本书没有可阅读的内容'); }
    let index: number = 0;
    while (index + 1 < pages.length && pages[index + 1].offset <= offset) { index++; }
    return pages[index];
  }

  async neighbour(page: ReaderLeaf, direction: number): Promise<ReaderLeaf | undefined> {
    const pages = await this.chapter(page.chapterIndex);
    const index = page.pageIndex + direction;
    if (index >= 0 && index < pages.length) { return pages[index]; }
    for (let chapter = page.chapterIndex + direction; chapter >= 0 && chapter < this.document.chapters.length;
      chapter += direction) {
      const adjacent = await this.chapter(chapter);
      if (adjacent.length > 0) { return direction > 0 ? adjacent[0] : adjacent[adjacent.length - 1]; }
    }
    return undefined;
  }

  async count(chapter: number): Promise<number> { return (await this.chapter(chapter)).length; }

  /** Returns the cached pages of the current chapter without recomputing. */
  cachedChapter(chapter: number): ReaderLeaf[] | undefined { return this.cache.get(chapter); }

  private static sliceRuns(runs: TextRun[], start: number, length: number): TextRun[] {
    if (runs.length === 0 || length <= 0) { return []; }
    const result: TextRun[] = [];
    const end = start + length;
    let cursor = 0;
    for (const run of runs) {
      const runStart = cursor;
      const runEnd = cursor + run.text.length;
      cursor = runEnd;
      if (runEnd <= start || runStart >= end) { continue; }
      const from = Math.max(start, runStart) - runStart;
      const to = Math.min(end, runEnd) - runStart;
      const piece: TextRun = { text: run.text.slice(from, to) };
      if (run.bold) { piece.bold = true; } if (run.italic) { piece.italic = true; }
      if (run.underline) { piece.underline = true; } if (run.sup) { piece.sup = true; }
      if (run.sub) { piece.sub = true; } if (run.scale !== undefined) { piece.scale = run.scale; }
      if (run.letterSpacing !== undefined) { piece.letterSpacing = run.letterSpacing; }
      if (run.fontFamily) { piece.fontFamily = run.fontFamily; } if (run.link) { piece.link = run.link; }
      if (run.image) { piece.image = run.image; }
      result.push(piece);
    }
    return result;
  }

  private pushPage(pages: ReaderLeaf[], index: number, fragments: ReaderFragment[]): void {
    pages.push(new ReaderLeaf(index, pages.length, fragments));
  }


  /** Width factor of inline runs relative to the base glyph (small/sup/sub, bold, letter spacing). */
  private static runWidthScale(runs: TextRun[] | undefined): number {
    if (!runs || runs.length === 0) { return 1; }
    let weighted = 0;
    let total = 0;
    for (const run of runs) {
      if (run.image) { weighted += 1.15; total += 1; continue; }
      const count = run.text.length;
      if (count === 0) { continue; }
      const size = run.sup || run.sub ? 0.72 : (run.scale ?? 1);
      const bold = run.bold ? 1.04 : 1;
      const spacing = run.letterSpacing !== undefined ?
        Math.max(-0.2, Math.min(1, run.letterSpacing)) : 0;
      const factor = Math.max(0.5, Math.min(2.2, size * bold + spacing));
      let advance = 0;
      for (let index = 0; index < run.text.length; index++) {
        advance += ReaderFontMetrics.charWidth(run.text.charAt(index));
      }
      weighted += advance * factor;
      total += advance;
    }
    if (total === 0) { return 1; }
    const scale = weighted / total;
    return Math.abs(scale - 1) < 0.015 ? 1 : Math.max(0.5, Math.min(2, scale));
  }

  /** Splits a row taller than one page into page-sized slices so no cells are clipped. */
  static splitTableRow(cells: string[], text: string, header: boolean, rowHeight: number,
    maxHeight: number): TableRowSlice[] {
    if (rowHeight <= maxHeight || cells.length === 0) {
      const single: TableRowSlice = { cells: cells, text: text, height: rowHeight, header: header };
      return [single];
    }
    const parts = Math.max(2, Math.ceil(rowHeight / Math.max(1, maxHeight * 0.9)));
    const result: TableRowSlice[] = [];
    for (let part = 0; part < parts; part++) {
      const sliced = cells.map((cell: string) => {
        const from = Math.floor(cell.length * part / parts);
        const to = Math.floor(cell.length * (part + 1) / parts);
        return cell.slice(from, Math.max(from + 1, to));
      });
      const slice: TableRowSlice = { cells: sliced, text: sliced.join('\t'), height: Math.ceil(rowHeight / parts),
        header: header && part === 0 };
      result.push(slice);
    }
    return result;
  }

  /** Max characters whose measured height fits `available`, plus that height (bounded binary search). */
  private fitCount(points: string[], cursor: number, available: number, heading: boolean, indentChars: number,
    insetVp: number, lineHeightScale: number, wordBreak: string, widthScale: number, prefix: string): number[] {
    const total = points.length - cursor;
    const style = `${heading ? 1 : 0}|${lineHeightScale}|${wordBreak}|${indentChars}|${insetVp}|${widthScale}`;
    let unit = ReaderPagination.lineUnits.get(style);
    if (unit === undefined) {
      unit = this.measure('国', heading, 0, insetVp, lineHeightScale, wordBreak, widthScale);
      if (!(unit > 0)) { unit = Math.max(8, this.fontSize); }
      if (ReaderPagination.lineUnits.size > 64) { ReaderPagination.lineUnits.clear(); }
      ReaderPagination.lineUnits.set(style, unit);
    }
    const lines = Math.max(1, Math.floor(Math.max(1, available) / unit));
    const perLine = Math.max(4, Math.floor(((this.contentWidth - insetVp) / Math.max(0.5, widthScale)) /
      Math.max(1, this.fontSize)));
    const probe = (count: number): number => this.measure(prefix + points.slice(cursor, cursor + count).join(''),
      heading, indentChars, insetVp, lineHeightScale, wordBreak, widthScale);
    let low: number = 0; let best: number = 0; let high: number = Math.min(total, lines * perLine + 8);
    let measured = probe(high);
    while (measured <= available && high < total) {
      low = high; best = measured; high = Math.min(total, high * 2 + 8); measured = probe(high);
    }
    if (high === total && measured <= available) { return [total, measured]; }
    while (low < high) {
      const middle = Math.ceil((low + high) / 2);
      const value = probe(middle);
      if (value <= available) { low = middle; best = value; } else { high = middle - 1; }
    }
    return [low, best];
  }

  private async chapter(index: number): Promise<ReaderLeaf[]> {
    if (!this.active) { throw new Error('页面加载已取消'); }
    const cached = this.cache.get(index);
    if (cached) {
      this.cache.delete(index);
      this.cache.set(index, cached);
      return cached;
    }
    const cacheKey = this.signature ? `${this.signature}#${index}` : '';
    const shared = cacheKey ? ReaderPagination.shared.get(cacheKey) : undefined;
    if (shared) {
      ReaderPagination.shared.delete(cacheKey); ReaderPagination.shared.set(cacheKey, shared);
      this.cache.set(index, shared); return shared;
    }
    const start = this.document.chapters[index].paragraphIndex;
    const end = this.document.chapters[index + 1]?.paragraphIndex ?? this.document.paragraphs.length;
    const pages: ReaderLeaf[] = [];
    let fragments: ReaderFragment[] = [];
    let used: number = 0;
    let work: number = 0;
    let headerCells: string[] | undefined = undefined;
    let headerText: string = '';
    let headerOffset: number = 0;
    let headerHeight: number = 0;
    for (let paragraph: number = start; paragraph < end; paragraph++) {
      const source = this.document.paragraphs[paragraph];
      if (source.image) {
        if (source.cover === true) {
          // A cover plate owns its page: fill the reading box, never share or split.
          if (fragments.length > 0) { this.pushPage(pages, index, fragments); fragments = []; used = 0; }
          fragments.push(new ReaderFragment('', source.offset, paragraph, false, 0, 0, this.height, source.image,
            true, 0, true, { align: source.align, imageWidth: this.contentWidth, cover: true }));
          this.pushPage(pages, index, fragments); fragments = []; used = 0; continue;
        }
        const imageHeight = Math.min(this.imageHeightFor(source.image, this.contentWidth, this.height), this.height);
        const gap = fragments.length > 0 ? this.paragraphGap : 0;
        if (used + gap + imageHeight > this.height && fragments.length > 0) {
          this.pushPage(pages, index, fragments); fragments = []; used = 0;
        }
        const imageGap = fragments.length > 0 ? this.paragraphGap : 0;
        used += imageGap + imageHeight;
        const imageWidth = this.imageWidthFor ? this.imageWidthFor(source.image, this.contentWidth) : 0;
        fragments.push(new ReaderFragment(source.text, source.offset, paragraph, false, 0, 0,
          imageHeight, source.image, true, 0, source.centered === true,
          { align: source.align, imageWidth }));
        continue;
      }
      if (source.rule === true) {
        const gap = fragments.length > 0 ? this.paragraphGap : 0;
        if (used + gap + ReaderPagination.ruleHeight > this.height && fragments.length > 0) {
          this.pushPage(pages, index, fragments); fragments = []; used = 0;
        }
        const ruleGap = fragments.length > 0 ? this.paragraphGap : 0;
        used += ruleGap + ReaderPagination.ruleHeight;
        fragments.push(new ReaderFragment('', source.offset, paragraph, false, 0, 0,
          ReaderPagination.ruleHeight, '', true, 0, false, { rule: true }));
        continue;
      }
      if (source.cells && source.cells.length > 0) {
        const isHeader = source.tableHeader === true;
        const gap = fragments.length > 0 ? this.paragraphGap : 0;
        const rowHeight = Math.min(this.height, this.tableHeightFor !== undefined ?
          this.tableHeightFor(source.cells, isHeader) :
          this.measure(source.text, false, 0, 0) + ReaderPagination.tableRowInset);
        if (used + gap + rowHeight > this.height && fragments.length > 0) {
          this.pushPage(pages, index, fragments); fragments = []; used = 0;
        }
        // Repeat the current table header at the top of a continuation page.
        if (fragments.length === 0 && !isHeader && headerCells !== undefined) {
          fragments.push(new ReaderFragment(headerText, headerOffset, paragraph, false, 0, 0,
            headerHeight, '', true, 0, false, { cells: headerCells, tableHeader: true }));
          used += headerHeight;
        }
        if (isHeader) {
          headerCells = source.cells; headerText = source.text; headerOffset = source.offset; headerHeight = rowHeight;
        }
        const slices = ReaderPagination.splitTableRow(source.cells, source.text, isHeader, rowHeight, this.height);
        for (const slice of slices) {
          const sliceGap = fragments.length > 0 ? this.paragraphGap : 0;
          if (used + sliceGap + slice.height > this.height && fragments.length > 0) {
            this.pushPage(pages, index, fragments); fragments = []; used = 0;
          }
          const actualGap = fragments.length > 0 ? this.paragraphGap : 0;
          used += actualGap + slice.height;
          fragments.push(new ReaderFragment(slice.text, source.offset, paragraph, false, 0, 0,
            slice.height, '', true, 0, false, { cells: slice.cells, tableHeader: slice.header }));
        }
        continue;
      }
      // Bisect code points rather than UTF-16 units, preserving surrogate pairs at every page break.
      const points: string[] = ReaderFontMetrics.codePoints(source.text);
      let cursor: number = 0;
      let offset: number = source.offset;
      let charStart: number = 0;
      const hasRuns = source.runs !== undefined && source.runs.length > 0;
      const listLevel = source.listLevel ?? 0;
      // Exact insets in vp, computed with the same rounding as ReaderLeafView's padding.
      const insetVp = listLevel * Math.round(this.fontSize * 1.5) + (source.quote === true ? 15 : 0) +
        Math.max(0, Math.round((source.leftInset ?? 0) * this.fontSize)) +
        Math.max(0, Math.round((source.rightInset ?? 0) * this.fontSize));
      const wordBreak = source.wordBreak ?? ''; const align = source.align ?? '';
      const lineHeightScale = source.lineHeight ?? 0;
      const cssTop = Math.round((source.marginTop ?? 0) * this.fontSize);
      const cssBottom = Math.round((source.marginBottom ?? 0) * this.fontSize);
      const marker = source.listMarker ? `${source.listMarker} ` : '';
      const widthScale = ReaderPagination.runWidthScale(source.runs) * this.fontWidthRatio;
      while (cursor < points.length) {
        if (!this.active) { throw new Error('页面加载已取消'); }
        const heading = source.heading && cursor === 0;
        const firstLine = !heading && cursor === 0;
        const indentChars = firstLine && listLevel === 0 ?
          (source.indent !== undefined ? source.indent : this.paragraphIndent) : 0;
        const centered = !heading && (align === 'center' || (align === '' && source.centered === true));
        const top = (heading ? Spacing.xl : 0) + cssTop;
        const bottom = (heading ? Spacing.md : 0) + cssBottom;
        const gap = fragments.length > 0 ? this.paragraphGap : 0;
        const available = this.height - used - gap - top - bottom;
        const prefix = firstLine ? marker : '';
        const fitted = this.fitCount(points, cursor, available, heading, indentChars, insetVp, lineHeightScale,
          wordBreak, widthScale, prefix);
        const low = fitted[0]; const best = fitted[1];
        if (low === 0) {
          if (fragments.length === 0) { throw new Error('当前窗口太小，请扩大窗口或减小字号'); }
          this.pushPage(pages, index, fragments); fragments = []; used = 0; continue;
        }
        const text = points.slice(cursor, cursor + low).join('');
        const height = best > 0 ? best :
          this.measure(prefix + text, heading, indentChars, insetVp, lineHeightScale, wordBreak, widthScale);
        const extra: ReaderFragmentExtra = {};
        if (hasRuns) { extra.runs = ReaderPagination.sliceRuns(source.runs ?? [], charStart, text.length); }
        if (listLevel > 0) { extra.listLevel = listLevel; }
        if (firstLine && source.listMarker) { extra.listMarker = source.listMarker; }
        if (source.quote === true) { extra.quote = true; }
        if (align) { extra.align = align; }
        if (lineHeightScale > 0) { extra.lineHeight = lineHeightScale; }
        if ((source.leftInset ?? 0) > 0) { extra.leftInset = source.leftInset; }
        if ((source.rightInset ?? 0) > 0) { extra.rightInset = source.rightInset; }
        if (source.wordBreak) { extra.wordBreak = source.wordBreak; }
        if (source.pre === true) { extra.pre = true; }
        fragments.push(new ReaderFragment(text, offset, paragraph, heading, top, bottom,
          height, '', firstLine, indentChars, centered, extra));
        used += gap + top + bottom + height;
        cursor += low;
        offset += text.length;
        charStart += text.length;
        if (cursor < points.length) {
          this.pushPage(pages, index, fragments);
          fragments = [];
          used = 0;
        }
        // Long chapters yield to the UI and can be cancelled by resize, navigation or a font change.
        if (++work % 64 === 0) { await new Promise<void>((resolve) => setTimeout(resolve, 0)); }
      }
    }
    if (fragments.length > 0) { this.pushPage(pages, index, fragments); }
    if (!this.active) { throw new Error('页面加载已取消'); }
    this.cache.set(index, pages);
    if (this.cache.size > 12) {
      const oldest = Array.from(this.cache.keys())[0];
      if (oldest !== undefined) { this.cache.delete(oldest); }
    }
    if (cacheKey) {
      ReaderPagination.shared.delete(cacheKey); ReaderPagination.shared.set(cacheKey, pages);
      while (ReaderPagination.shared.size > 24) {
        const first: string | undefined = ReaderPagination.shared.keys().next().value;
        if (first === undefined) { break; }
        ReaderPagination.shared.delete(first);
      }
    }
    return pages;
  }
}

/** Default height used when a paginator is created without an aspect-ratio provider. */
export class ReaderImageFallback {
  static height(_source: string, _contentWidth: number, pageHeight: number): number {
    return Math.min(ReaderType.imageHeight, pageHeight);
  }
}
