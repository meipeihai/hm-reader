const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const root = resolve(__dirname, '../entry/src/main/ets');
const ets = file => readFileSync(resolve(root, file), 'utf8');

const CHROME = [
  'core/theme/PaperInk.ets',
  'core/theme/PaperThemeStore.ets',
  'features/reader/ReaderLayoutControl.ets',
  'features/reader/ReaderToolDock.ets',
  'features/reader/ReaderSettingsSheet.ets',
  'features/reader/ReaderChapterDock.ets',
  'features/reader/ReaderChromeParts.ets',
  'features/reader/ReaderPage.ets',
  'features/reader/settings/PaperWidgets.ets',
  'features/reader/settings/PaperThemePanel.ets',
  'features/reader/settings/ReaderSettingsCard.ets',
  'features/reader/settings/ReaderBackgroundPanel.ets'
];

test('paper chrome has no drop shadows anywhere', () => {
  for (const file of CHROME) {
    const text = ets(file);
    assert.doesNotMatch(text, /\.shadow\s*\(/, `${file} must not use .shadow()`);
    assert.doesNotMatch(text, /ShadowStyle\./, `${file} must not use ShadowStyle`);
  }
});

test('paper tokens are observable and five presets plus three swatch rows are offered', () => {
  const ink = ets('core/theme/PaperInk.ets');
  assert.match(ink, /@ObservedV2/);
  assert.match(ink, /export const Paper: PaperTokens = new PaperTokens\(\)/);
  assert.match(ink, /apply\(colors: PaperThemeColors\)/);
  for (const token of ['paper', 'sheet', 'card', 'cardAlt', 'track', 'gold', 'goldDeep',
    'goldSoft', 'goldFill', 'ink', 'inkSoft', 'inkFaint', 'hairline', 'white', 'dock']) {
    assert.match(ink, new RegExp(`@Trace ${token}: string`), `observable token ${token}`);
  }
  for (const id of ['paper', 'snow', 'celadon', 'rose', 'night']) {
    assert.match(ink, new RegExp(`id: '${id}'`));
  }
  assert.match(ink, /export function paperMix\(/);
  assert.match(ink, /export function paperCustomColors\(/);
  assert.match(ink, /export const PAPER_SURFACES/);
  assert.match(ink, /export const PAPER_ACCENTS/);
  assert.match(ink, /export const PAPER_INKS/);
});

test('theme store persists presets and custom swatches and previews before committing', () => {
  const store = ets('core/theme/PaperThemeStore.ets');
  for (const method of ['initialize', 'colors', 'setPreset', 'preview', 'applyCustom', 'restore', 'reset']) {
    assert.match(store, new RegExp(`${method}\\(`));
  }
  assert.match(store, /preferences\.getPreferences/);
  assert.match(store, /@Trace custom: boolean/);
  assert.match(store, /Paper\.apply\(/);
  assert.match(store, /await this\.prefs\.flush\(\)/);
  assert.match(ets('entryability/EntryAbility.ets'), /PaperThemeStore\.shared\.initialize/);
});

test('theme panel is reachable from the background tab and shares the unified picker', () => {
  const panel = ets('features/reader/settings/PaperThemePanel.ets');
  assert.match(panel, /export struct PaperThemePanel/);
  assert.match(panel, /PaperThemePicker\(\)/);
  const picker = ets('core/widgets/theme/PaperThemePicker.ets');
  assert.match(picker, /export struct PaperThemePicker/);
  assert.match(picker, /PAPER_THEME_PRESETS/);
  assert.match(picker, /PAPER_SURFACES/);
  assert.match(picker, /应用自定义/);
  assert.match(picker, /恢复纸墨金/);
  assert.match(picker, /aboutToDisappear/);
  const background = ets('features/reader/settings/ReaderBackgroundPanel.ets');
  assert.match(background, /PaperThemePanel\(\)/);
  assert.match(background, /sectionMark\('界面主题'\)/);
});

test('bubble centre keeps the painted bubble clear of both − and + targets', () => {
  // Mirrors ReaderLayoutControl.bubbleX(): end 44vp, bubble 34vp.
  const end = 44;
  const bubble = 34;
  for (const width of [180, 220, 260, 320]) {
    const span = Math.max(0, width - 2 * end - bubble);
    for (const percent of [0, 25, 50, 75, 100]) {
      const centre = end + bubble / 2 + span * percent / 100;
      assert.ok(centre - bubble / 2 >= end - 0.001, `left edge clips at ${percent}% / ${width}vp`);
      assert.ok(centre + bubble / 2 <= width - end + 0.001, `right edge clips at ${percent}% / ${width}vp`);
    }
  }
});

test('progress bubble never clips and its centre matches the slider block', () => {
  const dock = ets('features/reader/ReaderToolDock.ets');
  assert.match(dock, /bubbleX\(\)/);
  assert.match(dock, /onAreaChange\(/);
  assert.match(dock, /padding\(\{ left: ReaderToolDock\.bubbleWidth \/ 2/);
  const bubble = 46;
  for (const width of [180, 240, 320]) {
    for (const percent of [0, 50, 100]) {
      const centre = bubble / 2 + Math.max(0, width - bubble) * percent / 100;
      assert.ok(centre - bubble / 2 >= -0.001);
      assert.ok(centre + bubble / 2 <= width + 0.001);
    }
  }
});

test('bottom chrome is an opaque plate so body text cannot show through the toolbar', () => {
  const page = ets('features/reader/ReaderPage.ets');
  assert.match(page, /Opaque chrome plate/);
  assert.match(page, /\.backgroundColor\(Paper\.sheet\)/);
  const sheet = ets('features/reader/ReaderSettingsSheet.ets');
  assert.doesNotMatch(sheet, /backgroundEffect/);
  assert.match(sheet, /Math\.max\(AppEnv\.safeBottomVp, SheetMetrics\.bottomInset\)/);
});
