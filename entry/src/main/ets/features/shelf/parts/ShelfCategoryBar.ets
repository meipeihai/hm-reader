import { ShelfGroup } from '../../../core/library/ShelfGroupStore';
import { Spacing } from '../../../core/theme/Tokens';
import { GlassPill } from '../../../core/widgets/glass/GlassPill';
import { ShelfFilterOption } from '../ShelfViewModel';

@ComponentV2
export struct ShelfCategoryBar {
  @Param filters: ShelfFilterOption[] = [];
  @Param filterIndex: number = 0;
  @Param groups: ShelfGroup[] = [];
  @Param folderFilter: string = '';
  @Param tags: string[] = [];
  @Param tagFilter: string = '';
  @Param sideInset: number = Spacing.lg;
  @Event onSelectFilter: (index: number) => void = () => {};
  @Event onToggleFolder: (groupId: string) => void = () => {};
  @Event onToggleTag: (tag: string) => void = () => {};

  build() {
    Scroll() {
      Row({ space: Spacing.sm }) {
        ForEach(this.filters, (option: ShelfFilterOption) => {
          GlassPill({
            label: option.label,
            selected: this.filterIndex === option.index,
            pillId: `shelfFilter-${option.index}`,
            onActivate: () => this.onSelectFilter(option.index)
          })
        }, (option: ShelfFilterOption) => `filter-${option.index}`)

        ForEach(this.groups, (group: ShelfGroup) => {
          GlassPill({
            label: group.name,
            selected: this.folderFilter === group.id,
            accent: group.color,
            pillId: `shelfFolder-${group.id}`,
            onActivate: () => this.onToggleFolder(this.folderFilter === group.id ? '' : group.id)
          })
        }, (group: ShelfGroup) => group.id)

        ForEach(this.tags, (tag: string) => {
          GlassPill({
            label: `＃${tag}`,
            selected: this.tagFilter === tag,
            pillId: `shelfTag-${tag}`,
            onActivate: () => this.onToggleTag(this.tagFilter === tag ? '' : tag)
          })
        }, (tag: string) => tag)
      }
      .padding({ left: this.sideInset, right: this.sideInset })
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.Start)
  }
}
