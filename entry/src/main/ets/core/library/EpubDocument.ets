import { EpubXml, EpubXmlNode } from './EpubXml';
import { EpubCss, EpubCssStyle, EpubFontFace } from './EpubCss';
import { TextChapter, TextDocument, TextDocumentSnapshot, TextFixedPage, TextParagraph, TextParagraphExtra, TextRun } from './TextDocument';

export interface EpubMetadata {
  publisher: string;
  language: string;
  description: string;
  identifier: string;
  series: string;
  date: string;
  fixedLayout: boolean;
}

export function emptyEpubMetadata(): EpubMetadata {
  return { publisher: '', language: '', description: '', identifier: '', series: '', date: '', fixedLayout: false };
}

export interface EpubPublicationSnapshot {
  title: string; author: string; cover: string; document: TextDocumentSnapshot; characterCount: number; images: string[];
  metadata?: EpubMetadata; fontFaces?: EpubFontFace[];
}

export type EpubReadText = (path: string) => Promise<string>;
export type EpubHasResource = (path: string) => boolean;

class EpubResource {
  readonly id: string;
  readonly path: string;
  readonly type: string;
  readonly properties: string[];
  constructor(node: EpubXmlNode, base: string) {
    this.id = node.attr('id'); this.path = EpubXml.path(base, node.attr('href'));
    this.type = node.attr('media-type'); this.properties = node.attr('properties').split(/\s+/);
  }
}

class EpubTocEntry {
  readonly title: string;
  readonly target: string;
  readonly level: number;
  constructor(title: string, target: string, level: number = 0) {
    this.title = title; this.target = target; this.level = level;
  }
}

class EpubListState {
  readonly ordered: boolean;
  readonly style: string;
  counter: number = 0;
  constructor(ordered: boolean, style: string) { this.ordered = ordered; this.style = style; }
}

class EpubPendingList {
  readonly level: number;
  readonly marker: string;
  constructor(level: number, marker: string) { this.level = level; this.marker = marker; }
}

const SKIP_TAGS: string[] = ['head', 'script', 'style', 'nav', 'rt', 'rp', 'audio', 'video', 'noscript', 'template',
  'title', 'defs', 'symbol', 'path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon', 'use', 'clippath',
  'mask', 'pattern', 'lineargradient', 'radialgradient', 'stop', 'marker', 'iframe', 'object', 'embed', 'form',
  'input', 'button', 'select', 'textarea'];
const BLOCK_TAGS: string[] = ['p', 'div', 'section', 'article', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'blockquote',
  'pre', 'hr', 'figure', 'figcaption', 'dt', 'dd', 'aside', 'center', 'main', 'header', 'footer', 'address', 'details',
  'summary', 'caption'];
const INLINE_TAGS: string[] = ['a', 'span', 'em', 'strong', 'b', 'i', 'u', 'ins', 'small', 'big', 'sup', 'sub', 'code',
  'tt', 'kbd', 'samp', 'cite', 'var', 'dfn', 'q', 'ruby', 'mark', 'abbr', 'time', 'label', 's', 'del'];
const NOTE_TYPES: string[] = ['footnote', 'endnote', 'rearnote', 'footnotes', 'endnotes', 'rearnotes'];

/** Package, spine, TOC, CSS subset and XHTML conversion are independent of native file storage. */
export class EpubDocument {
  private document: TextDocument = new TextDocument('');
  private offset: number = 0;
  private pending: string = '';
  private pendingRuns: TextRun[] = [];
  private pendingLastSpace: boolean = true;
  private pendingList: EpubPendingList | undefined = undefined;
  private pendingListLevel: number = 0;
  private pendingQuote: boolean = false;
  private paragraphPre: boolean = false;
  private heading: boolean = false;
  private linkTarget: string = '';
  private inNoteRef: boolean = false;
  private file: string = '';
  private anchors: Map<string, number> = new Map();
  private images: Set<string> = new Set();
  private imageResources: Set<string> = new Set();
  private coverPageImage: string = '';
  private footnoteIndex: Map<string, number> = new Map();
  private skipped: Set<EpubXmlNode> = new Set();
  private noterefTargets: Set<string> = new Set();
  private listStack: EpubListState[] = [];
  private css: EpubCss = new EpubCss();
  private faces: EpubFontFace[] = [];
  private metadata: EpubMetadata = emptyEpubMetadata();
  private hasResource: EpubHasResource;

  private constructor(hasResource: EpubHasResource) {
    this.hasResource = hasResource;
    this.document.chapters.splice(0);
    this.document.toc.splice(0);
  }

  // ---------------------------------------------------------------- text runs

  private static sameFormat(left: TextRun, right: TextRun): boolean {
    return left.bold === right.bold && left.italic === right.italic && left.underline === right.underline &&
      left.sup === right.sup && left.sub === right.sub && left.scale === right.scale &&
      left.letterSpacing === right.letterSpacing && left.fontFamily === right.fontFamily &&
      left.link === right.link && left.image === right.image;
  }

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
      if (run.bold) { piece.bold = true; }
      if (run.italic) { piece.italic = true; }
      if (run.underline) { piece.underline = true; }
      if (run.sup) { piece.sup = true; }
      if (run.sub) { piece.sub = true; }
      if (run.scale !== undefined) { piece.scale = run.scale; }
      if (run.letterSpacing !== undefined) { piece.letterSpacing = run.letterSpacing; }
      if (run.fontFamily) { piece.fontFamily = run.fontFamily; }
      if (run.link) { piece.link = run.link; }
      if (run.image) { piece.image = run.image; }
      result.push(piece);
    }
    return result;
  }

  private appendRun(text: string, style: EpubCssStyle, link: string): void {
    if (!text) { return; }
    const run: TextRun = { text };
    if (style.bold) { run.bold = true; }
    if (style.italic) { run.italic = true; }
    if (style.underline) { run.underline = true; }
    if (style.sup) { run.sup = true; }
    if (style.sub) { run.sub = true; }
    if (Math.abs(style.scale - 1) > 0.001) { run.scale = Math.round(style.scale * 100) / 100; }
    if (Math.abs(style.letterSpacing) > 0.001) { run.letterSpacing = Math.round(style.letterSpacing * 100) / 100; }
    if (style.fontFamily) { run.fontFamily = style.fontFamily; }
    if (link) {
      run.link = /^[a-z][\w+.-]*:/i.test(link) ? 'external' : link;
    }
    const last = this.pendingRuns.length > 0 ? this.pendingRuns[this.pendingRuns.length - 1] : undefined;
    if (last && last.image === undefined && EpubDocument.sameFormat(last, run)) {
      last.text += text;
    } else {
      this.pendingRuns.push(run);
    }
    this.pending += text;
  }

  private pushInlineImage(path: string, style: EpubCssStyle, link: string): void {
    const run: TextRun = { text: '\uFFFC', image: path };
    if (style.bold) { run.bold = true; }
    if (style.italic) { run.italic = true; }
    if (style.scale !== undefined && Math.abs(style.scale - 1) > 0.001) { run.scale = style.scale; }
    if (link) {
      run.link = /^[a-z][\w+.-]*:/i.test(link) ? 'external' : link;
    }
    const last = this.pendingRuns.length > 0 ? this.pendingRuns[this.pendingRuns.length - 1] : undefined;
    if (last && last.image === undefined && EpubDocument.sameFormat(last, run)) {
      last.image = path; last.text += '\uFFFC';
    } else {
      this.pendingRuns.push(run);
    }
    this.pending += '\uFFFC';
    this.pendingLastSpace = false;
  }

  private static transformText(value: string, mode: string): string {
    if (mode === 'uppercase') { return value.toUpperCase(); }
    if (mode === 'lowercase') { return value.toLowerCase(); }
    if (mode === 'capitalize') { return value.replace(/(^|[\s-])(\S)/g, (_whole: string, lead: string, rest: string) => lead + rest.toUpperCase()); }
    return value;
  }

  private pushText(value: string, style: EpubCssStyle, link: string): void {
    if (!value) { return; }
    if (style.textTransform) { value = EpubDocument.transformText(value, style.textTransform); }
    if (style.pre) {
      const lines = value.split('\n');
      for (let index = 0; index < lines.length; index++) {
        if (index > 0) {
          this.flush(0, '', style);
          this.paragraphPre = true;
        }
        if (lines[index]) {
          this.appendRun(lines[index], style, link);
          this.pendingLastSpace = false;
        }
      }
      return;
    }
    let text = value.replace(/[\t\n\r\f ]+/g, ' ');
    if (this.pending.length === 0 || this.pendingLastSpace) { text = text.replace(/^ /, ''); }
    if (!text) { return; }
    this.appendRun(text, style, link);
    this.pendingLastSpace = text.endsWith(' ');
  }

  /** Emits the pending paragraph, chunked to <= 400 code units with runs sliced to match. */
  private flush(indent?: number, align: string = '', style?: EpubCssStyle): void {
    const preserve = this.paragraphPre;
    this.paragraphPre = false;
    const value = this.pending;
    const runs = this.pendingRuns;
    const list = this.pendingList;
    const listLevel = list ? list.level : this.pendingListLevel;
    const quote = this.pendingQuote;
    const heading = this.heading;
    this.pending = '';
    this.pendingRuns = [];
    this.pendingLastSpace = true;
    this.pendingList = undefined;
    let text = value;
    if (!preserve) {
      while (text.endsWith(' ')) { text = text.slice(0, -1); }
    }
    if (!text) {
      this.pendingList = list;
      return;
    }
    const effectiveRuns = runs.length > 0 ? EpubDocument.sliceRuns(runs, 0, text.length) : [];
    const hasList = list !== undefined || listLevel > 0;
    const paragraphIndent = heading || hasList || quote ? (indent === undefined ? 0 : indent) : indent;
    const centered = align === 'center';
    let start = 0;
    while (start < text.length) {
      let end = Math.min(start + 400, text.length);
      if (end < text.length) {
        const code = text.charCodeAt(end - 1);
        if (code >= 0xD800 && code <= 0xDBFF) { end--; }
      }
      const chunk = text.slice(start, end);
      const extra: TextParagraphExtra = { runs: EpubDocument.sliceRuns(effectiveRuns, start, chunk.length) };
      if (hasList) { extra.listLevel = listLevel; }
      if (list !== undefined && list.marker && start === 0) { extra.listMarker = list.marker; }
      if (quote) { extra.quote = true; }
      if (align) { extra.align = align; }
      if (preserve) { extra.pre = true; }
      if (style) {
        if (style.lineHeight > 0) { extra.lineHeight = Math.round(style.lineHeight * 100) / 100; }
        if (Math.abs(style.boxLeft()) > 0.001) { extra.leftInset = Math.round(style.boxLeft() * 100) / 100; }
        if (Math.abs(style.boxRight()) > 0.001) { extra.rightInset = Math.round(style.boxRight() * 100) / 100; }
        if (Math.abs(style.boxTop()) > 0.001) { extra.marginTop = Math.round(style.boxTop() * 100) / 100; }
        if (Math.abs(style.boxBottom()) > 0.001) { extra.marginBottom = Math.round(style.boxBottom() * 100) / 100; }
        if (style.wordBreak) { extra.wordBreak = style.wordBreak; }
      }
      this.document.paragraphs.push(new TextParagraph(this.offset, chunk, heading, '',
        paragraphIndent, centered, extra));
      this.offset += chunk.length + 1;
      if (this.offset > 48 * 1024 * 1024) { throw new Error('EPUB 正文过大，请拆分后再导入'); }
      start = end;
    }
  }

  // ---------------------------------------------------------------- list markers

  private static roman(value: number): string {
    const numerals: number[] = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
    const letters: string[] = ['m', 'cm', 'd', 'cd', 'c', 'xc', 'l', 'xl', 'x', 'ix', 'v', 'iv', 'i'];
    let remaining = Math.max(1, Math.min(3999, value));
    let out = '';
    for (let index = 0; index < numerals.length; index++) {
      while (remaining >= numerals[index]) { out += letters[index]; remaining -= numerals[index]; }
    }
    return out;
  }

  private static alpha(value: number): string {
    const index = (value - 1) % 26;
    return String.fromCharCode(97 + Math.max(0, index));
  }

  private static formatMarker(state: EpubListState): string {
    if (state.style === 'none') { return ''; }
    if (!state.ordered) {
      if (state.style === 'circle') { return '◦'; }
      if (state.style === 'square') { return '▪'; }
      return '•';
    }
    const value = state.counter;
    if (state.style === 'lower-alpha' || state.style === 'lower-latin') { return `${EpubDocument.alpha(value)}.`; }
    if (state.style === 'upper-alpha' || state.style === 'upper-latin') { return `${EpubDocument.alpha(value).toUpperCase()}.`; }
    if (state.style === 'lower-roman') { return `${EpubDocument.roman(value)}.`; }
    if (state.style === 'upper-roman') { return `${EpubDocument.roman(value).toUpperCase()}.`; }
    return `${value}.`;
  }

  // ---------------------------------------------------------------- CSS defaults

  private static applyUserAgent(node: EpubXmlNode, style: EpubCssStyle): void {
    const name = node.name;
    if (name === 'b' || name === 'strong' || name === 'th') { style.bold = true; }
    if (name === 'i' || name === 'em' || name === 'cite' || name === 'var' || name === 'dfn') { style.italic = true; }
    if (name === 'u' || name === 'ins') { style.underline = true; }
    if (name === 'sup') { style.sup = true; style.sub = false; }
    if (name === 'sub') { style.sub = true; style.sup = false; }
    if (name === 'small') { style.scale = Math.max(0.7, style.scale * 0.85); }
    if (name === 'big') { style.scale = Math.min(1.8, style.scale * 1.15); }
    if (name === 'a' && node.attr('href')) { style.underline = true; }
    if (name === 'center') { style.align = 'center'; }
    if (/^h[1-6]$/.test(name)) { style.bold = true; }
    if (name === 'pre') { style.pre = true; }
    const tag = node.attr('align').toLowerCase();
    if (!style.align && (tag === 'center' || tag === 'right' || tag === 'left')) { style.align = tag; }
    if (!style.align && /\b(center|centered|poem|verse|epigraph|subtitle)\b/i.test(node.attr('class'))) {
      style.align = 'center';
    }
    if (node.attr('hidden') || node.attr('aria-hidden') === 'true') { style.invisible = true; }
  }

  private static isNoteRef(node: EpubXmlNode): boolean {
    const tokens = `${node.attr('epub:type')} ${node.attr('role')}`.toLowerCase();
    return /\bnoteref\b/.test(tokens) || /\bdoc-noteref\b/.test(tokens);
  }

  private static canonical(base: string, href: string): string {
    try {
      const path = EpubXml.path(base, href);
      const hash = href.indexOf('#');
      const fragment = hash >= 0 ? decodeURIComponent(href.slice(hash + 1)) : '';
      return fragment ? `${path}#${fragment}` : path;
    } catch (_error) {
      return '';
    }
  }

  // ---------------------------------------------------------------- footnote extraction

  private static noteText(node: EpubXmlNode, parts: string[]): void {
    if (SKIP_TAGS.indexOf(node.name) >= 0) { return; }
    if (node.name === '#text') { parts.push(node.value); return; }
    if (node.name === 'img' || node.name === 'image') {
      const alt = node.attr('alt');
      if (alt) { parts.push(alt); }
      return;
    }
    if (node.name === 'br') { parts.push('\n'); return; }
    const block = /^(p|div|li|tr|h[1-6]|blockquote|pre|dt|dd)$/.test(node.name);
    if (block) { parts.push('\n'); }
    if (node.name === 'td' || node.name === 'th') { parts.push(' '); }
    for (const child of node.children) { EpubDocument.noteText(child, parts); }
    if (block) { parts.push('\n'); }
  }

  private static footnoteBody(node: EpubXmlNode): string {
    const parts: string[] = [];
    EpubDocument.noteText(node, parts);
    return parts.join('').replace(/[ \t]+/g, ' ').replace(/\s*\n\s*/g, '\n').trim().slice(0, 4000);
  }

  private registerFootnote(node: EpubXmlNode, file: string): void {
    const id = node.attr('id') || node.attr('xml:id');
    if (!id) { return; }
    const key = `${file}#${id}`;
    this.skipped.add(node);
    if (this.footnoteIndex.has(key)) { return; }
    const body = EpubDocument.footnoteBody(node);
    if (!body) { return; }
    this.footnoteIndex.set(key, this.document.footnotes.length);
    this.document.footnotes.push({ key, text: body });
  }

  private scanFootnotes(node: EpubXmlNode, file: string, localTargets: Set<string>, inside: boolean): void {
    if (node.name === '#text' || node.name === 'head' || node.name === 'script' || node.name === 'style') { return; }
    const id = node.attr('id') || node.attr('xml:id');
    const semantic = `${node.attr('epub:type')} ${node.attr('role')}`.toLowerCase();
    const tokens = semantic.split(/\s+/);
    const flagged = tokens.some((token: string) => NOTE_TYPES.indexOf(token) >= 0) || /doc-(foot|end)note/.test(semantic);
    const referenced = id !== '' && (localTargets.has(id) || this.noterefTargets.has(`${file}#${id}`));
    if (!inside && (flagged || referenced)) {
      this.registerFootnote(node, file);
      return;
    }
    for (const child of node.children) { this.scanFootnotes(child, file, localTargets, inside); }
  }

  // ---------------------------------------------------------------- table extraction

  private static collectRows(node: EpubXmlNode, out: EpubXmlNode[]): void {
    for (const child of node.children) {
      if (child.name === 'tr') { out.push(child); continue; }
      if (child.name === 'table') { continue; }
      EpubDocument.collectRows(child, out);
    }
  }

  private static cellText(cell: EpubXmlNode): string {
    const parts: string[] = [];
    EpubDocument.noteText(cell, parts);
    return parts.join('').replace(/[\t\n\r ]+/g, ' ').trim();
  }

  private parseTable(node: EpubXmlNode, style: EpubCssStyle): void {
    this.flush(style.indent, style.align, style);
    const rows: EpubXmlNode[] = [];
    EpubDocument.collectRows(node, rows);
    for (const row of rows) {
      const cells: string[] = [];
      let header = false;
      for (const cell of row.children) {
        if (cell.name !== 'td' && cell.name !== 'th') { continue; }
        if (cell.name === 'th') { header = true; }
        const colspan = Number.parseInt(cell.attr('colspan') || '1', 10);
        const span = Number.isFinite(colspan) ? Math.max(1, Math.min(12, colspan)) : 1;
        cells.push(EpubDocument.cellText(cell));
        for (let index = 1; index < span; index++) { cells.push(''); }
      }
      while (cells.length > 0 && cells[cells.length - 1] === '') { cells.pop(); }
      if (cells.length === 0) { continue; }
      const text = cells.join('  ');
      const extra: TextParagraphExtra = { cells, tableHeader: header };
      if (style.align) { extra.align = style.align; }
      this.document.paragraphs.push(new TextParagraph(this.offset, text, false, '', 0, false, extra));
      this.offset += text.length + 1;
      if (this.offset > 48 * 1024 * 1024) { throw new Error('EPUB 正文过大，请拆分后再导入'); }
    }
  }

  // ---------------------------------------------------------------- block walking

  private collectLinkTargets(node: EpubXmlNode): void {
    if (node.name === 'a' && EpubDocument.isNoteRef(node)) {
      const href = node.attr('href');
      if (href) {
        const target = EpubDocument.canonical(this.file, href);
        if (target) { this.noterefTargets.add(target); }
      }
    }
    for (const child of node.children) { this.collectLinkTargets(child); }
  }

  private static isSmallImage(node: EpubXmlNode): boolean {
    for (const key of ['width', 'height']) {
      const value = node.attr(key).trim().toLowerCase();
      if (/^[0-9.]+$/.test(value) && Number.parseFloat(value) <= 48) { return true; }
      if (/^(?:[0-9.]+)(em)$/.test(value) && Number.parseFloat(value) <= 3) { return true; }
    }
    const style = node.attr('style').toLowerCase();
    const match = /(?:width|height)\s*:\s*([0-9.]+)(px|em|pt)/.exec(style);
    if (match) {
      const value = Number.parseFloat(match[1]);
      if (match[2] === 'px' && value <= 48) { return true; }
      if (match[2] === 'em' && value <= 3) { return true; }
    }
    return /\b(icon|emoji|symbol|bullet)\b/i.test(node.attr('class'));
  }

  private walk(node: EpubXmlNode, inherited: EpubCssStyle, insideInline: boolean = false, depth: number = 0): void {
    if (depth > 96 || this.skipped.has(node)) { return; }
    const name = node.name;
    if (name === '#text') {
      this.pushText(node.value, inherited, this.linkTarget);
      return;
    }
    if (SKIP_TAGS.indexOf(name) >= 0) { return; }
    // Running headers read as duplicated body text, but a header holding a real heading stays.
    if (name === 'footer') { return; }
    if (name === 'header' && node.all('h1').length + node.all('h2').length + node.all('h3').length === 0) { return; }
    const base = inherited.clone();
    EpubDocument.applyUserAgent(node, base);
    const style = this.css.compute(node, base);
    if (style.invisible) { return; }
    const cssBlock = style.display === 'block' || style.display === 'table' || style.display === 'list-item' ||
      style.display === 'flex' || style.display === 'grid' || style.float === 'left' || style.float === 'right' ||
      style.position === 'absolute' || style.position === 'fixed';
    const isBlock = (BLOCK_TAGS.indexOf(name) >= 0 && style.display !== 'inline' && style.display !== 'inline-block') || cssBlock;
    const id = node.attr('id') || node.attr('xml:id');
    if (id) {
      // Block anchors point at the block that is about to start, not at pending text of the previous block.
      const anchorBlock = isBlock || name === 'table' || /^(ul|ol|dl)$/.test(name);
      const index = this.document.paragraphs.length + (anchorBlock && this.pending.length > 0 ? 1 : 0);
      this.anchors.set(`${this.file}#${id}`, index);
    }
    if (name === 'table' && !insideInline) { this.parseTable(node, style); return; }
    if (name === 'img' || name === 'image') { this.walkImage(node, style, insideInline); return; }
    if (name === 'hr') {
      this.flush(style.indent, style.align, style);
      this.document.paragraphs.push(new TextParagraph(this.offset, '', false, '', 0, true, { rule: true }));
      this.offset += 1;
      return;
    }
    if (name === 'br') { this.flush(style.indent, style.align, style); return; }
    if (name === 'ul' || name === 'ol') { this.walkList(node, style, insideInline, depth); return; }
    if (name === 'li') { this.walkListItem(node, style, insideInline, depth); return; }
    if (name === 'blockquote') { this.walkQuote(node, style, depth); return; }
    if (name === 'pre') {
      this.flush(style.indent, style.align, style);
      style.pre = true;
      this.paragraphPre = true;
      const savedHeading = this.heading;
      for (const child of node.children) { this.walk(child, style, true, depth + 1); }
      this.flush(0, '', style);
      this.heading = savedHeading;
      return;
    }
    if (name === 'a') { this.walkAnchor(node, style, depth); return; }
    if (isBlock) {
      this.flush(style.indent, style.align, style);
      const savedHeading = this.heading;
      if (/^h[1-6]$/.test(name)) { this.heading = true; }
      for (const child of node.children) { this.walk(child, style, insideInline, depth + 1); }
      this.flush(style.indent, style.align, style);
      this.heading = savedHeading;
      return;
    }
    const inline = insideInline || INLINE_TAGS.indexOf(name) >= 0;
    for (const child of node.children) { this.walk(child, style, inline, depth + 1); }
  }

  private walkImage(node: EpubXmlNode, style: EpubCssStyle, insideInline: boolean): void {
    const href = node.attr('src') || node.attr('href') || node.attr('xlink:href');
    let path = '';
    try { path = EpubXml.path(this.file, href); } catch (_error) { path = ''; }
    const valid = path !== '' && this.imageResources.has(path) && this.hasResource(path);
    const alt = node.attr('alt') || node.attr('title');
    if (!valid) {
      if (alt) { this.pushText(alt, style, this.linkTarget); }
      return;
    }
    this.images.add(path);
    const inline = insideInline || this.pending.length > 0 || EpubDocument.isSmallImage(node);
    if (inline) {
      this.pushInlineImage(path, style, this.linkTarget);
      return;
    }
    this.flush(style.indent, style.align, style);
    const extra: TextParagraphExtra = {};
    if (style.align) { extra.align = style.align; }
    this.document.paragraphs.push(new TextParagraph(this.offset, '\uFFFC', false, path,
      undefined, style.align === 'center', extra));
    this.offset += 2;
  }

  private walkAnchor(node: EpubXmlNode, style: EpubCssStyle, depth: number): void {
    const href = node.attr('href');
    const noteRef = EpubDocument.isNoteRef(node);
    let target = href ? EpubDocument.canonical(this.file, href) : '';
    if (href && /^[a-z][\w+.-]*:/i.test(href)) { target = href; }
    if (noteRef) {
      style.sup = true;
      if (target) { this.noterefTargets.add(target); }
    }
    const savedLink = this.linkTarget;
    const savedNoteRef = this.inNoteRef;
    this.linkTarget = target;
    this.inNoteRef = noteRef;
    for (const child of node.children) { this.walk(child, style, true, depth + 1); }
    this.linkTarget = savedLink;
    this.inNoteRef = savedNoteRef;
  }

  private walkList(node: EpubXmlNode, style: EpubCssStyle, insideInline: boolean, depth: number): void {
    this.flush(style.indent, style.align, style);
    const ordered = node.name === 'ol';
    const typeHint = node.attr('type');
    const hinted = typeHint === 'a' ? 'lower-alpha' : typeHint === 'A' ? 'upper-alpha' :
      typeHint === 'i' ? 'lower-roman' : typeHint === 'I' ? 'upper-roman' : '';
    const listStyle = style.listStyle || (ordered ? (hinted || 'decimal') : 'disc');
    const state = new EpubListState(ordered, listStyle);
    const start = Number.parseInt(node.attr('start') || '1', 10);
    if (Number.isFinite(start) && start > 0) { state.counter = start - 1; }
    this.listStack.push(state);
    const savedLevel = this.pendingListLevel;
    this.pendingListLevel = 0;
    for (const child of node.children) { this.walk(child, style, insideInline, depth + 1); }
    this.pendingListLevel = savedLevel;
    this.listStack.pop();
    this.flush(style.indent, style.align, style);
  }

  private walkListItem(node: EpubXmlNode, style: EpubCssStyle, insideInline: boolean, depth: number): void {
    this.flush(style.indent, style.align, style);
    const state = this.listStack.length > 0 ? this.listStack[this.listStack.length - 1] : undefined;
    let marker = '';
    if (state) {
      if (state.ordered) { state.counter++; }
      marker = EpubDocument.formatMarker(state);
    }
    const savedList = this.pendingList;
    const savedLevel = this.pendingListLevel;
    this.pendingList = new EpubPendingList(this.listStack.length, marker);
    this.pendingListLevel = Math.max(1, this.listStack.length);
    for (const child of node.children) { this.walk(child, style, insideInline, depth + 1); }
    this.flush(style.indent, style.align, style);
    this.pendingList = savedList;
    this.pendingListLevel = savedLevel;
  }

  private walkQuote(node: EpubXmlNode, style: EpubCssStyle, depth: number): void {
    this.flush(style.indent, style.align, style);
    const savedQuote = this.pendingQuote;
    this.pendingQuote = true;
    const savedList = this.pendingList;
    for (const child of node.children) { this.walk(child, style, false, depth + 1); }
    this.flush(style.indent, style.align, style);
    this.pendingQuote = savedQuote;
    this.pendingList = savedList;
  }

  /** Marks an image that is the only content of its spine page (cover or full-page plate). */
  private markCoverPage(start: number, end: number, firstPage: boolean): void {
    let only: TextParagraph | undefined = undefined;
    for (let index = start; index < end; index++) {
      const paragraph = this.document.paragraphs[index];
      if (!paragraph.image && paragraph.text.trim().length === 0) { continue; }
      if (only) { return; }
      only = paragraph;
    }
    if (!only || !only.image) { return; }
    if (firstPage || (this.coverPageImage.length > 0 && only.image === this.coverPageImage)) {
      only.cover = true;
    }
  }

  // ---------------------------------------------------------------- TOC, cover, metadata

  private static target(base: string, href: string): string {
    const path = EpubXml.path(base, href);
    const fragment = href.includes('#') ? decodeURIComponent(href.slice(href.indexOf('#') + 1)) : '';
    return fragment ? `${path}#${fragment}` : path;
  }

  private static async cover(packagePath: string, tree: EpubXmlNode, resources: EpubResource[],
    read: EpubReadText, has: EpubHasResource, images: Set<string>): Promise<string> {
    const candidates: string[] = [];
    for (const resource of resources.filter((item: EpubResource) => item.properties.includes('cover-image'))) {
      candidates.push(resource.path);
    }
    const coverId = tree.all('metadata')[0]?.all('meta')
      .find((node: EpubXmlNode) => node.attr('name') === 'cover')?.attr('content');
    const declared = resources.find((item: EpubResource) => item.id === coverId);
    if (declared) { candidates.push(declared.path); }
    for (const reference of tree.all('guide')[0]?.all('reference') ?? []) {
      if (reference.attr('type').toLowerCase().split(/\s+/).includes('cover')) {
        try { candidates.push(EpubXml.path(packagePath, reference.attr('href'))); } catch (_) { /* Optional malformed guide. */ }
      }
    }
    for (const candidate of candidates) {
      if (!has(candidate)) { continue; }
      if (images.has(candidate)) { return candidate; }
      const resource = resources.find((item: EpubResource) => item.path === candidate);
      if (!resource || !['application/xhtml+xml', 'text/html', 'image/svg+xml'].includes(resource.type)) { continue; }
      try {
        const page = EpubXml.parse(await read(candidate));
        for (const node of [...page.all('img'), ...page.all('image')]) {
          const path = EpubXml.path(candidate, node.attr('src') || node.attr('href') || node.attr('xlink:href'));
          if (images.has(path) && has(path)) { return path; }
        }
      } catch (_) { /* A broken optional cover must not block the book. */ }
    }
    return '';
  }

  private static navEntries(parent: EpubXmlNode, navPath: string, level: number, out: EpubTocEntry[]): void {
    for (const child of parent.children) {
      if (child.name === 'ol' || child.name === 'ul') {
        EpubDocument.navEntries(child, navPath, level, out);
        continue;
      }
      if (child.name !== 'li') { continue; }
      const anchor = child.children.find((entry: EpubXmlNode) => entry.name === 'a' && entry.attr('href').length > 0);
      const label = (anchor ? anchor.text : (child.children.find((entry: EpubXmlNode) => entry.name === 'span')?.text ?? '')).trim();
      if (label) {
        out.push(new EpubTocEntry(label, anchor ? EpubDocument.target(navPath, anchor.attr('href')) : '', level));
      }
      for (const nested of child.children) {
        if (nested.name === 'ol' || nested.name === 'ul') {
          EpubDocument.navEntries(nested, navPath, level + 1, out);
        }
      }
    }
  }

  private static ncxEntries(parent: EpubXmlNode, ncxPath: string, level: number, out: EpubTocEntry[]): void {
    for (const child of parent.children) {
      if (child.name === 'navpoint') {
        const label = child.children.find((entry: EpubXmlNode) => entry.name === 'navlabel');
        const content = child.children.find((entry: EpubXmlNode) => entry.name === 'content');
        const text = label?.text.trim() ?? '';
        const src = content?.attr('src') ?? '';
        if (text) {
          out.push(new EpubTocEntry(text, src ? EpubDocument.target(ncxPath, src) : '', level));
        }
        EpubDocument.ncxEntries(child, ncxPath, level + 1, out);
      } else if (child.name !== 'navlabel' && child.name !== 'content') {
        EpubDocument.ncxEntries(child, ncxPath, level, out);
      }
    }
  }

  /** EPUB3 `page-list` nav maps print page labels to spine document paths. */
  private static async pageList(resources: EpubResource[], read: EpubReadText): Promise<Map<string, string>> {
    const result = new Map<string, string>();
    const nav = resources.find((resource: EpubResource) => resource.properties.includes('nav'));
    if (!nav) { return result; }
    try {
      const tree = EpubXml.parse(await read(nav.path));
      const list = tree.all('nav').find((node: EpubXmlNode) =>
        (node.attr('epub:type') || node.attr('type')).split(/\s+/).includes('page-list'));
      if (!list) { return result; }
      const entries: EpubTocEntry[] = [];
      EpubDocument.navEntries(list, nav.path, 0, entries);
      for (const entry of entries) {
        const path = entry.target.split('#')[0];
        if (path && !result.has(path)) { result.set(path, entry.title.trim()); }
      }
    } catch (_error) { /* Optional page-list navigation. */ }
    return result;
  }

  private static async toc(resources: EpubResource[], spine: EpubXmlNode, read: EpubReadText): Promise<EpubTocEntry[]> {
    const nav = resources.find((resource: EpubResource) => resource.properties.includes('nav'));
    const ncx = resources.find((resource: EpubResource) => resource.id === spine.attr('toc')) ??
      resources.find((resource: EpubResource) => resource.type === 'application/x-dtbncx+xml');
    if (nav) {
      const tree = EpubXml.parse(await read(nav.path));
      const toc = tree.all('nav').find((node: EpubXmlNode) =>
        (node.attr('epub:type') || node.attr('type')).split(/\s+/).includes('toc') || node.attr('role') === 'doc-toc');
      if (toc) {
        const entries: EpubTocEntry[] = [];
        EpubDocument.navEntries(toc, nav.path, 0, entries);
        const valid = entries.filter((entry: EpubTocEntry) => entry.target.length > 0);
        if (valid.length > 0) { return valid; }
      }
    }
    if (ncx) {
      const tree = EpubXml.parse(await read(ncx.path));
      const entries: EpubTocEntry[] = [];
      EpubDocument.ncxEntries(tree, ncx.path, 0, entries);
      return entries.filter((entry: EpubTocEntry) => entry.target.length > 0);
    }
    return [];
  }

  private static plain(value: string, limit: number): string {
    return value.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, limit);
  }

  private static readMetadata(tree: EpubXmlNode, fixedLayout: boolean): EpubMetadata {
    const metadata = tree.all('metadata')[0];
    if (!metadata) {
      return { publisher: '', language: '', description: '', identifier: '', series: '', date: '', fixedLayout };
    }
    const first = (name: string): string => metadata.all(name)[0]?.text.trim() ?? '';
    const metas = metadata.all('meta');
    const series = metas.find((node: EpubXmlNode) => node.attr('property') === 'belongs-to-collection' ||
      node.attr('name') === 'calibre:series');
    const identifiers = metadata.all('identifier').map((node: EpubXmlNode) => node.text.trim());
    const isbn = identifiers.find((value: string) => /isbn/i.test(value)) ??
      metas.find((node: EpubXmlNode) => node.attr('scheme') === 'ISBN')?.text.trim() ?? identifiers[0] ?? '';
    return {
      publisher: first('publisher'),
      language: first('language'),
      description: EpubDocument.plain(first('description'), 800),
      identifier: isbn.replace(/^urn:isbn:/i, '').slice(0, 64),
      series: (series?.text.trim() ?? '').slice(0, 120),
      date: first('date').slice(0, 32),
      fixedLayout
    };
  }

  // ---------------------------------------------------------------- parse entry

  /** Reads a stylesheet and inlines local `@import` rules so the synchronous CSS parser sees them. */
  private static async cssText(read: EpubReadText, has: EpubHasResource, path: string, depth: number,
    visited: Set<string>): Promise<string> {
    if (depth > 4 || visited.has(path)) { return ''; }
    visited.add(path);
    const source = (await read(path)).slice(0, 2 * 1024 * 1024);
    const pattern: RegExp = /@import\s+(?:url\(\s*)?['"]?([^'")\s;]+)['"]?\s*\)?[^;]*;/gi;
    let result = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(source)) !== null) {
      result += source.slice(cursor, match.index);
      cursor = match.index + match[0].length;
      const href = match[1];
      if (/^[a-z][\w+.-]*:/i.test(href) || href.startsWith('//')) { continue; }
      try {
        const imported = EpubXml.path(path, href);
        if (has(imported)) { result += await EpubDocument.cssText(read, has, imported, depth + 1, visited); }
      } catch (_error) { /* Broken optional import must not discard the remaining stylesheet. */ }
    }
    return result + source.slice(cursor);
  }

  /** First EPUB pagebreak marker inside a fixed page, used to show the original print page label. */
  private static pageLabel(content: EpubXmlNode): string {
    const tags: string[] = ['div', 'span', 'a', 'p', 'aside', 'section', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'];
    for (const tag of tags) {
      for (const node of content.all(tag)) {
        const kind = `${node.attr('epub:type')} ${node.attr('role')}`.toLowerCase();
        if (!kind.includes('pagebreak')) { continue; }
        const label = (node.attr('title') || node.attr('aria-label') || node.text).trim().slice(0, 12);
        if (label) { return label; }
      }
    }
    return '';
  }

  /** Extracts the fixed-layout viewport (meta viewport, original-resolution, SVG viewBox, fallback). */
  private static pageSize(content: EpubXmlNode): number[] {
    for (const meta of content.all('meta')) {
      const name = (meta.attr('name') || meta.attr('property')).toLowerCase();
      const value = meta.attr('content');
      if (name === 'viewport' || name === 'original-resolution') {
        const width = /width\s*=\s*([0-9.]+)/i.exec(value) ?? /([0-9.]+)\s*x\s*[0-9.]+/i.exec(value);
        const height = /height\s*=\s*([0-9.]+)/i.exec(value) ?? /[0-9.]+\s*x\s*([0-9.]+)/i.exec(value);
        if (width && height) {
          const w = Number.parseFloat(width[1]);
          const h = Number.parseFloat(height[1]);
          if (w >= 100 && h >= 100 && w <= 20000 && h <= 20000) { return [Math.round(w), Math.round(h)]; }
        }
      }
    }
    const svg = content.all('svg')[0];
    if (svg) {
      const box = svg.attr('viewbox').split(/[\s,]+/).map((value: string) => Number.parseFloat(value));
      if (box.length === 4 && box[2] >= 100 && box[3] >= 100 && box[2] <= 20000 && box[3] <= 20000) {
        return [Math.round(box[2]), Math.round(box[3])];
      }
    }
    return [600, 800];
  }

  static async parse(read: EpubReadText, has: EpubHasResource): Promise<EpubPublication> {
    if ((await read('mimetype')).trim() !== 'application/epub+zip') { throw new Error('无法识别这份 EPUB 文件'); }
    const container = EpubXml.parse(await read('META-INF/container.xml'));
    const root = container.all('rootfile').find((node: EpubXmlNode) =>
      node.attr('media-type') === 'application/oebps-package+xml') ?? container.all('rootfile')[0];
    if (!root?.attr('full-path')) { throw new Error('这本书的文件已损坏，无法打开'); }
    const packagePath = EpubXml.path('', root.attr('full-path'));
    const tree = EpubXml.parse(await read(packagePath));
    const metadataNode = tree.all('metadata')[0];
    const manifest = tree.all('manifest')[0];
    const spine = tree.all('spine')[0];
    if (!metadataNode || !manifest || !spine) { throw new Error('这本书的文件已损坏，无法打开'); }
    const fixedLayout = metadataNode.all('meta').some((node: EpubXmlNode) =>
      node.attr('property') === 'rendition:layout' && node.text.trim() === 'pre-paginated');
    const resources = manifest.children.filter((node: EpubXmlNode) => node.name === 'item')
      .map((node: EpubXmlNode) => new EpubResource(node, packagePath));
    const resourceMap: Map<string, EpubResource> = new Map();
    for (const resource of resources) {
      if (!resource.id || resourceMap.has(resource.id)) { throw new Error('这本书的文件已损坏，无法打开'); }
      resourceMap.set(resource.id, resource);
    }
    const builder = new EpubDocument(has);
    builder.metadata = EpubDocument.readMetadata(tree, fixedLayout);
    for (const meta of metadataNode.all('meta')) {
      if (meta.attr('property') === 'rendition:spread') { builder.document.spreadMode = meta.text.trim().toLowerCase() || 'auto'; }
    }
    for (const resource of resources) {
      if (/^image\/(jpeg|png|gif|webp|bmp|svg\+xml)$/.test(resource.type)) { builder.imageResources.add(resource.path); }
    }
    const cssVisited: Set<string> = new Set();
    for (const resource of resources) {
      if (resource.type !== 'text/css' || !has(resource.path) || builder.faces.length >= 32) { continue; }
      try {
        const text = await EpubDocument.cssText(read, has, resource.path, 0, cssVisited);
        if (text) { builder.css.parse(text, resource.path, builder.faces); }
      } catch (_error) { /* One broken stylesheet must not block the book. */ }
    }
    const cover = await EpubDocument.cover(packagePath, tree, resources, read, has, builder.imageResources);
    builder.coverPageImage = cover;
    if (cover) { builder.images.add(cover); }
    let toc: EpubTocEntry[] = [];
    try { toc = await EpubDocument.toc(resources, spine, read); } catch (_error) { /* Optional TOC falls back to spine headings. */ }
    const pageLabels = await EpubDocument.pageList(resources, read);
    const fallback: TextChapter[] = [];
    const fileRanges: Map<string, number[]> = new Map();
    const visited: Set<string> = new Set();
    let pageNumber: number = 0;
    let encrypted: Set<string> = new Set();
    if (has('META-INF/encryption.xml')) {
      const encryption = EpubXml.parse(await read('META-INF/encryption.xml'));
      encrypted = new Set(encryption.all('cipherreference').map((node: EpubXmlNode) => EpubXml.path('', node.attr('uri'))));
    }
    for (const item of spine.children.filter((node: EpubXmlNode) => node.name === 'itemref' && node.attr('linear') !== 'no')) {
      const resource = resourceMap.get(item.attr('idref'));
      if (!resource) { throw new Error('这本书的文件已损坏，无法打开'); }
      if (encrypted.has(resource.path)) { throw new Error('暂不支持已加密保护的 EPUB 书籍'); }
      if (!['application/xhtml+xml', 'text/html'].includes(resource.type)) { throw new Error('这本书的格式暂不支持'); }
      if (visited.has(resource.path)) { continue; }
      visited.add(resource.path);
      const content = EpubXml.parse(await read(resource.path));
      const body = content.all('body')[0];
      if (!body) { throw new Error('这本书的文件已损坏，无法打开'); }
      builder.file = resource.path;
      builder.css = EpubCss.inherit(builder.css);
      for (const styleNode of content.all('style')) {
        try { builder.css.parse(styleNode.text, resource.path, builder.faces); } catch (_error) { /* ignore broken inline style */ }
      }
      builder.collectLinkTargets(body);
      const localTargets: Set<string> = new Set();
      for (const key of builder.noterefTargets) {
        if (key.startsWith(`${resource.path}#`)) { localTargets.add(key.slice(resource.path.length + 1)); }
      }
      builder.scanFootnotes(body, resource.path, localTargets, false);
      const start = builder.document.paragraphs.length;
      builder.anchors.set(resource.path, start);
      builder.linkTarget = '';
      builder.pendingLastSpace = true;
      builder.pendingList = undefined;
      builder.pendingListLevel = 0;
      builder.pendingQuote = false;
      builder.paragraphPre = false;
      builder.heading = false;
      builder.listStack = [];
      const baseStyle = new EpubCssStyle();
      builder.walk(body, baseStyle);
      builder.flush();
      let pageEnd = builder.document.paragraphs.length;
      if (fixedLayout && pageEnd === start) {
        // Text-less pre-paginated pages still need a stable paragraph anchor for progress and TOC jumps.
        builder.document.paragraphs.push(new TextParagraph(builder.offset, '', false, '', 0, true));
        builder.offset += 1;
        pageEnd = builder.document.paragraphs.length;
      }
      fileRanges.set(resource.path, [start, pageEnd]);
      builder.markCoverPage(start, pageEnd, pageNumber === 0);
      pageNumber++;
      const firstHeading = content.all('h1')[0] ?? content.all('h2')[0] ?? content.all('title')[0];
      const tocTitle = toc.find((entry: EpubTocEntry) => entry.target.split('#')[0] === resource.path)?.title;
      const chapterTitle = tocTitle || firstHeading?.text.trim() || '';
      if (fixedLayout) {
        const size = EpubDocument.pageSize(content);
        const props = item.attr('properties').split(/\s+/);
        const page: TextFixedPage = {
          path: resource.path, width: size[0], height: size[1], start, end: pageEnd,
          title: chapterTitle || `第 ${builder.document.fixedPages.length + 1} 页`
        };
        if (props.includes('page-spread-left')) { page.spread = 'left'; }
        else if (props.includes('page-spread-right')) { page.spread = 'right'; }
        else if (props.includes('page-spread-center')) { page.spread = 'center'; }
        const label = EpubDocument.pageLabel(content) || pageLabels.get(resource.path) || '';
        if (label) { page.label = label; }
        builder.document.fixedPages.push(page);
      }
      if (pageEnd > start) {
        fallback.push(new TextChapter(chapterTitle || `第 ${fallback.length + 1} 章`, start));
      }
    }
    if (builder.document.paragraphs.length === 0) {
      if (!fixedLayout) { throw new Error('这本书没有可阅读的内容'); }
      builder.document.paragraphs.push(new TextParagraph(0, '', false, '', undefined, true));
      for (const page of builder.document.fixedPages) { page.end = Math.max(page.end, 1); }
    }
    builder.resolveLinks();
    builder.buildChapters(toc, fallback, fileRanges);
    const fontFaces: EpubFontFace[] = [];
    const seenFaces: Set<string> = new Set();
    for (const face of builder.faces) {
      if (seenFaces.has(face.path) || !has(face.path) || fontFaces.length >= 16) { continue; }
      seenFaces.add(face.path);
      fontFaces.push(face);
    }
    return new EpubPublication(metadataNode.all('title')[0]?.text.trim() ?? '',
      metadataNode.all('creator').map((node: EpubXmlNode) => node.text.trim())
        .filter((name: string) => name.length > 0).join('、') || '未知作者',
      cover, builder.document, builder.offset, Array.from(builder.images), builder.metadata, fontFaces);
  }

  private resolveLinks(): void {
    for (const paragraph of this.document.paragraphs) {
      if (!paragraph.runs || paragraph.runs.length === 0) { continue; }
      for (const run of paragraph.runs) {
        const target = run.link ?? '';
        if (!target || target === 'external') { continue; }
        const note = this.footnoteIndex.get(target);
        if (note !== undefined) { run.link = `fn:${note}`; continue; }
        const anchor = this.anchors.get(target);
        if (anchor !== undefined) { run.link = `jump:${anchor}`; continue; }
        const fileAnchor = this.anchors.get(target.split('#')[0]);
        if (fileAnchor !== undefined) { run.link = `jump:${fileAnchor}`; continue; }
        run.link = undefined;
      }
    }
  }

  private buildChapters(toc: EpubTocEntry[], fallback: TextChapter[], fileRanges: Map<string, number[]>): void {
    const boundary: Map<number, string> = new Map();
    for (const entry of fallback) { boundary.set(entry.paragraphIndex, entry.title); }
    const tocIndexes: Set<number> = new Set();
    for (const entry of toc) {
      const index = this.anchors.get(entry.target);
      const range = fileRanges.get(entry.target.split('#')[0]);
      if (index !== undefined && range && index >= range[0] && index < range[1] && entry.title) {
        if (!tocIndexes.has(index)) {
          boundary.set(index, entry.title);
          tocIndexes.add(index);
        }
      }
    }
    const sorted = Array.from(boundary.keys()).sort((a: number, b: number) => a - b);
    const chapterStarts: Set<number> = new Set(sorted);
    for (const index of sorted) {
      this.document.chapters.push(new TextChapter(boundary.get(index) ?? '正文', index));
    }
    // Full navigation tree keeps every TOC level; boundary entries without a TOC row are merged in by position.
    const tree: TextChapter[] = [];
    const used: Set<number> = new Set();
    for (const entry of toc) {
      const index = this.anchors.get(entry.target);
      const range = fileRanges.get(entry.target.split('#')[0]);
      if (index === undefined || !range || index < range[0] || index >= range[1] || !entry.title) { continue; }
      tree.push(new TextChapter(entry.title, index, Math.max(0, entry.level)));
      used.add(index);
    }
    for (const index of sorted) {
      if (used.has(index)) { continue; }
      // Insert untitled-by-TOC boundaries at their reading position to keep the list ordered.
      let position = tree.length;
      for (let cursor = 0; cursor < tree.length; cursor++) {
        if (tree[cursor].paragraphIndex > index) { position = cursor; break; }
      }
      tree.splice(position, 0, new TextChapter(boundary.get(index) ?? '正文', index, 0));
    }
    for (const chapter of tree) { this.document.toc.push(chapter); }
    void chapterStarts;
  }
}

export class EpubPublication {
  readonly title: string;
  readonly author: string;
  readonly cover: string;
  readonly document: TextDocument;
  readonly characterCount: number;
  readonly images: string[];
  readonly metadata: EpubMetadata;
  readonly fontFaces: EpubFontFace[];
  constructor(title: string, author: string, cover: string, document: TextDocument, characterCount: number, images: string[],
    metadata: EpubMetadata = emptyEpubMetadata(), fontFaces: EpubFontFace[] = []) {
    this.title = title; this.author = author; this.cover = cover;
    this.document = document; this.characterCount = characterCount; this.images = images;
    this.metadata = metadata; this.fontFaces = fontFaces;
  }
}
