import { common } from '@kit.AbilityKit';
import { BookStatusModel, BookStatusRecord, READING_STATUS_OPTIONS, ReadingStatus } from '../../core/library/BookStatusModel';
import { BookStatusStore } from '../../core/library/BookStatusStore';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';

/** Shelf status, star rating and tags editor shown on the book detail page and wide shelf pane. */
@ComponentV2
export struct BookStatusCard {
  @Param bookId: string = '';
  @Local store: BookStatusStore = BookStatusStore.shared;
  @Local tagDraft: string = '';
  @Local draftBookId: string = '';

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context && !this.store.ready) { void this.store.initialize(context); }
    this.syncDraft();
  }

  @Monitor('bookId')
  bookChanged(): void { this.syncDraft(); }

  private syncDraft(): void {
    if (this.bookId === this.draftBookId) { return; }
    this.draftBookId = this.bookId;
    this.tagDraft = this.store.record(this.bookId).tags.join('、');
  }

  private record(): BookStatusRecord {
    return this.store.record(this.bookId);
  }

  private async chooseStatus(status: ReadingStatus): Promise<void> {
    if (!this.bookId) { return; }
    await this.store.setStatus(this.bookId, status);
  }

  private async chooseRating(star: number): Promise<void> {
    if (!this.bookId) { return; }
    await this.store.setRating(this.bookId, this.record().rating === star ? 0 : star);
  }

  private async saveTags(): Promise<void> {
    if (!this.bookId) { return; }
    await this.store.setTags(this.bookId, this.tagDraft);
    this.tagDraft = this.store.record(this.bookId).tags.join('、');
    this.getUIContext().getPromptAction().showToast({ message: '标签已保存' });
  }

  build() {
    SettingsGroup() {
      Column({ space: Spacing.sm }) {
        Text('阅读状态').fontSize(Type.label).fontColor(Palette.textSecondary).width('100%')
        Row({ space: Spacing.sm }) {
          ForEach(READING_STATUS_OPTIONS, (status: ReadingStatus) => {
            Button(BookStatusModel.statusLabel(status))
              .buttonStyle(ButtonStyleMode.NORMAL).fontSize(Type.label).height(Size.minimumTouch)
              .layoutWeight(1).borderRadius(Radius.pill)
              .backgroundColor(this.record().status === status ? Palette.accent : Palette.surfaceAlt)
              .fontColor(this.record().status === status ? Palette.onAccent : Palette.textPrimary)
              .onClick(() => { void this.chooseStatus(status); })
          }, (status: ReadingStatus) => status)
        }.width('100%')
        Text('评分').fontSize(Type.label).fontColor(Palette.textSecondary).width('100%')
        Row({ space: Spacing.xs }) {
          ForEach([1, 2, 3, 4, 5], (star: number) => {
            Text(star <= this.record().rating ? '★' : '☆')
              .fontSize(24).fontColor(star <= this.record().rating ? Palette.accent : Palette.textTertiary)
              .width(Size.minimumTouch).height(Size.minimumTouch).textAlign(TextAlign.Center)
              .accessibilityText(`${star} 星`)
              .onClick(() => { void this.chooseRating(star); })
          }, (star: number) => `${star}`)
          Text(this.record().rating > 0 ? `${this.record().rating} 星` : '未评分')
            .fontSize(Type.caption).fontColor(Palette.textSecondary).margin({ left: Spacing.sm })
        }.width('100%').alignItems(VerticalAlign.Center)
        Text('标签').fontSize(Type.label).fontColor(Palette.textSecondary).width('100%')
        Row({ space: Spacing.sm }) {
          TextInput({ placeholder: '逗号或空格分隔，最多 8 个', text: this.tagDraft })
            .layoutWeight(1).height(Size.minimumTouch).fontSize(Type.label).fontColor(Palette.textPrimary)
            .backgroundColor(Palette.surfaceAlt).borderRadius(Radius.pill)
            .onChange((value: string) => { this.tagDraft = value; })
          Button('保存标签').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
            .height(Size.minimumTouch).onClick(() => { void this.saveTags(); })
        }.width('100%').alignItems(VerticalAlign.Center)
      }.width('100%').padding({ left: Spacing.lg, right: Spacing.lg, top: 13, bottom: 13 })
    }
  }
}
