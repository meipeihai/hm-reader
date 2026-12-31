const { test } = require('node:test');
const assert = require('node:assert/strict');
const { checkBrandHygiene } = require('../scripts/check-brand-hygiene.cjs');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');

test('仓库不包含竞品名称、官方宣称或越界出现的上游品牌词', () => {
  const result = checkBrandHygiene();
  assert.deepEqual(result.violations, []);
  assert.ok(result.filesScanned > 100);
});

test('免责声明与信息页明确个人自用性质、上游来源与开源条例', () => {
  const legal = JSON.parse(readFileSync(resolve(__dirname, '../entry/src/main/resources/rawfile/legal/documents.json'), 'utf8'));
  const disclaimer = legal.documents.find(doc => doc.id === 'disclaimer');
  assert.ok(disclaimer, 'disclaimer document must exist');
  assert.equal(disclaimer.requiresAcceptance, false);
  const text = disclaimer.sections.flatMap(s => s.paragraphs).join('\n');
  assert.match(text, /个人自用/);
  assert.match(text, /非官方发行版/);
  assert.match(text, /AGPL-3\.0-only/);
  assert.match(text, /提供完整的对应源代码/);
  assert.match(text, /保留上游版权声明/);
  const info = readFileSync(resolve(__dirname, '../entry/src/main/ets/app/AppInfo.ets'), 'utf8');
  assert.match(info, /upstreamName/);
  assert.match(info, /openSourceLicense/);
  const about = readFileSync(resolve(__dirname, '../entry/src/main/ets/features/help/AboutSupportPage.ets'), 'utf8');
  assert.match(about, /AppInfo\.personalEditionNotice/);
  assert.match(about, /legalDocument, 'disclaimer'/);
});
