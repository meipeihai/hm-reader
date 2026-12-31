import { LibraryStore } from '../../core/library/LibraryStore';
import { LibraryHit, searchLibrary } from '../../core/library/LibrarySearch';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { AppPage } from '../../core/widgets/page/AppPage';

/** Cross-book search over titles, authors, notes, bookmarks and full text. */
@ComponentV2
export struct LibrarySearchPanel {
  @Param onClose: () => void = () => {};
  @Param onOpenBook: (bookId: string) => void = () => {};
  @Local library: LibraryStore = LibraryStore.shared;
  @Local notes: ReadingNoteStore = ReadingNoteStore.shared;
  @Local query: string = '';
  @Local includeText: boolean = true;
  @Local hits: LibraryHit[] = [];
  @Local status: string = '';
  @Local busy: boolean = false;
  private revision: number = 0;

  private async run(): Promise<void> {
    const rev = ++this.revision;
    const keyword = this.query.trim();
    if (!keyword) { this.hits = []; this.status = ''; return; }
    this.busy = true;
    this.status = '正在搜索书库…';
    try {
      const result = await searchLibrary(this.library.books, this.notes.notes, this.library.bookmarks,
        keyword, this.includeText, (id: string) => this.library.readBook(id), () => rev !== this.revision);
      if (rev !== this.revision) { return; }
      this.hits = result.hits;
      this.status = result.hits.length === 0 ? '没有找到匹配内容' :
        `找到 ${result.hits.length} 条结果${result.truncated ? '（已截断）' : ''}`;
    } catch (error) {
      if (rev === this.revision) { this.status = (error as Error).message || '搜索失败'; }
    } finally {
      if (rev === this.revision) { this.busy = false; }
    }
  }

  private kindLabel(kind: string): string {
    if (kind === 'title') { return '书名'; }
    if (kind === 'author') { return '作者'; }
    if (kind === 'note') { return '笔记'; }
    if (kind === 'bookmark') { return '书签'; }
    return '正文';
  }

  build() {
    AppPage({ title: '全库搜索', onBackPress: () => { this.onClose(); return false; } }) {
      Column({ space: Spacing.md }) {
        Row({ space: Spacing.sm }) {
          Search({ value: this.query, placeholder: '搜索书名、作者、笔记或正文' })
            .height(Size.search).layoutWeight(1).backgroundColor(Palette.surface)
            .borderRadius(Radius.pill).onChange((value: string) => { this.query = value; void this.run(); })
          Button(this.includeText ? '含正文' : '仅目录')
            .buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
            .onClick(() => { this.includeText = !this.includeText; void this.run(); })
        }.width('100%')
        if (this.status) {
          Text(this.status).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
        }
        if (this.busy) { LoadingProgress().width(Size.iconButton).height(Size.iconButton) }
        List({ space: Spacing.sm }) {
          ForEach(this.hits, (hit: LibraryHit, index: number) => {
            ListItem() {
              Column({ space: 4 }) {
                Row({ space: Spacing.xs }) {
                  Text(this.kindLabel(hit.kind)).fontSize(Type.caption).fontColor(Palette.accent)
                  Text(hit.bookTitle).fontSize(Type.label).fontWeight(FontWeight.Medium)
                    .fontColor(Palette.textPrimary).layoutWeight(1).maxLines(1)
                  if (hit.chapter) {
                    Text(hit.chapter).fontSize(Type.caption).fontColor(Palette.textSecondary).maxLines(1)
                  }
                }.width('100%')
                Text(hit.snippet).fontSize(Type.caption).fontColor(Palette.textSecondary)
                  .maxLines(2).lineHeight(Type.body).width('100%')
              }.width('100%').padding(Spacing.md).backgroundColor(Palette.surface)
                .borderRadius(Radius.card).alignItems(HorizontalAlign.Start)
                .onClick(() => { this.onOpenBook(hit.bookId); this.onClose(); })
            }
          }, (hit: LibraryHit, index: number) => `${hit.bookId}:${hit.kind}:${hit.offset}:${index}`)
        }.layoutWeight(1).width('100%')
      }.width('100%').height('100%').padding(Spacing.lg)
    }
  }
}
