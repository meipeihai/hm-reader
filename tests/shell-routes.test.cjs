const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');

const root = resolve(__dirname, '..');
const ets = rel => readFileSync(resolve(root, 'entry/src/main/ets', rel), 'utf8');

test('RouteDispatcher uses mutually exclusive if/else-if branches instead of unconditional builders', () => {
  const dispatcher = ets('pages/shell/routes/RouteDispatcher.ets');
  assert.match(dispatcher, /if\s*\(isReaderRoute\(name\)\)\s*\{[\s\S]*\}\s*else if\s*\(isLibraryRoute\(name\)\)\s*\{/);
  assert.match(dispatcher, /else if\s*\(isHelpRoute\(name\)\)\s*\{/);
  assert.match(dispatcher, /isLibraryRoute[\s\S]*RouteName\.stats/);
  assert.doesNotMatch(dispatcher, /SourceRoute|globalSearch|onlineReader/);
});

test('every RouteName constant is handled by exactly one route module and no network routes remain', () => {
  const router = ets('core/router/AppRouter.ets');
  const routeNames = [...router.matchAll(/static readonly (\w+):\s*string\s*=/g)].map(m => m[1]);
  assert.ok(routeNames.length >= 15);
  assert.ok(routeNames.includes('stats'));
  for (const removed of ['globalSearch', 'onlineReader', 'sources', 'sourceWeb', 'webDav']) {
    assert.ok(!routeNames.includes(removed), `${removed} must not exist in an offline-only build`);
  }

  const routeFiles = [
    'pages/shell/routes/ReaderRoutes.ets',
    'pages/shell/routes/LibraryRoutes.ets',
    'pages/shell/routes/SettingsRoutes.ets',
    'pages/shell/routes/HelpRoutes.ets'
  ].map(f => ({ file: f, text: ets(f) }));

  for (const name of routeNames) {
    const handlers = routeFiles.filter(rf => new RegExp(`RouteName\\.${name}\\b`).test(rf.text));
    assert.equal(handlers.length, 1, `RouteName.${name} handled in ${handlers.map(h => h.file).join(', ')}`);
  }
});

test('offline-by-default build confines HTTP clients to optional cloud sync', () => {
  const moduleJson = readFileSync(resolve(root, 'entry/src/main/module.json5'), 'utf8');
  assert.match(moduleJson, /ohos\.permission\.INTERNET/);
  const etsDir = resolve(root, 'entry/src/main/ets');
  const walk = dir => readdirSync(dir, { withFileTypes: true }).flatMap(item =>
    item.isDirectory() ? walk(resolve(dir, item.name)) :
      item.name.endsWith('.ets') ? [readFileSync(resolve(dir, item.name), 'utf8')] : []);
  const { readdirSync } = require('node:fs');
  for (const text of walk(etsDir)) {
    if (text.includes('http.createHttp(') || text.includes('@ohos.net.http')) {
      assert.match(text, /core\/sync\//);
    }
  }
});
