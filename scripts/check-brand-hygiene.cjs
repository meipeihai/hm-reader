// Brand & wording hygiene: personal builds must not carry competitor names or
// user-facing claims of an official release. Upstream attribution is allowed only
// in legal documents, attribution metadata, documentation and data-compat keys.
const { readdirSync, readFileSync, statSync, existsSync } = require('node:fs');
const { join, relative, resolve } = require('node:path');

const ROOT = resolve(__dirname, '..');
const IGNORED = new Set(['.git', 'node_modules', 'oh_modules', 'build', '.hvigor', '.idea', 'dist', '.preview']);

/** Never allowed anywhere in the repository (competitor brands and official claims). */
const FORBIDDEN = [
  { name: 'competitor app name', regex: /格物(阅读)?/ },
  { name: 'competitor app name', regex: /微信读书|WeChat Read/i },
  { name: 'competitor app name', regex: /掌阅|iReader/ },
  { name: 'competitor app name', regex: /Kindle/i },
  { name: 'competitor app name', regex: /起点读书|番茄小说|七猫小说|七猫免费小说/ },
  { name: 'competitor app name', regex: /京东读书|多看阅读|静读天下|QQ阅读|当当云阅读/ },
  { name: 'official-release claim', regex: /官方出品|官方正版|官方推荐|官方授权|官方应用商店/ }
];

/** Upstream project identifiers: attribution only in allowlisted files. */
const UPSTREAM = [
  { name: 'upstream project name', regex: /元知|开元阅读|Origo|origo|miloquinn/ }
];

const UPSTREAM_ALLOWLIST = new Set([
  'entry/src/main/ets/app/AppInfo.ets',
  'entry/src/main/resources/rawfile/legal/documents.json',
  'README.md', 'ARCHITECTURE.md', 'PROJECT_CONTEXT.md', 'DESIGN.md', 'CORE_FEATURES.md',
  'LICENSE', 'CLA.md', 'CONTRIBUTING.md', 'SECURITY.md',
  // Persisted storage / backup compatibility identifiers, not user-facing branding.
  'entry/src/main/ets/core/reading/ReadingGoalStore.ets',
  'entry/src/main/ets/core/reading/ReadingNoteStore.ets',
  'entry/src/main/ets/core/backup/BackupManifest.ets',
  'entry/src/main/ets/core/backup/LibraryBackup.ets',
  'entry/src/main/ets/core/sync/CacheCleaner.ets'
]);

const ALLOWLIST_PREFIXES = ['docs/', 'tests/', 'scripts/'];

function walk(dir, out = []) {
  if (!existsSync(dir)) return out;
  for (const entry of readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
    if (IGNORED.has(entry.name)) continue;
    const full = join(dir, entry.name);
    if (entry.isDirectory()) walk(full, out);
    else if (entry.isFile()) out.push(full);
  }
  return out;
}

function isText(buffer) {
  return !buffer.subarray(0, Math.min(buffer.length, 4096)).includes(0);
}

function allowedUpstream(rel) {
  return UPSTREAM_ALLOWLIST.has(rel) || ALLOWLIST_PREFIXES.some(prefix => rel.startsWith(prefix));
}

function checkBrandHygiene() {
  const violations = [];
  const files = walk(ROOT);
  for (const full of files) {
    const rel = relative(ROOT, full).replace(/\\/g, '/');
    if (rel === 'scripts/check-brand-hygiene.cjs' || rel === 'tests/brand-hygiene.test.cjs') continue;
    if (!statSync(full).isFile()) continue;
    const buf = readFileSync(full);
    if (!isText(buf)) continue;
    const text = buf.toString('utf8');
    const lines = text.split(/\r?\n/);
    // Upstream attribution is permitted only inside allowlisted files.
    if (!allowedUpstream(rel)) {
      for (const { name, regex } of UPSTREAM) {
        lines.forEach((line, index) => {
          if (regex.test(line)) violations.push({ file: rel, line: index + 1, rule: name });
        });
      }
    }
    for (const { name, regex } of FORBIDDEN) {
      lines.forEach((line, index) => {
        if (regex.test(line)) violations.push({ file: rel, line: index + 1, rule: name });
      });
    }
  }
  // The app's legal disclaimer must exist and carry the required statements.
  const legal = JSON.parse(readFileSync(resolve(ROOT, 'entry/src/main/resources/rawfile/legal/documents.json'), 'utf8'));
  const disclaimer = legal.documents.find(doc => doc.id === 'disclaimer');
  if (!disclaimer) violations.push({ file: 'legal/documents.json', line: 0, rule: 'missing disclaimer document' });
  else {
    const body = disclaimer.sections.map(section => `${section.title}\n${section.paragraphs.join('\n')}`).join('\n');
    for (const required of ['个人自用', 'AGPL-3.0', 'miloquinn/origo-x-harmonyos', '不附带任何明示或默示担保', '与用词声明']) {
      if (!body.includes(required)) {
        violations.push({ file: 'legal/documents.json', line: 0, rule: `disclaimer missing statement: ${required}` });
      }
    }
  }
  return { filesScanned: files.length, violations };
}

if (require.main === module) {
  const result = checkBrandHygiene();
  if (result.violations.length) {
    for (const item of result.violations) console.error(`${item.file}:${item.line} ${item.rule}`);
    process.exit(1);
  }
  console.log(`Brand hygiene OK: ${result.filesScanned} files scanned, disclaimer present.`);
}
module.exports = { checkBrandHygiene, FORBIDDEN, UPSTREAM, UPSTREAM_ALLOWLIST };
