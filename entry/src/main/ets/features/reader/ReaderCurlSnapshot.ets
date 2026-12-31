import { image } from '@kit.ImageKit';
import { FontCatalog } from '../../core/fonts/FontCatalog';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderType } from '../../core/theme/Tokens';
import { ReaderLeaf } from './ReaderModel';
import { ReaderLeafView } from './ReaderLeafView';

/**
 * Offscreen snapshot source for the real page curl. It lives outside the visible
 * viewport so neighbouring pages can be rendered into PixelMaps without ever
 * stacking their text over the page the reader is looking at.
 */
@ComponentV2
export struct ReaderCurlSnapshot {
  @Param page: ReaderLeaf | undefined = undefined;
  @Param pageToken: number = 0;
  @Param fontSize: number = ReaderType.defaultSize;
  @Param fontFamily: string = FontCatalog.systemFamily;
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param surfaceWidth: number = 0;
  @Param surfaceHeight: number = 0;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param horizontalMargin: number = 0;
  @Param lineHeight: number = ReaderType.lineHeightRatio;
  @Param paragraphGap: number = ReaderType.paragraphGap;
  @Param letterSpacing: number = 0;
  @Param fontWeight: number = FontWeight.Normal;
  @Param paragraphIndent: number = 0;
  @Param textJustify: boolean = false;
  @Param transparent: boolean = false;

  build() {
    Column() {
      ReaderLeafView({ page: this.page, pageToken: this.pageToken, fontSize: this.fontSize,
        fontFamily: this.fontFamily, palette: this.palette, transparent: this.transparent,
        topInset: this.topInset, bottomInset: this.bottomInset, horizontalMargin: this.horizontalMargin,
        lineHeight: this.lineHeight, paragraphGap: this.paragraphGap,
        letterSpacing: this.letterSpacing, fontWeight: this.fontWeight,
        paragraphIndent: this.paragraphIndent, textJustify: this.textJustify })
    }.width(this.surfaceWidth).height(this.surfaceHeight)
      .position({ x: -this.surfaceWidth * 3, y: 0 })
      .id('readerCurlSnapshot')
      .hitTestBehavior(HitTestMode.None)
  }
}

/** Result of one snapshot batch: current, next and previous page bitmaps. */
export type CurlSnapshotSet = (image.PixelMap | undefined)[];

/**
 * Drives the offscreen component through current/next/previous pages, waiting one
 * frame between each so getSync sees freshly rendered text. A token cancels any
 * in-flight batch when the page, layout or turn mode changes.
 */
export class ReaderCurlSnapshotter {
  private token: number = 0;
  private setPage: (page: ReaderLeaf | undefined) => void;
  private grab: () => image.PixelMap | undefined;
  private commit: (maps: CurlSnapshotSet) => void;

  constructor(setPage: (page: ReaderLeaf | undefined) => void,
    grab: () => image.PixelMap | undefined, commit: (maps: CurlSnapshotSet) => void) {
    this.setPage = setPage;
    this.grab = grab;
    this.commit = commit;
  }

  cancel(): void {
    this.token++;
    this.setPage(undefined);
  }

  capture(current: ReaderLeaf | undefined, next: ReaderLeaf | undefined, previous: ReaderLeaf | undefined): void {
    const token = ++this.token;
    const pages: (ReaderLeaf | undefined)[] = [current, next, previous];
    const maps: CurlSnapshotSet = [undefined, undefined, undefined];
    const step = (index: number): void => {
      if (token !== this.token) { return; }
      if (index >= pages.length) {
        this.setPage(undefined);
        this.commit(maps);
        return;
      }
      this.setPage(pages[index]);
      setTimeout(() => {
        if (token !== this.token) { return; }
        try { maps[index] = this.grab(); }
        catch (error) { console.warn('[DuskGlow] curl snapshot skipped: ' + (error as Error).message); }
        step(index + 1);
      }, 24);
    };
    step(0);
  }
}
