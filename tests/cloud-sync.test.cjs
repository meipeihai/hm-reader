const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');

function load(file, names) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
  return new Function(stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn {${names}};`)();
}

const { CloudSyncConfig, parseCloudSnapshot, serializeCloudSnapshot, mergeCloudSnapshots } =
  load('core/sync/CloudSyncModel.ets',
    'CloudSyncConfig, parseCloudSnapshot, serializeCloudSnapshot, mergeCloudSnapshots');
const { makeLayoutTemplate, restoreLayoutTemplates, serializeLayoutTemplates, MAX_LAYOUT_TEMPLATES } =
  load('core/library/ReaderLayoutTemplate.ets',
    'makeLayoutTemplate, restoreLayoutTemplates, serializeLayoutTemplates, MAX_LAYOUT_TEMPLATES');
const ets = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8');

const book = (id, lastReadAt, readOffset = 100) => ({
  id, title: '书', author: '作者', progress: 0.1, coverTop: '#fff', coverBottom: '#000',
  fileName: `${id}.epub`, encoding: '', characterCount: 1000, readOffset, importedAt: 1,
  lastReadAt, coverPath: '', customCoverPath: '', sortOrder: 0, folderId: '', mediaType: 'ebook'
});

test('cloud sync config normalizes WebDAV URLs and requires a passphrase', () => {
  assert.equal(CloudSyncConfig.normalizeUrl('  https://dav.example.com/dusk/// '), 'https://dav.example.com/dusk');
  assert.equal(CloudSyncConfig.normalizeUrl('ftp://dav.example.com'), '');
  assert.equal(CloudSyncConfig.endpoint('https://dav.example.com/dusk/'), 'https://dav.example.com/dusk/duskglow-sync.bin');
  const c = new CloudSyncConfig();
  c.url = 'https://dav.example.com'; c.passphrase = '123';
  assert.equal(CloudSyncConfig.valid(c), false);
  c.passphrase = '1234';
  assert.equal(CloudSyncConfig.valid(c), true);
});

test('cloud snapshot serialization validates schema and bounds', () => {
  const snap = { schema: 1, updatedAt: 100, deviceId: 'd1', books: [book('a'.repeat(64), 10)],
    bookmarks: [], notes: [], layouts: { ['a'.repeat(64)]: '{"lineHeight":2}' } };
  const parsed = parseCloudSnapshot(serializeCloudSnapshot(snap));
  assert.equal(parsed.books.length, 1);
  assert.equal(parsed.layouts['a'.repeat(64)], '{"lineHeight":2}');
  assert.throws(() => parseCloudSnapshot('{"schema":2}'), /格式不正确/);
  assert.throws(() => parseCloudSnapshot(''), /过大或为空/);
});

test('cloud merge resolves conflicts by last write and keeps newer local state', () => {
  const id = 'a'.repeat(64);
  const local = { schema: 1, updatedAt: 100, deviceId: 'local', books: [book(id, 200, 200)],
    bookmarks: [{ bookId: id, offset: 30, chapter: '一', excerpt: '', createdAt: 10 }],
    notes: [{ id: 'n1', bookId: id, updatedAt: 50 }], layouts: { [id]: '{"lineHeight":2}' } };
  const remote = { schema: 1, updatedAt: 120, deviceId: 'remote', books: [book(id, 300, 400), book('b'.repeat(64), 10)],
    bookmarks: [{ bookId: id, offset: 90, chapter: '二', excerpt: '', createdAt: 20 }],
    notes: [{ id: 'n1', bookId: id, updatedAt: 90 }, { id: 'n2', bookId: id, updatedAt: 20 }],
    layouts: { [id]: '{"lineHeight":3}', ['b'.repeat(64)]: '{"lineHeight":1.8}' } };
  const result = mergeCloudSnapshots(local, remote);
  assert.equal(result.snapshot.books.length, 2);
  assert.equal(result.snapshot.books.find(b => b.id === id).readOffset, 400);
  assert.equal(result.snapshot.bookmarks.length, 2);
  assert.equal(result.snapshot.notes.length, 2);
  assert.equal(result.snapshot.notes.find(n => n.id === 'n1').updatedAt, 90);
  assert.equal(result.snapshot.layouts[id], '{"lineHeight":2}');
  assert.ok(result.conflicts >= 1);
  assert.equal(result.appliedBooks, 2);
});

test('layout templates round-trip and respect capacity', () => {
  const items = [];
  for (let i = 0; i < MAX_LAYOUT_TEMPLATES + 3; i++) {
    items.push(makeLayoutTemplate(`模板${i}`, '{"lineHeight":2}'));
  }
  const restored = restoreLayoutTemplates(serializeLayoutTemplates(items));
  assert.equal(restored.length, MAX_LAYOUT_TEMPLATES);
  assert.equal(restored[0].name, '模板0');
  assert.throws(() => restoreLayoutTemplates('not-json'));
  assert.equal(makeLayoutTemplate('  ', '{}').name, '未命名排版');
});

test('cloud sync panel and reader-theme following are wired', () => {
  const panel = ets('features/settings/CloudSyncPanel.ets');
  assert.match(panel, /CloudSyncService\.shared/);
  assert.match(panel, /默认关闭/);
  assert.match(panel, /立即同步/);
  const service = ets('core/sync/CloudSyncService.ets');
  assert.match(service, /BackupCipher\.encrypt/);
  assert.match(service, /mergeCloudSnapshots/);
  assert.match(service, /syncNow\(\)/);
  const client = ets('core/sync/CloudSyncClient.ets');
  assert.match(client, /core\/sync\//);
  assert.match(client, /@kit\.NetworkKit/);
  const data = ets('features/settings/DataPage.ets');
  assert.match(data, /CloudSyncPanel\(\)/);
  const theme = ets('core/theme/PaperThemeStore.ets');
  assert.match(theme, /followReader/);
  assert.match(theme, /paperFromReader/);
  const page = ets('features/reader/ReaderPage.ets');
  assert.match(page, /originalPageLabel\(\)/);
  assert.match(page, /@Monitor\('appearance\.readerThemeId'\)/);
  const tpl = ets('features/reader/settings/ReaderTemplatePanel.ets');
  assert.match(tpl, /vm\.applyLayout/);
});
