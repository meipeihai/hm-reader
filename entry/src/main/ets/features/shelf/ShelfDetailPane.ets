import { BookItem } from '../../core/library/BookItem';
import { LibraryStore } from '../../core/library/LibraryStore';
import { AppRouter, RouteName } from '../../core/router/AppRouter';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { BookCover } from '../../core/widgets/book/BookCover';
import { BookStatusCard } from './BookStatusCard';

/** Right-hand book pane shown beside the shelf grid on wide tablet / 2-in-1 windows. */
@ComponentV2
export struct ShelfDetailPane {
  @Param bookId: string = '';
  @Local library: LibraryStore = LibraryStore.shared;

  private book(): BookItem | undefined {
    return this.library.find(this.bookId);
  }

  build() {
    Column({ space: Spacing.md }) {
      if (this.book()) {
        Row({ space: Spacing.md }) {
          BookCover({ book: this.book() as BookItem }).width(72)
          Column({ space: Spacing.xs }) {
            Text(this.book()?.title ?? '').fontSize(Type.label).fontWeight(FontWeight.Medium)
              .fontColor(Palette.textPrimary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.book()?.author ?? '').fontSize(Type.caption).fontColor(Palette.textSecondary).maxLines(1)
            Text(this.book()?.progress !== undefined && (this.book()?.progress ?? 0) >= 1 ? '已读完' :
              `${Math.round((this.book()?.progress ?? 0) * 100)}% · ${this.book()?.characterCount ?? 0}`)
              .fontSize(Type.caption).fontColor(Palette.textSecondary)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').alignItems(VerticalAlign.Top)
        Row({ space: Spacing.sm }) {
          Button('继续阅读').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent)
            .fontColor(Palette.onAccent).fontSize(Type.label).height(Size.minimumTouch).layoutWeight(1)
            .onClick(() => AppRouter.push(RouteName.reader, this.bookId))
          Button('详情').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt)
            .fontColor(Palette.textPrimary).fontSize(Type.label).height(Size.minimumTouch).layoutWeight(1)
            .onClick(() => AppRouter.push(RouteName.bookDetail, this.bookId))
        }.width('100%')
        BookStatusCard({ bookId: this.bookId })
      } else {
        Text('点选一本左侧的书，在这里查看详情、状态与标签。')
          .fontSize(Type.label).fontColor(Palette.textSecondary).width('100%')
      }
    }.width('100%').height('100%').padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.md, bottom: Spacing.md })
      .backgroundColor(Palette.surface).borderRadius(Radius.card)
      .border({ width: 0.5, color: Palette.cardBorder })
  }
}
