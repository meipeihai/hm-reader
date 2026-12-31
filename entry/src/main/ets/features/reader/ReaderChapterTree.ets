import { TextChapter } from '../../core/library/TextDocument';

/** One visible row of the collapsible table of contents. */
export interface ChapterTreeRow {
  index: number;
  level: number;
  hasChildren: boolean;
  expanded: boolean;
}

/**
 * Pure tree helpers for the nested EPUB table of contents. A chapter owns every
 * following entry with a deeper level; collapsing hides that whole range.
 */
export class ReaderChapterTree {
  static hasChildren(chapters: TextChapter[], index: number): boolean {
    if (index < 0 || index + 1 >= chapters.length) { return false; }
    const level = chapters[index].level ?? 0;
    return (chapters[index + 1].level ?? 0) > level;
  }

  static subtreeEnd(chapters: TextChapter[], index: number): number {
    if (index < 0 || index >= chapters.length) { return chapters.length; }
    const level = chapters[index].level ?? 0;
    let end = index + 1;
    while (end < chapters.length && (chapters[end].level ?? 0) > level) { end++; }
    return end;
  }

  /** Parent chain (outermost first) of the chapter at `index`. */
  static ancestors(chapters: TextChapter[], index: number): number[] {
    const stack: number[] = [];
    if (index < 0 || index >= chapters.length) { return stack; }
    for (let cursor = 0; cursor < index; cursor++) {
      const level = chapters[cursor].level ?? 0;
      while (stack.length > 0 && (chapters[stack[stack.length - 1]].level ?? 0) >= level) { stack.pop(); }
      stack.push(cursor);
    }
    const targetLevel = chapters[index].level ?? 0;
    while (stack.length > 0 && (chapters[stack[stack.length - 1]].level ?? 0) >= targetLevel) { stack.pop(); }
    return stack;
  }

  /** Collapse every parent branch except the ones leading to the current chapter. */
  static defaultCollapsed(chapters: TextChapter[], currentIndex: number): number[] {
    const keep = ReaderChapterTree.ancestors(chapters, currentIndex);
    if (currentIndex >= 0 && currentIndex < chapters.length) { keep.push(currentIndex); }
    const collapsed: number[] = [];
    for (let index = 0; index < chapters.length; index++) {
      if (ReaderChapterTree.hasChildren(chapters, index) && keep.indexOf(index) < 0) { collapsed.push(index); }
    }
    return collapsed;
  }

  static visibleRows(chapters: TextChapter[], collapsed: number[]): ChapterTreeRow[] {
    const rows: ChapterTreeRow[] = [];
    let index = 0;
    while (index < chapters.length) {
      const level = chapters[index].level ?? 0;
      const children = ReaderChapterTree.hasChildren(chapters, index);
      const folded = children && collapsed.indexOf(index) >= 0;
      rows.push({ index, level, hasChildren: children, expanded: children && !folded });
      index = folded ? ReaderChapterTree.subtreeEnd(chapters, index) : index + 1;
    }
    return rows;
  }

  static toggle(collapsed: number[], index: number): number[] {
    const next: number[] = collapsed.filter((item: number) => item !== index);
    if (next.length === collapsed.length) { next.push(index); }
    return next.sort((left: number, right: number) => left - right);
  }

  /** Locates the chapter whose paragraph matches the reader's current position. */
  static currentIndex(chapters: TextChapter[], paragraphIndex: number): number {
    let found = 0;
    for (let index = 0; index < chapters.length; index++) {
      if (chapters[index].paragraphIndex > paragraphIndex) { break; }
      if (chapters[index].paragraphIndex === paragraphIndex) { return index; }
      found = index;
    }
    return found;
  }
}
