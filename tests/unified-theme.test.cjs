const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync, readdirSync, existsSync } = require('node:fs');
const { resolve, join } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

const root = resolve(__dirname, '../entry/src/main/ets');
const read = rel => readFileSync(resolve(root, rel), 'utf8');

function stripped(file) {
  return stripTypeScriptTypes(read(file)
    .replace(/^import[\s\S]*?from\s+'[^']+';\r?\n/gm, '')
    .replace(/^export /gm, '')
    .replace(/^@ObservedV2\r?\n/gm, '')
    .replace(/@Trace /g, ''), { mode: 'transform' });
}

const ink = new Function(stripped('core/theme/PaperInk.ets') +
  '\nreturn { PAPER_THEME_PRESETS, paperPreset, paperMix, paperDarkVariant, paperIsDark, paperLuminance, paperReadableOn, paperCustomColors, Paper };')();
const palette = new Function('paperDarkVariant', 'paperIsDark', 'paperMix', 'paperPreset', 'paperReadableOn', 'common',
  stripped('core/theme/Palette.ets') + '\nreturn { Palette, applyPaperPalette, applyAppPalette };')
  (ink.paperDarkVariant, ink.paperIsDark, ink.paperMix, ink.paperPreset, ink.paperReadableOn, {});

function contrast(a, b) {
  const x = ink.paperLuminance(a);
  const y = ink.paperLuminance(b);
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
}

function assertReadable(colors, label) {
  palette.applyPaperPalette(colors);
  const p = palette.Palette;
  assert.ok(contrast(p.textPrimary, p.bg) >= 7, `${label} primary ${contrast(p.textPrimary, p.bg)}`);
  assert.ok(contrast(p.textSecondary, p.bg) >= 4.5, `${label} secondary ${contrast(p.textSecondary, p.bg)}`);
  assert.ok(contrast(p.textSecondary, p.surface) >= 4.5, `${label} secondary on card`);
  assert.ok(contrast(p.textTertiary, p.bg) >= 3, `${label} tertiary ${contrast(p.textTertiary, p.bg)}`);
  assert.ok(contrast(p.accent, p.bg) >= 4.5, `${label} accent ${contrast(p.accent, p.bg)}`);
  assert.ok(contrast(p.accent, p.surface) >= 4.5, `${label} accent on card`);
  assert.ok(contrast(p.onAccent, p.accent) >= 4.5, `${label} onAccent ${contrast(p.onAccent, p.accent)}`);
  assert.equal(p.cardShadow, '#00000000', `${label} cards carry no shadow colour`);
  assert.equal(p.systemBarDark, colors.ink, `${label} system bar icons use ink`);
  assert.equal(p.bg, colors.paper, `${label} bg follows paper`);
  assert.equal(p.surface, colors.card, `${label} surface follows card`);
}

test('every paper preset and its dark variant keeps AA-level contrast on app tokens', () => {
  for (const preset of ink.PAPER_THEME_PRESETS) {
    assertReadable(preset.colors, `${preset.id}/light`);
    assertReadable(ink.paperDarkVariant(preset.colors), `${preset.id}/dark`);
  }
  assert.equal(ink.PAPER_THEME_PRESETS.length, 5);
  assert.deepEqual(ink.PAPER_THEME_PRESETS.map(p => p.id), ['paper', 'snow', 'celadon', 'rose', 'night']);
});

test('custom swatches stay readable in light and dark mode', () => {
  const base = ink.paperPreset('paper').colors;
  assertReadable(ink.paperCustomColors(base, '#EEF2F8', '#6C7FB0', '#2B2925'), 'custom-light');
  assertReadable(ink.paperCustomColors(base, '#272A31', '#C8A96A', '#F0EDE4'), 'custom-dark');
  const night = ink.paperCustomColors(base, '#272A31', '#C8A96A', '#F0EDE4');
  assertReadable(ink.paperDarkVariant(night), 'custom-dark-variant');
});

test('paperDarkVariant keeps the accent family, darkens the paper and is idempotent', () => {
  const light = ink.paperPreset('paper').colors;
  const dark = ink.paperDarkVariant(light);
  assert.equal(ink.paperIsDark(light), false);
  assert.equal(ink.paperIsDark(dark), true);
  assert.ok(ink.paperLuminance(dark.paper) < ink.paperLuminance(light.paper));
  assert.ok(ink.paperLuminance(dark.ink) > ink.paperLuminance(light.ink));
  assert.deepEqual(ink.paperDarkVariant(dark), dark);
  assert.ok(contrast(ink.paperReadableOn(dark.gold), dark.gold) >= 4.5);
  assert.ok(contrast(ink.paperReadableOn(light.gold), light.gold) >= 4.5);
  assert.notEqual(dark.gold, light.gold);
});

test('legacy app-theme ids resolve onto paper palettes instead of neon colours', () => {
  palette.applyAppPalette('verdantInk', false);
  const verdant = palette.Palette;
  assert.equal(verdant.bg, ink.paperPreset('celadon').colors.paper);
  palette.applyAppPalette('coralPaper', false);
  assert.equal(palette.Palette.bg, ink.paperPreset('rose').colors.paper);
  palette.applyAppPalette('duskGlow', true);
  assert.equal(ink.paperIsDark({ ...ink.paperPreset('paper').colors, paper: palette.Palette.bg }), true);
});

test('app chrome has no drop shadows and no neon gradients anywhere', () => {
  const files = [];
  const walk = dir => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) { walk(full); } else if (entry.name.endsWith('.ets')) { files.push(full); }
    }
  };
  walk(resolve(root, 'features'));
  walk(resolve(root, 'core/widgets'));
  const offenders = [];
  for (const file of files) {
    const text = readFileSync(file, 'utf8');
    const rel = file.replace(root, '').replace(/\\/g, '/');
    if (/\.shadow\s*\(|ShadowStyle\./.test(text)) { offenders.push(`${rel}: shadow`); }
    if (rel !== '/core/widgets/glass/GlowBackdrop.ets' && /linearGradient\s*\(/.test(text)) { offenders.push(`${rel}: gradient`); }
  }
  assert.deepEqual(offenders, []);
  const backdrop = read('core/widgets/glass/GlowBackdrop.ets');
  assert.match(backdrop, /backgroundColor\(Palette\.glowViolet\)/);
  assert.match(backdrop, /\.blur\(96\)/);
  assert.doesNotMatch(backdrop.split('/** Gold progress rail')[0], /linearGradient/, 'the wash is a soft halo, no gradient band');
  assert.doesNotMatch(backdrop, /Palette\.glowCyan/);
  assert.doesNotMatch(backdrop, /Palette\.glowMagenta, 0\.78/);
  const pill = read('core/widgets/glass/GlassPill.ets');
  assert.match(pill, /backgroundColor\(this\.selected \? Palette\.accent : Palette\.surface\)/);
  assert.match(pill, /Palette\.onAccent/);
  assert.match(pill, /height\(Size\.minimumTouch\)/);
});

test('paper theme store drives both reader chrome and the app palette', () => {
  const store = read('core/theme/PaperThemeStore.ets');
  assert.match(store, /Paper\.apply\(colors\)/);
  assert.match(store, /applyPaperPalette\(colors\)/);
  assert.match(store, /AppearanceStore\.shared\.refreshBars\(\)/);
  assert.match(store, /setPaletteListener\(\(\) => \{ this\.publish\(\); \}\)/);
  assert.match(store, /paperDarkVariant\(base\)/);
  assert.match(store, /themeLabel\(\): string/);
  assert.match(store, /private static instance: PaperThemeStore \| undefined = undefined/,
    'lazy singleton: eager static init creates the instance before @ObservedV2 registers, breaking @Trace');
  assert.match(store, /this\.followReader = false;/);
  assert.match(read('entryability/EntryAbility.ets'), /import \{ PaperThemeStore \} from '\.\.\/core\/theme\/PaperThemeStore'/);
  assert.match(read('core/theme/AppearanceStore.ets'), /if \(this\.paletteListener\) \{ this\.paletteListener\(\); \}/);
  assert.match(read('features/reader/ReaderPage.ets'), /PaperThemeStore\.shared\.publish\(\)/);
  assert.equal(existsSync(resolve(root, 'features/reader/PaperInk.ets')), false, 'PaperInk moved to core/theme');
  assert.equal(existsSync(resolve(root, 'features/reader/PaperThemeStore.ets')), false, 'PaperThemeStore moved to core/theme');
});

test('one picker with presets, follow-reading and custom swatches serves both entry points', () => {
  const picker = read('core/widgets/theme/PaperThemePicker.ets');
  assert.match(picker, /PAPER_THEME_PRESETS/);
  assert.match(picker, /for \(let index = 0; index < colors\.length; index \+= 4\)/);
  assert.match(picker, /PAPER_SURFACES/);
  assert.match(picker, /应用自定义/);
  assert.match(picker, /恢复纸墨金/);
  assert.match(picker, /toggleFollow/);
  assert.match(picker, /aboutToDisappear/);
  assert.doesNotMatch(picker, /Text\('界面主题'\)/, 'panel section already titles the picker; avoid duplicate heading');
  assert.match(read('core/widgets/page/AppPage.ets'), /backgroundColor: Palette\.bg,[\s\S]*backgroundBlurStyle: BlurStyle\.NONE/);
  assert.match(read('features/reader/ReaderAutoReadControl.ets'), /Palette\.accent : Palette\.textPrimary/);
  assert.match(read('features/settings/AppearancePage.ets'), /PaperThemePicker\(\{ showHeading: false \}\)/);
  assert.match(read('features/settings/AppearancePage.ets'), /this\.paper\.themeLabel\(\)/);
  assert.match(read('features/reader/settings/PaperThemePanel.ets'), /PaperThemePicker\(\)/);
  assert.doesNotMatch(read('features/reader/settings/PaperThemePanel.ets'), /PaperCardTitle/, 'section mark already titles the panel');
  assert.match(read('features/mine/MinePage.ets'), /this\.paper\.themeLabel\(\)/);
  assert.equal(existsSync(resolve(root, 'core/widgets/theme/AppThemePicker.ets')), false, 'old neon picker removed');
  for (const file of ['features/settings/AppearancePage.ets', 'features/reader/settings/PaperThemePanel.ets']) {
    assert.doesNotMatch(read(file), /AppThemePicker/, `${file} must use the unified picker`);
  }
});

test('small controls reach the 44vp touch target and icon buttons stay labelled', () => {
  const files = [];
  const walk = dir => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) { walk(full); } else if (entry.name.endsWith('.ets')) { files.push(full); }
    }
  };
  walk(resolve(root, 'features'));
  walk(resolve(root, 'core/widgets'));
  const small = [];
  for (const file of files) {
    if (file.includes(`${join('features', 'reader')}`)) { continue; }
    const text = readFileSync(file, 'utf8');
    if (/\.height\((?:34|36)\)/.test(text)) { small.push(file.replace(root, '').replace(/\\/g, '/')); }
  }
  assert.deepEqual(small, []);
  const notes = read('features/notes/NotesCenterPage.ets');
  assert.match(notes, /responseRegion\(\{ x: -2, y: -2, width: Size\.minimumTouch, height: Size\.minimumTouch \}\)/);
  const status = read('features/shelf/BookStatusCard.ets');
  assert.match(status, /accessibilityText\(`\$\{star\} 星`\)/);
  assert.match(read('features/mine/MinePage.ets'), /accessibilityText\('外观与主题'\)/);
  assert.match(read('features/shelf/ShelfPage.ets'), /accessibilityText\('书库操作'\)/);
  assert.match(read('features/shelf/ShelfArrangeBar.ets'), /\.height\(Size\.minimumTouch\)/);
});

test('wide windows use a balanced two-column layout for home and mine', () => {
  const mine = read('features/mine/MinePage.ets');
  assert.match(mine, /private isWide\(\): boolean/);
  assert.match(mine, /this\.windowWidth >= 840 && ResponsiveLayout\.isWideLayout/);
  assert.match(mine, /this\.brandCard\(\)[\s\S]*this\.quickTiles\(\)[\s\S]*this\.preferenceGroups\(\)/);
  assert.match(read('pages/shell/ShellTabs.ets'), /MinePage\(\{[\s\S]*windowWidth: this\.windowWidth/);
  assert.match(read('features/home/HomePage.ets'), /if \(this\.isWide && this\.vm\.continueBook\(\)\)/);
});
