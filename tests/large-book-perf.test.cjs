const { test } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { resolve } = require('node:path');

test('large-book baseline script paginates a synthetic book within budget', () => {
  const output = execFileSync(process.execPath, [
    resolve(__dirname, '../scripts/book-perf-baseline.cjs'), '--megabytes', '4', '--json'
  ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
  const result = JSON.parse(output);
  assert.equal(result.ok, true);
  assert.ok(result.paragraphs > 10000);
  assert.ok(result.chapters > 400);
  assert.ok(result.firstChapterPages > 0);
  assert.ok(result.timings.parseMs < result.budgets.parseMs);
  assert.ok(result.timings.chapterMs < result.budgets.chapterMs);
  assert.ok(result.timings.turnMs < result.budgets.turnMs);
  assert.ok(result.timings.seekMs < result.budgets.seekMs);
  assert.equal(result.hasNextChapter, true);
});
