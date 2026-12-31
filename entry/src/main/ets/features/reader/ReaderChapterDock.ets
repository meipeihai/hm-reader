import { BookCover } from '../../core/widgets/book/BookCover';
import { Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { Paper } from '../../core/theme/PaperInk';
import { ReaderViewModel } from './ReaderViewModel';

/** Book summary at the top of the table of contents, matching the paper-ink reference. */
@ComponentV2
export struct ReaderChapterHeader {
  @Param vm: ReaderViewModel = new ReaderViewModel();

  build() {
    Row({ space: Spacing.md }) {
      if (this.vm.book) {
        BookCover({ book: this.vm.book, compact: true }).width(56).height(76).borderRadius(6)
      }
      Column({ space: 4 }) {
        Text(this.vm.book?.title ?? '').fontSize(Type.body).fontWeight(FontWeight.Bold)
          .fontColor(Paper.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`当前：${this.vm.chapterTitle}`).fontSize(Type.caption).fontColor(Paper.inkSoft)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`已读 ${this.vm.percentage}% · ${this.vm.chapters.totalCount()} 章`)
          .fontSize(Type.caption).fontColor(Paper.inkFaint)
        Stack({ alignContent: Alignment.TopStart }) {
          Row().width('100%').height(4).borderRadius(2).backgroundColor(Paper.track)
          Row().width(`${Math.max(0, Math.min(100, this.vm.percentage))}%`).height(4)
            .borderRadius(2).backgroundColor(Paper.gold)
        }.width('100%').height(4).margin({ top: 4 })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').padding({ left: Spacing.xs, right: Spacing.xs, bottom: Spacing.xs })
  }
}

/** Contents / notes / bookmarks capsules with image and search shortcuts. */
@ComponentV2
export struct ReaderChapterTabs {
  @Param selected: number = 0;
  @Event onSelect: (index: number) => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onImages: () => void = () => {};

  @Builder
  capsule(label: string, index: number) {
    Text(label).fontSize(Type.body)
      .fontColor(this.selected === index ? Paper.ink : Paper.inkSoft)
      .fontWeight(this.selected === index ? FontWeight.Medium : FontWeight.Regular)
      .height(34).layoutWeight(1).textAlign(TextAlign.Center)
      .borderRadius(Radius.pill)
      .backgroundColor(this.selected === index ? Paper.white : Color.Transparent)
      .border({ width: this.selected === index ? 0.5 : 0, color: Paper.hairline })
      .onClick(() => this.onSelect(index))
  }

  @Builder
  circle(glyph: string, hint: string, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Text(glyph).fontSize(Size.smallIcon).fontColor(Paper.inkSoft)
    }.width(34).height(34).backgroundColor(Paper.cardAlt)
      .accessibilityText(hint).onClick(action)
  }

  build() {
    Row({ space: Spacing.sm }) {
      Row({ space: 3 }) {
        this.capsule('目录', 0)
        this.capsule('笔记', 1)
        this.capsule('书签', 2)
      }.layoutWeight(1).height(40).padding(3).borderRadius(Radius.pill)
        .backgroundColor(Paper.cardAlt)
      this.circle('▧', '查看插图', () => this.onImages())
      this.circle('⌕', '搜索章节', () => this.onSearch())
    }.width('100%').alignItems(VerticalAlign.Center)
  }
}

/** Dark floating capsule with reverse / collapse / locate actions. */
@ComponentV2
export struct ReaderChapterDock {
  @Event onReverse: () => void = () => {};
  @Event onCollapse: () => void = () => {};
  @Event onLocate: () => void = () => {};

  @Builder
  action(glyph: string, label: string, action: () => void) {
    Column({ space: 2 }) {
      Text(glyph).fontSize(Size.smallIcon).fontColor(Paper.white)
      Text(label).fontSize(10).fontColor(Paper.white)
    }.width('100%').height(44).justifyContent(FlexAlign.Center)
      .onClick(action)
  }

  build() {
    Column({ space: 2 }) {
      this.action('⇅', '倒序', () => this.onReverse())
      this.action('⌃', '折叠', () => this.onCollapse())
      this.action('◎', '定位', () => this.onLocate())
    }.width(46).padding(4).borderRadius(Radius.pill).backgroundColor(Paper.dock)
      .border({ width: 0.5, color: Paper.hairline })
      .margin({ right: Spacing.xs, bottom: Spacing.md })
  }
}
