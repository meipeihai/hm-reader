import { TextRun } from '../../core/library/TextDocument';

export interface ReaderFragmentExtra {
  runs?: TextRun[];
  listMarker?: string;
  listLevel?: number;
  quote?: boolean;
  rule?: boolean;
  cells?: string[];
  tableHeader?: boolean;
  align?: string;
  imageWidth?: number;
  lineHeight?: number;
  leftInset?: number;
  rightInset?: number;
  wordBreak?: string;
  cover?: boolean;
  pre?: boolean;
}

/** One painted block on a page: a paragraph piece, rule, image, cover or table row. */
export class ReaderFragment {
  readonly text: string;
  readonly offset: number;
  readonly paragraphIndex: number;
  readonly heading: boolean;
  readonly top: number;
  readonly bottom: number;
  readonly height: number;
  readonly image: string;
  readonly firstLine: boolean;
  readonly indentChars: number;
  readonly centered: boolean;
  readonly runs: TextRun[];
  readonly listMarker: string;
  readonly listLevel: number;
  readonly quote: boolean;
  readonly rule: boolean;
  readonly cells: string[];
  readonly tableHeader: boolean;
  readonly align: string;
  readonly imageWidth: number;
  readonly lineHeightScale: number;
  readonly leftInsetEm: number;
  readonly rightInsetEm: number;
  readonly wordBreak: string;
  readonly cover: boolean;
  readonly pre: boolean;
  constructor(text: string, offset: number, paragraphIndex: number,
    heading: boolean, top: number, bottom: number, height: number, image: string = '',
    firstLine: boolean = true, indentChars: number = 0, centered: boolean = false,
    extra?: ReaderFragmentExtra) {
    this.text = text; this.offset = offset; this.paragraphIndex = paragraphIndex;
    this.heading = heading; this.top = top; this.bottom = bottom; this.height = height;
    this.image = image; this.firstLine = firstLine; this.indentChars = indentChars; this.centered = centered;
    this.runs = extra?.runs ?? []; this.listMarker = extra?.listMarker ?? ''; this.listLevel = extra?.listLevel ?? 0;
    this.quote = extra?.quote === true; this.rule = extra?.rule === true; this.cells = extra?.cells ?? [];
    this.tableHeader = extra?.tableHeader === true; this.align = extra?.align ?? '';
    this.imageWidth = extra?.imageWidth ?? 0; this.lineHeightScale = extra?.lineHeight ?? 0;
    this.leftInsetEm = extra?.leftInset ?? 0; this.rightInsetEm = extra?.rightInset ?? 0;
    this.wordBreak = extra?.wordBreak ?? ''; this.cover = extra?.cover === true;
    this.pre = extra?.pre === true;
  }
}

export class ReaderLeaf {
  readonly chapterIndex: number;
  readonly pageIndex: number;
  readonly fragments: ReaderFragment[];
  constructor(chapterIndex: number, pageIndex: number, fragments: ReaderFragment[]) {
    this.chapterIndex = chapterIndex; this.pageIndex = pageIndex; this.fragments = fragments;
  }
  get offset(): number { return this.fragments[0].offset; }
  get endOffset(): number {
    const last = this.fragments[this.fragments.length - 1];
    return last.offset + last.text.length;
  }
  get lastParagraph(): number { return this.fragments[this.fragments.length - 1].paragraphIndex; }
}
