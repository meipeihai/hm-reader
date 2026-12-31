import { LibraryStore } from '../../../core/library/LibraryStore';
import { ReaderLayout } from '../../../core/library/ReaderLayout';
import { ReaderLayoutTemplate } from '../../../core/library/ReaderLayoutTemplate';
import { Palette, Radius, Size, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderSession } from '../ReaderSession';
import { ReaderSettingsCard } from './ReaderSettingsCard';

/** Save and apply named typography templates across books. */
@ComponentV2
export struct ReaderTemplatePanel {
  @Param vm: ReaderSession = new ReaderSession();
  @Local library: LibraryStore = LibraryStore.shared;
  @Local draftName: string = '';
  @Local message: string = '';

  private async save(): Promise<void> {
    try {
      await this.library.saveTemplate(this.draftName, this.vm.layout);
      this.draftName = '';
      this.message = '已保存当前排版模板';
    } catch (error) {
      this.message = (error as Error).message || '保存模板失败';
    }
  }

  private async apply(template: ReaderLayoutTemplate): Promise<void> {
    try {
      await this.vm.applyLayout(ReaderLayout.restore(template.layout, false));
      this.message = `已套用「${template.name}」`;
    } catch (error) {
      this.message = (error as Error).message || '套用模板失败';
    }
  }

  build() {
    Column({ space: Spacing.sm }) {
      Row({ space: Spacing.xs }) {
        Text('排版模板').fontSize(Type.body).fontWeight(FontWeight.Medium).fontColor(Paper.ink)
        Blank()
        if (this.message) {
          Text(this.message).fontSize(Type.caption).fontColor(Paper.goldDeep).maxLines(1)
        }
      }.width('100%')
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        Column({ space: Spacing.sm }) {
          Row({ space: Spacing.xs }) {
            TextInput({ placeholder: '给当前排版起个名字', text: this.draftName })
              .fontSize(Type.label).fontColor(Paper.ink).layoutWeight(1).height(36)
              .backgroundColor(Paper.cardAlt).borderRadius(Radius.pill)
              .onChange((value: string) => { this.draftName = value; })
            Button('保存', { type: ButtonType.Normal, stateEffect: true })
              .fontSize(Type.label).fontWeight(FontWeight.Medium)
              .fontColor(Palette.onAccent).backgroundColor(Palette.accent)
              .height(36).padding({ left: 14, right: 14 }).borderRadius(Radius.pill)
              .onClick(() => { void this.save(); })
          }.width('100%')
          if (this.library.templates.length === 0) {
            Text('还没有模板；调整好排版后保存，即可一键套用到其他书。')
              .fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%').lineHeight(18)
          } else {
            ForEach(this.library.templates, (template: ReaderLayoutTemplate) => {
              Row({ space: Spacing.xs }) {
                Text(template.name).fontSize(Type.label).fontColor(Paper.ink).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => { void this.apply(template); })
                Text('套用').fontSize(Type.caption).fontColor(Palette.accent)
                  .padding({ left: Spacing.md, right: Spacing.md, top: 6, bottom: 6 })
                  .borderRadius(Radius.pill).backgroundColor(Palette.accentSoft)
                  .onClick(() => { void this.apply(template); })
                Text('删除').fontSize(Type.caption).fontColor(Palette.textSecondary)
                  .padding({ left: Spacing.md, right: Spacing.md, top: 6, bottom: 6 })
                  .borderRadius(Radius.pill).backgroundColor(Palette.surfaceAlt)
                  .onClick(() => { void this.library.removeTemplate(template.id); })
              }.width('100%').height(Size.minimumTouch - 4)
            }, (template: ReaderLayoutTemplate) => template.id)
          }
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
