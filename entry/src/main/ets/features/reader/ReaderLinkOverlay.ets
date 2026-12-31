import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { Palette, Radius, Spacing, Type } from '../../core/theme/Tokens';
import { ReaderLinkStore } from './ReaderLinkStore';
import { ReaderViewModel } from './ReaderViewModel';

/**
 * Presents inline link targets: footnotes/endnotes become a dismissible reading card,
 * internal anchors jump, external URLs explain the offline policy instead of opening.
 */
@ComponentV2
export struct ReaderLinkOverlay {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Local store: ReaderLinkStore = ReaderLinkStore.shared;
  @Local title: string = '';
  @Local body: string = '';
  @Local visible: boolean = false;

  @Monitor('store.token')
  tokenChanged(): void {
    const token = this.store.token;
    if (!token) { return; }
    this.store.clear();
    if (token.startsWith('jump:')) {
      const index = Number.parseInt(token.slice(5), 10);
      const paragraph = Number.isFinite(index) ? this.vm.document?.paragraphs[index] : undefined;
      if (paragraph) { this.vm.seek(paragraph.offset); }
      return;
    }
    if (token.startsWith('fn:')) {
      this.title = '脚注';
      this.body = ReaderLinkStore.footnoteText(this.vm.document, token);
      this.visible = true;
      return;
    }
    if (token === 'external') {
      this.title = '外部链接';
      this.body = '当前为离线阅读模式，不会打开外部链接。';
      this.visible = true;
    }
  }

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%').height('100%')
          .backgroundColor(this.palette.dark ? '#99000000' : '#66000000')
          .onClick(() => { this.visible = false; })
        Column({ space: Spacing.md }) {
          Row({ space: Spacing.md }) {
            Text(this.title).fontSize(Type.headline).fontWeight(FontWeight.Bold)
              .fontColor(this.palette.text).layoutWeight(1)
            Button('关闭').fontSize(Type.label).fontColor(this.palette.text)
              .backgroundColor(this.palette.controlFill).borderRadius(Radius.pill)
              .onClick(() => { this.visible = false; })
          }.width('100%')
          Scroll() {
            Text(this.body).fontSize(Type.body).lineHeight(24).fontColor(this.palette.text).width('100%')
          }.constraintSize({ maxHeight: 220 }).width('100%').scrollBar(BarState.Auto)
        }
        .width('100%').padding({ left: Spacing.xl, right: Spacing.xl, top: Spacing.lg, bottom: Spacing.xl })
        .backgroundColor(this.palette.surface)
        .borderRadius({ topLeft: Radius.sheet, topRight: Radius.sheet })
        .border({ width: { top: 0.5 }, color: this.palette.border })
      }.width('100%').height('100%')
    }
  }
}
