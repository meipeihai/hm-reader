const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');
const { deflateSync, inflateSync } = require('node:zlib');

function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@(Concurrent|ObservedV2)\r?\n/gm, '').replace(/@Trace /g, '');
  return new Function(...Object.keys(dependencies), stripTypeScriptTypes(source) + `\nreturn {${names}};`)(...Object.values(dependencies));
}
const buffer = data => data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
const { TextDocument, TextParagraph, TextChapter } = load('core/library/TextDocument.ets', 'TextDocument, TextParagraph, TextChapter');
const { ReaderChapterTree } = load('features/reader/ReaderChapterTree.ets', 'ReaderChapterTree', { TextChapter });
const { EpubFonts } = load('core/library/EpubFonts.ets', 'EpubFonts');

test('SHA-1, IDPF and Adobe obfuscation restore font bytes without touching the tail', () => {
  assert.equal(Buffer.from(EpubFonts.sha1(Buffer.from('abc'))).toString('hex'),
    'a9993e364706816aba3e25717850c26c9cd0d89d');
  const original = new Uint8Array(1060);
  for (let i = 0; i < original.length; i++) original[i] = (i * 7 + 3) & 0xff;
  const idpf = EpubFonts.deobfuscate(buffer(original), EpubFonts.IDPF_OBFUSCATION, 'urn:uuid:1234 5678');
  assert.notDeepEqual(new Uint8Array(idpf).slice(0, 1040), original.slice(0, 1040));
  assert.deepEqual(new Uint8Array(idpf).slice(1040), original.slice(1040));
  const restored = new Uint8Array(EpubFonts.deobfuscate(idpf, EpubFonts.IDPF_OBFUSCATION, 'urn:uuid:12345678'));
  assert.deepEqual(restored, original);
  const adobe = EpubFonts.deobfuscate(buffer(original), EpubFonts.ADOBE_OBFUSCATION, 'urn:uuid:12345678-1234-1234-1234-123456789abc');
  assert.deepEqual(new Uint8Array(adobe).slice(1024), original.slice(1024));
  const adobeRestored = new Uint8Array(EpubFonts.deobfuscate(adobe, EpubFonts.ADOBE_OBFUSCATION,
    '12345678-1234-1234-1234-123456789abc'));
  assert.deepEqual(adobeRestored, original);
  assert.equal(EpubFonts.isFontObfuscation(EpubFonts.ADOBE_OBFUSCATION), true);
  assert.equal(EpubFonts.isFontObfuscation('http://example.test/drm'), false);
  assert.equal(EpubFonts.deobfuscate(buffer(original), 'http://example.test/drm', 'x').byteLength, original.length);
});

test('TTC extracts the first face and WOFF1 repacks compressed tables into a standalone SFNT', async () => {
  const tableA = Buffer.from('HEAD');
  const tableB = Buffer.from('BODYBODY');
  const ttc = Buffer.alloc(16 + 12 + 32 + 4 + 8);
  ttc.write('ttcf', 0, 'ascii'); ttc.writeUInt32BE(0x00010000, 4); ttc.writeUInt32BE(1, 8); ttc.writeUInt32BE(16, 12);
  ttc.writeUInt32BE(0x4f54544f, 16); ttc.writeUInt16BE(2, 20);
  ttc.write('head', 28, 'ascii'); ttc.writeUInt32BE(0, 32); ttc.writeUInt32BE(60, 36); ttc.writeUInt32BE(4, 40);
  ttc.write('body', 44, 'ascii'); ttc.writeUInt32BE(0, 48); ttc.writeUInt32BE(64, 52); ttc.writeUInt32BE(8, 56);
  tableA.copy(ttc, 60); tableB.copy(ttc, 64);
  const sfnt = EpubFonts.fromCollection(buffer(ttc));
  assert.ok(sfnt);
  assert.equal(EpubFonts.signature(sfnt), 'OTTO');
  assert.equal(EpubFonts.isSfnt(sfnt), true);
  const view = new DataView(sfnt);
  assert.equal(view.getUint16(4), 2);
  assert.equal(Buffer.from(sfnt, 12, 4).toString('ascii'), 'body');
  assert.equal(Buffer.from(sfnt, 44, 8).toString('ascii'), 'BODYBODY');
  assert.equal(EpubFonts.fromCollection(buffer(Buffer.from('not-a-collection'))), undefined);

  const tables = { head: Buffer.from('HEAD'), body: Buffer.from('BODY-REPEATED-BODY-REPEATED-BODY') };
  const compressed = deflateSync(tables.body);
  const woff = Buffer.alloc(44 + 40 + 4 + compressed.length + 4);
  woff.write('wOFF', 0, 'ascii'); woff.writeUInt32BE(0x00010000, 4); woff.writeUInt32BE(woff.length, 8);
  woff.writeUInt16BE(2, 12); woff.writeUInt32BE(60, 16);
  let offset = 44 + 40;
  woff.write('body', 44, 'ascii'); woff.writeUInt32BE(offset, 48); woff.writeUInt32BE(compressed.length, 52);
  woff.writeUInt32BE(tables.body.length, 56); woff.writeUInt32BE(0, 60);
  offset += compressed.length;
  woff.write('head', 64, 'ascii'); woff.writeUInt32BE(offset, 68); woff.writeUInt32BE(4, 72);
  woff.writeUInt32BE(4, 76); woff.writeUInt32BE(0, 80);
  compressed.copy(woff, 84);
  tables.head.copy(woff, offset);
  const packed = await EpubFonts.fromWoff(buffer(woff), async (bytes, expected) => {
    const output = inflateSync(Buffer.from(bytes));
    assert.equal(output.length, expected);
    return buffer(output);
  });
  assert.ok(packed);
  assert.equal(EpubFonts.isSfnt(packed), true);
  const packedView = new DataView(packed);
  assert.equal(packedView.getUint32(0), 0x00010000);
  assert.equal(Buffer.from(packed, 12, 4).toString('ascii'), 'body');
  assert.equal(Buffer.from(packed, 28, 4).toString('ascii'), 'head');
  const bodyOffset = packedView.getUint32(12 + 8);
  assert.equal(Buffer.from(packed, bodyOffset, tables.body.length).toString('ascii'), tables.body.toString('ascii'));
  assert.equal(await EpubFonts.fromWoff(buffer(Buffer.from('wOFF')), async () => new ArrayBuffer(0)), undefined);
});

test('chapter tree computes subtree ranges, default expansion and toggling', () => {
  const levels = [0, 1, 2, 1, 0, 1];
  const chapters = levels.map((level, index) => new TextChapter(`第${index}节`, index, level));
  assert.equal(ReaderChapterTree.hasChildren(chapters, 0), true);
  assert.equal(ReaderChapterTree.hasChildren(chapters, 1), true);
  assert.equal(ReaderChapterTree.hasChildren(chapters, 2), false);
  assert.equal(ReaderChapterTree.hasChildren(chapters, 4), true);
  assert.equal(ReaderChapterTree.hasChildren(chapters, 5), false);
  assert.deepEqual([ReaderChapterTree.subtreeEnd(chapters, 0), ReaderChapterTree.subtreeEnd(chapters, 1),
    ReaderChapterTree.subtreeEnd(chapters, 4)], [4, 3, 6]);
  assert.deepEqual(ReaderChapterTree.ancestors(chapters, 2), [0, 1]);
  assert.deepEqual(ReaderChapterTree.defaultCollapsed(chapters, 2), [4]);
  const rows = ReaderChapterTree.visibleRows(chapters, [4]);
  assert.deepEqual(rows.map(row => row.index), [0, 1, 2, 3, 4]);
  assert.equal(rows.find(row => row.index === 1).expanded, true);
  assert.equal(rows.find(row => row.index === 4).expanded, false);
  const foldedRoot = ReaderChapterTree.toggle([4], 0);
  assert.deepEqual(foldedRoot, [0, 4]);
  assert.deepEqual(ReaderChapterTree.visibleRows(chapters, foldedRoot).map(row => row.index), [0, 4]);
  assert.deepEqual(ReaderChapterTree.toggle(foldedRoot, 0), [4]);
  assert.equal(ReaderChapterTree.currentIndex(chapters, 2), 2);
  assert.equal(ReaderChapterTree.currentIndex(chapters, 99), 5);
});

test('document cache round-trips fixed pages, CSS paragraph metrics and run-level typography', () => {
  const { TextCache } = load('core/library/TextCache.ets', 'TextCache', {
    TextDocument, TextParagraph, TextChapter, fs: {}, LocalFiles: {}
  });
  const document = new TextDocument('', {
    paragraphs: [new TextParagraph(0, '第一段', false, '', undefined, false, {
      runs: [{ text: '第一段', letterSpacing: 0.1, fontFamily: 'book serif', bold: true }],
      lineHeight: 2, leftInset: 2.25, rightInset: 1.25, marginTop: 0.63, marginBottom: 0.38, wordBreak: 'break-all',
      cover: true
    })],
    chapters: [new TextChapter('第一卷', 0, 0), new TextChapter('第一章', 0, 1)],
    toc: [new TextChapter('第一卷', 0, 0), new TextChapter('第一章', 0, 1)],
    fonts: [{ family: 'Book Serif', familyName: 'DuskGlow_book', path: '/data/font.ttf', weight: 700, italic: true }],
    fixedPages: [{ path: 'OPS/page1.xhtml', width: 800, height: 1200, start: 0, end: 1, title: '第一页' }]
  });
  const raw = TextCache.encode(document);
  assert.ok(raw.startsWith('DKC5\n'));
  const restored = TextCache.decode(raw);
  assert.ok(restored);
  assert.deepEqual(restored.fixedPages.map(page => ({ ...page })), document.fixedPages.map(page => ({ ...page })));
  assert.deepEqual(restored.embeddedFonts.map(face => ({ ...face })), document.embeddedFonts.map(face => ({ ...face })));
  assert.deepEqual(restored.toc.map(c => ({ ...c })), document.toc.map(c => ({ ...c })));
  const paragraph = restored.paragraphs[0];
  assert.equal(paragraph.lineHeight, 2);
  assert.equal(paragraph.leftInset, 2.25);
  assert.equal(paragraph.rightInset, 1.25);
  assert.equal(paragraph.marginTop, 0.63);
  assert.equal(paragraph.marginBottom, 0.38);
  assert.equal(paragraph.wordBreak, 'break-all');
  assert.equal(paragraph.runs[0].letterSpacing, 0.1);
  assert.equal(paragraph.runs[0].fontFamily, 'book serif');
  assert.equal(paragraph.cover, true);
  assert.equal(restored.embeddedFonts[0].weight, 700);
  assert.equal(restored.embeddedFonts[0].italic, true);
  assert.equal(TextCache.decode('DKC2\nP\u001f0'), undefined);
});


test('AloudSentences splits at sentence marks and keeps closers, long spans and next()', () => {
  const { AloudSentences } = load('core/library/AloudSentences.ets', 'AloudSentences');
  const text = '  他走了。她说：“好！”然后呢？  Third sentence. End  ';
  const spans = AloudSentences.split(text);
  assert.deepEqual(spans.map(s => text.slice(s.start, s.end)),
    ['他走了。', '她说：“好！”', '然后呢？', 'Third sentence.', 'End']);
  const long = '甲'.repeat(120) + '，' + '乙'.repeat(120);
  const pieces = AloudSentences.split(long);
  assert.equal(pieces.length >= 2, true);
  assert.equal(pieces.map(s => long.slice(s.start, s.end)).join(''), long);
  assert.equal(pieces.every(s => s.end - s.start <= 160), true);
  assert.deepEqual(AloudSentences.next(spans, spans[0].end), spans[1]);
  assert.equal(AloudSentences.next(spans, spans[spans.length - 1].end), undefined);
  assert.deepEqual(AloudSentences.split('   '), []);
});

test('ReaderNoteMarks slices paragraphs at note and spoken ranges', () => {
  const { ReadingNote } = load('core/reading/ReadingNoteModels.ets', 'ReadingNote');
  const { ReaderNoteMarks } = load('core/reading/ReaderNoteMarks.ets', 'ReaderNoteMarks', { ReadingNote });
  assert.equal(ReaderNoteMarks.highlightFill('8fd3a8'), '#408FD3A8');
  const notes = [
    new ReadingNote('n1', 'b1', '书', '章', '第二句', '', 'highlight', '#F6D365', 4, 1, 1, 7),
    new ReadingNote('n2', 'b1', '书', '章', '第三', '', 'underline', '#8CC5F8', 9, 1, 1, 11),
    new ReadingNote('n3', 'b1', '书', '章', '旧笔记', '', 'highlight', '#F6D365', 1, 1, 1, 0),
    new ReadingNote('n4', 'b2', '别的书', '章', '其他', '', 'highlight', '#F6D365', 0, 1, 1, 2)
  ];
  const marks = ReaderNoteMarks.fromNotes(notes, 'b1');
  assert.equal(marks.length, 2);
  const slices = ReaderNoteMarks.slices('零一二三四五六七八九十', 0, marks, 7, 9);
  assert.equal(slices.map(s => s.text).join(''), '零一二三四五六七八九十');
  const byText = Object.fromEntries(slices.map(s => [s.text, s]));
  assert.equal(byText['零一二三'].fill, '');
  assert.equal(byText['四五六'].fill, '#40F6D365');
  assert.equal(byText['七八'].fill, ReaderNoteMarks.accentFill);
  assert.equal(byText['九十'].underline, true);
  assert.equal(byText['九十'].underlineColor, '#8CC5F8');
  const clipped = ReaderNoteMarks.slices('后段', 6, marks);
  assert.equal(clipped[0].fill, '#40F6D365');
  assert.deepEqual(ReaderNoteMarks.slices('', 0, marks), []);
});

test('ReaderMarginFit balances gutters and vertical insets for phones, tablets and image books', () => {
  const { ReaderMarginFit } = load('core/library/ReaderMarginFit.ets', 'ReaderMarginFit');
  assert.deepEqual(ReaderMarginFit.fit(200, 600), { horizontal: 20, top: 4, bottom: 0 });
  assert.deepEqual(ReaderMarginFit.fit(300, 600), { horizontal: 14, top: 44, bottom: 2 });
  assert.deepEqual(ReaderMarginFit.fit(360, 800), { horizontal: 18, top: 44, bottom: 18 });
  assert.deepEqual(ReaderMarginFit.fit(900, 600), { horizontal: 55, top: 44, bottom: 2 });
  assert.deepEqual(ReaderMarginFit.fit(900, 600, 40, 34, true), { horizontal: 51, top: 8, bottom: 0 });
  assert.deepEqual(ReaderMarginFit.fit(800, 420, 24, 20), { horizontal: 45, top: 16, bottom: 0 });
  assert.equal(ReaderMarginFit.fit(1200, 1600).horizontal, 72);
});
