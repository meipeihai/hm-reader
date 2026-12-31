import { AppEnv } from '../../app/AppEnv';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { RecycleEntry, RecycleBinStore } from '../../core/library/RecycleBinStore';
import { LibraryStore } from '../../core/library/LibraryStore';
import { AppConfirm } from '../../core/widgets/feedback/AppConfirm';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { EmptyStateCard } from '../../core/widgets/EmptyStateCard';

/** Lists books removed within the last seven days so a removal can be undone or finished. */
@ComponentV2
export struct RecycleBinSheet {
  @Event onDone: () => void = () => {};
  @Local bin: RecycleBinStore = RecycleBinStore.shared;
  @Local library: LibraryStore = LibraryStore.shared;
  @Local busy: boolean = false;

  private toast(message: string): void {
    AppFeedback.show(this.getUIContext(), message);
  }

  private static dayLabel(timestamp: number): string {
    const day = new Date(timestamp);
    const month = `${day.getMonth() + 1}`.padStart(2, '0');
    const date = `${day.getDate()}`.padStart(2, '0');
    return `${day.getFullYear()}-${month}-${date}`;
  }

  private async perform(action: () => Promise<void>, failure: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try { await action(); }
    catch (error) { this.toast((error as Error).message || failure); }
    finally { this.busy = false; }
  }

  private async restore(entry: RecycleEntry): Promise<void> {
    await this.perform(async () => {
      await this.library.restoreRemoved(entry.book);
      await this.bin.forget([entry.book.id]);
      this.toast(`《${entry.book.title}》已回到书库`);
    }, '恢复失败，请重试');
  }

  private async purge(entry: RecycleEntry): Promise<void> {
    const confirmed = await AppConfirm.ask(this.getUIContext(), {
      title: '彻底删除？',
      message: `《${entry.book.title}》的书籍文件将从设备中删除，之后无法恢复。`,
      confirmText: '删除',
      cancelText: '取消',
      destructive: true
    });
    if (!confirmed) { return; }
    await this.perform(async () => {
      await this.bin.purge([entry.book.id]);
      this.toast('已彻底删除');
    }, '删除失败，请重试');
  }

  private async empty(): Promise<void> {
    const confirmed = await AppConfirm.ask(this.getUIContext(), {
      title: '清空回收站？',
      message: `回收站里的 ${this.bin.entries.length} 本书将被彻底删除，无法恢复。`,
      confirmText: '清空',
      cancelText: '取消',
      destructive: true
    });
    if (!confirmed) { return; }
    await this.perform(async () => {
      await this.bin.empty();
      this.toast('回收站已清空');
    }, '清空失败，请重试');
  }

  @Builder
  entryRow(entry: RecycleEntry) {
    Row({ space: Spacing.sm }) {
      Column({ space: Spacing.xs }) {
        Text(entry.book.title).fontSize(Type.body).fontColor(Palette.textPrimary).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${entry.book.author} · 移除于 ${RecycleBinSheet.dayLabel(entry.removedAt)}`)
          .fontSize(Type.caption).fontColor(Palette.textSecondary).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button('恢复').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
        .height(Size.iconButton).enabled(!this.busy && this.library.ready).onClick(() => { this.restore(entry); })
      Button('删除').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.danger)
        .height(Size.iconButton).enabled(!this.busy).onClick(() => { this.purge(entry); })
    }.width('100%').height(Size.minimumTouch).padding({ left: Spacing.md, right: Spacing.sm })
      .backgroundColor(Palette.surface).borderRadius(Radius.card)
      .accessibilityGroup(true).accessibilityText(`回收站中的${entry.book.title}，可恢复或彻底删除`)
  }

  build() {
    Column({ space: Spacing.md }) {
      Text('最近 7 天移除的书籍保留在这里；恢复后阅读进度与分组不变，清空或到期后彻底删除。')
        .fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
      if (this.bin.entries.length > 0) {
        ForEach(this.bin.entries, (entry: RecycleEntry) => {
          this.entryRow(entry)
        }, (entry: RecycleEntry) => `${entry.book.id}:${entry.removedAt}`)
        Button('清空回收站').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.dangerSoft)
          .fontColor(Palette.danger).width('100%').height(Size.minimumTouch).fontSize(Type.label)
          .enabled(!this.busy).onClick(() => { this.empty(); })
      } else {
        EmptyStateCard({
          icon: $r('sys.symbol.bookshelf'),
          title: '回收站是空的',
          message: '移除书籍后会先保留 7 天，期间可以随时恢复。'
        })
      }
    }.width('100%').padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: AppEnv.safeBottomVp + Spacing.lg })
  }
}
