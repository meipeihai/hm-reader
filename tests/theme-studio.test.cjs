const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync, existsSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

const root = resolve(__dirname, '..');
const read = file => readFileSync(resolve(root, file), 'utf8');
function load(file, exports) {
  const source = read(file)
    .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')
    .replace(/^@ObservedV2\r?\n/gm, '').replace(/@Trace /g, '').replace(/^\s*@Computed\r?\n/gm, '');
  return new Function(stripTypeScriptTypes(source, { mode: 'transform' }) + `\nreturn { ${exports} };`)();
}

const {
  DEFAULT_APP_NAME, APP_NAME_MAX_LENGTH, BACKGROUND_OPACITY_MIN, BACKGROUND_OPACITY_MAX, BACKGROUND_OPACITY_DEFAULT,
  READER_BACKGROUND_OPACITY_MIN, READER_BACKGROUND_OPACITY_MAX, READER_BACKGROUND_OPACITY_DEFAULT,
  defaultThemeStudioState, serializeThemeStudioState, restoreThemeStudioState,
  clampBackgroundOpacity, clampReaderBackgroundOpacity, normalizeAppName
} = load('entry/src/main/ets/core/theme/ThemeStudioStore.ets',
  'DEFAULT_APP_NAME, APP_NAME_MAX_LENGTH, BACKGROUND_OPACITY_MIN, BACKGROUND_OPACITY_MAX, BACKGROUND_OPACITY_DEFAULT, '
  + 'READER_BACKGROUND_OPACITY_MIN, READER_BACKGROUND_OPACITY_MAX, READER_BACKGROUND_OPACITY_DEFAULT, '
  + 'defaultThemeStudioState, serializeThemeStudioState, restoreThemeStudioState, '
  + 'clampBackgroundOpacity, clampReaderBackgroundOpacity, normalizeAppName');

test('个性设置默认值与透明度边界', () => {
  const defaults = defaultThemeStudioState();
  assert.equal(defaults.version, 2);
  assert.equal(defaults.backgroundImage, '');
  assert.equal(defaults.readerBackgroundImage, '');
  assert.equal(defaults.appName, '');
  assert.equal(defaults.appIcon, '');
  assert.equal(defaults.backgroundOpacity, BACKGROUND_OPACITY_DEFAULT);
  assert.equal(defaults.readerBackgroundOpacity, READER_BACKGROUND_OPACITY_DEFAULT);
  assert.equal(clampReaderBackgroundOpacity(0), READER_BACKGROUND_OPACITY_MIN);
  assert.equal(clampReaderBackgroundOpacity(3), READER_BACKGROUND_OPACITY_MAX);
  assert.equal(clampReaderBackgroundOpacity(Number.NaN), READER_BACKGROUND_OPACITY_DEFAULT);
  assert.equal(clampBackgroundOpacity(0), BACKGROUND_OPACITY_MIN);
  assert.equal(clampBackgroundOpacity(9), BACKGROUND_OPACITY_MAX);
  assert.equal(clampBackgroundOpacity(0.556), 0.56);
  assert.equal(clampBackgroundOpacity(Number.NaN), BACKGROUND_OPACITY_DEFAULT);
  assert.equal(BACKGROUND_OPACITY_MIN > 0 && BACKGROUND_OPACITY_MAX <= 1, true);
});

test('应用名称清洗、限长与空白回落', () => {
  assert.equal(DEFAULT_APP_NAME, 'harmony-reader');
  assert.equal(normalizeAppName('  我的\u0007书房  '), '我的书房');
  assert.equal(normalizeAppName('一二三四五六七八九十十一十二十三'), '一二三四五六七八九十十一');
  assert.equal(normalizeAppName('一二三四五六七八九十十一十二十三').length, APP_NAME_MAX_LENGTH);
  assert.equal(normalizeAppName('   '), '');
  assert.equal(normalizeAppName('a\nb'), 'ab');
});

test('个性设置序列化往返与损坏数据回落', () => {
  const state = { ...defaultThemeStudioState(), backgroundOpacity: 0.5, readerBackgroundOpacity: 0.4, appName: '我的阅读' };
  assert.deepEqual(restoreThemeStudioState(serializeThemeStudioState(state)), state);
  assert.throws(() => restoreThemeStudioState('{bad'));
  assert.throws(() => restoreThemeStudioState(''));
  assert.throws(() => restoreThemeStudioState('x'.repeat(16385)));
  const restored = restoreThemeStudioState(JSON.stringify({ backgroundOpacity: 5, appName: 42 }));
  assert.equal(restored.backgroundOpacity, BACKGROUND_OPACITY_MAX);
  assert.equal(restored.appName, '');
});

test('只接受本应用主题目录下的图片路径', () => {
  const dir = '/data/app/files/theme';
  const good = 'file:///data/app/files/theme/background-1.jpg';
  const readerGood = 'file:///data/app/files/theme/reader-background-1.jpg';
  const saved = restoreThemeStudioState(JSON.stringify({
    backgroundImage: good, readerBackgroundImage: readerGood, appIcon: 'file:///data/app/files/theme/icon-1.png'
  }), dir);
  assert.equal(saved.backgroundImage, good);
  assert.equal(saved.readerBackgroundImage, readerGood);
  assert.equal(saved.appIcon, 'file:///data/app/files/theme/icon-1.png');
  for (const bad of ['file:///data/app/files/other/a.jpg', 'file:///data/app/files/theme/../secret.jpg',
    'https://example.com/a.jpg', '', 'file://']) {
    const restored = restoreThemeStudioState(JSON.stringify({ backgroundImage: bad, readerBackgroundImage: bad }), dir);
    assert.equal(restored.backgroundImage, '', `unexpected path accepted: ${bad}`);
    assert.equal(restored.readerBackgroundImage, '', `unexpected reader path accepted: ${bad}`);
  }
});

test('主题背景、透明度与应用形象接入页面并持久化', () => {
  const backdrop = read('entry/src/main/ets/core/widgets/glass/ThemeBackdrop.ets');
  assert.match(backdrop, /objectFit\(ImageFit\.Cover\)/);
  assert.match(backdrop, /this\.studio\.backgroundOpacity/);
  for (const file of ['entry/src/main/ets/core/widgets/page/AppPage.ets',
    'entry/src/main/ets/features/home/HomePage.ets',
    'entry/src/main/ets/features/shelf/ShelfPage.ets',
    'entry/src/main/ets/features/mine/MinePage.ets']) {
    assert.match(read(file), /ThemeBackdrop\(\)/, `${file} must host the custom backdrop`);
  }
  const page = read('entry/src/main/ets/features/settings/PersonalizationPage.ets');
  assert.match(page, /PhotoViewPicker/);
  assert.match(page, /Slider\(/);
  assert.match(page, /setBackgroundOpacity/);
  assert.match(page, /setAppName/);
  assert.match(page, /setAppIconFromUri/);
  assert.match(read('entry/src/main/ets/core/router/AppRouter.ets'), /personalization/);
  assert.match(read('entry/src/main/ets/pages/shell/routes/SettingsRoutes.ets'), /PersonalizationPage/);
  assert.match(read('entry/src/main/ets/entryability/EntryAbility.ets'), /ThemeStudioStore\.shared\.initialize/);
  assert.match(read('entry/src/main/ets/core/theme/ImageAssets.ets'), /createImagePacker/);
  assert.ok(existsSync(resolve(root, 'entry/src/main/ets/core/theme/ThemeStudioStore.ets')));
});

test('所有页面的按钮与控件都使用主题令牌，不残留系统默认强调样式', () => {
  const { readdirSync } = require('node:fs');
  const { join } = require('node:path');
  const files = [];
  const walk = dir => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith('.ets')) files.push(full);
    }
  };
  walk(resolve(root, 'entry/src/main/ets'));
  const offenders = [];
  for (const file of files) {
    const text = readFileSync(file, 'utf8');
    if (text.includes('ButtonStyleMode.EMPHASIZED')) offenders.push(`${file}: EMPHASIZED`);
    if (/fontColor\([^)]*Palette\.warning/.test(text)) offenders.push(`${file}: Palette.warning as text`);
  }
  assert.deepEqual(offenders, []);
  const themes = read('entry/src/main/ets/core/theme/AppThemes.ets');
  assert.equal((themes.match(/new AppThemeColors\(/g) || []).length, 28);
  assert.equal((themes.match(/'#FF8A93', '#33FF8A93'/g) || []).length, 14);
  assert.equal((themes.match(/'#B3261E', '#1FB3261E'/g) || []).length, 14);
  assert.match(read('entry/src/main/ets/core/theme/Palette.ets'), /Palette\.onAccent = paperReadableOn\(accent\)/);
  assert.match(read('entry/src/main/ets/core/theme/Palette.ets'), /Palette\.danger = danger/);
});

test('阅读页背景、透明度与液态玻璃选项已接入', () => {
  const backdrop = read('entry/src/main/ets/features/reader/ReaderBackdrop.ets');
  assert.match(backdrop, /this\.studio\.readerBackgroundOpacity/);
  assert.match(backdrop, /objectFit\(ImageFit\.Cover\)/);
  const page = read('entry/src/main/ets/features/reader/ReaderPage.ets');
  assert.match(page, /ReaderBackdrop\(/);
  assert.match(page, /readerSheetOptions/);
  assert.match(read('entry/src/main/ets/features/reader/ReaderPagedSurface.ets'), /transparentBackground/);
  assert.match(read('entry/src/main/ets/features/reader/ReaderLeafView.ets'), /this\.transparent \? Color\.Transparent/);
  const panel = read('entry/src/main/ets/features/reader/settings/ReaderBackgroundPanel.ets');
  assert.match(panel, /photoAccessHelper\.PhotoViewPicker/);
  assert.match(panel, /setReaderBackgroundFromUri/);
  assert.match(panel, /setReaderBackgroundOpacity/);
  assert.match(panel, /previewReaderBackgroundOpacity/);
  assert.match(panel, /previewGlassOpacity/);
  assert.match(panel, /sliderInteractionMode\(SliderInteraction\.SLIDE_ONLY\)/);
  const appearance = read('entry/src/main/ets/features/settings/AppearancePage.ets');
  assert.match(appearance, /玻璃不透明度/);
  assert.match(appearance, /setGlassOpacity/);
  assert.match(read('entry/src/main/ets/core/theme/AppearanceStore.ets'), /previewGlassOpacity/);
  assert.match(read('entry/src/main/ets/core/theme/GlassKit.ets'), /surfaceTint/);
});

test('阅读设置五页使用触控安全布局与更高面板', () => {
  const sheet = read('entry/src/main/ets/features/reader/ReaderSettingsSheet.ets');
  assert.match(sheet, /height\(46\)/);
  assert.match(sheet, /SHEET_HINTS/);
  assert.match(read('entry/src/main/ets/core/theme/ResponsiveLayout.ets'), /readerSheetHeightPx/);
  assert.match(read('entry/src/main/ets/core/theme/NativeUI.ets'), /readerSheetOptions/);
  const control = read('entry/src/main/ets/features/reader/ReaderLayoutControl.ets');
  assert.match(control, /sliderInteractionMode\(SliderInteraction\.SLIDE_ONLY\)/);
  assert.match(control, /stepBy\(/);
  assert.match(control, /Size\.minimumTouch/);
  for (const name of ['ReaderBackgroundPanel', 'ReaderTypographyPanel', 'ReaderSpacingPanel', 'ReaderPagePanel', 'ReaderPagingPanel']) {
    const text = read(`entry/src/main/ets/features/reader/settings/${name}.ets`);
    assert.match(text, /sectionMark/, `${name} should use the unified section marker`);
    assert.match(text, /Radius\.card - 4|Radius\.card - 6/, `${name} should use rounded cards`);
  }
  assert.match(read('entry/src/main/ets/features/settings/PersonalizationPage.ets'), /apply-brand\.py/);
  assert.ok(existsSync(resolve(root, 'scripts/apply-brand.py')));
});
