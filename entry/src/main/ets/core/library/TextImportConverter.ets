/** Converts Markdown / HTML side-loaded files into the plain-text pipeline the shelf imports. */
export class TextImportConverter {
  static isConvertible(name: string): boolean {
    return /\.(md|markdown|html|htm)$/i.test(name);
  }

  static isMarkdown(name: string): boolean {
    return /\.(md|markdown)$/i.test(name);
  }

  static toPlainText(name: string, raw: string): string {
    return TextImportConverter.isMarkdown(name) ? TextImportConverter.fromMarkdown(raw) : TextImportConverter.fromHtml(raw);
  }

  private static decodeEntities(text: string): string {
    return text
      .replace(/&nbsp;/gi, ' ')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;|&apos;/gi, '\'')
      .replace(/&#x([0-9a-f]+);/gi, (match: string, hex: string): string => {
        const code = parseInt(hex, 16);
        return Number.isFinite(code) && code > 0 && code < 0x110000 ? String.fromCodePoint(code) : match;
      })
      .replace(/&#(\d+);/g, (match: string, digits: string): string => {
        const code = parseInt(digits, 10);
        return Number.isFinite(code) && code > 0 && code < 0x110000 ? String.fromCodePoint(code) : match;
      })
      .replace(/&amp;/gi, '&');
  }

  private static tidy(text: string): string {
    const lines = text.replace(/\r\n?/g, '\n').split('\n').map((line: string) => line.replace(/[ \t]+$/g, ''));
    const out: string[] = [];
    let blank = 0;
    for (const line of lines) {
      if (line.trim().length === 0) {
        blank++;
        if (blank <= 1) { out.push(''); }
        continue;
      }
      blank = 0;
      out.push(line);
    }
    return out.join('\n').trim();
  }

  static fromMarkdown(raw: string): string {
    const lines = raw.replace(/\r\n?/g, '\n').split('\n');
    const out: string[] = [];
    let inFence = false;
    for (const line of lines) {
      if (/^\s*(```|~~~)/.test(line)) { inFence = !inFence; continue; }
      if (inFence) { out.push(line); continue; }
      if (/^\s*([-*_])\s*\1\s*\1[\s\-*_]*$/.test(line)) { out.push(''); continue; }
      let text = line
        .replace(/^\s{0,3}#{1,6}\s+/, '')
        .replace(/\s+#+\s*$/, '')
        .replace(/^\s{0,3}>\s?/, '')
        .replace(/^\s*([-*+]|\d+[.)])\s+/, '')
        .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
        .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
        .replace(/`{1,3}([^`]*)`{1,3}/g, '$1')
        .replace(/~~([^~]+)~~/g, '$1')
        .replace(/(\*\*|__)(.*?)\1/g, '$2')
        .replace(/(\*|_)(?=\S)([^*_]+?)(?<=\S)\1/g, '$2')
        .replace(/^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/, '')
        .replace(/\s*\|\s*/g, ' ');
      out.push(TextImportConverter.decodeEntities(text));
    }
    return TextImportConverter.tidy(out.join('\n'));
  }

  static fromHtml(raw: string): string {
    const text = raw
      .replace(/<!--[\s\S]*?-->/g, '')
      .replace(/<head[\s\S]*?<\/head>/gi, '')
      .replace(/<(script|style|noscript|template)[\s\S]*?<\/\1>/gi, '')
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/(p|div|section|article|li|tr|h[1-6]|blockquote|pre|table)>/gi, '\n')
      .replace(/(?=<(?:p|div|section|article|li|tr|h[1-6]|blockquote|pre|table)[\s>])/gi, '\n')
      .replace(/<\/t[dh]>/gi, '\t')
      .replace(/<[^>]+>/g, '');
    return TextImportConverter.tidy(TextImportConverter.decodeEntities(text).replace(/\t+/g, ' '));
  }
}
