import { resourceManager } from '@kit.LocalizationKit';

/**
 * Lightweight resource-backed UI strings. Call `install` once when a page appears;
 * any key missing from the active locale falls back to the bundled Chinese literal,
 * so offline builds and unit tests without a resource manager stay deterministic.
 */
export class UIString {
  private static values: Record<string, string> = {};

  static register(key: string, fallback: string): void {
    if (UIString.values[key] === undefined) { UIString.values[key] = fallback; }
  }

  static install(manager: resourceManager.ResourceManager | undefined): void {
    if (!manager) { return; }
    for (const key of Object.keys(UIString.values)) {
      try { UIString.values[key] = manager.getStringByNameSync(key); }
      catch (_) { /* Keep the fallback literal when a locale omits the key. */ }
    }
  }

  static get(key: string, fallback: string): string {
    return UIString.values[key] ?? fallback;
  }

  static keys(): string[] {
    return Object.keys(UIString.values);
  }
}

UIString.register('tab_page', '页面');
UIString.register('tab_background', '背景');
UIString.register('tab_text', '文字');
UIString.register('tab_paragraph', '段落');
UIString.register('tab_turn', '翻页');
UIString.register('tab_diag', '诊断');
UIString.register('action_save', '保存');
UIString.register('action_cancel', '取消');
UIString.register('action_apply', '应用');
UIString.register('action_sync', '立即同步');
UIString.register('action_reset', '恢复默认');
UIString.register('action_delete', '删除');
UIString.register('action_use', '套用');
UIString.register('label_prev_chapter', '上一章');
UIString.register('label_next_chapter', '下一章');
UIString.register('label_progress', '整体进度');
UIString.register('label_note', '记笔记');
UIString.register('status_offline', '未开启');
UIString.register('status_syncing', '正在同步…');
