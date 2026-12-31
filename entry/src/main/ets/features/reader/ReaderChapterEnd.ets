import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { Radius, Spacing, Type } from '../../core/theme/Tokens';
import { ReaderViewModel } from './ReaderViewModel';

/** Closing card shown after the final paragraph with shortcuts back to navigation or notes. */
@ComponentV2
export struct ReaderChapterEnd {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Event onNextChapter: () => void = () => {};
  @Event onOpenChapters: () => void = () => {};
  @Event onOpenNotes: () => void = () => {};

  private hasNext(): boolean {
    const total = this.vm.document?.chapters.length ?? 0;
    return this.vm.chapterIndex + 1 < total;
  }

  build() {
    Column({ space: Spacing.sm }) {
      Divider().width('36%').color(this.palette.border).strokeWidth(1)
      Text(this.hasNext() ? '本章读完' : '全书读完').fontSize(Type.body).fontWeight(FontWeight.Medium)
        .fontColor(this.palette.text)
      Text(this.vm.chapterTitle).fontSize(Type.caption).fontColor(this.palette.secondaryText)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: Spacing.sm }) {
        if (this.hasNext()) {
          Button('下一章').fontSize(Type.label).height(36).fontColor(this.palette.onAccent)
            .backgroundColor(this.palette.accent).borderRadius(Radius.pill)
            .onClick(() => this.onNextChapter())
        }
        Button('目录').fontSize(Type.label).height(36).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).borderRadius(Radius.pill)
          .onClick(() => this.onOpenChapters())
        Button('笔记').fontSize(Type.label).height(36).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).borderRadius(Radius.pill)
          .onClick(() => this.onOpenNotes())
      }.alignItems(VerticalAlign.Center)
    }.width('100%').padding({ top: Spacing.xl, bottom: Spacing.xl + 24 }).alignItems(HorizontalAlign.Center)
  }
}
