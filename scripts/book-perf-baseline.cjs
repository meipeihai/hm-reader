#!/usr/bin/env node
/**
 * Large-book performance baseline (Node only, no device needed).
 *
 * Builds a synthetic book of roughly `--megabytes` MB (default 50), parses it with the
 * same TextDocument/ReaderPagination code the app ships, and times the operations a
 * reader performs when opening and turning pages. Exits non-zero when a budget is blown
 * so a regression is caught before it reaches a device.
 *
 * Usage: node scripts/book-perf-baseline.cjs [--megabytes 50] [--json]
 */
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');

function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@(ObservedV2|Concurrent)\r?\n/gm, '').replace(/@Trace /g, '');
  return new Function(...Object.keys(dependencies),
    stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn {${names}};`)(...Object.values(dependencies));
}

const { ReaderType, ReaderLayoutLimits } = load('core/theme/ReaderTokens.ets', 'ReaderType, ReaderLayoutLimits');
const { Spacing } = load('core/theme/Metrics.ets', 'Spacing');
const { TextDocument } = load('core/library/TextDocument.ets', 'TextDocument');
const { ReaderFragment, ReaderLeaf } = load('features/reader/ReaderModel.ets', 'ReaderFragment, ReaderLeaf');
const { ReaderFontMetrics } = load('features/reader/ReaderFontMetrics.ets', 'ReaderFontMetrics');
const { ReaderPagination } = load('features/reader/ReaderPagination.ets', 'ReaderPagination',
  { ReaderType, ReaderLayoutLimits, Spacing, ReaderFragment, ReaderLeaf, ReaderFontMetrics });

const args = process.argv.slice(2);
const megabytes = Number(args[args.indexOf('--megabytes') + 1]) > 0 && args.includes('--megabytes')
  ? Number(args[args.indexOf('--megabytes') + 1]) : 50;
const asJson = args.includes('--json');

// Budgets are deliberately generous (roughly 5x observed laptop timings) so slow CI
// machines still pass while algorithmic regressions (O(n^2) pagination, re-measuring
// every fragment, dropping the shared cache) fail loudly.
const BUDGETS = { parseMs: 9000, firstPageMs: 1500, chapterMs: 3000, turnMs: 25, seekMs: 2500 };
// Deterministic stand-in for native text measurement: ~20 glyphs per line, 32vp per line.
const measure = text => Math.ceil(Array.from(text).length / 20) * 32;
const CHAPTER_PARAGRAPHS = 24;

function buildBook(targetBytes) {
  const sentence = '这是一段用于性能基线测试的中文正文，包含标点、数字 123 与 English words。';
  const paragraph = sentence.repeat(4);
  const parts = [];
  let bytes = 0;
  let chapter = 0;
  let index = 0;
  while (bytes < targetBytes) {
    chapter++;
    const heading = `第${chapter}章 性能基线`;
    parts.push(heading);
    bytes += Buffer.byteLength(heading) + 2;
    for (let count = 0; count < CHAPTER_PARAGRAPHS && bytes < targetBytes; count++) {
      const line = paragraph + (index % 7 === 0 ? '　' + index : '');
      parts.push(line);
      bytes += Buffer.byteLength(line) + 2;
      index++;
    }
  }
  return { text: parts.join('\n\n'), paragraphs: index, chapters: chapter, bytes };
}

const now = () => Number(process.hrtime.bigint()) / 1e6;
const round = value => Math.round(value * 10) / 10;

async function main() {
  const book = buildBook(megabytes * 1024 * 1024);
  const started = now();
  const document = new TextDocument(book.text);
  const parseMs = now() - started;
  const totalParagraphs = document.paragraphs.length;
  const totalChapters = document.chapters.length;

  const paginator = new ReaderPagination(document, 1000, measure, undefined, undefined, undefined,
    undefined, undefined, undefined, 'perf-baseline');
  ReaderPagination.clearShared();

  const t0 = now();
  const first = await paginator.locate(0);
  const firstPageMs = now() - t0;

  const t1 = now();
  const firstChapterPages = await paginator.count(0);
  const chapterMs = now() - t1;

  // Turning a page inside an already-paginated chapter should be near-instant.
  const turnStarted = now();
  let current = first;
  let turns = 0;
  for (let step = 0; step < 20; step++) {
    const next = await paginator.neighbour(current, 1);
    if (!next) { break; }
    current = next;
    turns++;
  }
  const turnMs = turns > 0 ? (now() - turnStarted) / turns : 0;

  // Seek to the middle of the book: must reuse/paginate only the target chapter.
  const t2 = now();
  const middle = document.paragraphs[Math.floor(totalParagraphs / 2)];
  await paginator.locate(middle.offset);
  const seekMs = now() - t2;

  // Neighbour chapter traversal (background pre-pagination path).
  const t3 = now();
  const second = await paginator.neighbour(first, 1);
  let lastInChapter = first;
  for (let step = 1; step < firstChapterPages && second; step++) {
    const next = await paginator.neighbour(lastInChapter, 1);
    if (!next) { break; }
    lastInChapter = next;
  }
  const nextChapter = await paginator.neighbour(lastInChapter, 1);
  const chapterTurnMs = now() - t3;

  const memoryMb = round(process.memoryUsage().heapUsed / (1024 * 1024));
  const result = {
    inputMb: round(book.bytes / (1024 * 1024)),
    textChars: book.text.length,
    paragraphs: totalParagraphs,
    chapters: totalChapters,
    firstChapterPages,
    timings: {
      parseMs: round(parseMs), firstPageMs: round(firstPageMs), chapterMs: round(chapterMs),
      turnMs: round(turnMs), seekMs: round(seekMs), chapterTurnMs: round(chapterTurnMs)
    },
    budgets: BUDGETS,
    memoryMb,
    hasNextChapter: nextChapter !== undefined
  };
  const failures = Object.keys(BUDGETS).filter(key => result.timings[key] > BUDGETS[key])
    .map(key => `${key} ${result.timings[key]}ms > ${BUDGETS[key]}ms`);
  result.ok = failures.length === 0 && nextChapter !== undefined;

  if (asJson) {
    console.log(JSON.stringify(result, null, 2));
  } else {
    console.log(`大书性能基线：${result.inputMb} MB / ${result.paragraphs} 段 / ${result.chapters} 章 / 首章 ${firstChapterPages} 页`);
    console.log(`  打开解析 ${result.timings.parseMs} ms（预算 ${BUDGETS.parseMs}）`);
    console.log(`  首页分页 ${result.timings.firstPageMs} ms（预算 ${BUDGETS.firstPageMs}）`);
    console.log(`  整章分页 ${result.timings.chapterMs} ms（预算 ${BUDGETS.chapterMs}）`);
    console.log(`  章内翻页 ${result.timings.turnMs} ms/页（预算 ${BUDGETS.turnMs}）`);
    console.log(`  中部跳转 ${result.timings.seekMs} ms（预算 ${BUDGETS.seekMs}）`);
    console.log(`  跨章翻页 ${result.timings.chapterTurnMs} ms（含下一章预分页）`);
    console.log(`  堆内存 ${result.memoryMb} MB`);
    if (!result.ok) {
      console.error(`未达标：${failures.join('；') || '跨章翻页失败'}`);
    }
    console.log(result.ok ? 'PASS 大书性能基线达标' : 'FAIL 大书性能基线未达标');
  }
  process.exitCode = result.ok ? 0 : 1;
}

main().catch(error => { console.error(error); process.exitCode = 1; });
