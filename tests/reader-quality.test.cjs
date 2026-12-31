const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');

function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@(Concurrent|ObservedV2)\r?\n/gm, '').replace(/@Trace /g, '');
  return new Function(...Object.keys(dependencies),
    stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn {${names}};`)(...Object.values(dependencies));
}

const { TextDocument, TextParagraph, TextChapter } = load('core/library/TextDocument.ets', 'TextDocument, TextParagraph, TextChapter');
const { FixedSpread } = load('core/library/FixedSpread.ets', 'FixedSpread');
const { ReaderImageBook } = load('core/library/ReaderImageBook.ets', 'ReaderImageBook');
const { TextSearch } = load('core/library/TextSearch.ets', 'TextSearch');
const { ReaderNoteMarks } = load('core/reading/ReaderNoteMarks.ets', 'ReaderNoteMarks');
const { ReaderBrightness } = load('features/reader/ReaderBrightness.ets', 'ReaderBrightness');
const { TextCache } = load('core/library/TextCache.ets', 'TextCache',
  { TextDocument, TextParagraph, TextChapter, fs: {}, LocalFiles: {} });
const { CacheCleaner } = load('core/sync/CacheCleaner.ets', 'CacheCleaner', { common: {}, fs: {} });
const { ReaderTypography, ReaderType, ReaderLayoutLimits } = load('core/theme/ReaderTokens.ets', 'ReaderTypography, ReaderType, ReaderLayoutLimits');
const { Spacing } = load('core/theme/Metrics.ets', 'Spacing');
const { ReaderFragment, ReaderLeaf } = load('features/reader/ReaderModel.ets', 'ReaderFragment, ReaderLeaf');
const { ReaderFontMetrics } = load('features/reader/ReaderFontMetrics.ets', 'ReaderFontMetrics');
const { ReaderPagination } = load('features/reader/ReaderPagination.ets', 'ReaderPagination',
  { ReaderType, ReaderLayoutLimits, Spacing, ReaderFragment, ReaderLeaf, ReaderFontMetrics });
const { ReaderPageTuner, ReaderPageTuneWatch } = load('features/reader/ReaderPageTuner.ets', 'ReaderPageTuner, ReaderPageTuneWatch');
const { ReaderTapGate } = load('features/reader/ReaderTapGate.ets', 'ReaderTapGate');
const { ReaderDiagFormat } = load('features/reader/ReaderDiagReport.ets', 'ReaderDiagFormat');
const { ReaderPageAudit } = load('features/reader/ReaderPageAudit.ets', 'ReaderPageAudit',
  { ReaderFragment, ReaderLeaf });
const { ReaderTextMeasure } = load('features/reader/ReaderTextMeasure.ets', 'ReaderTextMeasure', {
  ReaderTypography, ReaderType,
  WordBreak: { NORMAL: 'normal', BREAK_ALL: 'break-all', BREAK_WORD: 'break-word' },
  FontWeight: { Normal: 400, Medium: 500, Bold: 700 },
  TextAlign: { Start: 1, Center: 2, End: 3, JUSTIFY: 4 }
});
const page = (index, spread) => ({ path: `p${index}.xhtml`, width: 800, height: 1200, start: index, end: index + 1,
  title: `P${index}`, spread });

test('fixed-layout spreads honour page-spread hints and rendition:spread=none', () => {
  const pages = [page(0), page(1), page(2, 'right'), page(3, 'left'), page(4), page(5, 'center'), page(6), page(7)];
  assert.deepEqual(FixedSpread.groups(pages, 'auto'), [[0, 1], [2], [3, 4], [5], [6, 7]]);
  assert.deepEqual(FixedSpread.groups([page(0, 'right'), page(1), page(2)], 'auto'), [[0], [1, 2]]);
  assert.deepEqual(FixedSpread.groups([page(0), page(1), page(2)], 'none'), [[0], [1], [2]]);
  assert.deepEqual(FixedSpread.groups([], 'auto'), []);
  const groups = FixedSpread.groups(pages, 'auto');
  assert.equal(FixedSpread.spreadAt(groups, 0), 0);
  assert.equal(FixedSpread.spreadAt(groups, 2), 1);
  assert.equal(FixedSpread.spreadAt(groups, 4), 2);
  assert.equal(FixedSpread.spreadAt(groups, 99), groups.length - 1);
  assert.equal(FixedSpread.spreadAt(groups, -5), 0);
  assert.equal(FixedSpread.spreadAt([], 3), 0);
  assert.equal(FixedSpread.allowsSpread('auto'), true);
  assert.equal(FixedSpread.allowsSpread('none'), false);
});

test('image-heavy books switch to the strip reader while illustrated novels and covers do not', () => {
  const images = count => Array.from({ length: count }, (_, index) => new TextParagraph(index * 10, '', false, `img${index}.jpg`));
  const text = count => Array.from({ length: count }, (_, index) => new TextParagraph(1000 + index, '正文'.repeat(20)));
  assert.equal(ReaderImageBook.isImageHeavy(undefined), false);
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: images(4) })), true);
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: [...images(4), ...text(2)] })), true);
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: [...images(3), ...text(30)] })), false);
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: images(1) })), false);
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: [...images(3), ...text(1), ...text(1)] })), true);
  const captions = Array.from({ length: 4 }, (_, index) => new TextParagraph(index, '短'.repeat(200), true));
  assert.equal(ReaderImageBook.isImageHeavy(new TextDocument('', { paragraphs: [...images(4), ...captions] })), false);
});

test('search folds full-width ASCII and ideographic spaces without shifting offsets', () => {
  assert.equal(TextSearch.fold('ＡＢＣ　ｄｅｆ１２３'), 'abc def123');
  assert.equal(TextSearch.fold('Straße İx'), Array.from('Straße İx').map(ch => ch.toLowerCase().length === 1 ? ch.toLowerCase() : ch).join(''));
  assert.equal(TextSearch.fold('ＡＢＣ').length, 3);
  const document = new TextDocument('say ＨＥＬＬＯ world\n第二段 hello');
  return TextSearch.find(document, 'hello').then(matches => {
    assert.equal(matches.length, 2);
    assert.equal(matches[0].offset, 4);
    assert.equal(matches[0].match, 'ＨＥＬＬＯ');
    assert.equal(matches[1].match, 'hello');
    return TextSearch.find(document, 'ｗｏｒｌｄ');
  }).then(matches => {
    assert.equal(matches.length, 1);
    assert.equal(matches[0].match, 'world');
  });
});

test('annotation slices carry the covering note id and read-aloud tint stays id-less', () => {
  const marks = ReaderNoteMarks.fromNotes([
    { id: 'n1', bookId: 'b', offset: 2, endOffset: 6, color: '#F6D365', type: 'highlight' },
    { id: 'n2', bookId: 'b', offset: 4, endOffset: 8, color: '#8FD3A8', type: 'underline' },
    { id: 'other', bookId: 'x', offset: 0, endOffset: 10, color: '#F6D365', type: 'note' }
  ], 'b');
  assert.deepEqual(marks.map(mark => mark.id), ['n1', 'n2']);
  const slices = ReaderNoteMarks.slices('0123456789', 0, marks, 8, 10);
  assert.equal(slices.map(slice => slice.text).join(''), '0123456789');
  const idAt = char => slices.find(slice => slice.text.includes(char)).noteId;
  assert.equal(idAt('0'), '');
  assert.equal(idAt('2'), 'n1');
  assert.equal(idAt('4'), 'n1');
  assert.equal(idAt('7'), 'n2');
  assert.equal(idAt('8'), '');
  assert.equal(slices.find(slice => slice.text.includes('8')).fill, ReaderNoteMarks.accentFill);
  assert.equal(slices.find(slice => slice.text.includes('4')).underline, true);
});

test('brightness clamps, rounds, is idempotent and derives a bounded dim opacity', () => {
  const brightness = ReaderBrightness.shared;
  brightness.restore();
  assert.equal(brightness.level, 1);
  assert.equal(brightness.dimOpacity(), 0);
  brightness.set(0.1);
  assert.equal(brightness.level, 0.35);
  assert.equal(brightness.dimOpacity(), 0.4);
  brightness.set(2);
  assert.equal(brightness.level, 1);
  brightness.set(Number.NaN);
  assert.equal(brightness.level, 1);
  brightness.set(0.732);
  assert.equal(brightness.level, 0.73);
  brightness.set(0.734);
  assert.equal(brightness.level, 0.73);
  brightness.restore();
  assert.equal(brightness.level, 1);
});

test('measurement callback mirrors rendering options: vp width, numeric metrics, word break', () => {
  const calls = [];
  const ui = {
    getMeasureUtils: () => ({
      measureTextSize: options => {
        calls.push(options);
        return { height: 24 * Math.ceil(Array.from(options.textContent).length / 10) };
      }
    }),
    px2vp: value => value
  };
  const measure = ReaderTextMeasure.create(ui, {
    contentWidth: 360, fontSize: 18, fontFamily: 'Book Serif', lineHeight: 1.8,
    letterSpacing: 0.5, fontWeight: 400, textJustify: true
  });
  const height = measure('正文'.repeat(12), false, 2, 60, 1.5, 'break-all');
  assert.equal(height, 72);
  const body = calls[0];
  assert.equal(body.constraintWidth, '300vp');
  assert.equal(typeof body.lineHeight, 'number');
  assert.equal(body.lineHeight, Math.round(ReaderTypography.lineHeight(18, 1.8, false) * 1.5 * 100) / 100);
  assert.equal(typeof body.letterSpacing, 'number');
  assert.equal(typeof body.textIndent, 'number');
  assert.equal(body.textIndent, ReaderTypography.indent(18, 2));
  assert.equal(body.wordBreak, 'break-all');
  assert.equal(body.textAlign, 4);
  assert.equal(body.fontSize, '18vp');
  measure('标题', true, 2, 0, 1.4, 'normal');
  const heading = calls[1];
  assert.equal(heading.fontSize, `${ReaderTypography.headingSize(18)}vp`);
  assert.equal(heading.textIndent, 0);
  assert.equal(heading.wordBreak, 'normal');
  assert.equal(heading.textAlign, 1);
  assert.equal(measure('x', false, 0, 999, 0, 'keep-all'), 24);
  assert.equal(calls[2].constraintWidth, '60vp');
  assert.equal(calls[2].wordBreak, 'normal');
  assert.equal(ReaderTextMeasure.wordBreak(''), 'break-word');
  assert.equal(measure('正文'.repeat(12), false, 2, 60, 1.5, 'break-all', 0.8), 72);
  assert.equal(calls[3].constraintWidth, '375vp');
  const table = ReaderTextMeasure.table(ui, {
    contentWidth: 360, fontSize: 18, fontFamily: 'Book Serif', lineHeight: 1.8, letterSpacing: 0.5,
    fontWeight: 400, textJustify: true
  });
  assert.equal(table(['左边很长的文字', '右边'], true), 37);
  const cell = calls[calls.length - 1];
  assert.equal(cell.constraintWidth, '167vp');
  assert.equal(cell.fontSize, '16vp');
  assert.equal(cell.lineHeight, 27);
  assert.equal(cell.fontWeight, 500);
});

test('document cache DKC5 round-trips spread hints, page labels and rendition spread mode', () => {
  const document = new TextDocument('', {
    paragraphs: [new TextParagraph(0, '第一页'), new TextParagraph(1, '第二页')],
    chapters: [new TextChapter('正文', 0)],
    fixedPages: [{ path: 'OPS/p1.xhtml', width: 800, height: 1200, start: 0, end: 1, title: '第一页', spread: 'left', label: '12' },
      { path: 'OPS/p2.xhtml', width: 800, height: 1200, start: 1, end: 2, title: '第二页' }],
    spreadMode: 'none'
  });
  const raw = TextCache.encode(document);
  assert.ok(raw.startsWith('DKC5\n'));
  const restored = TextCache.decode(raw);
  assert.equal(restored.spreadMode, 'none');
  assert.equal(restored.fixedPages[0].spread, 'left');
  assert.equal(restored.fixedPages[0].label, '12');
  assert.equal(restored.fixedPages[1].spread, undefined);
  assert.equal(restored.fixedPages[1].label, undefined);
  const auto = TextCache.decode(TextCache.encode(new TextDocument('', {
    paragraphs: [new TextParagraph(0, '字')], chapters: [new TextChapter('正文', 0)]
  })));
  assert.equal(auto.spreadMode, 'auto');
  assert.ok(!raw.includes('\nS\u001Fauto'));
});

test('cache cleaner only classifies regenerable book caches and never originals', () => {
  const id = 'a'.repeat(64);
  assert.equal(CacheCleaner.classifyEntry('books', `${id}-assets`), 'epubAssets');
  assert.equal(CacheCleaner.classifyEntry('books', `${id}.dgc`), 'documentCache');
  assert.equal(CacheCleaner.classifyEntry('books', `${id}.dgc.meta`), 'documentCache');
  assert.equal(CacheCleaner.classifyEntry('books', `${id}.epub`), undefined);
  assert.equal(CacheCleaner.classifyEntry('books', `${id}.txt`), undefined);
  assert.equal(CacheCleaner.classifyEntry('books', `${id}.dgc.tmp`), undefined);
  assert.equal(CacheCleaner.classifyEntry('books', 'cover.jpg'), undefined);
  assert.equal(CacheCleaner.classifyEntry('books', '../escape'), undefined);
  assert.equal(CacheCleaner.classifyEntry('fonts', 'custom_serif.ttf'), undefined);
  assert.equal(CacheCleaner.classifyEntry('fonts', 'newsreader.ttf'), 'legacyFonts');
  assert.equal(CacheCleaner.classifyEntry('cache', 'dusk-backup-1.zip'), 'tempExports');
  assert.equal(CacheCleaner.classifyEntry('cache', 'thumb.png'), 'systemCache');
});

test('pagination measures list markers, run width scale, quote border and table rows', async () => {
  const seen = [];
  const greek = (text, heading, indent, inset, lh, wb, scale) => {
    seen.push({ text, inset, scale });
    return Math.ceil(Array.from(text).length / 10) * 20 + (scale && scale !== 1 ? 40 : 0);
  };
  const document = new TextDocument('', {
    paragraphs: [
      new TextParagraph(0, '项目文字'.repeat(4), false, '', undefined, false,
        { listLevel: 1, listMarker: '•' }),
      new TextParagraph(100, '大字段落'.repeat(4), false, '', undefined, false,
        { runs: [{ text: '大字', scale: 1.4 }, { text: '小字', scale: 0.8 }] }),
      new TextParagraph(200, '引用', false, '', undefined, false, { quote: true }),
      new TextParagraph(210, '表格', false, '', undefined, false, { cells: ['很长的单元格'.repeat(4), '另一格'.repeat(2)] })
    ],
    chapters: [new TextChapter('正文', 0)]
  });
  const rowHeight = cells => 120 + Math.max(...cells.map(cell => cell.length));
  const paginator = new ReaderPagination(document, 1000, greek, 12, 320, 2, undefined, undefined, 18,
    'quality', rowHeight);
  const leaf = await paginator.locate(0);
  assert.equal(leaf.fragments.length, 4);
  assert.ok(seen.some(call => call.text.startsWith('• ')), 'list marker joins the measured text');
  assert.ok(seen.some(call => call.inset === 27), 'list level inset is reserved');
  assert.ok(seen.some(call => call.inset === 15), 'quote reserves padding plus border');
  assert.ok(seen.some(call => Math.abs(call.scale - 1.1) < 0.001), 'inline run sizes feed width scale');
  const row = leaf.fragments[3];
  assert.equal(row.height, 120 + 24);
});

test('page tuner shrinks overflowing pages, recovers split paragraphs and bounds retries', () => {
  ReaderPageTuner.clear();
  const key = 'layout';
  assert.equal(ReaderPageTuner.cached(key), 0);
  assert.equal(ReaderPageTuner.settle(key, '1', 650, 600, 32, true), -53);
  assert.equal(ReaderPageTuner.cached(key), -53);
  assert.equal(ReaderPageTuner.settle(key, '1', 650, 600, 32, true), -106);
  assert.equal(ReaderPageTuner.settle(key, '1', 650, 600, 32, true), -159);
  assert.equal(ReaderPageTuner.settle(key, '1', 650, 600, 32, true), -212);
  assert.equal(ReaderPageTuner.settle(key, '1', 650, 600, 32, true), undefined, 'urgent offset cap');
  // Slack before a heading, image or table is normal layout: never loosens the budget.
  assert.equal(ReaderPageTuner.settle(key, '2', 500, 600, 32, true), undefined);
  assert.equal(ReaderPageTuner.settle(key, '2', 500, 600, 32, false, true), undefined, 'needs a next page');
  assert.equal(ReaderPageTuner.settle(key, '2', 500, 600, 32, true, true), -122);
  assert.equal(ReaderPageTuner.settle(key, '3', 500, 600, 32, false, true), undefined);
  assert.equal(ReaderPageTuner.settle(key, '4', 600, 600, 32, true, true), undefined);
  ReaderPageTuner.clear();
  assert.equal(ReaderPageTuner.cached(key), 0);
});

test('diagnostic replay: a positive tune can never inflate the budget past the painted box', () => {
  ReaderPageTuner.clear();
  // Exported from 惊悚乐园 第192章: budget 730.9 vs box 709.7 clipped the last line in half.
  const key = '8f1cabfa|1|18|DuskGlowWenKai|2.15|0|400|2|1|12|18|29|0|373x842|0';
  const available = 701.7;
  const box = 709.7;
  const line = 38.7;
  assert.equal(ReaderPageTuner.budget(available, 29.2), 701.7);
  assert.equal(ReaderPageTuner.budget(available, 51.6), 701.7);
  assert.equal(ReaderPageTuner.budget(available, -22.4), 679.3);
  assert.ok(ReaderPageTuner.budget(available, 29.2) <= box);
  // A mid-paragraph split with 57.3vp slack used to inflate the budget to 51.6.
  assert.equal(ReaderPageTuner.settle(key, '597859', 652.4, box, line, true, true), undefined);
  assert.equal(ReaderPageTuner.cached(key), 0);
  // The following page measured 729.2vp in a 709.7vp box: tighten, never loosen.
  assert.equal(ReaderPageTuner.settle(key, '597405', 729.2, box, line, true, true), -22.5);
  assert.ok(ReaderPageTuner.budget(available, ReaderPageTuner.cached(key)) < box - line / 2);
  ReaderPageTuner.clear();
});

test('tune watch marks recovery as deferred and tightening as immediate', () => {
  ReaderPageTuner.clear();
  const key = 'watch';
  const watch = new ReaderPageTuneWatch();
  ReaderPageTuner.settle(key, 'seed', 680, 600, 32, true, true);
  watch.measure(500, 40);
  const loosen = watch.check(key, 40, 600, 32, true, true);
  assert.equal(loosen.adjust, 0, 'recovery stops at the geometric baseline');
  assert.equal(loosen.tighten, false, 'underfill is cached for the next paginator build');
  assert.equal(watch.check(key, 40, 600, 32, true, true), undefined, 'watch resets after a decision');
  const before = ReaderPageTuner.cached(key);
  watch.measure(680, 80);
  const tighten = watch.check(key, 80, 600, 32, true, true);
  assert.equal(tighten.adjust, before - 83);
  assert.equal(tighten.tighten, true, 'overflow repaints now to avoid a clipped bottom');
  const paged = readFileSync(resolve(__dirname, '../entry/src/main/ets/features/reader/ReaderPagedSurface.ets'), 'utf8');
  assert.match(paged, /decision\.tighten/);
  assert.match(paged, /continuesParagraph\(leaf, this\.next\)/);
  ReaderPageTuner.clear();
});

test('tap gate blocks surface taps after handled text and dismisses active selections', () => {
  ReaderTapGate.reset();
  assert.equal(ReaderTapGate.blocked(), false);
  ReaderTapGate.hold();
  assert.equal(ReaderTapGate.blocked(), true);
  let dismissed = 0;
  ReaderTapGate.selectionChanged(true, () => { dismissed++; });
  assert.equal(ReaderTapGate.hasSelection, true);
  assert.equal(ReaderTapGate.dismissSelection(), true);
  assert.equal(dismissed, 1);
  ReaderTapGate.selectionChanged(false);
  assert.equal(ReaderTapGate.hasSelection, false);
  ReaderTapGate.reset();
  assert.equal(ReaderTapGate.blocked(), false);
  assert.equal(ReaderTapGate.hasSelection, false);
});

test('page tuner keeps a bounded history of adjustment decisions for diagnostics', () => {
  ReaderPageTuner.clear();
  const key = 'diag-layout';
  assert.deepEqual(ReaderPageTuner.history(), []);
  ReaderPageTuner.settle(key, '120', 830, 800, 28.8, true);
  ReaderPageTuner.settle(key, '240', 600, 800, 28.8, true, true);
  ReaderPageTuner.settle(key, '260', 600, 800, 28.8, true);
  ReaderPageTuner.settle(key, '360', 790, 800, 28.8, true);
  const history = ReaderPageTuner.history();
  assert.equal(history.length, 2, 'only pages that trigger a decision are recorded');
  assert.equal(history[0].target, '120');
  assert.equal(history[0].actual, 830);
  assert.equal(history[0].box, 800);
  assert.equal(history[0].overflow, 30);
  assert.equal(history[0].slack, -30);
  assert.equal(history[0].tuned, -33);
  assert.equal(history[1].target, '240');
  assert.equal(history[1].slack, 200);
  assert.equal(history[1].tuned, 0, 'recovery cannot inflate the budget past the baseline');
  for (let index = 0; index < 40; index++) { ReaderPageTuner.settle(`k${index}`, `${index}`, 900, 800, 30, true); }
  assert.ok(ReaderPageTuner.history().length <= 24, 'history ring stays bounded');
  ReaderPageTuner.clear();
  assert.deepEqual(ReaderPageTuner.history(), []);
});

test('pagination audit reports bottom slack and the block that caused it', () => {
  const text = (value, height, offset) => new ReaderFragment(value, offset, 0, false, 0, 0, height);
  const table = (cells, height, offset) => new ReaderFragment(cells.join(' '), offset, 0, false, 0, 0, height,
    '', true, 0, false, { cells, tableHeader: false });
  const leaves = [
    new ReaderLeaf(0, 0, [text('第一页正文', 40, 0), text('继续', 50, 5)]),
    new ReaderLeaf(0, 1, [text('第二页', 70, 10)]),
    new ReaderLeaf(0, 2, [table(['甲', '乙'], 20, 20)])
  ];
  const summary = ReaderPageAudit.inspect(leaves, 100, 20, 10);
  assert.equal(summary.pageCount, 3);
  assert.equal(summary.pages[0].used, 100, 'paragraph gap between blocks is charged');
  assert.equal(summary.pages[0].slackLines, 0);
  assert.equal(summary.pages[0].flagged, false);
  assert.equal(summary.pages[1].slack, 30);
  assert.equal(summary.pages[1].slackLines, 1.5);
  assert.equal(summary.pages[1].nextKind, 'table');
  assert.equal(summary.pages[1].flagged, true);
  assert.equal(summary.pages[2].flagged, false, 'the last page is never flagged');
  assert.equal(summary.flagged, 1);
  assert.equal(summary.blocked, 1);
  assert.equal(summary.maxSlackLines, 4);
  const lines = ReaderPageAudit.format(summary, '第 1 章 · 潮汐', 100, 20);
  assert.match(lines[0], /3 页 · 页高 100vp · 行高 20vp/);
  assert.match(lines[1], /底部留白超过 1\.15 行：1 页，其中 1 页/);
  assert.match(lines[2], /第 2 页 · 留白 1\.5 行 · 下一块为表格（整块，不可拆分）/);
  assert.match(lines[3], /各页填充率：1:100% 2:70% 3:20%/);
  const clean = ReaderPageAudit.inspect([new ReaderLeaf(0, 0, [text('满页', 96, 0)])], 100, 20, 10);
  assert.equal(clean.flagged, 0);
  assert.match(ReaderPageAudit.format(clean, '单页', 100, 20)[1], /未发现底部留白超过 1\.15 行/);
});

test('diagnostic report keeps anchors short and reports layout facts', () => {
  assert.equal(ReaderDiagFormat.anchor('  潮汐\n在夜里  退去  ', 0, 6), '潮汐 在夜里');
  assert.equal(ReaderDiagFormat.anchor('短', 5, 24), '短');
  assert.equal(ReaderDiagFormat.anchor('', 0), '');
  const report = {
    schema: 1, at: '2026-12-30T02:00:00.000Z', mode: 'single',
    display: { wPx: 1260, hPx: 2720, density: 3, wVp: 420, hVp: 906.7 },
    system: { os: 'HarmonyOS 6.0.0', api: 26, model: 'test' },
    book: { id: 'b1', title: '书', chapter: '潮汐', chapterIndex: 2, readOffset: 812, page: 3, pageCount: 9,
      percentage: 12, anchor: '潮汐 在夜里' },
    layout: { mode: 'single', fontSize: 18, fontFamily: 'sans', lineHeight: 1.8, letterSpacing: 0.5,
      fontWeight: 400, paragraphIndent: 2, justify: 1, paragraphGap: 12, hMargin: 24, topMargin: 48,
      bottomMargin: 40, pageWidth: 420, viewportHeight: 906, contentWidth: 372, budget: 806, adjust: -22 },
    tuner: { key: 'b1|...', tuned: -22, history: [] }
  };
  const parsed = JSON.parse(ReaderDiagFormat.serialize(report));
  assert.equal(parsed.layout.budget, 806);
  assert.equal(parsed.book.anchor, '潮汐 在夜里');
  assert.equal(ReaderDiagFormat.summary(parsed), '潮汐 · 第 3/9 页 · 页高 806vp · 校准 -22');
});

test('paged and spread surfaces build paginators through one shared factory', () => {
  const read = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8');
  const paged = read('features/reader/ReaderPagedSurface.ets');
  const spread = read('features/reader/ReaderSpreadSurface.ets');
  assert.match(paged, /ReaderPageSetup\.create\(\{[\s\S]{0,260}mode: 'single'/);
  assert.match(spread, /ReaderPageSetup\.create\(\{[\s\S]{0,260}mode: 'spread'/);
  assert.doesNotMatch(paged, /new ReaderPagination\(/);
  assert.doesNotMatch(spread, /new ReaderPagination\(/);
  const setup = read('features/reader/ReaderPageSetup.ets');
  for (const token of ['Math.min(0, ReaderPageTuner.cached(baseKey))',
    'ReaderPageTuner.budget(ReaderInsets.available(layout, input.viewportHeight), adjust)',
    'ReaderDiagState.remember', 'ReaderTextMeasure.create(input.ui, spec)', 'ReaderTextMeasure.table(input.ui, spec)']) {
    assert.ok(setup.includes(token), `factory should keep ${token}`);
  }
  assert.match(read('features/reader/ReaderSettingsSheet.ets'), /ReaderDiagnosticsPanel/);
  assert.match(read('features/reader/settings/ReaderDiagnosticsPanel.ets'), /ReaderPageAudit\.inspect/);
});
