// One-command local verification: unit tests, architecture/hygiene guards, release contracts
// and (optionally) an unsigned HAP build. Usage:
//   node scripts/verify.cjs                 tests + guards
//   node scripts/verify.cjs --build         also assembleHap
//   node scripts/verify.cjs --only reader   only test files whose name contains "reader"
//   node scripts/verify.cjs --deveco "D:\\software\\DevEco Studio"
const { spawnSync } = require('node:child_process');
const { existsSync, readdirSync, statSync } = require('node:fs');
const { join, resolve } = require('node:path');

const ROOT = resolve(__dirname, '..');
const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const option = (name) => {
  const index = args.indexOf(name);
  return index >= 0 && index + 1 < args.length ? args[index + 1] : '';
};
const only = option('--only');
const steps = [];

function record(name, result, started) {
  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  const ok = result.status === 0;
  steps.push({ name, ok, seconds });
  if (!ok) {
    process.stdout.write(result.stdout || '');
    process.stderr.write(result.stderr || '');
  }
  console.log(`[${ok ? 'PASS' : 'FAIL'}] ${name} (${seconds}s)`);
  return ok;
}

function runNode(name, nodeArgs) {
  const started = Date.now();
  const result = spawnSync(process.execPath, nodeArgs, { cwd: ROOT, encoding: 'utf8' });
  return record(name, result, started);
}

function testFiles() {
  const dir = join(ROOT, 'tests');
  const files = readdirSync(dir).filter((file) => file.endsWith('.test.cjs')).sort()
    .map((file) => join('tests', file));
  return only ? files.filter((file) => file.toLowerCase().includes(only.toLowerCase())) : files;
}

function devecoHome() {
  const explicit = option('--deveco') || process.env.DEVECO_HOME || '';
  const candidates = [explicit, 'D:\\software\\DevEco Studio',
    join(process.env.ProgramFiles || 'C:\\Program Files', 'Huawei', 'DevEco Studio'),
    join(process.env.ProgramFiles || 'C:\\Program Files', 'DevEco Studio')].filter(Boolean);
  return candidates.find((home) => existsSync(join(home, 'tools', 'hvigor', 'bin', 'hvigorw.bat'))) || '';
}

function buildHap() {
  const home = devecoHome();
  if (!home) {
    console.log('[SKIP] assembleHap: DevEco Studio not found, pass --deveco <dir>');
    return true;
  }
  const started = Date.now();
  const script = `. '${join(ROOT, 'env.ps1')}' -DevEcoHome '${home}'; ` +
    `& '${join(home, 'tools', 'hvigor', 'bin', 'hvigorw.bat')}' assembleHap --no-daemon`;
  const result = spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', script],
    { cwd: ROOT, encoding: 'utf8' });
  process.stdout.write(result.stdout || '');
  process.stderr.write(result.stderr || '');
  const ok = record('assembleHap --no-daemon', result, started);
  const hap = join(ROOT, 'entry/build/default/outputs/default/entry-default-unsigned.hap');
  if (ok && existsSync(hap)) {
    console.log(`HAP ${hap} (${statSync(hap).size} bytes)`);
  }
  return ok;
}

const selected = testFiles();
if (selected.length === 0) {
  console.error(`No test files matched --only ${only}`);
  process.exit(1);
}
runNode('unit tests', ['--test', ...selected]);
runNode('architecture guard', ['scripts/check-architecture.cjs']);
runNode('oss hygiene', ['scripts/check-oss-hygiene.cjs']);
runNode('brand hygiene', ['scripts/check-brand-hygiene.cjs']);
runNode('release contracts', ['scripts/release-contracts.cjs']);
if (flag('--build')) { buildHap(); }

const failed = steps.filter((step) => !step.ok);
console.log(failed.length === 0 ? `\nAll ${steps.length} checks passed.` :
  `\n${failed.length}/${steps.length} checks failed: ${failed.map((step) => step.name).join(', ')}`);
process.exitCode = failed.length === 0 ? 0 : 1;
