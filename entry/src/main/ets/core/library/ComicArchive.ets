import { TextDocument, TextParagraph } from './TextDocument';

/** CBZ comic archives: pick page images in natural order and turn them into an image-strip document. */
export class ComicArchive {
  static isComic(name: string): boolean {
    return /\.cbz$/i.test(name);
  }

  static isImageEntry(name: string): boolean {
    if (!/\.(jpe?g|png|gif|webp|bmp|avif)$/i.test(name)) { return false; }
    const lower = name.toLowerCase();
    if (lower.startsWith('__macosx/') || lower.includes('/._') || lower.startsWith('.')) { return false; }
    return true;
  }

  /** Natural order so page 2 sorts before page 10. */
  static sortNames(names: string[]): string[] {
    return names.slice().sort((a: string, b: string) => {
      const split = (value: string): string[] => value.toLowerCase().split(/(\d+)/);
      const left = split(a);
      const right = split(b);
      const count = Math.min(left.length, right.length);
      for (let i = 0; i < count; i++) {
        if (left[i] === right[i]) { continue; }
        const leftNumber = /^\d+$/.test(left[i]);
        const rightNumber = /^\d+$/.test(right[i]);
        if (leftNumber && rightNumber) {
          const diff = Number(left[i]) - Number(right[i]);
          if (diff !== 0) { return diff; }
        }
        return left[i] < right[i] ? -1 : 1;
      }
      return left.length - right.length;
    });
  }

  static imageEntries(names: string[]): string[] {
    const images: string[] = [];
    for (const name of names) {
      if (ComicArchive.isImageEntry(name)) { images.push(name); }
    }
    return ComicArchive.sortNames(images);
  }

  static titleFromName(name: string): string {
    const base = name.replace(/^.*[\\/]/, '').replace(/\.cbz$/i, '').trim();
    return base || '未命名漫画';
  }

  /** One paragraph per extracted page; each page lives in app-private storage as a file URI. */
  static buildDocument(pageUris: string[]): TextDocument {
    // The empty document already carries a single 正文 chapter from the text constructor.
    const document = new TextDocument('');
    for (let index = 0; index < pageUris.length; index++) {
      document.paragraphs.push(new TextParagraph(index, '', false, pageUris[index]));
    }
    return document;
  }
}
