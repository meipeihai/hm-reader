const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

// Same loader as tests/shelf-organization.test.cjs.
function decodeEnums(source) {
  return source.replace(/\benum (\w+) \{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',').map(item => item.trim()).filter(Boolean).map(item => {
      const [key, value] = item.split('=').map(part => part.trim());
      return `${key}: ${value}`;
    });
    return `const ${name} = {${entries.join(', ')}};`;
  });
}
function load(file, names, dependencies = {}) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8')
    .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export \{.*\} from .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@ObservedV2\r?\n/gm, '').replace(/@Trace |@Computed\s*/g, '');
  return new Function(...Object.keys(dependencies), stripTypeScriptTypes(decodeEnums(source)) + `\nreturn {${names.join(',')}};`)
    (...Object.values(dependencies));
}
const source = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8');

const { BookItem } = load('core/library/BookItem.ets', ['BookItem']);
const { ReadingBookmark } = load('core/library/ReadingBookmark.ets', ['ReadingBookmark']);
const { BookStatusModel } = load('core/library/BookStatusModel.ets', ['BookStatusModel']);
const { RecycleBinModel } = load('core/library/RecycleBinStore.ets', ['RecycleBinModel'],
  { common: {}, preferences: {}, fs: {}, BookItem });
const { ShelfViewModel } = load('features/shelf/ShelfViewModel.ets', ['ShelfViewModel'], {
  LibraryStore: { shared: {} }, common: {}, preferences: {}, BookStatusModel,
  BookStatusStore: { shared: { record: () => BookStatusModel.empty(), matchesTag: () => true } },
  ShelfGroupStore: { shared: { groups: [], create: async () => { throw new Error('groups are stubbed here'); } } }
});

function preferenceFixture(initial = {}) {
  let memory = { ...initial }, disk = { ...initial }, fail = false;
  const prefs = {
    get: async (key, fallback) => memory[key] ?? fallback,
    getAll: async () => ({ ...memory }),
    has: async key => Object.hasOwn(memory, key),
    put: async (key, value) => { memory[key] = value; },
    delete: async key => { delete memory[key]; },
    flush: async () => { if (fail) { fail = false; throw new Error('disk full'); } disk = { ...memory }; }
  };
  return { prefs, disk: () => disk, fail: () => { fail = true; } };
}

/** A real LibraryStore over an in-memory file system, with the recycle bin recording removals. */
async function libraryFixture(initial = {}, content = {}) {
  const storage = preferenceFixture(initial);
  const disk = new Map(Object.entries(content));
  const handles = new Map();
  const recycled = [];
  let next = 3;
  const fs = {
    OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, CREATE: 2, TRUNC: 4 },
    accessSync: path => disk.has(path),
    mkdir: async () => {},
    unlink: async path => { disk.delete(path); },
    rmdir: async path => { disk.delete(path); },
      statSync: path => {
        const bytes = disk.get(path);
        if (!bytes) { throw new Error('No such file or directory'); }
        return { size: bytes.length, mtime: Date.now() };
      },
    open: async (path, mode) => {
      if (mode === 0 && !disk.has(path)) { throw new Error('No such file or directory'); }
      if (mode & 4) { disk.set(path, Buffer.alloc(0)); }
      const fd = next++;
      handles.set(fd, path);
      return { fd, name: path };
    },
    stat: async fd => ({ size: disk.get(handles.get(fd)).length, isDirectory: () => false }),
    read: async (fd, scratch, options) => {
      const bytes = disk.get(handles.get(fd));
      const count = Math.min(options.length, bytes.length - options.offset);
      new Uint8Array(scratch, 0, count).set(bytes.subarray(options.offset, options.offset + count));
      return count;
    },
    write: async (fd, chunk) => {
      const path = handles.get(fd);
      const data = Buffer.from(chunk);
      disk.set(path, Buffer.concat([disk.get(path), data]));
      return data.length;
    },
    fsync: async () => {}, close: async fd => { handles.delete(fd); },
    rename: async (from, to) => { disk.set(to, disk.get(from)); disk.delete(from); }
  };
  const { LibraryStore } = load('core/library/LibraryStore.ets', ['LibraryStore'], {
    preferences: { getPreferences: async () => storage.prefs }, fs,
    fileUri: { FileUri: class { constructor(uri) { this.name = uri.slice(uri.lastIndexOf('/') + 1); } } },
    hash: { hash: async path => createHash('sha256').update(disk.get(path)).digest('hex') },
    ReadingWorker: { inspectFile: async () => ({ encoding: 'utf-8', characterCount: 12 }) },
    BookItem, ReadingBookmark,
    TextImportConverter: { isConvertible: () => false },
    ComicArchive: { isComic: () => false },
    RecycleBinModel,
    RecycleBinStore: { shared: { add: async book => { recycled.push(book); } } },
    EpubStore: { ensureCover: async () => '', openFile: async () => ({ title: '', author: '', cover: '', characterCount: 0, images: [], metadata: {} }) },
    util: {}, EpubZip: class {}, LocalFiles: {},
    Palette: { blueTop: '#000', blueBottom: '#111' }, ReaderType: { defaultSize: 20, min: 16, max: 28 },
    ReaderMode: { Scroll: 'scroll' }, readerMode: value => value, ReaderLayout: class { static restore() { return new this(); } }
  });
  const library = new LibraryStore();
  await library.initialize({ filesDir: '/private' });
  assert.equal(library.error, '');
  return { library, storage, LibraryStore, disk, recycled };
}

const ids = ['a', 'b'].map(letter => letter.repeat(64));
/** 书0 and 书1, 书0 newest. `extra` overrides the trailing and reading fields. */
function makeBook(index, extra = {}) {
  return new BookItem(`书${index}`, '作者', 0, '#000', '#111', ids[index], extra.file ?? `${ids[index]}.txt`, 'utf-8',
    1000, extra.offset ?? 0, 40 - index * 10, extra.lastReadAt ?? 0, '', '', extra.sortOrder ?? 0,
    extra.folderId ?? '', extra.mediaType ?? '');
}
function stored(...books) {
  const initial = {};
  for (const book of books) { initial[`book_${book.id}`] = JSON.stringify(book); }
  return initial;
}

test('extended sorts compare authors, progress, counts, sizes and series with a direction', () => {
  const title = (a, b) => a.title.localeCompare(b.title, 'zh-CN');
  const authorA = new BookItem('甲书', '安记', 0, '', '', ids[0], `${ids[0]}.txt`, '', 500, 0, 40, 0);
  const authorB = new BookItem('乙书', '白石', 0, '', '', ids[1], `${ids[1]}.txt`, '', 900, 0, 30, 0);
  const none = () => 0;
  assert.deepEqual(ShelfViewModel.sorts, ['最近阅读', '最近导入', '书名', '手动排序', '作者', '进度', '字数', '大小', '系列']);
  assert.equal(ShelfViewModel.compare(authorA, authorB, 4, false, none, none) < 0, true, 'authors sort by name');
  assert.equal(ShelfViewModel.compare(authorA, authorB, 4, true, none, none) > 0, true, 'the direction flips the author sort');
  const fresh = new BookItem('新书', '安记', 0, '', '', ids[1], `${ids[1]}.txt`, '', 500, 0, 30, 0);
  assert.equal(ShelfViewModel.compare(authorA, fresh, 4, false, none, none) !== 0, true, 'ties fall back to the title');
  const half = new BookItem('半本', '作者', 0.5, '', '', ids[0], `${ids[0]}.txt`, '', 100, 0, 40, 0);
  const whole = new BookItem('整本', '作者', 1, '', '', ids[1], `${ids[1]}.txt`, '', 100, 0, 30, 0);
  assert.equal(ShelfViewModel.compare(half, whole, 5, false, none, none) < 0, true);
  const big = new BookItem('大部头', '作者', 0, '', '', ids[0], `${ids[0]}.txt`, '', 100, 0, 40, 0);
  const small = new BookItem('小册子', '作者', 0, '', '', ids[1], `${ids[1]}.txt`, '', 100, 0, 30, 0);
  const size = id => id === ids[0] ? 9000 : 10;
  assert.equal(ShelfViewModel.compare(big, small, 7, false, size, none) > 0, true);
  assert.equal(ShelfViewModel.compare(big, small, 7, true, size, none) < 0, true);
  const seriesA = new BookItem('阿书', '作者', 0, '', '', ids[0], `${ids[0]}.epub`, '', 100, 0, 40, 0);
  const seriesB = new BookItem('伯书', '作者', 0, '', '', ids[1], `${ids[1]}.epub`, '', 100, 0, 30, 0);
  const series = id => id === ids[0] ? '三体' : '银河帝国';
  assert.equal(ShelfViewModel.compare(seriesA, seriesB, 8, false, none, series) < 0, true);
  assert.equal(ShelfViewModel.compare(seriesA, seriesB, 8, false, none, () => '') === 0, false, 'missing series sink behind named ones');
});

test('the recycle bin keeps removals for seven days, caps the list and rejects damaged records', () => {
  const now = 1_800_000_000_000;
  const keep = RecycleBinModel.entryOf(makeBook(0), now - 1000);
  const stale = RecycleBinModel.entryOf(makeBook(1), now - 8 * 24 * 60 * 60 * 1000);
  assert.deepEqual(RecycleBinModel.prune([stale, keep, stale], now).map(entry => entry.book.id), [ids[0]]);
  const many = Array.from({ length: 60 }, (_, index) => RecycleBinModel.entryOf(
    new BookItem(`书${index}`, '作者', 0, '', '', `${String(index).padStart(8, '0')}${'a'.repeat(56)}`,
      `${String(index).padStart(8, '0')}${'a'.repeat(56)}.txt`, '', 100, 0, index, 0), now - index));
  assert.equal(RecycleBinModel.prune(many, now).length, RecycleBinModel.maxEntries);
  assert.equal(RecycleBinModel.prune([{ book: new BookItem('坏', '', 0, '', '', 'nothex', 'x.txt', '', 1, 0, 1, 0), removedAt: now }], now).length, 0);
  const round = RecycleBinModel.parse(RecycleBinModel.serialize([keep]), now);
  assert.deepEqual(round.map(entry => entry.book.id), [ids[0]]);
  assert.equal(round[0].book.title, '书0');
  assert.equal(RecycleBinModel.parse('not json', now).length, 0);
});

test('a removed book waits in the recycle bin and a restore brings it back with its place', async () => {
  const { library, disk, storage, recycled } = await libraryFixture(stored(makeBook(0, { sortOrder: 512, folderId: 'g1' })),
    { [`/private/books/${ids[0]}.txt`]: Buffer.from('content'), '/picked/again.txt': Buffer.from('again') });
  await library.removeBooks([ids[0]]);
  assert.deepEqual(Object.keys(storage.disk()).filter(key => key.startsWith('book_')), []);
  const binPath = `/private/books/recycle_${ids[0]}.txt`;
  assert.ok(disk.has(binPath), 'the original file moves into the recycle bin');
  assert.deepEqual(recycled.map(book => book.id), [ids[0]]);
  await assert.rejects(library.restoreRemoved(makeBook(1)), /已彻底清除|无法恢复/, 'a book without a kept file cannot be restored');
  await library.restoreRemoved(recycled[0]);
  await assert.rejects(library.restoreRemoved(recycled[0]), /已经回到书库/, 'a second restore is refused');
  assert.deepEqual(library.books.map(book => book.title), ['书0']);
  assert.ok(disk.has(`/private/books/${ids[0]}.txt`));
  assert.ok(!disk.has(binPath));
  assert.equal(library.find(ids[0]).sortOrder, 512);
  assert.equal(library.find(ids[0]).folderId, 'g1');
  const again = await library.importFile('/picked/again.txt', '新书');
  assert.equal(again.warning, '');
});

test('imports remember file sizes and same-title imports warn about likely duplicates', async () => {
  const { library } = await libraryFixture({}, {
    '/picked/big.txt': Buffer.alloc(4096, 7), '/picked/tiny.txt': Buffer.alloc(16, 3), '/picked/more.txt': Buffer.alloc(32, 5)
  });
  const big = await library.importFile('/picked/big.txt', '大书', '作者');
  const tiny = await library.importFile('/picked/tiny.txt', '小书', '作者');
  assert.equal(library.sizeOf(big.book.id), 4096);
  assert.equal(library.sizeOf(tiny.book.id), 16);
  assert.equal(ShelfViewModel.compare(big.book, tiny.book, 7, false, id => library.sizeOf(id), () => '') > 0, true);
  const same = await library.importFile('/picked/more.txt', '大书', '作者');
  assert.match(same.warning, /疑似重复：书库中已有《大书》/);
  assert.equal(same.duplicate, false, 'different content still imports');
});

test('one import per series groups ungrouped EPUB series books and keeps colors', async () => {
  const seriesMeta = { publisher: '', language: '', description: '', identifier: '', series: '三体', date: '', fixedLayout: false };
  const storage = preferenceFixture({
    ...stored(makeBook(0, { file: `${ids[0]}.epub` }), makeBook(1)),
    [`meta_${ids[0]}`]: JSON.stringify(seriesMeta)
  });
  const disk = new Map([[`/private/books/${ids[0]}.epub`, Buffer.from('epub')], [`/private/books/${ids[1]}.txt`, Buffer.from('txt')]]);
  const { LibraryStore } = load('core/library/LibraryStore.ets', ['LibraryStore'], {
    preferences: { getPreferences: async () => storage.prefs },
    fs: {
      OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, CREATE: 2, TRUNC: 4 },
      accessSync: path => disk.has(path), mkdir: async () => {}, unlink: async path => { disk.delete(path); },
      rmdir: async path => { disk.delete(path); },
      statSync: path => { const bytes = disk.get(path); if (!bytes) { throw new Error('missing'); } return { size: bytes.length, mtime: Date.now() }; },
      open: async () => ({ fd: 1 }), stat: async () => ({ size: 1, isDirectory: () => false }),
      read: async () => 0, write: async () => 0, fsync: async () => {}, close: async () => {},
      rename: async (from, to) => { disk.set(to, disk.get(from)); disk.delete(from); }
    },
    fileUri: { FileUri: class { constructor(uri) { this.name = uri.slice(uri.lastIndexOf('/') + 1); } } },
    hash: { hash: async path => createHash('sha256').update(disk.get(path)).digest('hex') },
    ReadingWorker: { inspectFile: async () => ({ encoding: 'utf-8', characterCount: 12 }) },
    BookItem, ReadingBookmark,
    TextImportConverter: { isConvertible: () => false }, ComicArchive: { isComic: () => false },
    RecycleBinModel, RecycleBinStore: { shared: { add: async () => {} } },
    EpubStore: { ensureCover: async () => '' },
    util: {}, EpubZip: class {}, LocalFiles: {},
    Palette: { blueTop: '#000', blueBottom: '#111' }, ReaderType: { defaultSize: 20, min: 16, max: 28 },
    ReaderMode: { Scroll: 'scroll' }, readerMode: value => value, ReaderLayout: class { static restore() { return new this(); } }
  });
  const library = new LibraryStore();
  await library.initialize({ filesDir: '/private' });
  const groupStorage = preferenceFixture();
  const { ShelfGroupStore } = load('core/library/ShelfGroupStore.ets', ['ShelfGroupStore'],
    { common: {}, preferences: { getPreferences: async () => groupStorage.prefs } });
  const groups = new ShelfGroupStore();
  await groups.load({ filesDir: '/private' });
  const { ShelfViewModel } = load('features/shelf/ShelfViewModel.ets', ['ShelfViewModel'], {
    LibraryStore: { shared: library }, common: {}, preferences: {}, BookStatusModel,
    BookStatusStore: { shared: { record: () => BookStatusModel.empty(), matchesTag: () => true } },
    ShelfGroupStore: { shared: groups }
  });
  const vm = new ShelfViewModel();
  vm.library = library;
  assert.equal(await vm.organizeBySeries(), 1);
  assert.deepEqual(groups.groups.map(group => group.name), ['三体']);
  assert.ok(groups.groups[0].color, 'auto accents land on created groups');
  assert.equal(library.find(ids[0]).folderId, groups.groups[0].id);
  assert.equal(library.find(ids[1]).folderId, '', 'books without a series stay ungrouped');
  assert.equal(await vm.organizeBySeries(), 0, 'grouped books are left alone');
});

test('refresh metadata, series saving and broken-record cleanup wire through the library store', () => {
  const library = source('core/library/LibraryStore.ets');
  assert.match(library, /async refreshMetadata\(id: string\)/);
  assert.match(library, /EpubStore\.openFile\(path, this\.epubAssetsDirectory\(book\)/);
  assert.match(library, /await this\.editBook\(id, title, publication\.author/);
  assert.match(library, /async saveSeries\(id: string, series: string\)/);
  assert.match(library, /await this\.enqueue\(`meta_\$\{id\}`/);
  assert.match(library, /brokenBookIds\(\): string\[\]/);
  assert.match(library, /RecycleBinModel\.recyclePath\(this\.directory, book\.fileName\)/);
  assert.match(library, /RecycleBinStore\.shared\.add\(book\)/);
  assert.match(library, /async restoreRemoved\(book: BookItem\)/);
  assert.match(library, /private fileSizes: Map<string, number>/);
  assert.match(library, /sizeOf\(id: string\): number/);
  const shelf = source('features/shelf/ShelfPage.ets');
  for (const marker of ["'回收站'", "'清理失效书籍'", 'RecycleBinSheet({', 'ShelfBulkActions.exportSelected', 'ShelfBulkActions.cleanBroken',
    'vm.loadViewPrefs(context)', 'tags: BookStatusStore.shared.allTags()', 'onToggleTag:']) {
    assert.ok(shelf.includes(marker), marker);
  }
  assert.equal((shelf.match(/\.bindSheet\(/g) || []).length, 1, 'the recycle bin reuses the page sheet');
  assert.match(source('features/shelf/RecycleBinSheet.ets'), /export struct RecycleBinSheet\b/);
  assert.match(source('features/shelf/RecycleBinSheet.ets'), /this\.bin\.empty\(\)/);
  assert.match(source('features/shelf/ShelfBulkActions.ets'), /DocumentViewPicker\(context\)\.save\(/);
  assert.match(source('features/shelf/ShelfBulkActions.ets'), /brokenBookIds\(\)/);
  assert.match(source('features/shelf/ShelfViewModel.ets'), /shelf_view_v1/);
  assert.match(source('features/shelf/ShelfViewModel.ets'), /async organizeBySeries\(\)/);
  assert.match(source('features/shelf/ShelfViewModel.ets'), /beginArrange\(\): void[\s\S]*?this\.sortIndex = ShelfViewModel\.manualSort/);
  assert.doesNotMatch(source('features/shelf/ShelfViewModel.ets'), /beginArrange\(\): void[\s\S]*?folderFilter = ''/);
  assert.match(source('features/shelf/FolderSheet.ets'), /按系列整理书籍/);
  assert.match(source('features/shelf/FolderSheet.ets'), /onColor: \(color: string\) => this\.recolor/);
  assert.match(source('features/shelf/ShelfArrangeBar.ets'), /onMark: \(status: ReadingStatus\)/);
  assert.match(source('features/shelf/parts/ShelfCategoryBar.ets'), /＃\$\{tag\}/);
  assert.match(source('core/widgets/glass/GlassPill.ets'), /@Param accent: string = ''/);
  assert.match(source('core/library/RecycleBinStore.ets'), /shelf_recycle_v1/);
  assert.match(source('entryability/EntryAbility.ets'), /RecycleBinStore\.shared\.initialize/);
  const preview = source('features/shelf/BookPreviewPage.ets');
  for (const marker of ["'文件大小'", "'导入时间'", "'分组'", "'来源'", "'系列'", '重新提取元数据', 'saveSeries']) {
    assert.ok(preview.includes(marker), marker);
  }
});

test('group accents survive a rename and invalid colors are dropped', async () => {
  const storage = preferenceFixture();
  const { ShelfGroupStore } = load('core/library/ShelfGroupStore.ets', ['ShelfGroup', 'ShelfGroupStore'],
    { common: {}, preferences: { getPreferences: async () => storage.prefs } });
  const groups = new ShelfGroupStore();
  await groups.load({ filesDir: '/private' });
  const created = await groups.create('科幻', '#6688AE');
  assert.equal(created.color, '#6688AE');
  await groups.rename(created.id, '科幻世界', '#FF00FF');
  assert.deepEqual([groups.groups[0].name, groups.groups[0].color], ['科幻世界', '#6688AE'], 'off-palette colors are ignored');
  await groups.setColor(created.id, '#9680B8');
  assert.equal(groups.groups[0].color, '#9680B8');
  assert.equal(ShelfGroupStore.cleanColor('nope'), '');
});
