/** User-set shelf status, rating and free-form tags. Pure model, no platform imports. */
export type ReadingStatus = 'want' | 'reading' | 'done';

export const READING_STATUS_OPTIONS: ReadingStatus[] = ['want', 'reading', 'done'];

export interface BookStatusRecord {
  status: string;
  /** 0 means unrated; 1..5 is a half-free integer star rating. */
  rating: number;
  tags: string[];
  updatedAt: number;
}

export class BookStatusModel {
  static normalizeStatus(value: string): ReadingStatus {
    if (value === 'want' || value === 'reading' || value === 'done') { return value; }
    return 'want';
  }

  static statusLabel(value: string): string {
    const status = BookStatusModel.normalizeStatus(value);
    if (status === 'reading') { return '在读'; }
    if (status === 'done') { return '已读'; }
    return '想读';
  }

  /** A manual status set by the reader wins; untouched books follow reading progress. */
  static effectiveStatus(record: BookStatusRecord, progress: number): ReadingStatus {
    if (record && record.updatedAt > 0) { return BookStatusModel.normalizeStatus(record.status); }
    if (progress >= 1) { return 'done'; }
    if (progress > 0) { return 'reading'; }
    return 'want';
  }

  static clampRating(value: number): number {
    if (!Number.isFinite(value)) { return 0; }
    return Math.max(0, Math.min(5, Math.round(value)));
  }

  static empty(): BookStatusRecord {
    return { status: 'want', rating: 0, tags: [], updatedAt: 0 };
  }

  /** Splits a raw tag string on Chinese/English commas, semicolons and spaces; dedupes and bounds it. */
  static parseTags(raw: string): string[] {
    const result: string[] = [];
    const parts = raw.split(/[,，、;；\s]+/);
    for (const part of parts) {
      const tag = part.trim().slice(0, 12);
      if (!tag || result.includes(tag)) { continue; }
      result.push(tag);
      if (result.length >= 8) { break; }
    }
    return result;
  }

  static normalizeRecord(raw: Partial<BookStatusRecord> | undefined): BookStatusRecord {
    if (!raw) { return BookStatusModel.empty(); }
    const tags: string[] = [];
    if (Array.isArray(raw.tags)) {
      for (const tag of raw.tags) {
        const text = typeof tag === 'string' ? tag.trim().slice(0, 12) : '';
        if (text && !tags.includes(text) && tags.length < 8) { tags.push(text); }
      }
    }
    return {
      status: BookStatusModel.normalizeStatus(typeof raw.status === 'string' ? raw.status : ''),
      rating: BookStatusModel.clampRating(typeof raw.rating === 'number' ? raw.rating : 0),
      tags: tags,
      updatedAt: Number.isFinite(raw.updatedAt) ? Number(raw.updatedAt) : 0
    };
  }

  static parseMap(json: string): Record<string, BookStatusRecord> {
    const result: Record<string, BookStatusRecord> = {};
    if (!json) { return result; }
    try {
      const parsed = JSON.parse(json) as Record<string, BookStatusRecord>;
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) { return result; }
      for (const key of Object.keys(parsed)) {
        if (key.length === 0 || key.length > 128) { continue; }
        result[key] = BookStatusModel.normalizeRecord(parsed[key]);
      }
    } catch (_error) {
      return {};
    }
    return result;
  }

  static serializeMap(map: Record<string, BookStatusRecord>): string {
    return JSON.stringify(map);
  }

  static recordFor(map: Record<string, BookStatusRecord>, bookId: string): BookStatusRecord {
    return map[bookId] ?? BookStatusModel.empty();
  }

  static matchesTag(record: BookStatusRecord, tag: string): boolean {
    const needle = tag.trim().toLowerCase();
    if (!needle) { return true; }
    return record.tags.some((item: string) => item.toLowerCase() === needle);
  }

  /** All distinct tags across the shelf, sorted for stable filter chips. */
  static collectTags(map: Record<string, BookStatusRecord>): string[] {
    const seen: string[] = [];
    for (const key of Object.keys(map)) {
      for (const tag of map[key].tags) {
        if (!seen.includes(tag)) { seen.push(tag); }
      }
    }
    seen.sort((a: string, b: string) => a.localeCompare(b, 'zh-CN'));
    return seen;
  }
}
