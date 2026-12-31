import { TextFixedPage } from './TextDocument';

/**
 * Groups fixed-layout pages into spreads. `rendition:spread=none` forces single pages;
 * otherwise consecutive pages pair up, honouring OPF page-spread hints (a page marked
 * `left` or `center` always starts a fresh spread and a `right` page closes one).
 */
export class FixedSpread {
  static groups(pages: TextFixedPage[], mode: string = 'auto'): number[][] {
    const result: number[][] = [];
    if (pages.length === 0) { return result; }
    if (mode === 'none') {
      for (let index = 0; index < pages.length; index++) { result.push([index]); }
      return result;
    }
    let index: number = 0;
    while (index < pages.length) {
      const current = pages[index];
      const next = index + 1 < pages.length ? pages[index + 1] : undefined;
      const startsNew = next !== undefined && (next.spread === 'left' || next.spread === 'center');
      const single = current.spread === 'right' || current.spread === 'center';
      if (next === undefined || single || startsNew) {
        result.push([index]);
        index += 1;
      } else {
        result.push([index, index + 1]);
        index += 2;
      }
    }
    return result;
  }

  /** Index of the spread containing `pageIndex` (or the last spread when out of range). */
  static spreadAt(groups: number[][], pageIndex: number): number {
    if (groups.length === 0) { return 0; }
    for (let index = 0; index < groups.length; index++) {
      if (groups[index].includes(pageIndex)) { return index; }
    }
    return pageIndex < 0 ? 0 : groups.length - 1;
  }

  /** True when the reader should show two pages side by side for this spread mode. */
  static allowsSpread(mode: string): boolean { return mode !== 'none'; }
}
