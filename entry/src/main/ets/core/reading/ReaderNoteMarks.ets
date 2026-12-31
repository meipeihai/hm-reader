import { ReadingNote, ReadingNoteType } from './ReadingNoteModels';

/** Absolute document range of an annotation that should be painted in the text. */
export interface ReaderTextMark {
  id: string;
  start: number;
  end: number;
  color: string;
  type: ReadingNoteType;
}

/** One styled piece of a run: normal text, highlighted text or underlined text. */
export interface ReaderTextSlice {
  text: string;
  fill: string;
  underline: boolean;
  underlineColor: string;
  /** Id of the first note covering this slice ('' when only read-aloud tint applies). */
  noteId: string;
}

/**
 * Turns anchored notes and the speaking sentence into visible spans. Pure helpers keep
 * pagination, scrolling and tests on the same rules instead of duplicating offsets.
 */
export class ReaderNoteMarks {
  static readonly accentFill: string = '#334A90D9';
  static readonly highlightAlpha: string = '40';

  static highlightFill(color: string): string {
    const hex = color.startsWith('#') ? color.slice(1) : color;
    return /^[0-9A-Fa-f]{6}$/.test(hex) ? `#${ReaderNoteMarks.highlightAlpha}${hex.toUpperCase()}` : '#40F6D365';
  }

  static fromNotes(notes: ReadingNote[], bookId: string): ReaderTextMark[] {
    const marks: ReaderTextMark[] = [];
    const target = bookId.trim();
    if (!target) { return marks; }
    for (const note of notes) {
      if (note.bookId !== target || note.endOffset <= note.offset) { continue; }
      marks.push({ id: note.id, start: note.offset, end: note.endOffset, color: note.color, type: note.type });
    }
    marks.sort((left: ReaderTextMark, right: ReaderTextMark) => left.start - right.start);
    return marks;
  }

  static overlapping(marks: ReaderTextMark[], start: number, end: number): ReaderTextMark[] {
    return marks.filter((mark: ReaderTextMark) => mark.end > start && mark.start < end);
  }

  /** Splits `text` at note edges and the spoken range; every returned slice is non-empty. */
  static slices(text: string, absoluteStart: number, marks: ReaderTextMark[],
    accentStart: number = -1, accentEnd: number = -1): ReaderTextSlice[] {
    if (!text) { return []; }
    const absoluteEnd = absoluteStart + text.length;
    const cuts: number[] = [0, text.length];
    const overlaps = ReaderNoteMarks.overlapping(marks, absoluteStart, absoluteEnd);
    for (const mark of overlaps) {
      cuts.push(Math.max(0, mark.start - absoluteStart));
      cuts.push(Math.min(text.length, mark.end - absoluteStart));
    }
    const accented = accentEnd > accentStart && accentEnd > absoluteStart && accentStart < absoluteEnd;
    if (accented) {
      cuts.push(Math.max(0, accentStart - absoluteStart));
      cuts.push(Math.min(text.length, accentEnd - absoluteStart));
    }
    cuts.sort((left: number, right: number) => left - right);
    const slices: ReaderTextSlice[] = [];
    for (let index = 0; index + 1 < cuts.length; index++) {
      const from = cuts[index];
      const to = cuts[index + 1];
      if (to <= from) { continue; }
      const absFrom = absoluteStart + from;
      const absTo = absoluteStart + to;
      let fill = '';
      let underline = false;
      let underlineColor = '';
      let noteId = '';
      let covered = false;
      for (const mark of overlaps) {
        if (mark.end <= absFrom || mark.start >= absTo) { continue; }
        covered = true;
        if (!noteId) { noteId = mark.id; }
        if (mark.type === 'underline') {
          underline = true;
          underlineColor = mark.color;
        } else if (!fill) {
          fill = ReaderNoteMarks.highlightFill(mark.color);
        }
      }
      if (!covered && accented && absFrom >= accentStart && absTo <= accentEnd) {
        fill = ReaderNoteMarks.accentFill;
      }
      slices.push({ text: text.slice(from, to), fill, underline, underlineColor, noteId });
    }
    return slices;
  }
}
