import { TextDocument } from '../../core/library/TextDocument';

/**
 * Single tap target for rich-text links in both paged and scrolling surfaces.
 * Runs carry compact link tokens: `fn:<footnoteIndex>`, `jump:<paragraphIndex>`, `external`.
 */
@ObservedV2
export class ReaderLinkStore {
  private static instance: ReaderLinkStore | undefined = undefined;
  @Trace token: string = '';

  static get shared(): ReaderLinkStore {
    if (!ReaderLinkStore.instance) { ReaderLinkStore.instance = new ReaderLinkStore(); }
    return ReaderLinkStore.instance;
  }

  activate(token: string): void {
    if (!token) { return; }
    this.token = token;
  }

  clear(): void { this.token = ''; }

  /** Resolves a token against the open document for the overlay that presents it. */
  static footnoteText(document: TextDocument | undefined, token: string): string {
    const index = Number(token.slice(3));
    if (!document || !Number.isFinite(index)) { return '未找到脚注内容'; }
    const note = document.footnotes[Math.floor(index)];
    return note ? note.text : '未找到脚注内容';
  }
}
