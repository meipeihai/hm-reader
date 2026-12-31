const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync, existsSync, readdirSync } = require('node:fs');
const { resolve, join } = require('node:path');

const root = resolve(__dirname, '..');
const ets = rel => readFileSync(resolve(root, 'entry/src/main/ets', rel), 'utf8');
const allEts = (dir = resolve(root, 'entry/src/main/ets')) =>
  readdirSync(dir, { withFileTypes: true }).flatMap(item => item.isDirectory() ?
    allEts(join(dir, item.name)) : item.name.endsWith('.ets') ? [readFileSync(join(dir, item.name), 'utf8')] : []);

test('offline-by-default build confines network access to optional cloud sync and has no source runtime', () => {
  const moduleJson = readFileSync(resolve(root, 'entry/src/main/module.json5'), 'utf8');
  assert.match(moduleJson, /ohos\.permission\.INTERNET/);
  assert.match(moduleJson, /"supportWindowMode": \["fullscreen", "split", "floating"\]/);
  assert.match(moduleJson, /"2in1"/);
  for (const source of allEts()) {
    if (source.includes('http.createHttp(') || source.includes('@ohos.net.http') || source.includes('@kit.NetworkKit')) {
      assert.match(source, /core\/sync\//);
    }
    assert.doesNotMatch(source, /core\/sources|features\/discover/);
    assert.doesNotMatch(source, /request\.downloadFile|raw\.githubusercontent|cdn\.jsdelivr/);
    assert.doesNotMatch(source, /import \{[^}]*\brequest\b[^}]*\} from '@kit\.BasicServicesKit'/);
  }
  assert.equal(existsSync(resolve(root, 'entry/src/main/ets/core/sources')), false);
  assert.equal(existsSync(resolve(root, 'entry/src/main/ets/features/discover')), false);
  assert.equal(existsSync(resolve(root, 'entry/src/main/resources/rawfile/legado-runtime.js')), false);
});

test('user-facing copy describes an offline-by-default reader without stale service promises', () => {
  const gate = ets('features/legal/AgreementGate.ets');
  assert.match(gate, /默认离线运行/);
  assert.doesNotMatch(gate, /书源规则|账号、书源/);
  const guide = ets('features/help/GettingStartedPage.ets');
  assert.match(guide, /默认离线/);
  assert.doesNotMatch(guide, /官方云同步|配置书源/);
  assert.doesNotMatch(ets('features/help/AboutSupportPage.ets'), /ORSP/);
  assert.doesNotMatch(ets('features/shelf/ShelfViewModel.ets'), /label: '书源'/);
  assert.doesNotMatch(ets('features/shelf/parts/ShelfBookCards.ets'), /'书源'/);
  assert.doesNotMatch(ets('features/settings/FontSettingsPage.ets'), /下载并使用|下载中/);
});

test('simulation page turn and page-aware auto reading are wired in', () => {
  assert.match(ets('core/library/ReaderMode.ets'), /Simulation = 'simulation'/);
  assert.match(ets('features/reader/settings/ReaderPagingPanel.ets'), /'仿真翻页'/);
  assert.match(ets('features/reader/ReaderPagedSurface.ets'), /ReaderMode\.Simulation/);
  const auto = ets('features/reader/ReaderAutoReadControl.ets');
  assert.match(auto, /Math\.round\(total \/ Math\.max\(1, this\.vm\.pageCount\)\)/);
  assert.match(auto, /@Monitor\('vm\.pageNumber'\)/);
  assert.match(auto, /this\.scroller\.scrollTo\(\{ xOffset: 0, yOffset: base \+ Math\.round\(this\.scrollStep \* pace\)/);
  assert.match(ets('features/reader/ReaderPage.ets'), /scrollStep: Math\.max\(160, Math\.round\(this\.windowHeight \* 0\.55\)\)/);
});

test('illustrations open a full-screen zoom viewer', () => {
  const page = ets('features/reader/ReaderPage.ets');
  assert.match(page, /ReaderImageViewer\(\{ source: this\.zoomImage/);
  assert.match(page, /onZoomImage: \(source: string\) => \{ this\.zoomImage = source; \}/);
  assert.match(ets('features/reader/ReaderScrollContent.ets'), /ReaderInlineImage\(\{/);
  assert.match(ets('features/reader/ReaderInlineImage.ets'), /ReaderTapGate\.hold\(\); this\.onExpand\(this\.source\)/);
  assert.match(ets('features/reader/ReaderPagedSurface.ets'), /onZoomImage: \(source: string\) => this\.onZoomImage\(source\)/);
  const viewer = ets('features/reader/ReaderImageViewer.ets');
  assert.match(viewer, /objectFit\(ImageFit\.Contain\)/);
  assert.match(viewer, /PinchGesture/);
  assert.match(viewer, /TapGesture\(\{ count: 2 \}\)/);
});

test('privacy lock and encrypted backup are local-only features', () => {
  const lock = ets('core/privacy/PrivacyLockStore.ets');
  assert.match(lock, /createMd\('SHA256'\)/);
  assert.match(lock, /@Trace locked: boolean/);
  assert.match(ets('pages/shell/AppShell.ets'), /if \(this\.privacy\.locked\) \{ PrivacyLockOverlay\(\) \}/);
  assert.match(ets('features/settings/PrivacyLockPage.ets'), /async apply\(enable: boolean\)/);
  const cipher = ets('core/backup/BackupCipher.ets');
  assert.match(cipher, /AES256\|GCM\|NoPadding/);
  assert.match(cipher, /MAGIC: string = 'DGENC2'/);
  assert.match(cipher, /LEGACY_MAGIC: string = 'DGENC1'/);
  assert.match(cipher, /PBKDF2\|SHA256/);
  assert.match(ets('features/settings/DataPage.ets'), /BackupCipher\.encrypt\(payload, this\.backupPassword\)/);
  assert.match(ets('features/settings/DataPage.ets'), /BackupCipher\.decrypt\(bytes, this\.backupPassword\)/);
  assert.doesNotMatch(ets('features/settings/DataPage.ets'), /WebDAV/);
});

test('import and backup limits were raised for larger local libraries', () => {
  assert.match(ets('core/library/LibraryStore.ets'), /maxFileBytes: number = 96 \* 1024 \* 1024/);
  assert.match(ets('core/library/EpubZip.ets'), /maxExpandedBytes: number = 512 \* 1024 \* 1024/);
  assert.match(ets('core/library/LibraryStore.ets'), /maxBackupBytes: number = 200 \* 1024 \* 1024/);
});

test('reader chrome was split into reusable components and empty failures are logged', () => {
  const parts = ets('features/reader/ReaderChromeParts.ets');
  for (const name of ['ReaderProgressBar', 'ReaderChapterList', 'ReaderAloudPanel', 'ReaderHeaderBar']) {
    assert.match(parts, new RegExp(`export struct ${name}\\b`));
  }
  assert.ok(ets('features/reader/ReaderPage.ets').split('\n').length < 440);
  let empty = 0;
  for (const source of allEts()) {
    empty += (source.match(/catch \(_:?[^)]*\) *\{ *\}/g) || []).length;
  }
  assert.equal(empty, 0);
});
