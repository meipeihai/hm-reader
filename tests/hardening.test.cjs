const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');

const root = resolve(__dirname, '../entry/src/main/ets');
const ets = file => readFileSync(resolve(root, file), 'utf8');

test('backup encryption uses a salted PBKDF2 key while legacy archives still decrypt', () => {
  const cipher = ets('core/backup/BackupCipher.ets');
  assert.match(cipher, /MAGIC: string = 'DGENC2'/);
  assert.match(cipher, /LEGACY_MAGIC: string = 'DGENC1'/);
  assert.match(cipher, /createKdf\('PBKDF2\|SHA256'\)/);
  assert.match(cipher, /SALT_LENGTH: number = 16/);
  assert.match(cipher, /ITERATIONS: number = 210000/);
  assert.match(cipher, /password\.length < 8/);
  assert.match(cipher, /legacyKey\(password\)/);
  const page = ets('features/settings/DataPage.ets');
  assert.match(page, /至少 8 位/);
  assert.match(page, /PBKDF2 \+ AES-256-GCM/);
});

test('privacy lock salts and iterates its PIN, throttles failures, auto-locks and blocks screenshots', () => {
  const lock = ets('core/privacy/PrivacyLockStore.ets');
  assert.match(lock, /createKdf\('PBKDF2\|SHA256'\)/);
  assert.match(lock, /PIN_ITERATIONS: number = 120000/);
  assert.match(lock, /PIN_SALT_BYTES: number = 16/);
  assert.match(lock, /safeEqual/);
  assert.match(lock, /backoffMs/);
  assert.match(lock, /尝试过于频繁/);
  assert.match(lock, /setWindowPrivacyMode\(this\.enabled\)/);
  assert.match(ets('entryability/EntryAbility.ets'), /PrivacyLockStore\.shared\.lock\(\)/);
  assert.match(ets('features/settings/PrivacyLockPage.ets'), /加盐的 PBKDF2 摘要/);
});

test('imports stream through fixed windows and backup limits agree everywhere', () => {
  const library = ets('core/library/LibraryStore.ets');
  assert.match(library, /private async copyStream\(source: string, destination: string\)/);
  assert.match(library, /private static async streamCopy\(inputFd: number, outputFd: number, size: number\)/);
  assert.match(library, /private async writeChunks\(path: string, payload: ArrayBuffer\)/);
  assert.match(library, /maxBackupBytes: number = 200 \* 1024 \* 1024/);
  assert.match(library, /await this\.copyStream\(uri, temporary\)/);
  assert.doesNotMatch(library, /payload\.slice\(written\)/);
  assert.doesNotMatch(library, /bytes\.slice\(offset\)/);
  assert.match(ets('core/backup/LibraryBackup.ets'), /maximum: number = 200 \* 1024 \* 1024/);
  assert.match(ets('features/settings/DataPage.ets'), /单次上限 200 MB/);
});

test('folder scans stat concurrently and avoid opening every document', () => {
  const scan = ets('core/library/FolderScanService.ets');
  assert.match(scan, /const lanes: number = Math\.min\(8, paths\.length\)/);
  assert.match(scan, /private static async statFile\(uri: string\)/);
  assert.match(scan, /return await fs\.stat\(uri\)/);
  assert.doesNotMatch(scan, /const file: fs\.File = await fs\.open\(uri, fs\.OpenMode\.READ_ONLY\);\s+try \{\s+const stat: fs\.Stat = await fs\.stat\(file\.fd\);/);
});

test('embedded covers live outside the removable asset cache and restore lazily', () => {
  const library = ets('core/library/LibraryStore.ets');
  const assets = ets('core/library/EpubAssets.ets');
  // Nested covers/<id> folders need recursive creation; a plain mkdir made every imported cover silently fail.
  assert.match(assets, /fs\.mkdir\(directory, true\)/);
  assert.match(assets, /if \(directory && !fs\.accessSync\(directory\)\) \{ await fs\.mkdir\(directory, true\); \}/);
  assert.match(assets, /static async writeImage\(/);
  const store = ets('core/library/EpubStore.ets');
  assert.match(store, /@Concurrent\r?\nasync function repairEpubCover\(path: string, coverDirectory: string\)/);
  assert.match(store, /static async ensureCover\(path: string, directory: string, coverDirectory: string\)/);
  assert.match(library, /EpubStore\.ensureCover\(path, this\.epubAssetsDirectory\(book\), this\.coverDirectory\(book\.id\)\)/);
  assert.match(library, /coverDirectory\(id: string\): string \{ return `\$\{this\.directory\}\/covers\/\$\{id\}`; \}/);
  assert.match(library, /private backfillCovers\(ids: string\[\]\)/);
  assert.match(ets('core/library/EpubStore.ets'), /coverDirectory: string = ''/);
  assert.match(ets('core/library/EpubAssets.ets'), /coverDirectory \|\| directory/);
  const cleaner = ets('core/sync/CacheCleaner.ets');
  assert.doesNotMatch(cleaner, /covers'\)/);
  assert.match(ets('core/library/TextCache.ets'), /`\$\{path\}\.meta\.tmp`/);
  assert.match(ets('core/library/EpubStore.ets'), /documentBytes/);
});

test('notes reject the limit explicitly instead of silently dropping or truncating', () => {
  const notes = ets('core/reading/ReadingNoteStore.ets');
  assert.match(notes, /笔记数据超过 1 MB 上限，未能加载/);
  assert.match(notes, /笔记数量已达上限/);
  assert.match(notes, /本次更改未保存/);
  assert.doesNotMatch(notes, /\.slice\(0, MAX_READING_NOTES\)/);
  assert.match(ets('features/notes/NotesCenterPage.ets'), /this\.store\.error/);
  assert.match(ets('features/reader/ReaderToolsSheet.ets'), /this\.noteStore\.error/);
});

test('cache quota, cleanup copy and quota check are wired in', () => {
  const cleaner = ets('core/sync/CacheCleaner.ets');
  assert.match(cleaner, /quotaBytes: number = 300 \* 1024 \* 1024/);
  assert.match(cleaner, /async enforceQuota\(context: common\.Context/);
  assert.match(ets('entryability/EntryAbility.ets'), /CacheCleaner\.shared\.enforceQuota/);
  const page = ets('features/settings/CacheManagementPage.ets');
  assert.match(page, /清理「\$\{category\.title\}」/);
  assert.match(page, /封面、书签、笔记与阅读记录/);
});

test('reader lists virtualize, snapshots cache marks and overlays use shared tokens', () => {
  const shelf = ets('features/shelf/ShelfPage.ets');
  assert.match(shelf, /Repeat<BookItem>\(this\.vm\.visibleBooks\)/);
  assert.match(shelf, /\.virtualScroll\(\)/);
  assert.match(ets('core/widgets/book/BookCover.ets'), /\.sourceSize\(/);
  const scroll = ets('features/reader/ReaderScrollContent.ets');
  assert.match(scroll, /private marksCache: ReaderTextMark\[\] = \[\]/);
  assert.doesNotMatch(scroll, /this\.noteStore\.revision\}:`/);
  assert.match(ets('features/reader/ReaderInlineImage.ets'), /onError\(\(\) => \{ this\.failed = true; \}\)/);
  assert.match(ets('features/reader/ReaderInlineImage.ets'), /图片加载失败，点按重试/);
  const chrome = ets('features/reader/ReaderChromeParts.ets');
  assert.match(chrome, /Repeat<ChapterTreeRow>\(this\.visibleRows\(\)\)/);
  assert.match(chrome, /responseRegion\(\{ x: -3, y: -3, width: Size\.minimumTouch, height: Size\.minimumTouch \}\)/);
  assert.match(ets('features/reader/ReaderSelectionBar.ets'), /responseRegion\(\{ x: -10, y: -10, width: Size\.minimumTouch, height: Size\.minimumTouch \}\)/);
  assert.match(ets('features/reader/ReaderSettingsSheet.ets'), /x: -7, y: -7, width: Size\.minimumTouch, height: Size\.minimumTouch/);
  assert.match(ets('features/reader/ReaderFixedSurface.ets'), /CACHE_LIMIT: number = 2/);
  assert.match(ets('features/reader/ReaderFixedSpreadSurface.ets'), /CACHE_LIMIT: number = 4/);
  assert.match(ets('features/reader/ReaderFixedHtml.ets'), /MAX_SHARED_BYTES: number = 24 \* 1024 \* 1024/);
  assert.match(ets('core/widgets/book/BookCover.ets'), /\.sourceSize\(/);
});

test('dead online-source code is gone, TTS stays offline and permissions explain themselves', () => {
  assert.throws(() => ets('core/library/DownloadQueue.ets'));
  assert.doesNotMatch(ets('core/library/TextDocument.ets'), /onlineSnapshot|downloadSnapshot/);
  assert.doesNotMatch(ets('core/library/ReadingWorker.ets'), /static async (online|download)\(/);
  assert.match(ets('features/reader/ReaderAloud.ets'), /online: 0/);
  const moduleJson = readFileSync(resolve(__dirname, '../entry/src/main/module.json5'), 'utf8');
  assert.match(moduleJson, /"reason": "\$string:permission_folder_reason"/);
  assert.match(moduleJson, /"reason": "\$string:permission_internet_reason"/);
  assert.match(moduleJson, /"usedScene": \{ "abilities": \["EntryAbility"\], "when": "inuse" \}/);
  const strings = readFileSync(resolve(__dirname, '../entry/src/main/resources/zh_CN/element/string.json'), 'utf8');
  assert.match(strings, /permission_folder_reason/);
});

test('reader startup and save paths share libraries instead of repeating work', () => {
  const app = ets('app/AppStartup.ets');
  assert.match(app, /await Promise\.all\(\[/);
  assert.match(ets('entryability/EntryAbility.ets'), /await Promise\.all\(\[/);
  assert.match(ets('core/reading/ReadingStore.ets'), /schedulePersist/);
  assert.match(ets('core/router/AppRouter.ets'), /now - AppRouter\.lastPushAt < 350/);
  assert.match(ets('features/reader/ReaderSession.ets'), /dispose\(\): Promise<void>/);
  assert.match(ets('features/reader/ReaderViewModel.ets'), /marginStatsRevision/);
  assert.match(ets('core/library/EpubZip.ets'), /private verified: Set<string> = new Set\(\)/);
  assert.doesNotMatch(ets('core/library/EpubAssets.ets'), /EpubZip\.crc32/);
});
