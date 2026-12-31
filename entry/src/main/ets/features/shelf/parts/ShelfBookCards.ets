import { AppRouter, RouteName } from '../../../core/router/AppRouter';
import { NativeUI } from '../../../core/theme/NativeUI';
import { Motion, Palette, Radius, Size, Spacing, Type } from '../../../core/theme/Tokens';
import { BookCover } from '../../../core/widgets/book/BookCover';
import { NeonProgressRail } from '../../../core/widgets/glass/GlowBackdrop';
import { BookItem, ShelfViewModel } from '../ShelfViewModel';

@ComponentV2
export struct BookCard {
  @Param @Require book: BookItem = new BookItem('', '', 0, Palette.blueTop, Palette.blueBottom);
  @Local pressed: boolean = false;
  @Event onRequestOpen: (bookId: string) => void = (bookId: string) => { AppRouter.push(RouteName.reader, bookId); };

  /** Reference shelf: 未读 / 读完 / one-decimal percentage printed on the cover band. */
  private progressLabel(): string {
    if (this.book.progress >= 1) { return '读完'; }
    if (this.book.lastReadAt > 0 || this.book.progress > 0) {
      const percent: number = Math.min(100, Math.max(0.1, this.book.progress * 100));
      return `${percent.toFixed(1)}%`;
    }
    return '未读';
  }

  private formatLabel(): string {
    const fileName: string = this.book.fileName.toLowerCase();
    if (fileName.endsWith('.epub')) { return 'EPUB'; }
    if (fileName.endsWith('.pdf')) { return 'PDF'; }
    if (fileName.endsWith('.cbz')) { return 'CBZ'; }
    if (fileName.endsWith('.md')) { return 'MD'; }
    if (fileName.endsWith('.html') || fileName.endsWith('.htm')) { return 'HTML'; }
    return 'TXT';
  }

  @Builder
  coverBadge() {
    Text(this.formatLabel())
      .fontSize(9.5)
      .fontWeight(FontWeight.Bold)
      .letterSpacing(1)
      .fontColor('#F8F3E7')
      .backgroundColor('#B8141114')
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .borderRadius({ bottomLeft: 8 })
      .accessibilityLevel('no')
  }

  @Builder
  progressBand() {
    Row() {
      Text(this.progressLabel())
        .fontSize(10.5)
        .lineHeight(14)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(0.2)
        .fontColor('#F7F1E4')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .backgroundColor('#D2403632')
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Start)
    .accessibilityLevel('no')
  }

  build() {
    Column({ space: 0 }) {
      Stack({ alignContent: Alignment.BottomStart }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          BookCover({ book: this.book, ratio: 0.7 })
          this.coverBadge()
        }
        .width('100%')
        this.progressBand()
      }
      .width('100%')
      .borderRadius(Radius.cover)
      .border({ width: 0.5, color: Palette.cardBorder })
      .clip(true)

      Text(this.book.title)
        .fontSize(Type.label)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.textPrimary)
        .maxLines(1)
        .lineHeight(19)
        .width('100%')
        .textAlign(TextAlign.Center)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 6 })
    }
    .alignItems(HorizontalAlign.Center)
    .width('100%')
    .id(`shelfBookCard-${this.book.id}`)
    .scale({ x: this.pressed ? Motion.pressedScale : 1, y: this.pressed ? Motion.pressedScale : 1 })
    .animation({ curve: NativeUI.spring() })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.pressed = true; }
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .onClick(() => this.onRequestOpen(this.book.id))
    .priorityGesture(LongPressGesture({ repeat: false, duration: 500 }).onAction(() => {
      this.pressed = false;
      AppRouter.push(RouteName.bookDetail, this.book.id);
    }))
    .accessibilityText(`${this.book.title}，${this.book.author}，${this.progressLabel()}，点按阅读，长按管理`)
    .accessibilityLevel('yes')
  }
}

@ComponentV2
export struct BookListRow {
  @Param @Require book: BookItem = new BookItem('', '', 0, Palette.blueTop, Palette.blueBottom);
  @Local pressed: boolean = false;
  @Event onRequestOpen: (bookId: string) => void = (bookId: string) => { AppRouter.push(RouteName.reader, bookId); };

  private statusText(): string {
    if (this.book.progress >= 1) { return '已读完'; }
    if (this.book.lastReadAt > 0 || this.book.progress > 0) {
      return `已读 ${Math.max(1, Math.round(this.book.progress * 100))}%`;
    }
    return '未开始';
  }

  private progressRatio(): number {
    return Math.max(0, Math.min(1, this.book.progress));
  }

  build() {
    Row({ space: Spacing.md + 2 }) {
      Column() {
        BookCover({ book: this.book, compact: true })
      }.width(50)
      Column({ space: 4 }) {
        Text(this.book.title).fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.book.author || '未知作者').fontSize(Type.caption).fontColor(Palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.statusText()).fontSize(Type.caption).fontColor(Palette.textTertiary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.progressRatio() > 0 && this.progressRatio() < 1) {
          NeonProgressRail({ ratio: this.progressRatio(), railHeight: 3 }).margin({ top: 2 })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(Size.chevron).fontColor([Palette.accent])
    }
    .width('100%')
    .padding(Spacing.md + 2)
    .backgroundColor(Palette.surface)
    .borderRadius(Radius.card)
    .border({ width: 0.5, color: Palette.cardBorder })
    .id(`shelfBookRow-${this.book.id}`)
    .scale({ x: this.pressed ? Motion.pressedScale : 1, y: this.pressed ? Motion.pressedScale : 1 })
    .animation({ curve: NativeUI.spring() })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.pressed = true; }
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .onClick(() => this.onRequestOpen(this.book.id))
    .priorityGesture(LongPressGesture({ repeat: false, duration: 500 }).onAction(() => {
      this.pressed = false;
      AppRouter.push(RouteName.bookDetail, this.book.id);
    }))
    .accessibilityText(`${this.book.title}，${this.book.author}，${this.statusText()}，点按阅读，长按管理`)
    .accessibilityLevel('yes')
  }
}

/**
 * A book while the shelf is organized: tap selects, long-press drags inside the Grid.
 */
@ComponentV2
export struct ArrangeCard {
  @Param @Require vm: ShelfViewModel = new ShelfViewModel();
  @Param @Require book: BookItem = new BookItem('', '', 0, Palette.blueTop, Palette.blueBottom);

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 0 }) {
        BookCover({ book: this.book, ratio: 0.7 })
        Text(this.book.title).fontSize(Type.label).fontColor(Palette.textPrimary).textAlign(TextAlign.Center)
          .maxLines(1).lineHeight(19).width('100%').textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 6 })
      }.alignItems(HorizontalAlign.Center).width('100%')
        .opacity(this.vm.selectedIds.includes(this.book.id) ? 0.6 : 1)
        .animation({ curve: NativeUI.spring() })
        .onClick(() => this.vm.toggle(this.book.id))
      Stack() {
        if (this.vm.selectedIds.includes(this.book.id)) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(Type.caption).fontColor([Palette.onCover])
        }
      }.width(Size.smallIcon + 4).height(Size.smallIcon + 4).borderRadius((Size.smallIcon + 4) / 2)
        .backgroundColor(this.vm.selectedIds.includes(this.book.id) ? Palette.accent : Palette.transparent)
        .border({ width: 1.5, color: Palette.onCover })
        .margin({ top: Spacing.xs, right: Spacing.xs })
        .hitTestBehavior(HitTestMode.None)
    }.width('100%').id(`shelfArrangeCard-${this.book.id}`).accessibilityLevel('yes')
      .accessibilityChecked(this.vm.selectedIds.includes(this.book.id))
      .accessibilityText(`${this.book.title}，${this.vm.selectedIds.includes(this.book.id) ? '已选中' : '点按选中'}，长按拖动排序`)
  }
}
