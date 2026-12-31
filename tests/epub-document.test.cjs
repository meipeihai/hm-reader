const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');
const { inflateRawSync } = require('node:zlib');
const { zip, publication } = require('./epub-fixtures.cjs');

function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
  return new Function(...Object.keys(dependencies), stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn {${names}};`)(...Object.values(dependencies));
}
const { TextDocument, TextParagraph, TextChapter } = load('core/library/TextDocument.ets', 'TextDocument, TextParagraph, TextChapter');
const { EpubXml } = load('core/library/EpubXml.ets', 'EpubXml');
const { EpubCss, EpubCssStyle } = load('core/library/EpubCss.ets', 'EpubCss, EpubCssStyle', { EpubXml });
const { EpubDocument } = load('core/library/EpubDocument.ets', 'EpubDocument',
  { EpubXml, EpubCss, EpubCssStyle, TextDocument, TextParagraph, TextChapter });
const util = { TextDecoder: { create: (encoding, options) => ({ decodeToString: bytes => new TextDecoder(encoding, options).decode(bytes) }) } };
// Native zlib is additionally exercised on the emulator. This adapter tests ZIP indexing/size/CRC contracts.
const zlib = { ReturnStatus: { OK: 0, STREAM_END: 1 }, CompressFlushMode: { FINISH: 4 }, createZip: async () => {
  let state;
  return {
  getZStream: async () => state,
  inflateInit2: async () => 0, inflateEnd: async () => 0,
  inflate: async stream => {
    const output = inflateRawSync(Buffer.from(stream.nextIn));
    state = { ...stream };
    if (output.length > stream.nextOut.byteLength) return -5;
    new Uint8Array(state.nextOut).set(output); state.totalOut = output.length; state.totalIn = stream.nextIn.byteLength; return 1;
  }
}; } };
const { EpubZip } = load('core/library/EpubZip.ets', 'EpubZip', { util, zlib });
const { ReaderType, ReaderLayoutLimits } = load('core/theme/ReaderTokens.ets', 'ReaderType, ReaderLayoutLimits');
const { Spacing } = load('core/theme/Metrics.ets', 'Spacing');
const { ReaderFragment, ReaderLeaf } = load('features/reader/ReaderModel.ets', 'ReaderFragment, ReaderLeaf');
const { ReaderFontMetrics } = load('features/reader/ReaderFontMetrics.ets', 'ReaderFontMetrics');
const { ReaderPagination } = load('features/reader/ReaderPagination.ets', 'ReaderPagination',
  { ReaderType, ReaderLayoutLimits, Spacing, ReaderFragment, ReaderLeaf, ReaderFontMetrics });
const buffer = data => data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
async function parse(files) {
  const archive = new EpubZip(buffer(zip(files)));
  return EpubDocument.parse(path => archive.text(path), path => archive.entries.has(path));
}

for (const version of [2, 3]) {
  test(`EPUB ${version} respects spine order, metadata, nested TOC fragments and local images`, async () => {
    const book = await parse(publication(version));
    assert.equal(book.title, `EPUB ${version} 阅读验证`);
    assert.equal(book.author, '开元阅读');
    assert.equal(book.cover, 'OPS/images/cover.png');
    assert.deepEqual(book.document.chapters.map(c => c.title), ['开始阅读', '章内跳转', '最后一章']);
    assert.deepEqual(book.document.toc.map(c => c.level), [0, 1, 0]);
    assert.equal(book.document.paragraphs[0].text, '第一章 春日');
    const text = book.document.paragraphs.map(p => p.text).join('');
    assert.ok(text.includes('English & emoji 😀'));
    assert.ok(!text.includes('不要'));
    assert.ok(book.document.paragraphs.some(p => p.image === book.cover));
    for (const p of book.document.paragraphs) assert.ok(p.text.length <= 400);
    assert.ok(book.characterCount > book.document.paragraphs.at(-1).offset);
    for (const c of book.document.chapters) assert.equal(book.document.paragraphAt(book.document.paragraphs[c.paragraphIndex].offset), c.paragraphIndex);
  });
}

test('native pagination traverses all EPUB chapters and images in both directions, and restores an anchor after reflow', async () => {
  const book = await parse(publication());
  const measure = text => Math.ceil(Array.from(text).length / 18) * 24;
  const paginator = new ReaderPagination(book.document, 320, measure);
  const pages = [await paginator.locate(0)];
  for (;;) {
    const next = await paginator.neighbour(pages.at(-1), 1);
    if (!next) break;
    assert.ok(next.offset > pages.at(-1).offset); pages.push(next);
    assert.ok(pages.length < 100);
  }
  assert.equal(pages.flatMap(p => p.fragments).map(f => f.text).join(''), book.document.paragraphs.map(p => p.text).join(''));
  for (const page of pages) assert.ok(page.fragments.reduce((sum, f) => sum + f.height + f.top + f.bottom, 0) + (page.fragments.length - 1) * ReaderType.paragraphGap <= 320);
  const imagePage = pages.find(p => p.fragments.some(f => f.image));
  assert.ok(imagePage);
  for (let i = pages.length - 1; i > 0; i--) assert.equal((await paginator.neighbour(pages[i], -1)).offset, pages[i - 1].offset);
  const offset = pages[Math.floor(pages.length / 2)].offset + 2;
  const reflowed = await new ReaderPagination(book.document, 400, measure).locate(offset);
  assert.ok(reflowed.offset <= offset && reflowed.endOffset > offset);
});

test('missing or malformed optional TOC falls back to nonempty spine chapters', async () => {
  const files = publication(); delete files['OPS/nav.xhtml']; delete files['OPS/toc.ncx'];
  const book = await parse(files);
  assert.deepEqual(book.document.chapters.map(c => c.title), ['第一章 春日', '第二章 回家']);
});

test('EPUB guide and XHTML/SVG wrappers resolve their declared raster cover', async () => {
  for (const wrapper of ['<img src="images/cover.png"/>', '<svg><image xlink:href="images/cover.png"/></svg>']) {
    const files = publication(2);
    files['OPS/package.opf'] = files['OPS/package.opf'].replace('<meta name="cover" content="cover"/>', '')
      .replace(' properties="cover-image"', '').replace('</manifest>', '<item id="cover-page" href="cover.xhtml" media-type="application/xhtml+xml"/></manifest>')
      .replace('</package>', '<guide><reference type="cover" href="cover.xhtml#front"/></guide></package>');
    files['OPS/cover.xhtml'] = `<html><body>${wrapper}</body></html>`;
    const book = await parse(files);
    assert.equal(book.cover, 'OPS/images/cover.png');
    assert.ok(book.images.includes(book.cover));
  }
});

test('a missing declared cover falls through to a valid guide; broken optional covers leave readable text', async () => {
  const files = publication();
  files['OPS/package.opf'] = files['OPS/package.opf'].replace('<meta name="cover" content="cover"/>', '<meta name="cover" content="missing"/>')
    .replace(' properties="cover-image"', '').replace('</manifest>', '<item id="missing" href="missing.png" media-type="image/png"/></manifest>')
    .replace('</package>', '<guide><reference type="cover" href="images/cover.png"/></guide></package>');
  assert.equal((await parse(files)).cover, 'OPS/images/cover.png');
  files['OPS/package.opf'] = files['OPS/package.opf'].replace('href="images/cover.png"/></guide>', 'href="https://example.test/cover.png"/></guide>');
  const book = await parse(files);
  assert.equal(book.cover, '');
  assert.ok(book.characterCount > 0);
});

test('empty spine files and end-of-file anchors never alias the next chapter', async () => {
  const files = publication();
  files['OPS/package.opf'] = files['OPS/package.opf'].replace('</manifest>', '<item id="empty" href="empty.xhtml" media-type="application/xhtml+xml"/></manifest>')
    .replace('<spine toc="ncx">', '<spine toc="ncx"><itemref idref="empty"/>');
  files['OPS/empty.xhtml'] = '<html><body><p id="empty"/></body></html>';
  files['OPS/text/one.xhtml'] = files['OPS/text/one.xhtml'].replace('</body>', '<p id="trailing"/></body>');
  files['OPS/nav.xhtml'] = files['OPS/nav.xhtml'].replace('<ol>', '<ol><li><a href="empty.xhtml#empty">空白文件</a></li><li><a href="text/one.xhtml#trailing">空白锚点</a></li>');
  const book = await parse(files);
  assert.deepEqual(book.document.chapters.map(c => c.title), ['开始阅读', '章内跳转', '最后一章']);
});

test('entities, CDATA, namespace tags and quotes inside attributes preserve text', () => {
  const tree = EpubXml.parse('<x:root a="x > y &amp; z"><x:p><![CDATA[中文 < hi]]>&#x1F600; &nbsp; &lt;</x:p></x:root>');
  assert.equal(tree.all('root')[0].attr('a'), 'x > y & z');
  assert.equal(tree.all('p')[0].text, '中文 < hi😀 \u00a0 <');
  // Tolerant parsing: mismatched closes auto-close their ancestors and HTML4-style tags keep attributes.
  assert.equal(EpubXml.parse('<a><b></a>').all('b').length, 1);
  const loose = EpubXml.parse('<p>one<br>two<img src=x.png height=2></p>');
  assert.equal(loose.all('img')[0].attr('src'), 'x.png');
  assert.equal(loose.all('img')[0].attr('height'), '2');
  assert.throws(() => EpubXml.parse('<!DOCTYPE a [<!ENTITY evil SYSTEM "file:///x">]><a/>'), /损坏/);
});

test('resource references resolve parent directories and encoded names while rejecting external/traversal paths', () => {
  assert.equal(EpubXml.path('OPS/text/chapter.xhtml', '../images/%E5%B0%81%E9%9D%A2.png#x'), 'OPS/images/封面.png');
  for (const href of ['../../../outside', 'https://example.com/x', '/etc/passwd', '..\\x', '%00x']) assert.throws(() => EpubXml.path('OPS/ch.xhtml', href));
});

test('ZIP stored and deflated resources decode identically and corruption is rejected', async () => {
  for (const stored of [true, false]) {
    const archive = new EpubZip(buffer(zip({ '中文.txt': '正文😀' }, stored)));
    assert.equal(await archive.text('中文.txt'), '正文😀');
  }
  const data = zip({ mimetype: 'application/epub+zip' }); data[40] ^= 1;
  await assert.rejects(new EpubZip(buffer(data)).read('mimetype'), /损坏/);
  assert.throws(() => new EpubZip(buffer(Buffer.from('broken'))), /损坏/);
});

test('ZIP traversal, oversized entries, encrypted flags and forged expansion sizes are rejected', async () => {
  for (const name of ['../escape', '/absolute', 'C:/drive', 'a\\b']) assert.throws(() => new EpubZip(buffer(zip({ [name]: 'x' }))));
  const huge = zip({ 'x.txt': 'x' }); const central = huge.indexOf(Buffer.from([0x50, 0x4b, 0x01, 0x02]));
  huge.writeUInt32LE(65 * 1024 * 1024, central + 24);
  assert.throws(() => new EpubZip(buffer(huge)), /过大/);
  const encrypted = zip({ 'x.txt': 'x' }); encrypted.writeUInt16LE(0x801, 6); encrypted.writeUInt16LE(0x801, encrypted.indexOf(Buffer.from([0x50, 0x4b, 0x01, 0x02])) + 8);
  assert.throws(() => new EpubZip(buffer(encrypted)), /加密/);
  const forged = zip({ 'x.txt': 'many bytes' }); forged.writeUInt32LE(1, forged.indexOf(Buffer.from([0x50, 0x4b, 0x01, 0x02])) + 24);
  await assert.rejects(new EpubZip(buffer(forged)).read('x.txt'), /损坏/);
});

test('rich EPUB markup maps inline runs, links, footnotes, lists, tables, rules and CSS classes', async () => {
  const files = publication(3);
  files['OPS/package.opf'] = files['OPS/package.opf']
    .replace('</manifest>', '<item id="css" href="style.css" media-type="text/css"/></manifest>');
  files['OPS/style.css'] = '.custom { font-weight: bold; font-style: italic; }';
  files['OPS/text/one.xhtml'] = `<html xmlns:epub="http://www.idpf.org/2007/ops"><head><style>hr { margin: 1em 0; }</style></head><body>
    <header><p>页眉文字</p></header>
    <h1 id="begin">第一章 春日</h1>
    <p>前<strong>粗</strong><em>斜</em><u>下</u>后<a href="#note1">注</a><a href="two.xhtml#end">跳</a><a href="https://example.com/x">外</a></p>
    <p class="custom">样式</p>
    <ul><li>甲</li><li>乙</li></ul>
    <ol type="a"><li>丙</li></ol>
    <blockquote><p>引文</p></blockquote>
    <hr/>
    <table><tr><th>头1</th><th>头2</th></tr><tr><td>格1</td><td>格2</td></tr></table>
    <pre>  代码
缩进</pre>
    <aside id="note1" epub:type="footnote"><p>脚注文字</p></aside>
    <footer><p>页脚文字</p></footer>
  </body></html>`;
  const book = await parse(files);
  const paragraphs = book.document.paragraphs;
  const runs = paragraphs.flatMap(p => p.runs ?? []);
  assert.ok(runs.some(r => r.text === '粗' && r.bold));
  assert.ok(runs.some(r => r.text === '斜' && r.italic));
  assert.ok(runs.some(r => r.text === '下' && r.underline));
  assert.ok(runs.some(r => r.link?.startsWith('fn:')));
  assert.ok(runs.some(r => r.link?.startsWith('jump:')));
  assert.ok(runs.some(r => r.link === 'external'));
  const styled = paragraphs.find(p => p.text === '样式');
  assert.ok(styled && styled.runs.some(r => r.bold && r.italic));
  assert.equal(book.document.footnotes.length, 1);
  assert.ok(book.document.footnotes[0].text.includes('脚注文字'));
  const text = paragraphs.map(p => p.text).join('|');
  assert.ok(!text.includes('页眉文字') && !text.includes('页脚文字') && !text.includes('脚注文字'));
  assert.ok(paragraphs.some(p => p.listMarker === '•' && p.listLevel === 1 && p.text === '甲'));
  assert.ok(paragraphs.some(p => p.listMarker === 'a.' && p.text === '丙'));
  assert.ok(paragraphs.some(p => p.quote === true && p.text === '引文'));
  assert.ok(paragraphs.some(p => p.rule === true));
  assert.deepEqual(paragraphs.find(p => p.tableHeader === true)?.cells, ['头1', '头2']);
  assert.deepEqual(paragraphs.find(p => p.cells && !p.tableHeader)?.cells, ['格1', '格2']);
  assert.ok(paragraphs.some(p => p.pre === true && p.text.includes('  代码')));
});

test('missing spine content is rejected while fixed layouts expose per-page viewports and encrypted chapters stay blocked', async () => {
  const missing = publication(); delete missing['OPS/text/one.xhtml']; await assert.rejects(parse(missing), /损坏/);
  const fixed = publication(); fixed['OPS/package.opf'] = fixed['OPS/package.opf'].replace('</metadata>', '<meta property="rendition:layout">pre-paginated</meta></metadata>');
  fixed['OPS/text/one.xhtml'] = fixed['OPS/text/one.xhtml'].replace('<title>第一章</title>',
    '<title>第一章</title><meta name="viewport" content="width=800, height=1200"/>');
  const book = await parse(fixed);
  assert.equal(book.metadata.fixedLayout, true);
  assert.ok(book.characterCount > 0);
  assert.equal(book.document.fixedPages.length, 2);
  assert.equal(book.document.fixedPages[0].path, 'OPS/text/one.xhtml');
  assert.deepEqual([book.document.fixedPages[0].width, book.document.fixedPages[0].height], [800, 1200]);
  assert.deepEqual([book.document.fixedPages[1].width, book.document.fixedPages[1].height], [600, 800]);
  assert.ok(book.document.fixedPages[0].start < book.document.fixedPages[0].end);
  assert.equal(book.document.fixedPages[1].start, book.document.fixedPages[0].end);
  const encrypted = publication(); encrypted['META-INF/encryption.xml'] = '<encryption><EncryptedData><CipherData><CipherReference URI="OPS/text/one.xhtml"/></CipherData></EncryptedData></encryption>';
  await assert.rejects(parse(encrypted), /加密保护/);
});

test('complex CSS selectors, @media, @import, box spacing, text properties and @font-face reach the document', async () => {
  const files = publication(3);
  files['OPS/package.opf'] = files['OPS/package.opf']
    .replace('</manifest>', '<item id="css" href="style.css" media-type="text/css"/></manifest>');
  files['OPS/extra.css'] = '@font-face { font-family: "Book Serif"; src: url("fonts/book.ttf") format("truetype"); }' +
    '@font-face { font-family: "Book Serif"; font-weight: bold; font-style: italic; src: url("fonts/book-bold.ttf") format("truetype"); }' +
    ' body { font-family: "Book Serif", serif; } p.imported { font-style: italic; }';
  files['OPS/style.css'] = '@import url("extra.css");' +
    ' @media print { p.wide { display: none; } }' +
    ' @media (min-width: 300px) { p.wide { margin: 10px 20px; padding-left: 1em; letter-spacing: 0.1em;' +
    ' line-height: 2; word-break: break-all; } }' +
    ' .box > p:first-child { text-transform: uppercase; }' +
    ' p[data-x~="y"] { font-weight: bold; }' +
    ' p:not(.skip) { text-transform: lowercase; }' +
    ' h1 + p { font-style: italic; }' +
    ' .cols p { float: left; column-count: 2; position: relative; }';
  files['OPS/fonts/book.ttf'] = Buffer.from('font-placeholder');
  files['OPS/fonts/book-bold.ttf'] = Buffer.from('font-bold-placeholder');
  files['OPS/text/one.xhtml'] = `<html><body><h1 id="begin">第一章 春日</h1>
    <p class="after">AFTER</p>
    <div class="box"><p id="first" class="imported">alpha</p><p data-x="x y" class="wide">BETA GAMMA</p></div>
    <p class="skip">SKIP</p>
    <div class="cols"><p>COL</p></div>
  </body></html>`;
  const book = await parse(files);
  const paragraphs = book.document.paragraphs;
  const byText = pattern => paragraphs.find(p => pattern.test(p.text));
  const first = byText(/alpha/i);
  assert.ok(first && first.text === 'ALPHA');
  assert.ok(first.runs.some(r => r.italic));
  assert.ok(first.runs.every(r => r.fontFamily === 'book serif'));
  const after = paragraphs.find(p => p.text === 'after');
  assert.ok(after && after.runs.some(r => r.italic));
  const wide = paragraphs.find(p => /beta gamma/i.test(p.text));
  assert.ok(wide && wide.text === 'beta gamma');
  assert.ok(wide.runs.every(r => r.bold));
  assert.ok(wide.runs.every(r => r.letterSpacing === 0.1));
  assert.equal(wide.lineHeight, 2);
  assert.equal(wide.wordBreak, 'break-all');
  assert.equal(wide.marginTop, 0.63);
  assert.equal(wide.marginBottom, 0.63);
  assert.equal(wide.leftInset, 2.25);
  assert.equal(wide.rightInset, 1.25);
  assert.ok(paragraphs.some(p => p.text === 'SKIP'));
  assert.ok(paragraphs.some(p => p.text === 'col'));
  assert.equal(book.fontFaces.length, 2);
  assert.equal(book.fontFaces[0].family, 'Book Serif');
  assert.equal(book.fontFaces[0].path, 'OPS/fonts/book.ttf');
  const boldItalic = book.fontFaces.find(face => face.path === 'OPS/fonts/book-bold.ttf');
  assert.ok(boldItalic);
  assert.equal(boldItalic.weight, 700);
  assert.equal(boldItalic.italic, true);
  assert.ok(!book.fontFaces[0].italic);
});

test('a spine page that holds only the cover image is flagged as a full-page cover', async () => {
  const files = publication(3);
  files['OPS/package.opf'] = files['OPS/package.opf']
    .replace('</manifest>', '<item id="coverpage" href="text/cover.xhtml" media-type="application/xhtml+xml"/></manifest>')
    .replace('<itemref idref="one"/>', '<itemref idref="coverpage"/><itemref idref="one"/>');
  files['OPS/text/cover.xhtml'] = '<html><body><img src="../images/cover.png" alt="封面"/></body></html>';
  const book = await parse(files);
  const first = book.document.paragraphs[0];
  assert.equal(first.image, 'OPS/images/cover.png');
  assert.equal(first.cover, true);
  const inline = book.document.paragraphs.find(p => p.image === 'OPS/images/cover.png' && p.offset !== first.offset);
  assert.ok(inline);
  assert.equal(inline.cover, undefined);
});

test('malformed XML, CSS and truncated archives fail safely instead of hanging', async () => {
  assert.equal(EpubXml.parse('<a><b></a></b>').all('b').length, 1);
  assert.equal(EpubXml.parse('<a><b>').all('b').length, 1);
  assert.throws(() => EpubXml.parse('<a>' + '<b>'.repeat(130) + '</b>'.repeat(130) + '</a>'), /结构异常/);
  assert.equal(EpubXml.parse('<a>1 &amp; 2 &#x1F600; &unknown; &#x110000;</a>').text, '1 & 2 😀 &unknown; ');
  const css = new EpubCss();
  css.parse('p { color: red; /* never closed', 'a.css');
  css.parse('p { font-family: "unterminated', 'a.css');
  css.parse('@media (min-width: 10px) { p { margin: 1em }}}}} p { line-height: 2', 'a.css');
  assert.ok(Array.isArray(css.rules));
  assert.throws(() => new EpubZip(new ArrayBuffer(0)), /损坏/);
  const full = zip({ 'a.txt': 'hello world', 'b.txt': 'second' });
  for (const cut of [4, 20, Math.floor(full.length / 2), full.length - 10]) {
    let error = null;
    try { const archive = new EpubZip(buffer(full.subarray(0, cut))); await archive.read('a.txt'); } catch (thrown) { error = thrown; }
    assert.ok(error, `truncated archive at ${cut} must be rejected`);
  }
  const bogus = Buffer.from(full);
  const eocd = bogus.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  bogus.writeUInt16LE(60000, eocd + 10);
  assert.throws(() => new EpubZip(buffer(bogus)), /过大|损坏/);
});
