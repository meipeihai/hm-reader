import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { BookItem } from './BookItem';

/** One removed book kept on disk as `recycle_<fileName>` until the bin is emptied or expires. */
export interface RecycleEntry {
  book: BookItem;
  removedAt: number;
}

/** Pure rules of the recycle bin, testable without a device. */
export class RecycleBinModel {
  static readonly keepDays: number = 7;
  static readonly maxEntries: number = 50;
  private static readonly namePattern: RegExp = /^[a-f0-9]{64}\.(txt|epub|pdf|cbz)$/i;

  static entryOf(book: BookItem, removedAt: number): RecycleEntry {
    return { book: book, removedAt: removedAt > 0 ? removedAt : Date.now() };
  }

  /** Drops damaged records, expired ones and duplicates; newest removals come first. */
  static prune(entries: RecycleEntry[], now: number): RecycleEntry[] {
    const fresh: RecycleEntry[] = [];
    const seen: Set<string> = new Set<string>();
    for (const entry of entries) {
      if (!RecycleBinModel.valid(entry)) { continue; }
      if (now - entry.removedAt > RecycleBinModel.keepDays * 24 * 60 * 60 * 1000) { continue; }
      const id = entry.book.id.toLowerCase();
      if (seen.has(id)) { continue; }
      seen.add(id);
      fresh.push(entry);
    }
    fresh.sort((a: RecycleEntry, b: RecycleEntry) => b.removedAt - a.removedAt);
    return fresh.slice(0, RecycleBinModel.maxEntries);
  }

  static valid(entry: RecycleEntry): boolean {
    const book = entry?.book;
    if (!book || !/^[a-f0-9]{64}$/i.test(book.id)) { return false; }
    if (!RecycleBinModel.namePattern.test(book.fileName)) { return false; }
    return Number.isFinite(entry.removedAt) && entry.removedAt > 0;
  }

  static serialize(entries: RecycleEntry[]): string {
    return JSON.stringify(entries.map((entry: RecycleEntry): RecycleEntry =>
      ({ book: entry.book, removedAt: entry.removedAt })));
  }

  static parse(text: string, now: number): RecycleEntry[] {
    if (!text) { return []; }
    let parsed: RecycleEntry[] = [];
    try { parsed = JSON.parse(text) as RecycleEntry[]; } catch (_) { return []; }
    if (!Array.isArray(parsed)) { return []; }
    return RecycleBinModel.prune(parsed.map((entry: RecycleEntry): RecycleEntry => ({
      book: RecycleBinModel.bookOf(entry?.book), removedAt: Number(entry?.removedAt)
    })), now);
  }

  /** Rebuilds a real BookItem; records missing the essential fields are dropped by `valid`. */
  static bookOf(raw: BookItem): BookItem {
    if (!raw) { return new BookItem('', '', 0, '', ''); }
    return new BookItem(String(raw.title ?? ''), String(raw.author ?? ''), Number(raw.progress) || 0,
      String(raw.coverTop ?? ''), String(raw.coverBottom ?? ''), String(raw.id ?? ''), String(raw.fileName ?? ''),
      String(raw.encoding ?? ''), Number(raw.characterCount) || 0, Number(raw.readOffset) || 0,
      Number(raw.importedAt) || 0, Number(raw.lastReadAt) || 0, String(raw.coverPath ?? ''),
      String(raw.customCoverPath ?? ''), Number(raw.sortOrder) || 0, String(raw.folderId ?? ''),
      String(raw.mediaType ?? ''));
  }

  static recyclePath(directory: string, fileName: string): string {
    return `${directory}/recycle_${fileName}`;
  }
}

/** Keeps recently removed books on disk so the shelf can undo a removal for a few days. */
@ObservedV2
export class RecycleBinStore {
  private static instance: RecycleBinStore | undefined = undefined;
  static get shared(): RecycleBinStore {
    if (!RecycleBinStore.instance) {
      RecycleBinStore.instance = new RecycleBinStore();
    }
    return RecycleBinStore.instance;
  }
  @Trace entries: RecycleEntry[] = [];
  @Trace ready: boolean = false;
  private prefs: preferences.Preferences | undefined = undefined;
  private directory: string = '';
  private stored: string = '[]';

  async initialize(context: common.Context, directory: string): Promise<void> {
    this.directory = directory;
    try {
      this.prefs = await preferences.getPreferences(context, { name: 'shelf_recycle_v1' });
      this.adopt(String(await this.prefs.get('entries', '[]')));
      await this.sweep(Date.now());
    } catch (_) {
      this.prefs = undefined;
    }
    this.ready = true;
  }

  private adopt(text: string): void {
    this.entries = RecycleBinModel.parse(text, Date.now());
    this.stored = RecycleBinModel.serialize(this.entries);
  }

  /** Records without a file on disk cannot be restored; orphaned files past retention are deleted. */
  private async sweep(now: number): Promise<void> {
    if (!this.directory) { return; }
    const kept: RecycleEntry[] = [];
    const onDisk: Set<string> = new Set<string>();
    for (const entry of this.entries) {
      const path = RecycleBinModel.recyclePath(this.directory, entry.book.fileName);
      if (fs.accessSync(path)) { kept.push(entry); onDisk.add(entry.book.fileName); }
    }
    for (const name of this.listRecycleFiles()) {
      if (onDisk.has(name.slice('recycle_'.length))) { continue; }
      const path = `${this.directory}/${name}`;
      try {
        const stat = fs.statSync(path);
        if (now - stat.mtime > RecycleBinModel.keepDays * 24 * 60 * 60 * 1000) { await fs.unlink(path); }
      } catch (_) { /* The sweep retries on the next start. */ }
    }
    if (kept.length !== this.entries.length) { await this.persist(kept); }
  }

  private listRecycleFiles(): string[] {
    try {
      return fs.listFileSync(this.directory).filter((name: string) => name.startsWith('recycle_'));
    } catch (_) { return []; }
  }

  /** Called right after the book file was renamed aside; always updates memory, disk when possible. */
  async add(book: BookItem): Promise<void> {
    if (!RecycleBinModel.valid({ book: book, removedAt: Date.now() })) { return; }
    await this.persist(RecycleBinModel.prune([{ book: book, removedAt: Date.now() }, ...this.entries], Date.now()));
  }

  /** Forget entries whose file left the bin (restored or purged) without touching the file. */
  async forget(ids: string[]): Promise<void> {
    const gone = new Set<string>(ids.map((id: string) => id.toLowerCase()));
    await this.persist(this.entries.filter((entry: RecycleEntry) => !gone.has(entry.book.id.toLowerCase())));
  }

  /** Deletes the kept files right away and forgets the entries; failures stay for the next sweep. */
  async purge(ids: string[]): Promise<void> {
    const gone = new Set<string>(ids.map((id: string) => id.toLowerCase()));
    const targets: RecycleEntry[] = this.entries.filter((entry: RecycleEntry) => gone.has(entry.book.id.toLowerCase()));
    for (const entry of targets) {
      try {
        const path = RecycleBinModel.recyclePath(this.directory, entry.book.fileName);
        if (fs.accessSync(path)) { await fs.unlink(path); }
      } catch (_) { /* The next sweep retries leftover files. */ }
    }
    await this.persist(this.entries.filter((entry: RecycleEntry) => !gone.has(entry.book.id.toLowerCase())));
  }

  async empty(): Promise<void> {
    for (const entry of this.entries) {
      try {
        const path = RecycleBinModel.recyclePath(this.directory, entry.book.fileName);
        if (fs.accessSync(path)) { await fs.unlink(path); }
      } catch (_) { /* The next sweep retries leftover files. */ }
    }
    await this.persist([]);
  }

  private async persist(entries: RecycleEntry[]): Promise<void> {
    const text = RecycleBinModel.serialize(entries);
    if (this.prefs) {
      try {
        await this.prefs.put('entries', text);
        await this.prefs.flush();
        this.stored = text;
      } catch (_) {
        try { await this.prefs.put('entries', this.stored); await this.prefs.flush(); } catch (_) { /* Retried later. */ }
        throw new Error('回收站保存失败，书籍已移除但无法恢复');
      }
    }
    this.entries = entries;
  }
}
