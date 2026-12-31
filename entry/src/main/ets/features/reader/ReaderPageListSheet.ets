import { TextDocument } from '../../core/library/TextDocument';
import { AppEnv } from '../../app/AppEnv';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';

interface PageListEntry {
  label: string;
  offset: number;
  index: number;
}

/** Original print-page navigation built from EPUB pagebreak markers and page-list nav. */
@ComponentV2
export struct ReaderPageListSheet {
  @Param document: TextDocument | undefined = undefined;
  @Event onSelect: (offset: number) => void = () => {};

  private entries(): PageListEntry[] {
    const document = this.document;
    if (!document) { return []; }
    const result: PageListEntry[] = [];
    for (let index = 0; index < document.fixedPages.length; index++) {
      const page = document.fixedPages[index];
      if (!page.label) { continue; }
      const paragraph = document.paragraphs[page.start];
      result.push({ label: page.label, offset: paragraph?.offset ?? 0, index: index });
    }
    return result;
  }

  build() {
    Column({ space: Spacing.sm }) {
      Text('原书页码').fontSize(Type.headline).fontWeight(FontWeight.Bold).fontColor(Palette.textPrimary)
        .width('100%').padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.md })
      List({ space: Spacing.xs }) {
        ForEach(this.entries(), (entry: PageListEntry) => {
          ListItem() {
            Row() {
              Text(entry.label).fontSize(Type.body).fontColor(Palette.textPrimary).layoutWeight(1).maxLines(1)
              Text(`第 ${entry.index + 1} 页`).fontSize(Type.caption).fontColor(Palette.textSecondary)
            }.width('100%').height(Size.minimumTouch).padding({ left: Spacing.lg, right: Spacing.lg })
              .backgroundColor(Palette.surface).borderRadius(Radius.card)
              .onClick(() => this.onSelect(entry.offset))
          }
        }, (entry: PageListEntry) => `${entry.index}:${entry.label}`)
      }.layoutWeight(1).width('100%')
      if (this.entries().length === 0) {
        Text('这本书没有原书页码信息').fontSize(Type.label).fontColor(Palette.textSecondary)
          .width('100%').padding(Spacing.lg)
      }
    }.width('100%').height('100%').padding({ bottom: AppEnv.safeBottomVp + Spacing.md })
  }
}
