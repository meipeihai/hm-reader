import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { BackupCipher } from '../backup/BackupCipher';
import { BookItem } from '../library/BookItem';
import { ReadingBookmark } from '../library/ReadingBookmark';
import { ReaderLayout } from '../library/ReaderLayout';
import { LibraryStore } from '../library/LibraryStore';
import { ReadingNote } from '../reading/ReadingNoteModels';
import { ReadingNoteStore } from '../reading/ReadingNoteStore';
import { CloudSyncClient } from './CloudSyncClient';
import { CloudSnapshot, CloudSyncConfig, mergeCloudSnapshots, parseCloudSnapshot, serializeCloudSnapshot } from './CloudSyncModel';

const PREFS_NAME: string = 'reader_cloud_sync_v1';
const KEY_CONFIG: string = 'config_json';

/** Optional WebDAV sync of metadata, progress, bookmarks, notes and per-book layouts.
 * Book binaries stay on the device; everything uploaded is AES-256-GCM encrypted. */
@ObservedV2
export class CloudSyncService {
  private static instance: CloudSyncService = new CloudSyncService();
  static get shared(): CloudSyncService { return CloudSyncService.instance; }

  @Trace config: CloudSyncConfig = new CloudSyncConfig();
  @Trace busy: boolean = false;
  @Trace status: string = '未开启';
  @Trace lastError: string = '';
  private prefs: preferences.Preferences | undefined = undefined;

  async initialize(context: common.Context): Promise<void> {
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREFS_NAME });
      const raw = String(await this.prefs.get(KEY_CONFIG, ''));
      if (raw) {
        const parsed = JSON.parse(raw) as CloudSyncConfig;
        this.config = CloudSyncConfig.copy(parsed);
      }
      if (!this.config.deviceId) {
        this.config.deviceId = `dusk-${Date.now().toString(36)}-${Math.floor(Math.random() * 1e6).toString(36)}`;
        await this.save();
      }
      this.status = this.config.enabled ? '已开启，等待同步' : '未开启';
    } catch (error) {
      console.warn('[DuskGlow] cloud sync preferences unavailable: ' + (error as Error).message);
    }
  }

  async save(): Promise<void> {
    if (!this.prefs) { return; }
    try {
      await this.prefs.put(KEY_CONFIG, JSON.stringify(this.config));
      await this.prefs.flush();
    } catch (error) {
      console.warn('[DuskGlow] cloud sync config save failed: ' + (error as Error).message);
    }
  }

  async configure(next: CloudSyncConfig): Promise<void> {
    this.config = CloudSyncConfig.copy(next);
    await this.save();
    this.status = this.config.enabled ? '已开启，等待同步' : '未开启';
  }

  private localSnapshot(): CloudSnapshot {
    const library = LibraryStore.shared;
    const layouts: Record<string, string> = {};
    for (const book of library.books) {
      const layout = library.bookLayout(book.id);
      if (layout) { layouts[book.id] = JSON.stringify(layout); }
    }
    return {
      schema: 1, updatedAt: Date.now(), deviceId: this.config.deviceId,
      books: library.books.slice(), bookmarks: library.bookmarks.slice(),
      notes: ReadingNoteStore.shared.notes.slice(), layouts: layouts
    };
  }

  private async applySnapshot(snapshot: CloudSnapshot): Promise<void> {
    const library = LibraryStore.shared;
    const notes = ReadingNoteStore.shared;
    const byId = new Map<string, BookItem>();
    for (const book of library.books) { byId.set(book.id, book); }
    for (const remote of snapshot.books) {
      if (!remote || typeof remote.id !== 'string') { continue; }
      const local = byId.get(remote.id);
      if (!local) {
        if (remote.lastReadAt > 0) { await library.applySyncedMembership(remote.id, remote.folderId ?? '', remote.sortOrder ?? 0, remote.lastReadAt); }
        continue;
      }
      if (remote.lastReadAt > local.lastReadAt) {
        await library.applySyncedPosition(remote.id, remote.readOffset, remote.progress >= 1, remote.lastReadAt);
        await library.applySyncedMembership(remote.id, remote.folderId ?? '', remote.sortOrder ?? 0, remote.lastReadAt);
      }
    }
    const marks = new Map<string, ReadingBookmark>();
    for (const mark of library.bookmarks) { marks.set(mark.key, mark); }
    for (const mark of snapshot.bookmarks) {
      if (mark && mark.bookId && !marks.has(`${mark.bookId}:${mark.offset}`)) {
        try { await library.addBookmark(new ReadingBookmark(mark.bookId, mark.offset, mark.chapter ?? '', mark.excerpt ?? '', mark.createdAt ?? 0)); } catch (_) { continue; }
      }
    }
    for (const note of snapshot.notes) {
      if (note && note.id && note.bookId) { await notes.upsertSyncedNote(note as ReadingNote); }
    }
    for (const id of Object.keys(snapshot.layouts)) {
      if (library.bookLayout(id)) { continue; }
      try {
        const layout = JSON.parse(snapshot.layouts[id]) as ReaderLayout;
        if (layout && typeof layout.lineHeight === 'number') { await library.saveBookLayout(id, layout); }
      } catch (_) { continue; }
    }
  }

  private encode(text: string, passphrase: string): Promise<string> {
    const bytes = new util.TextEncoder().encodeInto(text);
    const helper = new util.Base64Helper();
    return BackupCipher.encrypt(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer, passphrase)
      .then((sealed: ArrayBuffer): string => helper.encodeToStringSync(new Uint8Array(sealed)));
  }

  private decode(base64: string, passphrase: string): Promise<string> {
    const sealed = new util.Base64Helper().decodeSync(base64);
    const buffer = sealed.buffer.slice(sealed.byteOffset, sealed.byteOffset + sealed.byteLength) as ArrayBuffer;
    return BackupCipher.decrypt(buffer, passphrase)
      .then((plain: ArrayBuffer): string => new util.TextDecoder().decodeToString(new Uint8Array(plain)));
  }

  /** Returns true when a sync actually completed; network failures degrade to local-only. */
  async syncNow(): Promise<boolean> {
    if (this.busy) { return false; }
    if (!this.config.enabled || !CloudSyncConfig.valid(this.config)) {
      this.lastError = '请先开启同步并填写有效的 WebDAV 地址与加密口令';
      this.status = '配置不完整';
      return false;
    }
    this.busy = true;
    this.status = '正在同步…';
    this.lastError = '';
    try {
      const local = this.localSnapshot();
      const remoteText = await CloudSyncClient.download(this.config);
      let merged = local;
      if (remoteText) {
        const remote = parseCloudSnapshot(await this.decode(remoteText, this.config.passphrase));
        merged = mergeCloudSnapshots(local, remote).snapshot;
        await this.applySnapshot(remote);
      }
      const payload = await this.encode(serializeCloudSnapshot(merged), this.config.passphrase);
      await CloudSyncClient.upload(this.config, payload);
      this.config.lastSyncAt = Date.now();
      await this.save();
      this.status = `同步完成 · ${new Date(this.config.lastSyncAt).toLocaleTimeString()}`;
      return true;
    } catch (error) {
      this.lastError = (error as Error).message || '同步失败，本地数据未受影响';
      this.status = '离线，已保留本地数据';
      return false;
    } finally {
      this.busy = false;
    }
  }
}
