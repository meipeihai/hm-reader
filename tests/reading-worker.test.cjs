const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');
function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@(Concurrent|ObservedV2)\r?\n/gm, '').replace(/@Trace /g, '');
  return new Function(...Object.keys(dependencies), stripTypeScriptTypes(source) + `\nreturn {${names}};`)(...Object.values(dependencies));
}
const util = { TextEncoder: class { encodeInto(value) { return new TextEncoder().encode(value); } } };
const { TextDocument, TextParagraph, TextChapter } = load('core/library/TextDocument.ets', 'TextDocument, TextParagraph, TextChapter', { util });
test('plain snapshot restores methods without rebuilding paragraph or chapter arrays', () => {
  const indexed = new TextDocument('前言\n正文😀\n\n第一章 春日\n' + '字'.repeat(850));
  const snapshot = structuredClone(indexed.snapshot());
  const restored = TextDocument.restore(snapshot);
  assert.equal(restored.paragraphs, snapshot.paragraphs);
  assert.equal(restored.chapters, snapshot.chapters);
  assert.equal(restored.paragraphAt(restored.paragraphs[2].offset), 2);
  assert.deepEqual(restored.paragraphs, indexed.paragraphs.map(p => ({ ...p })));
});
test('document cache round-trips paragraphs, chapters and book-like paragraph styles', () => {
  const { TextCache } = load('core/library/TextCache.ets', 'TextCache', {
    TextDocument, TextParagraph, TextChapter,
    fs: {}, LocalFiles: {}
  });
  const original = new TextDocument('第一章 春日\n　　正文段落😀\n第二章 夏夜\n尾声');
  original.paragraphs[1] = new TextParagraph(original.paragraphs[1].offset, original.paragraphs[1].text, false, '',
    2, true);
  original.paragraphs.push(new TextParagraph(999, '\uFFFC', false, 'OEBPS/img.png'));
  const raw = TextCache.encode(original);
  const restored = TextCache.decode(raw);
  assert.ok(restored);
  assert.equal(restored.paragraphs.length, original.paragraphs.length);
  assert.equal(restored.paragraphs[1].indent, 2);
  assert.equal(restored.paragraphs[1].centered, true);
  assert.equal(restored.paragraphs.at(-1).image, 'OEBPS/img.png');
  assert.deepEqual(restored.chapters.map(c => ({ ...c })), original.chapters.map(c => ({ ...c })));
  assert.equal(TextCache.decode('stale format'), undefined);
});

test('production worker facade propagates dispatch rejection', async () => {
  const failed = load('core/library/ReadingWorker.ets', 'ReadingWorker', {
    TextDocument,
    LocalFiles: { read: async () => new ArrayBuffer(0) },
    TextCache: { read: async () => undefined, write: async () => {} },
    fs: { stat: async () => ({ size: 32 }) },
    taskpool: { execute: async () => { throw Error('worker dispatch failed'); } }
  }).ReadingWorker;
  await assert.rejects(failed.inspectFile('/private/fixture'), /worker dispatch failed/);
  await assert.rejects(failed.openFile('/private/fixture', '/private/a.dgc'), /worker dispatch failed/);
});
