const { test } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { resolve } = require('node:path');
const { dependencyIssue, functionLengths } = require('../scripts/check-architecture.cjs');

test('architecture guard passes on the current repository', () => {
  const result = JSON.parse(execFileSync(process.execPath, [resolve(__dirname, '../scripts/check-architecture.cjs'), '--json'], {
    encoding: 'utf8'
  }));
  assert.equal(result.violations.length, 0, JSON.stringify(result.violations));
  assert.ok(result.stats.files > 0);
  assert.ok(result.stats.budgetFiles >= 10);
  assert.ok(result.stats.functions > 0);
});

test('dependency direction rejects core-to-feature and cross-feature imports', () => {
  assert.equal(dependencyIssue('core', 'feature:discover'), true);
  assert.equal(dependencyIssue('core', 'pages'), true);
  assert.equal(dependencyIssue('feature:discover', 'feature:reader'), true);
  assert.equal(dependencyIssue('feature:discover', 'core'), false);
  assert.equal(dependencyIssue('core', 'core'), false);
  assert.equal(dependencyIssue('feature:discover', 'feature:discover'), false);
});

test('function measurement ignores control blocks and UI builder blocks', () => {
  const body = Array.from({ length: 60 }, (_, index) => `    value += ${index};`);
  const source = [
    'class Example {',
    '  short() {',
    '    return 1;',
    '  }',
    '  long() {',
    ...body,
    '  }',
    '  Column() {',
    ...body,
    '  }',
    '  if (ready) {',
    ...body,
    '  }',
    '}'
  ].join('\n');
  const functions = functionLengths(source);
  assert.deepEqual(functions.map(item => item.name), ['short', 'long']);
  assert.ok(functions[1].length > 50);
});

test('no ETS component chains multiple bindSheet modifiers on the same node', () => {
  const { readFileSync, readdirSync } = require('node:fs');
  const { join } = require('node:path');
  const etsFiles = [];
  const walk = dir => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith('.ets')) etsFiles.push(full);
    }
  };
  walk(resolve(__dirname, '../entry/src/main/ets'));
  for (const file of etsFiles) {
    const source = readFileSync(file, 'utf8');
    let cursor = 0;
    while (true) {
      const start = source.indexOf('.bindSheet(', cursor);
      if (start < 0) break;
      let depth = 0;
      let end = start + '.bindSheet'.length;
      for (; end < source.length; end++) {
        if (source[end] === '(') depth++;
        else if (source[end] === ')') {
          depth--;
          if (depth === 0) { end++; break; }
        }
      }
      const tail = source.slice(end);
      // Inspect chained modifiers directly following this .bindSheet(...) on the same component.
      const nextChain = tail.match(/^(\s*\.[a-zA-Z_$][\w$]*\([^;{]*\))*/)?.[0] ?? '';
      assert.equal(nextChain.includes('.bindSheet('), false,
        `${file} chains multiple .bindSheet() calls on the same component node`);
      cursor = end;
    }
  }
});
