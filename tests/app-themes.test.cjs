const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

const root = resolve(__dirname, '..');
const ets = rel => readFileSync(resolve(root, 'entry/src/main/ets', rel), 'utf8');
const themes = new Function(stripTypeScriptTypes(
  ets('core/theme/AppThemes.ets').replace(/^export /gm, ''), { mode: 'transform' }) +
  '\nreturn { AppTheme, AppThemeColors };')();

function luminance(hex) {
  const h = hex.replace('#', '');
  const f = c => c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  const [r, g, b] = [0, 2, 4].map(i => f(parseInt(h.slice(i, i + 2), 16) / 255));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contrast(a, b) {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

test('fourteen app themes including the switchable colourways', () => {
  assert.deepEqual(themes.AppTheme.all.map(t => t.id), ['duskGlow', 'auroraMint', 'sakuraNeon', 'amberInk', 'oceanSlate', 'verdantInk',
    'violetDusk', 'coralPaper', 'indigoPorcelain', 'forestMoss', 'berryCream', 'seaGlass', 'mochaLatte', 'wisteriaMist']);
  assert.deepEqual(themes.AppTheme.all.map(t => t.label), ['暮色电光', '极光青柠', '霓虹樱粉', '琥珀墨金', '远山青蓝', '竹青纸墨',
    '暮紫星河', '珊瑚暖砂', '靛青瓷', '森苔晨雾', '莓果奶霜', '海盐琉璃', '黑巧拿铁', '紫藤雾霭']);
  assert.equal(themes.AppTheme.resolve('missing').id, 'duskGlow');
  assert.equal(themes.AppTheme.resolve('auroraMint').colors(true),
    themes.AppTheme.resolve('auroraMint').dark);
});

test('every theme variant is complete, hex-valued and distinct between dark and light', () => {
  for (const theme of themes.AppTheme.all) {
    for (const dark of [true, false]) {
      const c = theme.colors(dark);
      for (const key of ['bg', 'surface', 'surfaceAlt', 'accent', 'accentSoft', 'textPrimary',
        'textSecondary', 'textTertiary', 'hairline', 'cardBorder', 'cardShadow', 'segmentTrack',
        'glassTint', 'tintGreen', 'tintPurple', 'neonBorder', 'neonGlow', 'blueTop',
        'glowA', 'glowB', 'glowC', 'glowOrb', 'glowDeep']) {
        assert.match(c[key], /^#[0-9A-Fa-f]{6,8}$/, `${theme.id}/${dark}/${key}`);
      }
      assert.equal(c.heatmap.length, 5);
      assert.ok(contrast(c.textPrimary, c.bg) >= 7, `${theme.id}/${dark} primary`);
      assert.ok(contrast(c.textSecondary, c.bg) >= 4.5, `${theme.id}/${dark} secondary`);
      assert.ok(contrast(c.textTertiary, c.bg) >= 4.5, `${theme.id}/${dark} tertiary`);
      assert.ok(contrast(c.textTertiary, c.surface) >= 4.5, `${theme.id}/${dark} tertiary on surface`);
      assert.ok(contrast(c.accent, c.bg) >= 4.5, `${theme.id}/${dark} accent`);
    }
    assert.notEqual(theme.dark.accent, theme.light.accent);
    assert.notEqual(theme.dark.bg, theme.light.bg);
  }
});

test('unified paper theme drives the app palette through presets, custom swatches and light/dark', () => {
  const store = ets('core/theme/PaperThemeStore.ets');
  assert.match(store, /applyPaperPalette\(/);
  assert.match(store, /Paper\.apply\(/);
  assert.match(store, /setPaletteListener\(/);
  assert.match(store, /themeLabel\(\): string/);
  assert.match(store, /paperDarkVariant\(/);
  assert.match(store, /AppearanceStore\.shared\.appDark/);
  const palette = ets('core/theme/Palette.ets');
  assert.match(palette, /@ObservedV2[\s\S]*export const Palette: PaletteTokens = new PaletteTokens\(\)/);
  assert.match(palette, /export function applyPaperPalette/);
  assert.match(palette, /export function applyAppPalette\(id: string, dark: boolean\)/);
  assert.match(palette, /Palette\.onAccent = paperReadableOn\(accent\)/);
  assert.match(palette, /Palette\.cardShadow = '#00000000'/);
  const appearance = ets('core/theme/AppearanceStore.ets');
  assert.match(appearance, /@Trace appThemeId: string = 'amberInk'/);
  assert.match(appearance, /refreshAppPalette\(\): void[\s\S]*if \(this\.paletteListener\) \{ this\.paletteListener\(\); \}/);
  assert.match(appearance, /applyAppPalette\(this\.appThemeId, this\.appMode === AppColorMode\.Dark/);
  assert.match(ets('features/settings/AppearancePage.ets'), /PaperThemePicker\(\{ showHeading: false \}\)/);
  assert.match(ets('features/settings/AppearancePage.ets'), /this\.paper\.themeLabel\(\)/);
  const picker = ets('core/widgets/theme/PaperThemePicker.ets');
  assert.match(picker, /PAPER_THEME_PRESETS/);
  assert.match(picker, /PAPER_SURFACES/);
  assert.match(picker, /PAPER_ACCENTS/);
  assert.match(picker, /PAPER_INKS/);
  assert.match(picker, /followReader/);
  assert.match(picker, /应用自定义/);
  assert.match(picker, /恢复纸墨金/);
  assert.match(picker, /aboutToDisappear/);
});
