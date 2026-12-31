import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  DEFAULT_NOTE_COLOR,
  MAX_READING_NOTES,
  ReadingNote,
  ReadingNoteCatalog,
  ReadingNoteRecord,
  ReadingNoteStats,
  ReadingNoteType
} from './ReadingNoteModels';

interface ReadingNotesState {
  version: number;
  notes: ReadingNoteRecord[];
}

const PREFS_NAME: string = 'origo_reading_notes_v1';
const STATE_KEY: string = 'notes_json';
const MAX_STATE_BYTES: number = 1048576;

@ObservedV2
export class ReadingNoteStore {
  private static instance: ReadingNoteStore | undefined = undefined;
  static get shared(): ReadingNoteStore {
    if (!ReadingNoteStore.instance) { ReadingNoteStore.instance = new ReadingNoteStore(); }
    return ReadingNoteStore.instance;
  }

  @Trace notes: ReadingNote[] = [];
  /** Bumps on every mutation so rendered text knows when to repaint its marks. */
  @Trace revision: number = 0;
  @Trace error: string = '';
  private prefs: preferences.Preferences | undefined = undefined;
  private queue: Promise<void> = Promise.resolve();

  get ready(): boolean { return this.prefs !== undefined; }
  get count(): number { return this.notes.length; }

  async initialize(context: common.Context): Promise<void> {
    if (this.prefs) { return; }
    try {
      this.prefs = await preferences.getPreferences(context, PREFS_NAME);
      const raw = await this.prefs.get(STATE_KEY, '');
      if (typeof raw === 'string' && raw.length > MAX_STATE_BYTES) {
        this.error = '笔记数据超过 1 MB 上限，未能加载。请先从笔记中心导出备份，再清理部分笔记';
      } else if (typeof raw === 'string' && raw.length > 0) {
        const parsed = JSON.parse(raw) as Partial<ReadingNotesState>;
        if (parsed && Array.isArray(parsed.notes)) {
          const loaded: ReadingNote[] = [];
          let truncated = false;
          for (const item of parsed.notes) {
            if (loaded.length >= MAX_READING_NOTES) { truncated = true; break; }
            const note = ReadingNote.fromRecord(item);
            if (note) { loaded.push(note); }
          }
          loaded.sort((a: ReadingNote, b: ReadingNote) => b.updatedAt - a.updatedAt);
          this.notes = loaded;
          this.revision++;
          if (truncated) { this.error = `笔记超过 ${MAX_READING_NOTES} 条上限，仅显示最近的 ${MAX_READING_NOTES} 条`; }
        }
      }
    } catch (_) {
      this.error = '划线与笔记加载失败，请重启应用后再试';
    }
  }

  notesFor(bookId: string): ReadingNote[] {
    return ReadingNoteCatalog.filter(this.notes, '', 'all', bookId);
  }

  stats(): ReadingNoteStats {
    return ReadingNoteCatalog.stats(this.notes);
  }

  async addNote(
    bookId: string,
    bookTitle: string,
    chapter: string,
    excerpt: string,
    noteText: string,
    type: ReadingNoteType = 'highlight',
    color: string = DEFAULT_NOTE_COLOR,
    offset: number = 0,
    endOffset: number = -1
  ): Promise<ReadingNote> {
    if (!bookId.trim()) { throw new Error('无法保存笔记，请重新打开书籍后再试'); }
    if (!excerpt.trim() && !noteText.trim()) { throw new Error('请先输入笔记或摘录内容'); }
    if (this.notes.length >= MAX_READING_NOTES) {
      throw new Error(`笔记数量已达上限（${MAX_READING_NOTES} 条），请从笔记中心导出后清理部分笔记`);
    }
    const created = new ReadingNote('', bookId, bookTitle, chapter, excerpt, noteText, type, color, offset,
      Date.now(), Date.now(), endOffset);
    const next = [created, ...this.notes];
    this.notes = next;
    this.revision++;
    await this.persist();
    return created;
  }

  async updateNote(id: string, noteText: string, type: ReadingNoteType, color: string): Promise<void> {
    const next: ReadingNote[] = [];
    let changed = false;
    for (const item of this.notes) {
      if (item.id === id) {
        next.push(item.withEdit(noteText, type, color));
        changed = true;
      } else {
        next.push(item);
      }
    }
    if (!changed) { return; }
    next.sort((a: ReadingNote, b: ReadingNote) => b.updatedAt - a.updatedAt);
    this.notes = next;
    this.revision++;
    await this.persist();
  }

  async removeNote(id: string): Promise<void> {
    const next = this.notes.filter((item: ReadingNote) => item.id !== id);
    if (next.length === this.notes.length) { return; }
    this.notes = next;
    this.revision++;
    await this.persist();
  }

  async removeBookNotes(bookId: string): Promise<void> {
    const next = this.notes.filter((item: ReadingNote) => item.bookId !== bookId);
    if (next.length === this.notes.length) { return; }
    this.notes = next;
    this.revision++;
    await this.persist();
  }

  async upsertSyncedNote(note: ReadingNote): Promise<void> {
    const idx = this.notes.findIndex((item: ReadingNote) => item.id === note.id);
    const next = this.notes.slice();
    if (idx >= 0) {
      next[idx] = note;
    } else {
      if (this.notes.length >= MAX_READING_NOTES) {
        throw new Error(`笔记数量已达上限（${MAX_READING_NOTES} 条），请从笔记中心导出后清理部分笔记`);
      }
      next.unshift(note);
    }
    next.sort((a: ReadingNote, b: ReadingNote) => b.updatedAt - a.updatedAt);
    this.notes = next;
    this.revision++;
    await this.persist();
  }

  async mergeRecords(records: ReadingNoteRecord[]): Promise<number> {
    if (!Array.isArray(records) || records.length === 0) { return 0; }
    const byId = new Map<string, ReadingNote>();
    for (const existing of this.notes) {
      byId.set(existing.id, existing);
    }
    let added = 0;
    let changed = false;
    for (const raw of records) {
      const candidate = ReadingNote.fromRecord(raw);
      if (!candidate) { continue; }
      const current = byId.get(candidate.id);
      if (!current) {
        byId.set(candidate.id, candidate);
        added++;
        changed = true;
      } else if (candidate.updatedAt > current.updatedAt) {
        byId.set(candidate.id, candidate);
        changed = true;
      }
    }
    if (!changed) { return 0; }
    if (byId.size > MAX_READING_NOTES) {
      throw new Error(`合并后笔记将超过 ${MAX_READING_NOTES} 条上限，请先导出并清理部分笔记`);
    }
    const merged = Array.from(byId.values())
      .sort((a: ReadingNote, b: ReadingNote) => b.updatedAt - a.updatedAt);
    this.notes = merged;
    this.revision++;
    await this.persist();
    return added;
  }

  private persist(): Promise<void> {
    this.queue = this.queue.then(async () => {
      if (!this.prefs) { return; }
      const state: ReadingNotesState = {
        version: 1,
        notes: this.notes.map((item: ReadingNote) => item.toRecord())
      };
      const raw = JSON.stringify(state);
      if (raw.length > MAX_STATE_BYTES) {
        // Keep the last valid record instead of overwriting it with a truncated or unreadable state.
        this.error = '笔记数据超过 1 MB 上限，本次更改未保存。请先从笔记中心导出，再清理部分笔记';
        return;
      }
      await this.prefs.put(STATE_KEY, raw);
      await this.prefs.flush();
      this.error = '';
    }).catch(() => {
      this.error = '划线与笔记保存失败，请重试';
    });
    return this.queue;
  }
}
