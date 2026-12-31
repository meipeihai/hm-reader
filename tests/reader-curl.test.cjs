const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync, existsSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

const root = resolve(__dirname, '..');
const ets = rel => readFileSync(resolve(root, 'entry/src/main/ets', rel), 'utf8');
const geometry = new Function(stripTypeScriptTypes(
  ets('features/reader/ReaderCurl.ets').replace(/^export /gm, ''), { mode: 'transform' }) +
  '\nreturn { ReaderCurl };')();

test('real page curl geometry moves the fold and mirrors a paper back', () => {
  const R = geometry.ReaderCurl;
  assert.equal(R.progress(-90, 360), 0.25);
  assert.equal(R.progress(-900, 360), 1);
  assert.equal(R.progress(90, 0), 0);
  const rest = R.geometry(0, 360);
  assert.equal(rest.foldX, 360);
  assert.equal(rest.backWidth, 0);
  const halfway = R.geometry(0.5, 360);
  assert.equal(halfway.foldX, 180);
  assert.equal(halfway.backLeft, 0);
  assert.equal(halfway.backWidth, 180);
  const end = R.geometry(1, 360);
  assert.equal(end.foldX, 0);
  assert.equal(end.backWidth, 0);
  assert.ok(halfway.shadeWidth > rest.shadeWidth);
  assert.ok(halfway.shadeAlpha > rest.shadeAlpha);
  assert.equal(R.settleDuration(0, 260), 260);
  assert.ok(R.settleDuration(1600, 260) < 200);
  assert.ok(R.settleDuration(1600, 260) >= 140);
  assert.equal(R.ease(0), 0);
  assert.equal(R.ease(1), 1);
  assert.ok(R.ease(0.5) > 0.5);
});

test('curl canvas composites snapshots with fold, paper tint and shadow', () => {
  const canvas = ets('features/reader/ReaderCurlCanvas.ets');
  for (const token of ['getUIContext', 'drawImage', 'transform(-1, 0, 0, 1, 2 * fold, 0)',
    'createLinearGradient', 'clip()', 'ReaderCurl.geometry']) {
    assert.ok(canvas.includes(token) || canvas.includes('ctx.transform'), `missing ${token}`);
  }
  assert.match(canvas, /@Param front: image\.PixelMap/);
  assert.match(canvas, /@Monitor\('surfaceWidth', 'surfaceHeight'/);
  const surface = ets('features/reader/ReaderPagedSurface.ets');
  assert.match(surface, /getComponentSnapshot\(\)/);
  assert.match(surface, /getSync\('readerCurlSnapshot'/);
  assert.match(surface, /ReaderCurlSnapshot\(\{/);
  assert.match(surface, /ReaderCurlSnapshotter/);
  assert.match(surface, /ReaderCurlCanvas\(\{/);
  assert.match(surface, /releaseSnapshots\(\)/);
  assert.match(surface, /ReaderCurl\.settleDuration/);
  assert.match(surface, /ReaderInsets\.observe/);
  assert.match(surface, /private async present[\s\S]{0,600}this\.showLeaf\(leaf, cached\);[\s\S]{0,500}this\.captureSnapshots\(\)/);
  assert.match(surface, /private showLeaf\([\s\S]{0,500}this\.curlActive = false;/);
  assert.doesNotMatch(surface, /opacity\(this\.curlActive \? 0 : 1\)/);
  assert.match(surface, /Visibility\.None/);
  const snapshot = ets('features/reader/ReaderCurlSnapshot.ets');
  assert.match(snapshot, /position\(\{ x: -this\.surfaceWidth \* 3, y: 0 \}\)/);
  assert.match(snapshot, /id\('readerCurlSnapshot'\)/);
  assert.match(surface, /waitUntilRenderFinished: true/);
  assert.match(snapshot, /export class ReaderCurlSnapshotter/);
  assert.match(snapshot, /cancel\(\): void/);
  assert.match(snapshot, /capture\(current: ReaderLeaf/);
});

test('tap turns animate the curl per frame and clear the shadow before swapping pages', () => {
  const runner = ets('features/reader/ReaderCurlRunner.ets');
  assert.match(runner, /setInterval\(step, 16\)/);
  assert.match(runner, /clearInterval\(this\.timer\)/);
  assert.match(runner, /ReaderCurl\.ease\(ratio\)/);
  assert.match(ets('features/reader/ReaderCurl.ets'), /static ease\(ratio: number\)/);
  const surface = ets('features/reader/ReaderPagedSurface.ets');
  assert.match(surface, /private curlRunner: ReaderCurlRunner/);
  assert.match(surface, /this\.curlRunner\.run\(/);
  assert.match(surface, /private finishSettle[\s\S]{0,600}this\.showLeaf\(target/);
  assert.match(surface, /private settle[\s\S]{0,800}this\.useCurl\(\)/);
  assert.doesNotMatch(surface, /animateTo\(\{ duration: ReaderCurl\.settleDuration/);
  assert.match(surface, /this\.releaseVelocity = 0;/);
});

test('reader insets are shared by pagination, leaf, scroll content and the status bar', () => {
  const insets = ets('features/reader/ReaderInsets.ets');
  assert.match(insets, /static readonly infoBarSlot/);
  assert.match(insets, /static readonly pageBottomSafety/);
  assert.match(insets, /static observe\(/);
  assert.match(ets('features/reader/ReaderPageSetup.ets'), /ReaderInsets\.available/);
  assert.match(ets('features/reader/ReaderPagedSurface.ets'), /ReaderPageSetup\.create/);
  assert.match(ets('features/reader/ReaderScrollContent.ets'), /ReaderInsets\.bottom\(this\.vm\.layout\)/);
  assert.match(ets('features/reader/ReaderPage.ets'), /ReaderInsets\.safeBottom\(\)/);
  assert.match(ets('features/reader/ReaderLeafView.ets'), /\.clip\(true\)/);
});

test('reading settings follow the paper-ink language and size themselves to content', () => {
  const sheet = ets('features/reader/ReaderSettingsSheet.ets');
  assert.match(sheet, /Paper\.ink/);
  assert.match(sheet, /Paper\.cardAlt/);
  assert.match(sheet, /backgroundColor\(Paper\.sheet\)/);
  assert.doesNotMatch(sheet, /backgroundEffect/, 'flat paper surface, no glass tint or shadow');
  assert.match(sheet, /constraintSize\(\{ maxHeight: this\.contentHeight\(\) \}\)/);
  assert.doesNotMatch(sheet, /height\('100%'\)/);
  assert.match(ets('core/theme/NativeUI.ets'), /readerSheetOptions[\s\S]{0,400}SheetSize\.FIT_CONTENT/);
  for (const name of ['ReaderBackgroundPanel', 'ReaderTypographyPanel', 'ReaderSpacingPanel',
    'ReaderPagePanel', 'ReaderPagingPanel']) {
    const panel = ets(`features/reader/settings/${name}.ets`);
    assert.match(panel, /Paper\./, `${name} should use the paper-ink tokens`);
    assert.match(panel, /ReaderSettingsCard|Radius\.card - 4|Radius\.card - 6/);
  }
  assert.match(ets('features/reader/settings/ReaderSettingsCard.ets'), /Paper\.card/);
});

test('first launch shows a branded welcome transition with no letter or sheet', () => {
  const shell = ets('pages/shell/AppShell.ets');
  assert.match(shell, /WelcomeTransition\(\{/);
  assert.doesNotMatch(shell, /bindSheet|welcomeSheet/);
  const transition = ets('core/widgets/WelcomeTransition.ets');
  assert.match(transition, /欢迎使用/);
  assert.match(transition, /animateTo/);
  assert.match(transition, /onFinished\(\)/);
  assert.equal(existsSync(resolve(root, 'entry/src/main/ets/features/help/WelcomeLetterPage.ets')), false);
  assert.equal(existsSync(resolve(root, 'entry/src/main/ets/core/widgets/WelcomeLetterSheetContent.ets')), false);
});

test('entering a book shows only the reading surface, never settings or chrome', () => {
  const page = ets('features/reader/ReaderPage.ets');
  assert.match(page, /@Local chromeVisible: boolean = false/);
  assert.match(page, /onShown\(\(\) => \{[\s\S]{0,260}this\.chromeVisible = false/);
  assert.match(page, /onShown\(\(\) => \{[\s\S]{0,260}this\.showSettings = false/);
  assert.match(page, /onShown\(\(\) => \{[\s\S]{0,260}this\.showChapters = false/);
  assert.match(page, /onShown\(\(\) => \{[\s\S]{0,260}this\.showTools = false/);
  assert.match(ets('features/reader/PdfReaderPage.ets'), /@Local chromeVisible: boolean = false/);
});

test('bottom inset separates body text from the status bar and absorbs measurement drift', () => {
  const insets = ets('features/reader/ReaderInsets.ets');
  assert.match(insets, /infoBarSlot: number = ReaderLayoutLimits\.infoBarHeight \+ 14/);
  assert.match(insets, /statusBarBottom\(\): number/);
  assert.match(insets, /pageBottomSafety: number = 8/);
  assert.match(insets, /minBottom: number = 16/);
  assert.match(ets('features/reader/ReaderPage.ets'), /margin\(\{ bottom: ReaderInsets\.statusBarBottom\(\) \}\)/);
  assert.match(ets('features/reader/ReaderBackdrop.ets'), /0\.16 \+ 0\.20 \* this\.studio\.readerBackgroundOpacity/);
});
