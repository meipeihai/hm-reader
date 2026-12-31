const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');

function load(file, names, deps = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
  const keys = Object.keys(deps);
  const body = stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn {${names}};`;
  return new Function(...keys, body)(...keys.map(key => deps[key]));
}

const { BookStatusModel } = load('core/library/BookStatusModel.ets', 'BookStatusModel');
const { OfflineDictionary } = load('core/library/OfflineDictionary.ets', 'OfflineDictionary');
const { TextImportConverter } = load('core/library/TextImportConverter.ets', 'TextImportConverter');
const { TextDocument, TextParagraph } = load('core/library/TextDocument.ets', 'TextDocument, TextParagraph');
const { ComicArchive } = load('core/library/ComicArchive.ets', 'ComicArchive', { TextDocument, TextParagraph });
const ets = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8');

test('book status model normalizes status, rating and tags', () => {
  assert.equal(BookStatusModel.normalizeStatus('reading'), 'reading');
  assert.equal(BookStatusModel.normalizeStatus('unknown'), 'want');
  assert.equal(BookStatusModel.statusLabel('done'), '已读');
  assert.equal(BookStatusModel.clampRating(9), 5);
  assert.equal(BookStatusModel.clampRating(-2), 0);
  assert.equal(BookStatusModel.clampRating(2.6), 3);
  assert.deepEqual(BookStatusModel.parseTags('科幻, 悬疑、科幻  长篇\t\u3000; '), ['科幻', '悬疑', '长篇']);
  assert.equal(BookStatusModel.parseTags('a b c d e f g h i j k').length, 8);
  const record = BookStatusModel.normalizeRecord({ status: 'done', rating: 12, tags: ['科幻', '科幻', '', 'x'.repeat(20)] });
  assert.equal(record.rating, 5);
  assert.equal(record.tags.length, 2);
  assert.equal(record.tags[1].length, 12);
});

test('book status map round-trips and collects tags for shelf filters', () => {
  const map = {
    a: { status: 'reading', rating: 4, tags: ['科幻', '长篇'], updatedAt: 10 },
    b: { status: 'want', rating: 0, tags: ['科幻'], updatedAt: 20 }
  };
  const parsed = BookStatusModel.parseMap(BookStatusModel.serializeMap(map));
  assert.equal(parsed.a.rating, 4);
  assert.deepEqual(parsed.b.tags, ['科幻']);
  assert.equal(BookStatusModel.parseMap('not json').a, undefined);
  assert.deepEqual(BookStatusModel.parseMap('[1,2]'), {});
  assert.equal(BookStatusModel.recordFor(parsed, 'missing').status, 'want');
  assert.deepEqual(BookStatusModel.collectTags(parsed).sort(), ['科幻', '长篇'].sort());
  assert.equal(BookStatusModel.matchesTag(parsed.a, '科幻'), true);
  assert.equal(BookStatusModel.matchesTag(parsed.a, '历史'), false);
  assert.equal(BookStatusModel.matchesTag(parsed.a, ''), true);
});

test('offline dictionary looks up built-in entries and imported glossaries', () => {
  assert.ok(OfflineDictionary.builtin().length >= 30);
  const exact = OfflineDictionary.lookup('  「阒然」 ');
  assert.equal(exact[0].term, '阒然');
  assert.match(exact[0].definition, /寂静/);
  assert.ok(OfflineDictionary.lookup('缱绻').some(entry => entry.term === '缱绻'));
  assert.ok(OfflineDictionary.lookup('蹉跎岁月').some(entry => entry.term === '蹉跎'));
  assert.deepEqual(OfflineDictionary.lookup(''), []);
  assert.deepEqual(OfflineDictionary.lookup('这是一段很长很长很长很长很长很长的句子'), []);

  const imported = OfflineDictionary.parseImport('# 注释\n骈文 (pián wén) 讲究对偶的文体\n脱漏\t遗漏\n: 无效行\n');
  assert.equal(imported.length, 2);
  assert.equal(imported[0].term, '骈文');
  assert.equal(imported[0].reading, 'pián wén');
  assert.equal(imported[1].definition, '遗漏');
  OfflineDictionary.setUserEntries(imported);
  assert.equal(OfflineDictionary.userCount(), 2);
  assert.equal(OfflineDictionary.lookup('脱漏')[0].definition, '遗漏');
  OfflineDictionary.setUserEntries([]);
});

test('markdown and html imports are converted to readable plain text', () => {
  assert.equal(TextImportConverter.isConvertible('note.md'), true);
  assert.equal(TextImportConverter.isConvertible('page.HTML'), true);
  assert.equal(TextImportConverter.isConvertible('book.epub'), false);
  const markdown = TextImportConverter.fromMarkdown('# 第一章\n\n> 引用 **重点** 与 [链接](https://x.test) 和 `代码`\n\n- 列表项\n\n---\n\n![图](a.png)');
  assert.match(markdown, /^第一章$/m);
  assert.match(markdown, /引用 重点 与 链接 和 代码/);
  assert.match(markdown, /列表项/);
  assert.doesNotMatch(markdown, /[#>]|\]\(|---/);
  const html = TextImportConverter.fromHtml('<html><head><style>p{color:red}</style></head><body><h1>标题</h1><p>第一段<br>换行 &amp; 实体&#x4E2D;</p><script>alert(1)</script><ul><li>条目</li></ul></body></html>');
  assert.match(html, /标题/);
  assert.match(html, /第一段\n换行 & 实体中/);
  assert.match(html, /条目/);
  assert.doesNotMatch(html, /alert|color:red|<p>/);
});

test('cbz comic archive sorts pages naturally and builds an image document', () => {
  assert.equal(ComicArchive.isComic('漫画.CBZ'), true);
  assert.equal(ComicArchive.isComic('book.zip'), false);
  assert.equal(ComicArchive.isImageEntry('__MACOSX/._p1.jpg'), false);
  assert.equal(ComicArchive.isImageEntry('notes.txt'), false);
  assert.deepEqual(ComicArchive.imageEntries(['p10.jpg', 'p2.jpg', 'p1.png', 'readme.txt', 'p3.webp']),
    ['p1.png', 'p2.jpg', 'p3.webp', 'p10.jpg']);
  assert.equal(ComicArchive.titleFromName('dir/我的漫画.cbz'), '我的漫画');
  const document = ComicArchive.buildDocument(['file:///a/p1.jpg', 'file:///a/p2.jpg']);
  assert.equal(document.paragraphs.length, 2);
  assert.equal(document.paragraphs[0].image, 'file:///a/p1.jpg');
  assert.equal(document.paragraphs[1].offset, 1);
  assert.equal(document.chapters[0].title, '正文');
});

test('shelf, reader and detail pages expose status, dictionary, md/html and cbz entry points', () => {
  const library = ets('core/library/LibraryStore.ets');
  assert.match(library, /TextImportConverter\.toPlainText/);
  assert.match(library, /extractComic\(await this\.readBytes\(temporary\), assetPath\)/);
  assert.match(library, /book\.fileName\.endsWith\('\.cbz'\)/);
  assert.match(library, /fileName !== `\$\{book\.id\}\.cbz`/);
  const shelf = ets('features/shelf/ShelfPage.ets');
  assert.match(shelf, /\.md,\.html,\.htm/);
  assert.match(shelf, /CBZ 漫画包\|\.cbz/);
  const preview = ets('features/shelf/BookPreviewPage.ets');
  assert.match(preview, /BookStatusCard\(\{ bookId: this\.currentBook\(\)\.id \}\)/);
  const selection = ets('features/reader/ReaderSelectionBar.ets');
  assert.match(selection, /OfflineDictionary\.lookup/);
  assert.match(selection, /Button\('查词'\)/);
  const entry = ets('entryability/EntryAbility.ets');
  assert.match(entry, /BookStatusStore\.shared\.initialize/);
  assert.match(entry, /onNewWant\(want: Want/);
  assert.match(shelf, /AppEnv\.takeImports\(\)/);
  assert.match(shelf, /ShelfDetailPane\(\{ bookId: this\.splitBookId \}\)/);
  const cards = ets('features/shelf/parts/ShelfBookCards.ets');
  assert.match(cards, /onRequestOpen: \(bookId: string\) => void/);
  const moduleJson = readFileSync(resolve(__dirname, '../entry/src/main/module.json5'), 'utf8');
  assert.match(moduleJson, /ohos\.want\.action\.viewData/);
  assert.match(ets('features/shelf/ShelfDetailPane.ets'), /BookStatusCard\(\{ bookId: this\.bookId \}\)/);
});
