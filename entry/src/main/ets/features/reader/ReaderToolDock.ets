import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { Paper } from '../../core/theme/PaperInk';
import { ReaderAutoReadControl } from './ReaderAutoReadControl';
import { ReaderViewModel } from './ReaderViewModel';

/**
 * Paper-ink reader chrome: a chapter progress rail with a white percentage bubble,
 * a note row and four evenly spaced tool icons with no pill background behind them.
 */
@ComponentV2
export struct ReaderToolDock {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param scroller: ListScroller = new ListScroller();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param scrollStep: number = 300;
  @Param active: boolean = false;
  @Param aloudPlaying: boolean = false;
  @Event onChapters: () => void = () => {};
  @Event onBookmarks: () => void = () => {};
  @Event onAloud: () => void = () => {};
  @Event onSettings: () => void = () => {};
  @Event onNotes: () => void = () => {};
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};
  @Local draft: number = -1;
  @Local railWidth: number = 0;
  private static readonly bubbleWidth: number = 46;

  private percent(): number { return this.draft >= 0 ? this.draft : this.vm.percentage; }

  /** Bubble and invisible Slider block share this centre, so neither clips at 0% or 100%. */
  private bubbleX(): number {
    const width = this.railWidth > 0 ? this.railWidth : 240;
    const half = ReaderToolDock.bubbleWidth / 2;
    return half + Math.max(0, width - ReaderToolDock.bubbleWidth) * this.percent() / 100;
  }

  @Builder
  iconButton(symbol: Resource, hint: string, gold: boolean, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(symbol).fontSize(22).fontColor([gold ? Paper.gold : Paper.ink])
    }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
      .responseRegion({ x: -6, y: -6, width: Size.minimumTouch + 12, height: Size.minimumTouch + 12 })
      .accessibilityText(hint).onClick(action)
  }

  @Builder
  progressRow() {
    Row({ space: Spacing.sm }) {
      Text('上一章').fontSize(Type.caption).fontColor(Paper.inkSoft)
        .padding({ top: 10, bottom: 10 })
        .responseRegion({ x: -4, y: -4, width: 48, height: 40 })
        .onClick(() => this.onPrevious())
      Stack({ alignContent: Alignment.TopStart }) {
        Row().width('100%').height(Paper.sliderHeight).borderRadius(Radius.pill)
          .backgroundColor(Paper.track).margin({ top: 7 })
        Row().width(this.bubbleX()).height(Paper.sliderHeight).borderRadius(Radius.pill)
          .backgroundColor(Paper.goldFill).margin({ top: 7 })
        Row() {
          Slider({ value: this.percent(), min: 0, max: 100, step: 0.1 })
            .width('100%').height(Size.minimumTouch)
            .trackThickness(1).blockSize({ width: ReaderToolDock.bubbleWidth, height: 24 })
            .trackColor(Color.Transparent).selectedColor(Color.Transparent).blockColor(Color.Transparent)
            .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
            .accessibilityText('阅读进度')
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                this.draft = value;
              } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.draft = -1;
                this.vm.seekPercentage(Math.round(value));
              }
            })
        }.width('100%').height(Size.minimumTouch)
          .padding({ left: ReaderToolDock.bubbleWidth / 2, right: ReaderToolDock.bubbleWidth / 2 })
        Row() {
          Text(`${Math.round(this.percent())}%`).fontSize(Type.caption)
            .fontWeight(FontWeight.Medium).fontColor(Paper.ink).maxLines(1)
        }.width(ReaderToolDock.bubbleWidth).height(24).borderRadius(Radius.pill)
          .backgroundColor(Paper.white).justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .border({ width: 0.5, color: Paper.hairline })
          .position({ x: this.bubbleX() - ReaderToolDock.bubbleWidth / 2, y: 10 })
          .hitTestBehavior(HitTestMode.Transparent)
      }.layoutWeight(1).height(Size.minimumTouch)
        .onAreaChange((_old: Area, area: Area) => { this.railWidth = Number(area.width); })
      Text('下一章').fontSize(Type.caption).fontColor(Paper.inkSoft)
        .padding({ top: 10, bottom: 10 })
        .responseRegion({ x: -4, y: -4, width: 48, height: 40 })
        .onClick(() => this.onNext())
    }.width('100%').alignItems(VerticalAlign.Center)
  }

  @Builder
  notesRow() {
    Row({ space: Spacing.sm }) {
      Row({ space: 6 }) {
        Text('✎').fontSize(16).fontColor(Paper.inkSoft)
        Text('记笔记').fontSize(Type.caption).fontColor(Paper.inkSoft)
      }.onClick(() => this.onNotes())
      Blank()
      ReaderAutoReadControl({ vm: this.vm, scroller: this.scroller, palette: this.palette,
        scrollStep: this.scrollStep, active: this.active })
    }.width('100%').height(34).alignItems(VerticalAlign.Center)
  }

  build() {
    Column({ space: 6 }) {
      this.progressRow()
      this.notesRow()
      Row() {
        this.iconButton($r('sys.symbol.list_bullet'), '章节目录', false, () => this.onChapters())
        this.iconButton($r('sys.symbol.bookmark'), '书签与笔记', false, () => this.onBookmarks())
        this.iconButton($r('sys.symbol.gearshape'), '阅读设置', true, () => this.onSettings())
        this.iconButton($r('sys.symbol.headphones'), this.aloudPlaying ? '暂停朗读' : '开始朗读',
          false, () => this.onAloud())
      }.width('100%').height(Size.iconButton)
        .justifyContent(FlexAlign.SpaceAround).alignItems(VerticalAlign.Center)
    }.width('100%').padding({ left: Spacing.sm, right: Spacing.sm, top: 4, bottom: 2 })
  }
}
