import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BookStatusModel, BookStatusRecord, ReadingStatus } from './BookStatusModel';

const PREFS_NAME: string = 'reader_book_status_v1';
const KEY_MAP: string = 'map';

/** Persists shelf status, rating and tags per book id in a single preferences entry. */
@ObservedV2
export class BookStatusStore {
  private static instance: BookStatusStore = new BookStatusStore();
  static get shared(): BookStatusStore { return BookStatusStore.instance; }

  @Trace map: Record<string, BookStatusRecord> = {};
  @Trace ready: boolean = false;
  private prefs: preferences.Preferences | undefined = undefined;

  async initialize(context: common.Context): Promise<void> {
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREFS_NAME });
      this.map = BookStatusModel.parseMap(String(await this.prefs.get(KEY_MAP, '{}')));
    } catch (_) {
      this.prefs = undefined;
    }
    this.ready = true;
  }

  record(bookId: string): BookStatusRecord {
    return BookStatusModel.recordFor(this.map, bookId);
  }

  async setStatus(bookId: string, status: ReadingStatus): Promise<void> {
    const current = this.record(bookId);
    await this.write(bookId, { status: status, rating: current.rating, tags: current.tags, updatedAt: Date.now() });
  }

  async setRating(bookId: string, rating: number): Promise<void> {
    const current = this.record(bookId);
    await this.write(bookId, {
      status: current.status, rating: BookStatusModel.clampRating(rating), tags: current.tags, updatedAt: Date.now()
    });
  }

  async setTags(bookId: string, rawTags: string): Promise<void> {
    const current = this.record(bookId);
    await this.write(bookId, {
      status: current.status, rating: current.rating, tags: BookStatusModel.parseTags(rawTags), updatedAt: Date.now()
    });
  }

  private async write(bookId: string, record: BookStatusRecord): Promise<void> {
    if (!bookId) { return; }
    const copy: Record<string, BookStatusRecord> = {};
    for (const key of Object.keys(this.map)) { copy[key] = this.map[key]; }
    copy[bookId] = record;
    this.map = copy;
    if (!this.prefs) { return; }
    try {
      await this.prefs.put(KEY_MAP, BookStatusModel.serializeMap(copy));
      await this.prefs.flush();
    } catch (_) {
      // Keep the in-memory change; the next successful write persists the whole map again.
    }
  }

  allTags(): string[] {
    return BookStatusModel.collectTags(this.map);
  }

  matchesTag(bookId: string, tag: string): boolean {
    if (!tag) { return true; }
    return BookStatusModel.matchesTag(this.record(bookId), tag);
  }
}
