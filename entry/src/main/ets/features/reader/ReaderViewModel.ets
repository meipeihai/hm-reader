import { BookItem } from '../../core/library/BookItem';
import { LibraryStore } from '../../core/library/LibraryStore';
import { ReaderMode } from '../../core/library/ReaderMode';
import { TextChapter } from '../../core/library/TextDocument';
import { ReaderLayout, ReaderLayoutField } from '../../core/library/ReaderLayout';
import { ReaderMarginFit } from '../../core/library/ReaderMarginFit';
import { ReaderImageBook } from '../../core/library/ReaderImageBook';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { ParagraphSource, ReaderSession } from './ReaderSession';

export class ChapterSource implements IDataSource {
  private chapters: TextChapter[];
  constructor(chapters: TextChapter[] = []) { this.chapters = chapters; }
  totalCount(): number { return this.chapters.length; }
  getData(index: number): TextChapter { return this.chapters[index]; }
  registerDataChangeListener(_listener: DataChangeListener): void {}
  unregisterDataChangeListener(_listener: DataChangeListener): void {}
}

@ObservedV2
export class ReaderViewModel extends ReaderSession {
  marginStatsRevision: number = -1;
  marginTotal: number = 0;
  marginImages: number = 0;
  @Trace book: BookItem | undefined = undefined;
  @Trace chapters: ChapterSource = new ChapterSource();
  /** Comic/picture book whose scroll mode renders a continuous image strip. */
  @Trace imageBookMode: boolean = false;
  private loadRevision: number = 0;

  protected override layoutScope(): string {
    return this.book?.id ?? '';
  }

  /** True when the imported book is a pre-paginated fixed-layout EPUB. */
  fixedLayout(): boolean {
    return (this.document?.fixedPages.length ?? 0) > 0;
  }

  /** OPF rendition:spread=none asks readers to show one fixed page at a time. */
  spreadDisabled(): boolean {
    return this.document?.spreadMode === 'none';
  }

  /** Original print page label (pagebreak / page-list) for the current fixed page, if any. */
  originalPageLabel(): string {
    const pages = this.document?.fixedPages ?? [];
    const index = this.fixedPageIndex(this.readOffset);
    return pages[index]?.label ?? '';
  }

  private fixedPageIndex(offset: number): number {
    const document = this.document;
    const pages = document?.fixedPages ?? [];
    if (!document || pages.length === 0) { return 0; }
    const paragraph = document.paragraphAt(offset);
    for (let index = 0; index < pages.length; index++) {
      if (paragraph >= pages[index].start && paragraph < pages[index].end) { return index; }
    }
    let found = 0;
    for (let index = 0; index < pages.length; index++) {
      if (pages[index].start <= paragraph) { found = index; }
    }
    return found;
  }

  /**
   * Fits margins to the current window for books that have no saved per-book layout:
   * wider screens get calmer gutters, tall screens balance the top/bottom insets, and
   * image-heavy books trade a little gutter for larger plates. Manual per-book changes
   * always win because a saved book layout disables this pass.
   */
  applyAutoMargins(): void {
    const book = this.book;
    const document = this.document;
    if (!book || !document || document.fixedPages.length > 0) { return; }
    if (LibraryStore.shared.bookLayout(book.id) !== undefined) { return; }
    const width = ResponsiveLayout.windowWidth;
    const height = ResponsiveLayout.windowHeight;
    if (width <= 0 || height <= 0) { return; }
    if (this.marginStatsRevision !== this.documentRevision) {
      let images = 0;
      let total = 0;
      for (const paragraph of document.paragraphs) {
        if (!paragraph.image && paragraph.text.trim().length === 0) { continue; }
        total++;
        if (paragraph.image) { images++; }
      }
      this.marginStatsRevision = this.documentRevision;
      this.marginTotal = total;
      this.marginImages = images;
    }
    const fit = ReaderMarginFit.fit(width, height, ResponsiveLayout.topAvoidVp, ResponsiveLayout.safeBottomVp,
      this.marginTotal >= 8 && this.marginImages >= 4 && this.marginImages * 4 >= this.marginTotal);
    const layout = this.layout;
    if (layout.horizontalMargin === fit.horizontal && layout.topMargin === fit.top &&
      layout.bottomMargin === fit.bottom) { return; }
    layout.set(ReaderLayoutField.HorizontalMargin, fit.horizontal);
    layout.set(ReaderLayoutField.TopMargin, fit.top);
    layout.set(ReaderLayoutField.BottomMargin, fit.bottom);
    this.layoutRevision++;
  }

  override async resetLayout(): Promise<void> {
    await super.resetLayout();
    const book = this.book;
    if (!book) { return; }
    await LibraryStore.shared.removeBookLayout(book.id);
    this.applyAutoMargins();
  }

  /** Full nested TOC for the chapter sheet; falls back to boundary chapters for TXT. */
  chaptersForList(): TextChapter[] {
    const document = this.document;
    if (!document) { return []; }
    return document.toc.length > 0 ? document.toc : document.chapters;
  }

  currentChapterStart(): number {
    const chapters = this.document?.chapters ?? [];
    if (chapters.length === 0) { return 0; }
    const index = Math.max(0, Math.min(this.chapterIndex, chapters.length - 1));
    return chapters[index].paragraphIndex;
  }

  async load(id: string): Promise<void> {
    const started = Date.now();
    this.loading = true;
    const revision = ++this.loadRevision;
    try {
      this.book = LibraryStore.shared.find(id);
      if (!this.book) {
        throw new Error('找不到这本书，请返回重新导入');
      }
      const rawDocument = await LibraryStore.shared.readBook(id);
      if (revision !== this.loadRevision) { return; }
      const document = this.documentTransform ? this.documentTransform(rawDocument) : rawDocument;
      this.document = document;
      this.imageBookMode = !this.fixedLayout() && ReaderImageBook.isImageHeavy(document);
      this.documentRevision++;
      this.initialIndex = document.paragraphAt(this.book.readOffset);
      this.readOffset = this.book.readOffset;
      this.lastScrollTurnOffset = this.book.readOffset;
      this.paragraphIndex = this.initialIndex;
      this.paragraphs = new ParagraphSource(document.paragraphs);
      this.chapters = new ChapterSource(document.chapters);
      const bookLayout: ReaderLayout | undefined = LibraryStore.shared.bookLayout(id);
      this.layout = bookLayout ?? ReaderLayout.restore(LibraryStore.shared.readerLayout.serialize(), false);
      this.applyAutoMargins();
      this.layoutRevision++;
      this.prepareScrollRestore(this.initialIndex);
      this.updateProgress();
    } catch (error) {
      if (revision !== this.loadRevision) { return; }
      this.error = (error as Error).message || '无法打开这本书，请重新导入';
    } finally {
      if (revision === this.loadRevision) {
        this.loading = false;
        console.info(`[DuskGlow] open-book ready ${this.book?.fileName ?? id}: ${Date.now() - started}ms`);
      }
    }
  }

  protected override updateChapterLabel(): void {
    if (!this.document) { return; }
    for (let index: number = 0; index < this.document.chapters.length; index++) {
      const chapter: TextChapter = this.document.chapters[index];
      if (chapter.paragraphIndex > this.paragraphIndex) { break; }
      this.chapterTitle = chapter.title;
      this.chapterIndex = index;
    }
  }

  protected override calculatePercentage(): number {
    if (!this.book) { return 0; }
    const pages = this.document?.fixedPages ?? [];
    if (pages.length > 0) {
      const index = this.fixedPageIndex(this.readOffset);
      if (this.finished || index >= pages.length - 1) { return 100; }
      return Math.max(1, Math.min(99, Math.round((index + 1) / pages.length * 100)));
    }
    return this.finished ? 100 : Math.min(99, Math.round(this.readOffset / this.book.characterCount * 100));
  }

  override seekPercentage(value: number): void {
    if (!this.book) { return; }
    const percent = Math.max(0, Math.min(100, value));
    const pages = this.document?.fixedPages ?? [];
    if (pages.length > 0) {
      const index = percent >= 100 ? pages.length - 1 :
        Math.min(pages.length - 1, Math.max(0, Math.ceil(percent / 100 * pages.length) - 1));
      const start = pages[index].start;
      this.seek(this.document?.paragraphs[start]?.offset ?? 0, percent >= 100);
      return;
    }
    this.seek(this.book.characterCount * percent / 100, percent >= 100);
  }

  override async savePosition(): Promise<void> {
    if (!this.book || !this.document) { return; }
    try {
      await LibraryStore.shared.savePosition(this.book.id, this.readOffset, this.finished);
      this.saveError = '';
    } catch (_error) {
      this.saveError = '阅读进度保存失败，请检查存储空间';
    }
  }

  override dispose(): Promise<void> {
    this.loadRevision++;
    return super.dispose();
  }
}
