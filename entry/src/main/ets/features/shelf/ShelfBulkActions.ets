import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { AppConfirm } from '../../core/widgets/feedback/AppConfirm';
import { AppFeedback } from '../../core/widgets/feedback/AppFeedback';
import { BookItem, ShelfViewModel } from './ShelfViewModel';

/** Bulk shelf actions shared by organize mode and the library menu, kept off the page budget. */
export class ShelfBulkActions {
  private static cleanName(title: string): string {
    return title.replace(/[\\/:*?"<>|]/g, '_');
  }

  /** Imports books shared from other apps; unsupported files are skipped silently. */
  static async importShared(host: UIContext, vm: ShelfViewModel, uris: string[]): Promise<void> {
    let added = 0;
    for (const uri of uris) {
      try {
        const result = await vm.library.importFile(uri);
        if (!result.duplicate) { added++; }
      } catch (_) { /* Unsupported shared files are skipped silently. */ }
    }
    if (added > 0) { AppFeedback.show(host, `已从分享导入 ${added} 本`); }
  }

  /** Saves every selected book with the system file picker in one pass. */
  static async exportSelected(host: UIContext, vm: ShelfViewModel): Promise<void> {
    const ids: string[] = vm.selectedIds.slice();
    if (ids.length === 0 || vm.busy) { return; }
    const books: BookItem[] = [];
    for (const id of ids) {
      const book = vm.library.find(id);
      if (book && book.fileName) { books.push(book); }
    }
    if (books.length === 0) { return; }
    try {
      const context = host.getHostContext() as common.UIAbilityContext;
      const names = books.map((book: BookItem) => `${ShelfBulkActions.cleanName(book.title)}${book.fileName.slice(book.fileName.lastIndexOf('.'))}`);
      const suffixes: string[] = [];
      for (const book of books) {
        const suffix = book.fileName.slice(book.fileName.lastIndexOf('.'));
        if (!suffixes.includes(suffix)) { suffixes.push(suffix); }
      }
      const destinations = await new picker.DocumentViewPicker(context).save({
        newFileNames: names, fileSuffixChoices: suffixes
      });
      for (let index = 0; index < destinations.length && index < books.length; index++) {
        await vm.library.exportBook(books[index].id, destinations[index]);
      }
      AppFeedback.show(host, destinations.length > 0 ? `已导出 ${destinations.length} 本` : '导出已取消');
    } catch (error) { AppFeedback.show(host, (error as Error).message || '导出失败或已取消'); }
  }

  /** Removes shelf records whose book file disappeared; the confirm dialog names the count. */
  static async cleanBroken(host: UIContext, vm: ShelfViewModel): Promise<void> {
    const ids: string[] = vm.library.brokenBookIds();
    if (ids.length === 0) { AppFeedback.show(host, '没有失效的书籍记录'); return; }
    const confirmed = await AppConfirm.ask(host, {
      title: `清理 ${ids.length} 条失效书籍记录？`,
      message: '这些书的文件已不在设备上，无法阅读；清理只移除书库记录，不影响其他书籍。',
      confirmText: '清理',
      cancelText: '取消',
      destructive: true
    });
    if (!confirmed) { return; }
    try {
      await vm.library.removeBooks(ids);
      AppFeedback.show(host, `已清理 ${ids.length} 条失效记录`);
    } catch (_) { AppFeedback.show(host, '清理失败，请重试'); }
  }
}
