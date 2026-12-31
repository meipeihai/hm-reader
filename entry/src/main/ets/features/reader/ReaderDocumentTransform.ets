import { ReplaceRulesStore } from '../../core/content/ReplaceRulesStore';
import { TextDocument, TextParagraph, TextParagraphExtra, TextRun } from '../../core/library/TextDocument';

/**
 * Applies user replace rules to plain text while preserving EPUB structure: inline runs stay
 * intact when the text is unchanged, and tables/cells/footnotes/TOC/fonts survive every pass.
 */
export class ReaderDocumentTransform {
  private static extraOf(item: TextParagraph, runs: TextRun[] | undefined): TextParagraphExtra {
    const extra: TextParagraphExtra = {};
    if (runs !== undefined) { extra.runs = runs; }
    if (item.listLevel !== undefined) { extra.listLevel = item.listLevel; }
    if (item.listMarker !== undefined) { extra.listMarker = item.listMarker; }
    if (item.quote === true) { extra.quote = true; }
    if (item.cells !== undefined) { extra.cells = item.cells; }
    if (item.tableHeader === true) { extra.tableHeader = true; }
    if (item.rule === true) { extra.rule = true; }
    if (item.pre === true) { extra.pre = true; }
    if (item.align !== undefined) { extra.align = item.align; }
    if (item.lineHeight !== undefined) { extra.lineHeight = item.lineHeight; }
    if (item.leftInset !== undefined) { extra.leftInset = item.leftInset; }
    if (item.rightInset !== undefined) { extra.rightInset = item.rightInset; }
    if (item.marginTop !== undefined) { extra.marginTop = item.marginTop; }
    if (item.marginBottom !== undefined) { extra.marginBottom = item.marginBottom; }
    if (item.wordBreak !== undefined) { extra.wordBreak = item.wordBreak; }
    if (item.cover === true) { extra.cover = true; }
    return extra;
  }

  static apply(document: TextDocument, rules: ReplaceRulesStore): TextDocument {
    if (rules.enabledCount === 0) { return document; }
    const paragraphs: TextParagraph[] = [];
    for (const item of document.paragraphs) {
      if (item.image || (item.cells !== undefined && item.cells.length > 0) || item.rule === true) {
        paragraphs.push(new TextParagraph(item.offset, item.text, item.heading, item.image, item.indent, item.centered,
          ReaderDocumentTransform.extraOf(item, item.runs && item.runs.length > 0 ? item.runs : undefined)));
        continue;
      }
      const text = rules.apply(item.text);
      if (text === item.text) {
        paragraphs.push(new TextParagraph(item.offset, item.text, item.heading, item.image, item.indent, item.centered,
          ReaderDocumentTransform.extraOf(item, item.runs && item.runs.length > 0 ? item.runs : undefined)));
        continue;
      }
      // Rewritten text no longer matches the original inline runs, so it degrades to a plain paragraph.
      paragraphs.push(new TextParagraph(item.offset, text, item.heading, item.image, item.indent, item.centered,
        ReaderDocumentTransform.extraOf(item, undefined)));
    }
    return TextDocument.restore({
      paragraphs,
      chapters: document.chapters,
      toc: document.toc,
      footnotes: document.footnotes,
      fonts: document.embeddedFonts,
      fixedPages: document.fixedPages
    });
  }
}
