import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { GlassBarStyle } from '../../core/theme/GlassModifiers';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { ReadingStatus } from '../../core/library/BookStatusModel';

/** Bottom actions of shelf organize mode styled as a floating glass bar. */
@ComponentV2
export struct ShelfArrangeBar {
  @Param selectedCount: number = 0;
  @Param allSelected: boolean = false;
  @Param canMoveUp: boolean = false;
  @Param canMoveDown: boolean = false;
  @Param busy: boolean = false;
  @Event onToggleAll: () => void = () => {};
  /** -1 moves the selection up one place, 1 moves it down. */
  @Event onMove: (offset: number) => void = () => {};
  @Event onMoveToFolder: () => void = () => {};
  @Event onRemoveFromFolder: () => void = () => {};
  @Event onMark: (status: ReadingStatus) => void = () => {};
  @Event onExport: () => void = () => {};
  @Event onRemove: () => void = () => {};
  @Local private appearance: AppearanceStore = AppearanceStore.shared;

  build() {
    Column({ space: Spacing.sm }) {
      Row({ space: Spacing.sm }) {
        Text(this.selectedCount > 0 ? `已选 ${this.selectedCount} 本` : '点按多选，长按拖动排序')
          .fontSize(Type.caption).fontColor(Palette.textSecondary).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button(this.allSelected ? '取消全选' : '全选').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label)
          .fontColor(Palette.accent).height(Size.minimumTouch).enabled(!this.busy).onClick(() => this.onToggleAll())
      }.width('100%')
      Row({ space: Spacing.sm }) {
        this.moveAction('上移', -1)
        this.moveAction('下移', 1)
        Button('分组').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary).layoutWeight(1).height(Size.minimumTouch)
          .fontSize(Type.label).enabled(!this.busy && this.selectedCount > 0).onClick(() => this.onMoveToFolder())
        this.moreAction()
        Button('移除').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.dangerSoft).fontColor(Palette.danger).layoutWeight(1).height(Size.minimumTouch).fontSize(Type.label)
          .enabled(!this.busy && this.selectedCount > 0).onClick(() => this.onRemove())
      }.width('100%')
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.md })
    .borderRadius(Radius.panel)
    .attributeModifier(new GlassBarStyle({
      liquidGlassEnabled: this.appearance.liquidGlassEnabled,
      style: this.appearance.glassStyle,
      opacity: this.appearance.glassOpacity
    }))
    .margin({ left: Spacing.md, right: Spacing.md })
    .accessibilityGroup(true)
  }

  /** Bulk status, folder release and export sit behind one menu so the bar stays readable. */
  @Builder
  moreAction() {
    Button('更多').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary)
      .layoutWeight(1).height(Size.minimumTouch).fontSize(Type.label)
      .enabled(!this.busy && this.selectedCount > 0)
      .bindMenu(this.moreMenu())
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItemGroup({ header: '标记为' }) {
        MenuItem({ content: '想读' }).enabled(this.selectedCount > 0).onClick(() => this.onMark('want'))
        MenuItem({ content: '在读' }).enabled(this.selectedCount > 0).onClick(() => this.onMark('reading'))
        MenuItem({ content: '已读完' }).enabled(this.selectedCount > 0).onClick(() => this.onMark('done'))
      }
      MenuItem({ content: '移出分组' }).enabled(this.selectedCount > 0).onClick(() => this.onRemoveFromFolder())
      MenuItem({ content: '批量导出' }).enabled(this.selectedCount > 0).onClick(() => this.onExport())
    }
  }

  /** Reads the state itself: a builder's by-value arguments do not refresh when the selection changes. */
  @Builder
  moveAction(label: string, offset: number) {
    Button(label).buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary)
      .layoutWeight(1).height(Size.minimumTouch).fontSize(Type.label)
      .enabled(!this.busy && (offset < 0 ? this.canMoveUp : this.canMoveDown)).onClick(() => this.onMove(offset))
  }
}
