const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

const root = resolve(__dirname, '../entry/src/main/ets');
const ets = file => readFileSync(resolve(root, file), 'utf8');

function load(file, exports, dependencies = {}) {
  const source = ets(file)
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@ObservedV2\r?\n/gm, '').replace(/@Trace /g, '');
  return new Function(...Object.keys(dependencies), stripTypeScriptTypes(source, { mode: 'transform' })
    + `\nreturn { ${exports} };`)(...Object.values(dependencies));
}

function orientationFixture(seed = {}) {
  const values = new Map(Object.entries(seed));
  const applied = [];
  const windowStub = {
    Orientation: { UNSPECIFIED: 0, PORTRAIT: 1, AUTO_ROTATION: 5, AUTO_ROTATION_RESTRICTED: 8 },
    setPreferredOrientation: async (orientation) => { applied.push(orientation); }
  };
  let failWrite = false;
  const prefs = {
    get: async (key, fallback) => values.has(key) ? values.get(key) : fallback,
    put: async (key, value) => { if (failWrite) { throw new Error('disk full'); } values.set(key, value); },
    flush: async () => {}
  };
  const preferences = { getPreferences: async () => prefs };
  const { OrientationStore } = load('core/theme/OrientationStore.ets', 'OrientationStore', { preferences, window: windowStub });
  const store = new OrientationStore();
  const win = { setPreferredOrientation: async (orientation) => { applied.push(orientation); } };
  return { store, win, values, applied, failWrite: () => { failWrite = true; } };
}

test('shelf cards follow the reference cover: format badge, progress band, centred single-line title', () => {
  const cards = ets('features/shelf/parts/ShelfBookCards.ets');
  const card = cards.slice(cards.indexOf('export struct BookCard'), cards.indexOf('export struct BookListRow'));
  assert.match(card, /BookCover\(\{ book: this\.book, ratio: 0\.7 \}\)/);
  assert.match(card, /coverBadge\(\)/);
  assert.match(card, /progressBand\(\)/);
  assert.doesNotMatch(card, /NeonProgressRail/, 'progress is a caption band, not a rail under the title');
  assert.match(card, /return '未读'/);
  assert.match(card, /return '读完'/);
  assert.match(card, /percent\.toFixed\(1\)/);
  assert.match(card, /textAlign\(TextAlign\.Center\)/);
  assert.match(card, /maxLines\(1\)/);
  assert.match(card, /borderRadius\(\{ bottomLeft: 8 \}\)/);
  for (const format of ['EPUB', 'PDF', 'CBZ', 'MD', 'HTML', 'TXT']) {
    assert.match(card, new RegExp(`return '${format}'`));
  }
  const arrange = cards.slice(cards.indexOf('export struct ArrangeCard'));
  assert.match(arrange, /BookCover\(\{ book: this\.book, ratio: 0\.7 \}\)/);
  const cover = ets('core/widgets/book/BookCover.ets');
  assert.match(cover, /@Param ratio: number = 2 \/ 3/);
  assert.match(cover, /aspectRatio\(this\.ratio > 0 \? this\.ratio : 2 \/ 3\)/);
});

test('orientation store restores the portrait lock and applies the matching window orientation', async () => {
  const locked = orientationFixture({ portraitLock: '1' });
  await locked.store.initialize({}, locked.win);
  assert.equal(locked.store.portraitLocked, true);
  assert.deepEqual(locked.applied, [1], 'portrait lock pins the window to portrait');

  const following = orientationFixture({});
  await following.store.initialize({}, following.win);
  assert.equal(following.store.portraitLocked, false);
  assert.deepEqual(following.applied, [8], 'unlocked follows the system rotation switch');

  await following.store.setPortraitLocked(true);
  assert.equal(following.store.portraitLocked, true);
  assert.equal(following.values.get('portraitLock'), '1');
  assert.equal(following.applied.at(-1), 1);

  await following.store.setPortraitLocked(false);
  assert.equal(following.values.get('portraitLock'), '0');
  assert.equal(following.applied.at(-1), 8);

  following.failWrite();
  await assert.rejects(() => following.store.setPortraitLocked(true), /竖屏锁定设置暂时无法保存/);
  assert.equal(following.store.portraitLocked, false, 'a failed write rolls the switch back');
  assert.equal(following.applied.at(-1), 8);
});

test('portrait lock is reachable from reading preferences and restored at startup', () => {
  const store = ets('core/theme/OrientationStore.ets');
  assert.match(store, /preferences\.getPreferences/);
  assert.match(store, /await this\.prefs\.flush\(\)/);
  assert.match(store, /window\.Orientation\.PORTRAIT/);
  assert.match(store, /window\.Orientation\.AUTO_ROTATION_RESTRICTED/);
  assert.match(ets('entryability/EntryAbility.ets'), /OrientationStore\.shared\.initialize\(this\.context, this\.mainWindow\)/);
  const preferences = ets('features/settings/PreferencesPage.ets');
  assert.match(preferences, /OrientationStore/);
  assert.match(preferences, /title: '竖屏锁定'/);
  assert.match(preferences, /setPortraitLocked\(isOn\)/);
});
