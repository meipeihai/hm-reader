const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const root = resolve(__dirname, '../entry/src/main/ets');
const ets = file => readFileSync(resolve(root, file), 'utf8');

test('paper-ink design tokens capture the reference palette and geometry', () => {
  const ink = ets('core/theme/PaperInk.ets');
  for (const token of ['paper: string', 'sheet: string', 'card: string', 'gold: string', 'goldFill: string',
    'ink: string', 'inkSoft: string', 'hairline: string', 'track: string', 'dock: string']) {
    assert.match(ink, new RegExp(token), `missing token ${token}`);
  }
  assert.match(ink, /#F5F2E9/, 'warm rice-paper background');
  assert.match(ink, /#A98C50/, 'olive-gold accent');
  assert.match(ink, /radiusCard: number = 16/);
  assert.match(ink, /sliderHeight: number = 30/);
});

test('shared paper widgets provide rows, capsule groups, gold switches and more chips', () => {
  const widgets = ets('features/reader/settings/PaperWidgets.ets');
  for (const name of ['PaperRow', 'PaperMore', 'PaperCapsule', 'PaperToggle', 'PaperCardTitle']) {
    assert.match(widgets, new RegExp(`export struct ${name}\\b`));
  }
  assert.match(widgets, /Paper\.hairline/);
  assert.match(widgets, /selectedColor\(Paper\.gold\)/);
  assert.match(widgets, /@BuilderParam trailing/);
});

test('value control renders a gold-filled slider with a white value bubble', () => {
  const control = ets('features/reader/ReaderLayoutControl.ets');
  assert.match(control, /Paper\.goldFill/);
  assert.match(control, /Paper\.track/);
  assert.match(control, /Paper\.bubble/);
  assert.match(control, /bubbleX\(\)/);
  assert.match(control, /onAreaChange\(/);
  assert.match(control, /endButton\('−', -1\)/);
  assert.match(control, /sliderInteractionMode\(SliderInteraction\.SLIDE_ONLY\)/);
  assert.match(control, /stepBy\(/);
  assert.match(control, /Size\.minimumTouch/);
  assert.doesNotMatch(control, /\.shadow\(/, 'value bubble must not cast a drop shadow');
});

test('settings sheet uses the preset header, six capsules and content-fitted viewport', () => {
  const sheet = ets('features/reader/ReaderSettingsSheet.ets');
  assert.match(sheet, /fonts\.readerFont\.label/);
  assert.match(sheet, /恢复默认排版/);
  assert.match(sheet, /'页面', '背景', '文字', '段落', '翻页', '诊断'/);
  assert.match(sheet, /pillOffset\(\)/);
  assert.match(sheet, /panelViewport\(\)/);
  assert.match(sheet, /tabFade/);
  assert.match(sheet, /ReaderToolDock|ReaderSpacingPanel/);
  assert.match(sheet, /Paper\.sheet/);
});

test('reader tool dock follows the four-icon toolbar and gold progress rail', () => {
  const dock = ets('features/reader/ReaderToolDock.ets');
  for (const name of ['list_bullet', 'bookmark', 'gearshape', 'headphones']) {
    assert.match(dock, new RegExp(`sys\\.symbol\\.${name}`));
  }
  assert.match(dock, /上一章/);
  assert.match(dock, /下一章/);
  assert.match(dock, /记笔记/);
  assert.match(dock, /Paper\.goldFill/);
  assert.match(dock, /seekPercentage/);
  assert.match(dock, /ReaderAutoReadControl/);
  assert.match(ets('features/reader/ReaderPage.ets'), /ReaderToolDock\(\{/);
});

test('chapter list gains book summary, tabs and the floating action capsule', () => {
  const dock = ets('features/reader/ReaderChapterDock.ets');
  for (const name of ['ReaderChapterHeader', 'ReaderChapterTabs', 'ReaderChapterDock']) {
    assert.match(dock, new RegExp(`export struct ${name}\\b`));
  }
  for (const label of ['目录', '笔记', '书签', '倒序', '折叠', '定位']) {
    assert.match(dock, new RegExp(label));
  }
  assert.match(dock, /BookCover/);
  assert.match(dock, /Paper\.dock/);
  const parts = ets('features/reader/ReaderChromeParts.ets');
  assert.match(parts, /ReaderChapterHeader\(\{ vm: this\.vm \}\)/);
  assert.match(parts, /ReaderChapterTabs\(/);
  assert.match(parts, /ReaderChapterDock\(/);
  assert.match(parts, /onReverse:/);
});

test('bordered capsule buttons keep their pill radius on every platform', () => {
  // ArkUI drops borderRadius when a Button also sets border() without radius, which turned
  // capsule segments and preset cards into rectangles; every bordered capsule must pass radius.
  const widgets = ets('features/reader/settings/PaperWidgets.ets');
  assert.match(widgets, /border\(\{ width: this\.selected === index \? 0\.5 : 0, color: Paper\.hairline, radius: Radius\.pill \}\)/);
  const segmented = ets('core/widgets/list/SegmentedControl.ets');
  assert.match(segmented, /color: this\.selected === option\.value \? Palette\.cardBorder : Palette\.transparent, radius: Radius\.pill/);
  const page = ets('features/reader/settings/ReaderPagePanel.ets');
  assert.match(page, /radius: Radius\.card - 6 \}\)/);
});

test('all settings panels and cards share the paper-ink surface', () => {
  const names = ['ReaderBackgroundPanel', 'ReaderTypographyPanel', 'ReaderSpacingPanel',
    'ReaderPagePanel', 'ReaderPagingPanel', 'ReaderDiagnosticsPanel'];
  for (const name of names) {
    const panel = ets(`features/reader/settings/${name}.ets`);
    assert.match(panel, /Paper\./, `${name} should use paper tokens`);
    assert.doesNotMatch(panel, /Palette\.(blueTop|glowViolet|glowMagenta|neonBorder|cardShadow)/,
      `${name} should not fall back to legacy neon chrome tokens`);
  }
  assert.match(ets('features/reader/settings/ReaderSpacingPanel.ets'), /PaperRow\(/);
  assert.match(ets('features/reader/settings/ReaderPagePanel.ets'), /PaperCardTitle/);
  assert.match(ets('features/reader/settings/ReaderTypographyPanel.ets'), /PaperCapsule/);
});
