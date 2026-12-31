import { BookItem } from '../library/BookItem';
import { ReadingBookmark } from '../library/ReadingBookmark';
import { ReadingNoteRecord } from '../reading/ReadingNoteModels';

/** User-configured WebDAV endpoint for optional, explicit cloud sync (off by default). */
export class CloudSyncConfig {
  url: string = '';
  username: string = '';
  passphrase: string = '';
  enabled: boolean = false;
  autoSync: boolean = false;
  lastSyncAt: number = 0;
  deviceId: string = '';

  static normalizeUrl(raw: string): string {
    const trimmed = raw.trim().replace(/\/+$/, '');
    if (!/^https?:\/\/[^\s]+$/i.test(trimmed)) { return ''; }
    return trimmed;
  }

  static endpoint(raw: string): string {
    const base = CloudSyncConfig.normalizeUrl(raw);
    return base ? `${base}/duskglow-sync.bin` : '';
  }

  static valid(raw: CloudSyncConfig): boolean {
    return CloudSyncConfig.normalizeUrl(raw.url) !== '' && raw.passphrase.length >= 4;
  }

  static copy(raw: CloudSyncConfig): CloudSyncConfig {
    const value = new CloudSyncConfig();
    value.url = raw.url; value.username = raw.username; value.passphrase = raw.passphrase;
    value.enabled = raw.enabled; value.autoSync = raw.autoSync;
    value.lastSyncAt = raw.lastSyncAt; value.deviceId = raw.deviceId;
    return value;
  }
}

/** Encrypted payload exchanged between devices; book binaries stay local. */
export interface CloudSnapshot {
  schema: number;
  updatedAt: number;
  deviceId: string;
  books: BookItem[];
  bookmarks: ReadingBookmark[];
  notes: ReadingNoteRecord[];
  layouts: Record<string, string>;
}

export interface CloudMergeResult {
  snapshot: CloudSnapshot;
  conflicts: number;
  appliedBooks: number;
  appliedNotes: number;
}

export const CLOUD_SNAPSHOT_SCHEMA: number = 1;
export const CLOUD_MAX_BYTES: number = 4 * 1024 * 1024;

/** Parses and validates a decrypted snapshot before any of its records reach local stores. */
export function parseCloudSnapshot(text: string): CloudSnapshot {
  if (!text || text.length > CLOUD_MAX_BYTES) { throw new Error('云端同步数据过大或为空'); }
  const value = JSON.parse(text) as CloudSnapshot;
  if (!value || value.schema !== CLOUD_SNAPSHOT_SCHEMA || !Array.isArray(value.books) ||
    !Array.isArray(value.bookmarks) || !Array.isArray(value.notes)) {
    throw new Error('云端同步数据格式不正确');
  }
  if (value.books.length > 2000 || value.bookmarks.length > 10000 || value.notes.length > 2000) {
    throw new Error('云端同步数据超出上限');
  }
  const layouts: Record<string, string> = {};
  if (value.layouts && typeof value.layouts === 'object') {
    for (const key of Object.keys(value.layouts)) {
      if (/^[a-f0-9]{64}$/i.test(key) && typeof value.layouts[key] === 'string') {
        layouts[key] = value.layouts[key].slice(0, 4096);
      }
    }
  }
  return {
    schema: CLOUD_SNAPSHOT_SCHEMA,
    updatedAt: Number.isFinite(value.updatedAt) ? value.updatedAt : 0,
    deviceId: typeof value.deviceId === 'string' ? value.deviceId.slice(0, 64) : '',
    books: value.books,
    bookmarks: value.bookmarks,
    notes: value.notes,
    layouts: layouts
  };
}

export function serializeCloudSnapshot(snapshot: CloudSnapshot): string {
  return JSON.stringify({
    schema: CLOUD_SNAPSHOT_SCHEMA, updatedAt: snapshot.updatedAt, deviceId: snapshot.deviceId,
    books: snapshot.books, bookmarks: snapshot.bookmarks, notes: snapshot.notes, layouts: snapshot.layouts
  });
}

/** Last-write-wins merge by book id / note id / bookmark key; preserves newer local state. */
export function mergeCloudSnapshots(local: CloudSnapshot, remote: CloudSnapshot): CloudMergeResult {
  const books = new Map<string, BookItem>();
  let conflicts = 0;
  let appliedBooks = 0;
  for (const book of local.books) { books.set(book.id, book); }
  for (const book of remote.books) {
    if (!book || typeof book.id !== 'string') { continue; }
    const current = books.get(book.id);
    if (!current) { books.set(book.id, book); appliedBooks++; continue; }
    if (book.lastReadAt > current.lastReadAt) {
      if (Math.abs(book.lastReadAt - current.lastReadAt) > 1000) { conflicts++; }
      books.set(book.id, book); appliedBooks++;
    }
  }
  const bookmarks = new Map<string, ReadingBookmark>();
  for (const mark of local.bookmarks) {
    if (mark && typeof mark.bookId === 'string') { bookmarks.set(`${mark.bookId}:${mark.offset}`, mark); }
  }
  for (const mark of remote.bookmarks) {
    if (!mark || typeof mark.bookId !== 'string' || !Number.isFinite(mark.offset)) { continue; }
    const key = `${mark.bookId}:${mark.offset}`;
    if (!bookmarks.has(key)) { bookmarks.set(key, mark); }
  }
  const notes = new Map<string, ReadingNoteRecord>();
  for (const note of local.notes) {
    if (note && typeof note.id === 'string') { notes.set(note.id, note); }
  }
  let appliedNotes = 0;
  for (const note of remote.notes) {
    if (!note || typeof note.id !== 'string') { continue; }
    const id = note.id;
    const current = notes.get(id);
    if (!current || note.updatedAt > current.updatedAt) {
      if (current) { conflicts++; }
      notes.set(id, note); appliedNotes++;
    }
  }
  const layouts: Record<string, string> = {};
  for (const id of Object.keys(local.layouts)) { layouts[id] = local.layouts[id]; }
  for (const id of Object.keys(remote.layouts)) {
    if (!layouts[id]) { layouts[id] = remote.layouts[id]; }
  }
  const mergedBooks: BookItem[] = [];
  for (const book of books.values()) { mergedBooks.push(book); }
  const mergedMarks: ReadingBookmark[] = [];
  for (const mark of bookmarks.values()) { mergedMarks.push(mark); }
  const mergedNotes: ReadingNoteRecord[] = [];
  for (const note of notes.values()) { mergedNotes.push(note); }
  return {
    snapshot: {
      schema: CLOUD_SNAPSHOT_SCHEMA,
      updatedAt: Math.max(local.updatedAt, remote.updatedAt, Date.now()),
      deviceId: local.deviceId,
      books: mergedBooks,
      bookmarks: mergedMarks,
      notes: mergedNotes,
      layouts: layouts
    },
    conflicts: conflicts,
    appliedBooks: appliedBooks,
    appliedNotes: appliedNotes
  };
}
