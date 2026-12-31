import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { ReaderInsets } from './ReaderInsets';
import { ReaderImageMetrics } from './ReaderImageMetrics';
import { ReaderImageResolver } from './ReaderImageResolver';
import { ReaderViewModel } from './ReaderViewModel';
import { TextParagraph } from '../../core/library/TextDocument';

class ComicImageSource implements IDataSource {
  private items: TextParagraph[];
  constructor(items: TextParagraph[] = []) { this.items = items; }
  totalCount(): number { return this.items.length; }
  getData(index: number): TextParagraph { return this.items[index]; }
  registerDataChangeListener(_listener: DataChangeListener): void {}
  unregisterDataChangeListener(_listener: DataChangeListener): void {}
}

/**
 * Continuous strip for picture books and comics: full-width plates, neighbours cached by
 * the list, and a floating page counter. Falls back to normal reflow when the book is text-heavy.
 */
@ComponentV2
export struct ReaderComicContent {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  @Param windowWidth: number = 0;
  @Param scroller: ListScroller = new ListScroller();
  @Event onToggleChrome: () => void = () => {};
  @Event onUserTouch: () => void = () => {};
  @Local images: ComicImageSource = new ComicImageSource();
  @Local current: number = 0;
  @Local total: number = 0;
  @Local imageRevision: number = 0;
  private paragraphOffsets: number[] = [];
  private unsubscribeAspect: (() => void) | undefined = undefined;

  aboutToAppear(): void {
    this.unsubscribeAspect = ReaderImageMetrics.observe(() => { this.imageRevision++; });
    this.rebuild();
  }

  aboutToDisappear(): void {
    this.unsubscribeAspect?.();
    this.unsubscribeAspect = undefined;
  }

  @Monitor('vm.documentRevision')
  documentChanged(): void { this.rebuild(); }

  private rebuild(): void {
    const items: TextParagraph[] = [];
    this.paragraphOffsets = [];
    for (let index = 0; index < this.vm.paragraphs.totalCount(); index++) {
      const paragraph = this.vm.paragraphs.getData(index);
      if (paragraph.image) { items.push(paragraph); this.paragraphOffsets.push(index); }
    }
    this.images = new ComicImageSource(items);
    this.total = items.length;
    this.current = 0;
  }

  private imageWidth(): number {
    const inset = ResponsiveLayout.readerInset(this.windowWidth, 12);
    return Math.max(160, this.windowWidth - inset * 2);
  }

  private imageHeight(source: string): number {
    void this.imageRevision;
    const width = this.imageWidth();
    const ratio = ReaderImageMetrics.ratio(source);
    return Math.round(ratio > 0 ? width / ratio : width * 1.4);
  }

  private updateCurrent(start: number): void {
    this.current = Math.max(0, Math.min(Math.max(0, this.total - 1), start));
    const paragraph = this.paragraphOffsets[this.current];
    if (paragraph !== undefined) { this.vm.updatePosition(paragraph, paragraph, this.vm.documentRevision); }
  }

  @Builder
  plate(source: string) {
    Stack() {
      if (ReaderImageResolver.uri(source)) {
        Image(ReaderImageResolver.uri(source)).width(this.imageWidth()).height(this.imageHeight(source))
          .objectFit(ImageFit.Contain)
          .onComplete((event: ImageLoadResult) => {
            const ui = this.getUIContext();
            ReaderImageMetrics.record(source, event.width, event.height, ui.px2vp(event.width), ui.px2vp(event.height));
          })
      } else {
        Column().width(this.imageWidth()).height(this.imageHeight(source))
          .backgroundColor(this.appearance.readerPalette.controlFill)
      }
      if (this.appearance.readerPalette.dark) {
        Row().width(this.imageWidth()).height(this.imageHeight(source)).backgroundColor('#26FFFFFF')
          .hitTestBehavior(HitTestMode.None)
      }
    }.width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      List({ space: 0, scroller: this.scroller }) {
        LazyForEach(this.images, (paragraph: TextParagraph) => {
          ListItem() {
            this.plate(paragraph.image)
          }
        }, (paragraph: TextParagraph) => `${paragraph.offset}:${this.imageRevision}`)
      }
      .width('100%').height('100%')
      .cachedCount(2)
      .padding({ top: ReaderInsets.top(this.vm.layout), bottom: ReaderInsets.bottom(this.vm.layout) })
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .onScrollIndex((start: number) => this.updateCurrent(start))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.onUserTouch(); }
      })
      .onClick(() => this.onToggleChrome())
      if (this.total > 0) {
        Text(`${Math.min(this.total, this.current + 1)} / ${this.total}`)
          .fontSize(12).fontColor(this.appearance.readerPalette.onAccent)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 }).margin(16)
          .backgroundColor('#99000000').borderRadius(999).hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height('100%')
  }
}
