import { util } from '@kit.ArkTS';

/** Inline run produced by EPUB markup (bold, italic, links, inline images). */
export interface TextRun {
  text: string;
  bold?: boolean;
  italic?: boolean;
  underline?: boolean;
  sup?: boolean;
  sub?: boolean;
  /** Relative font-size multiplier, 1 by default. */
  scale?: number;
  /** CSS letter-spacing relative to font size (em). */
  letterSpacing?: number;
  /** Requested CSS font-family (matched against embedded faces at render time). */
  fontFamily?: string;
  /** '' | 'fn:<index>' | 'jump:<paragraphIndex>' | 'external:<url>' */
  link?: string;
  /** Resource path for an inline image run; text is U+FFFC. */
  image?: string;
}

/** Embedded EPUB typeface extracted to app storage; `family` is the CSS name, `familyName` the registered name. */
export interface TextFontFace {
  family: string;
  familyName: string;
  path: string;
  /** CSS font-weight of this face; undefined means normal (400). */
  weight?: number;
  /** CSS font-style italic/oblique. */
  italic?: boolean;
}

export interface TextFootnote {
  /** Canonical target such as `OPS/text/one.xhtml#fn1`; also the run link `fn:<index>` index. */
  key: string;
  text: string;
}

export interface TextParagraphExtra {
  runs?: TextRun[];
  listLevel?: number;
  listMarker?: string;
  quote?: boolean;
  cells?: string[];
  tableHeader?: boolean;
  rule?: boolean;
  pre?: boolean;
  /** Explicit CSS alignment: left | center | right | justify. */
  align?: string;
  /** CSS line-height multiplier; undefined keeps the reader setting. */
  lineHeight?: number;
  /** CSS box spacing in em applied by the reflow renderer. */
  leftInset?: number;
  rightInset?: number;
  marginTop?: number;
  marginBottom?: number;
  /** 'break-all' | 'break-word' when CSS requests aggressive wrapping. */
  wordBreak?: string;
  /** Sole image on a cover page: rendered full-page, contained and vertically centred. */
  cover?: boolean;
}

/** One fixed-layout spine page rendered by the Web surface; widths are CSS px from its viewport. */
export interface TextFixedPage {
  path: string;
  width: number;
  height: number;
  start: number;
  end: number;
  title: string;
  /** OPF page-spread hint: 'left' | 'right' | 'center' when the book declares one. */
  spread?: string;
  /** Original print page label parsed from a pagebreak marker, when present. */
  label?: string;
}

export interface TextParagraphSnapshot extends TextParagraphExtra {
  offset: number; text: string; heading: boolean; image: string;
  /** 0 = force no first-line indent, 2 = force 2-character indent, undefined = follow reader default. */
  indent?: number;
  /** Centered verse/title lines must not be stretched to both edges. */
  centered?: boolean;
}
export interface TextChapterSnapshot { title: string; paragraphIndex: number; level?: number; }
export interface TextDocumentSnapshot {
  paragraphs: TextParagraphSnapshot[]; chapters: TextChapterSnapshot[];
  toc?: TextChapterSnapshot[]; footnotes?: TextFootnote[]; fonts?: TextFontFace[];
  fixedPages?: TextFixedPage[];
  /** OPF rendition:spread: 'auto' | 'none' | 'landscape' | 'both'. */
  spreadMode?: string;
}

export class DecodedText {
  readonly text: string;
  readonly encoding: string;
  constructor(text: string, encoding: string) { this.text = text; this.encoding = encoding; }
}

export class TextParagraph implements TextParagraphSnapshot {
  readonly offset: number;
  readonly text: string;
  readonly heading: boolean;
  readonly image: string;
  readonly indent?: number;
  readonly centered?: boolean;
  runs: TextRun[] = [];
  listLevel?: number;
  listMarker?: string;
  quote?: boolean;
  cells?: string[];
  tableHeader?: boolean;
  rule?: boolean;
  pre?: boolean;
  align?: string;
  lineHeight?: number;
  leftInset?: number;
  rightInset?: number;
  marginTop?: number;
  marginBottom?: number;
  wordBreak?: string;
  cover?: boolean;
  constructor(offset: number, text: string, heading: boolean = false, image: string = '',
    indent?: number, centered?: boolean, extra?: TextParagraphExtra) {
    this.offset = offset; this.text = text; this.heading = heading; this.image = image;
    this.indent = indent; this.centered = centered;
    if (extra) {
      this.runs = extra.runs ?? [];
      this.listLevel = extra.listLevel; this.listMarker = extra.listMarker; this.quote = extra.quote;
      this.cells = extra.cells; this.tableHeader = extra.tableHeader; this.rule = extra.rule; this.pre = extra.pre;
      this.align = extra.align; this.lineHeight = extra.lineHeight;
      this.leftInset = extra.leftInset; this.rightInset = extra.rightInset;
      this.marginTop = extra.marginTop; this.marginBottom = extra.marginBottom; this.wordBreak = extra.wordBreak;
      this.cover = extra.cover;
    }
  }
}

export class TextChapter implements TextChapterSnapshot {
  readonly title: string;
  readonly paragraphIndex: number;
  readonly level: number;
  constructor(title: string, paragraphIndex: number, level: number = 0) {
    this.title = title; this.paragraphIndex = paragraphIndex; this.level = level;
  }
}

/** Text decoding and indexes share the same normalized character offsets across launches. */
export class TextDocument {
  readonly paragraphs: TextParagraph[] = [];
  readonly chapters: TextChapter[] = [];
  /** Full navigation tree (EPUB nested TOC); chapters stay a strictly increasing boundary list. */
  readonly toc: TextChapter[] = [];
  readonly footnotes: TextFootnote[] = [];
  readonly embeddedFonts: TextFontFace[] = [];
  /** Non-empty only for fixed-layout EPUBs; each entry is one pre-paginated spine page. */
  readonly fixedPages: TextFixedPage[] = [];
  /** Fixed-layout spread preference from the package document. */
  spreadMode: string = 'auto';
  private static readonly virtualChapterThreshold: number = 24000;
  private static readonly virtualChapterStride: number = 12000;
  private static readonly chapterPattern: RegExp = /^(第[零〇一二三四五六七八九十百千万两0-9]+[章节卷回部篇].{0,60}|(?:chapter|卷)[\s\d一二三四五六七八九十]+.{0,60}|序章|序言|前言|楔子|后记|尾声)$/i;
  static isHeading(text: string): boolean { return TextDocument.chapterPattern.test(text.trim()); }

  constructor(text: string, snapshot?: TextDocumentSnapshot) {
    if (snapshot) {
      this.paragraphs = snapshot.paragraphs as TextParagraph[];
      // Keep snapshot-owned arrays (plain snapshots from workers stay zero-copy).
      this.chapters = snapshot.chapters as TextChapter[];
      this.toc = (snapshot.toc ?? snapshot.chapters) as TextChapter[];
      this.footnotes = snapshot.footnotes ?? [];
      this.embeddedFonts = snapshot.fonts ?? [];
      this.fixedPages = snapshot.fixedPages ?? [];
      this.spreadMode = snapshot.spreadMode ?? 'auto';
      return;
    }
    let offset: number = 0;
    for (const line of text.split('\n')) {
      const trimmed: string = line.trim();
      if (trimmed.length > 0) {
        const heading: boolean = TextDocument.isHeading(trimmed);
        if (heading) {
          this.chapters.push(new TextChapter(trimmed, this.paragraphs.length));
        }
        // Bound each List item so long, unbroken TXT lines do not create giant layout nodes.
        let start: number = 0;
        while (start < line.length) {
          let end: number = Math.min(start + 400, line.length);
          if (end < line.length && line.charCodeAt(end - 1) >= 0xD800 && line.charCodeAt(end - 1) <= 0xDBFF) {
            end--;
          }
          this.paragraphs.push(new TextParagraph(offset + start, line.slice(start, end), heading && start === 0));
          start = end;
        }
      }
      offset += line.length + 1;
    }
    if (this.chapters.length === 0) {
      this.buildFallbackChapters(text.length);
    } else if (this.chapters[0].paragraphIndex !== 0) {
      this.chapters.unshift(new TextChapter('正文', 0));
    }
    for (const chapter of this.chapters) { this.toc.push(chapter); }
  }

  private buildFallbackChapters(totalLength: number): void {
    if (totalLength <= TextDocument.virtualChapterThreshold || this.paragraphs.length <= 1) {
      this.chapters.push(new TextChapter('正文', 0));
      return;
    }
    let sectionIndex: number = 1;
    let nextCutOffset: number = TextDocument.virtualChapterStride;
    this.chapters.push(new TextChapter(`正文 ${sectionIndex}`, 0));
    for (let i: number = 1; i < this.paragraphs.length; i++) {
      const paraOffset: number = this.paragraphs[i].offset;
      if (paraOffset >= nextCutOffset) {
        sectionIndex++;
        this.chapters.push(new TextChapter(`正文 ${sectionIndex}`, i));
        nextCutOffset = paraOffset + TextDocument.virtualChapterStride;
      }
    }
  }

  snapshot(): TextDocumentSnapshot {
    return {
      paragraphs: this.paragraphs.map((p: TextParagraph): TextParagraphSnapshot => ({
        offset: p.offset, text: p.text, heading: p.heading, image: p.image, indent: p.indent, centered: p.centered,
        runs: p.runs ?? [], listLevel: p.listLevel, listMarker: p.listMarker, quote: p.quote,
        cells: p.cells, tableHeader: p.tableHeader, rule: p.rule, pre: p.pre, align: p.align,
        lineHeight: p.lineHeight, leftInset: p.leftInset, rightInset: p.rightInset,
        marginTop: p.marginTop, marginBottom: p.marginBottom, wordBreak: p.wordBreak, cover: p.cover
      })),
      chapters: this.chapters.map((c: TextChapter): TextChapterSnapshot => ({
        title: c.title, paragraphIndex: c.paragraphIndex, level: c.level
      })),
      toc: this.toc.map((c: TextChapter): TextChapterSnapshot => ({
        title: c.title, paragraphIndex: c.paragraphIndex, level: c.level
      })),
      footnotes: this.footnotes,
      fonts: this.embeddedFonts,
      fixedPages: this.fixedPages,
      spreadMode: this.spreadMode
    };
  }

  static restore(snapshot: TextDocumentSnapshot): TextDocument { return new TextDocument('', snapshot); }

  paragraphAt(offset: number): number {
    let low: number = 0;
    let high: number = this.paragraphs.length - 1;
    while (low < high) {
      const middle: number = Math.ceil((low + high) / 2);
      if (this.paragraphs[middle].offset <= offset) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }

  static decode(buffer: ArrayBuffer): DecodedText {
    const bytes: Uint8Array = new Uint8Array(buffer);
    let encoding: string = 'utf-8';
    let text: string;
    if (bytes[0] === 0xFF && bytes[1] === 0xFE) {
      encoding = 'utf-16le';
    } else if (bytes[0] === 0xFE && bytes[1] === 0xFF) {
      encoding = 'utf-16be';
    }
    try {
      text = util.TextDecoder.create(encoding, { fatal: true }).decodeToString(bytes);
    } catch (_error) {
      if (encoding !== 'utf-8') {
        throw new Error('无法识别文件编码，请另存为 UTF-8 格式后重试');
      }
      encoding = 'gb18030';
      text = util.TextDecoder.create(encoding, { fatal: true }).decodeToString(bytes);
    }
    text = text.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n');
    if (text.includes('\u0000') || /[\u0001-\u0008\u000E-\u001F]/.test(text)) {
      throw new Error('这不是有效的 TXT 文本文件');
    }
    if (text.trim().length === 0) {
      throw new Error('文件里没有内容，请重新选择');
    }
    return new DecodedText(text, encoding);
  }
}
