import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalFiles } from '../files/LocalFiles';
import { TextChapter, TextDocument, TextFixedPage, TextFontFace, TextFootnote, TextParagraph, TextParagraphExtra } from './TextDocument';

const FIELD: string = '\u001F';
const MAGIC: string = 'DKC5';

/**
 * Compact on-disk cache for a parsed book. Books are immutable private files, so a parsed
 * document stays valid for the life of the book; the cache only needs versioning by magic.
 * Keeping parsing in the worker and handing the main thread a small metadata record removes
 * the 16 MB taskpool serialization ceiling and makes re-opening a book a single file read.
 */
export class TextCache {
  static encode(document: TextDocument): string {
    const lines: string[] = [MAGIC];
    for (const chapter of document.chapters) {
      lines.push(`C${FIELD}${chapter.paragraphIndex}${FIELD}${chapter.level}${FIELD}${TextCache.clean(chapter.title)}`);
    }
    for (const entry of document.toc) {
      lines.push(`T${FIELD}${entry.paragraphIndex}${FIELD}${entry.level}${FIELD}${TextCache.clean(entry.title)}`);
    }
    for (const note of document.footnotes) {
      lines.push(`F${FIELD}${TextCache.clean(note.key)}${FIELD}${TextCache.clean(note.text)}`);
    }
    for (const face of document.embeddedFonts) {
      lines.push(`E${FIELD}${TextCache.clean(face.family)}${FIELD}${TextCache.clean(face.familyName)}${FIELD}${TextCache.clean(face.path)}` +
        `${FIELD}${face.weight ?? ''}${FIELD}${face.italic === true ? '1' : '0'}`);
    }
    if (document.spreadMode && document.spreadMode !== 'auto') {
      lines.push(`S${FIELD}${TextCache.clean(document.spreadMode)}`);
    }
    for (const page of document.fixedPages) {
      lines.push(`G${FIELD}${TextCache.clean(page.path)}${FIELD}${page.width}${FIELD}${page.height}` +
        `${FIELD}${page.start}${FIELD}${page.end}${FIELD}${TextCache.clean(page.title)}` +
        `${FIELD}${TextCache.clean(page.spread ?? '')}${FIELD}${TextCache.clean(page.label ?? '')}`);
    }
    for (const paragraph of document.paragraphs) {
      let flags: number = 0;
      if (paragraph.heading) { flags |= 1; }
      if (paragraph.image) { flags |= 2; }
      const indent = paragraph.indent === undefined ? '-' : String(paragraph.indent);
      lines.push(`P${FIELD}${paragraph.offset}${FIELD}${flags}${FIELD}${indent}${FIELD}` +
        `${paragraph.centered ? 1 : 0}${FIELD}${TextCache.clean(paragraph.image)}${FIELD}` +
        `${TextCache.clean(paragraph.text)}${FIELD}${TextCache.encodeExtra(paragraph)}`);
    }
    return lines.join('\n');
  }

  /** Extra paragraph structure is only serialized when present, keeping TXT caches small. */
  private static encodeExtra(paragraph: TextParagraph): string {
    const extra: TextParagraphExtra = {};
    let present = false;
    if (paragraph.runs && paragraph.runs.length > 0) { extra.runs = paragraph.runs; present = true; }
    if (paragraph.listLevel !== undefined) { extra.listLevel = paragraph.listLevel; present = true; }
    if (paragraph.listMarker !== undefined) { extra.listMarker = paragraph.listMarker; present = true; }
    if (paragraph.quote === true) { extra.quote = true; present = true; }
    if (paragraph.cells !== undefined) { extra.cells = paragraph.cells; present = true; }
    if (paragraph.tableHeader === true) { extra.tableHeader = true; present = true; }
    if (paragraph.rule === true) { extra.rule = true; present = true; }
    if (paragraph.pre === true) { extra.pre = true; present = true; }
    if (paragraph.align !== undefined) { extra.align = paragraph.align; present = true; }
    if (paragraph.lineHeight !== undefined) { extra.lineHeight = paragraph.lineHeight; present = true; }
    if (paragraph.leftInset !== undefined) { extra.leftInset = paragraph.leftInset; present = true; }
    if (paragraph.rightInset !== undefined) { extra.rightInset = paragraph.rightInset; present = true; }
    if (paragraph.marginTop !== undefined) { extra.marginTop = paragraph.marginTop; present = true; }
    if (paragraph.marginBottom !== undefined) { extra.marginBottom = paragraph.marginBottom; present = true; }
    if (paragraph.wordBreak !== undefined) { extra.wordBreak = paragraph.wordBreak; present = true; }
    if (paragraph.cover === true) { extra.cover = true; present = true; }
    return present ? TextCache.clean(JSON.stringify(extra)) : '';
  }

  private static decodeExtra(raw: string): TextParagraphExtra | undefined {
    if (!raw) { return undefined; }
    try {
      return JSON.parse(raw) as TextParagraphExtra;
    } catch (_error) {
      return undefined;
    }
  }

  private static clean(value: string): string {
    return value.replace(/[\n\r\u001F]/g, ' ');
  }

  static decode(raw: string): TextDocument | undefined {
    const lines: string[] = raw.split('\n');
    if (lines.length < 2 || lines[0] !== MAGIC) { return undefined; }
    const paragraphs: TextParagraph[] = [];
    const chapters: TextChapter[] = [];
    const toc: TextChapter[] = [];
    const footnotes: TextFootnote[] = [];
    const fonts: TextFontFace[] = [];
    const fixedPages: TextFixedPage[] = [];
    let spreadMode: string = 'auto';
    for (let index: number = 1; index < lines.length; index++) {
      const line: string = lines[index];
      if (!line) { continue; }
      const parts: string[] = line.split(FIELD);
      if (parts[0] === 'S' && parts.length >= 2) {
        spreadMode = parts[1] || 'auto';
      } else if (parts[0] === 'C' && parts.length >= 4) {
        const at = Number(parts[1]);
        const level = Number(parts[2]);
        if (Number.isFinite(at)) {
          chapters.push(new TextChapter(parts.slice(3).join(FIELD), Math.max(0, at), Number.isFinite(level) ? level : 0));
        }
      } else if (parts[0] === 'T' && parts.length >= 4) {
        const at = Number(parts[1]);
        const level = Number(parts[2]);
        if (Number.isFinite(at)) {
          toc.push(new TextChapter(parts.slice(3).join(FIELD), Math.max(0, at), Number.isFinite(level) ? level : 0));
        }
      } else if (parts[0] === 'F' && parts.length >= 3) {
        footnotes.push({ key: parts[1], text: parts.slice(2).join(FIELD) });
      } else if (parts[0] === 'E' && parts.length >= 4) {
        const weight = parts[4] === undefined || parts[4] === '' ? undefined : Number(parts[4]);
        fonts.push({ family: parts[1], familyName: parts[2], path: parts[3],
          weight: weight !== undefined && Number.isFinite(weight) ? weight : undefined,
          italic: parts[5] === '1' });
      } else if (parts[0] === 'G' && parts.length >= 7) {
        const width = Number(parts[2]);
        const height = Number(parts[3]);
        const start = Number(parts[4]);
        const end = Number(parts[5]);
        if (Number.isFinite(width) && width > 0 && Number.isFinite(height) && height > 0) {
          const page: TextFixedPage = { path: parts[1], width: width, height: height,
            start: Number.isFinite(start) ? Math.max(0, start) : 0,
            end: Number.isFinite(end) ? Math.max(0, end) : 0,
            title: parts.slice(6, 7).join(FIELD) };
          if (parts[7]) { page.spread = parts[7]; }
          if (parts[8]) { page.label = parts[8]; }
          fixedPages.push(page);
        }
      } else if (parts[0] === 'P' && parts.length >= 8) {
        const offset = Number(parts[1]);
        const flags = Number(parts[2]) || 0;
        const indentValue = parts[3] === '-' ? undefined : Number(parts[3]);
        const indent = indentValue !== undefined && Number.isFinite(indentValue) ? indentValue : undefined;
        paragraphs.push(new TextParagraph(Number.isFinite(offset) ? offset : 0, parts[6],
          (flags & 1) !== 0, parts[5], indent, parts[4] === '1', TextCache.decodeExtra(parts[7])));
      }
    }
    if (paragraphs.length === 0) { return undefined; }
    if (chapters.length === 0 || chapters[0].paragraphIndex !== 0) {
      chapters.unshift(new TextChapter('正文', 0));
    }
    return new TextDocument('', { paragraphs, chapters, toc: toc.length > 0 ? toc : undefined, footnotes, fonts,
      fixedPages: fixedPages.length > 0 ? fixedPages : undefined, spreadMode: spreadMode });
  }

  /** Reads one cached book on the calling thread; returns undefined for a missing/old cache. */
  static async read(path: string): Promise<TextDocument | undefined> {
    try {
      if (!fs.accessSync(path)) { return undefined; }
      return TextCache.decode(await fs.readText(path));
    } catch (_error) {
      return undefined;
    }
  }

  static async write(path: string, document: TextDocument): Promise<void> {
    const bytes = LocalFiles.encode(TextCache.encode(document));
    const temp = `${path}.tmp`;
    await LocalFiles.write(temp, bytes);
    await fs.rename(temp, path);
  }

  static async writeMeta(path: string, json: string): Promise<void> {
    // Write-then-rename so a killed process never leaves a truncated metadata file.
    const temp = `${path}.meta.tmp`;
    await LocalFiles.write(temp, LocalFiles.encode(json));
    await fs.rename(temp, `${path}.meta`);
  }

  static async readMeta(path: string): Promise<string> {
    try {
      if (!fs.accessSync(`${path}.meta`)) { return ''; }
      return await fs.readText(`${path}.meta`);
    } catch (_error) {
      return '';
    }
  }
}
