import { TextDocument } from './TextDocument';

/**
 * Detects comic/photo books whose pages are full-page pictures with little running text.
 * Such books read better as a continuous image strip than as reflowed paragraphs.
 */
export class ReaderImageBook {
  static isImageHeavy(document: TextDocument | undefined): boolean {
    if (!document) { return false; }
    let images = 0;
    let blocks = 0;
    let textChars = 0;
    for (const paragraph of document.paragraphs) {
      if (paragraph.image) { images++; blocks++; continue; }
      const length = paragraph.text.trim().length;
      if (length === 0) { continue; }
      blocks++;
      textChars += length;
    }
    // A cover-only book, or illustrated novels with long chapters, stays in normal reflow mode.
    return images >= 3 && blocks >= 4 && images * 10 >= blocks * 6 && textChars <= images * 140;
  }
}
