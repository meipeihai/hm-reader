#!/usr/bin/env node
/** Generates the L3 on-device confirmation checklist and probes attached HarmonyOS devices. */
const { execFileSync } = require('node:child_process');

const CHECKS = [
  ['分页与裁字', '打开含表格/大图/行内混排的章节，确认页底无半行字、末行填充自然、翻页不闪烁'],
  ['滑块气泡手势', '设置面板拖动字号/行距/边距，确认气泡与手指重合、0%/100% 不裁切、−/+ 可点'],
  ['主题联动', '开启「跟随阅读主题」后切换阅读主题，确认面板/工具栏/目录同步变色并即时刷新'],
  ['面板主题预设', '切换 5 套预设与自定义三色，确认应用/取消/恢复生效且重启后保留'],
  ['底部底板', '在白天/护眼/黑夜主题下唤出工具栏，确认正文不从进度胶囊与图标间透出'],
  ['排版模板', '保存当前排版为模板，切到另一本书套用，确认仅当前书排版变化'],
  ['云同步', '开启并填写 WebDAV 地址与口令，同步后确认加密文件上传；关闭网络确认离线降级不报错'],
  ['原书页码', '打开含 pagebreak/page-list 的固定版式 EPUB，确认状态栏显示原书页码并可跳转'],
  ['代码块横滚', '打开含长行 pre 的 EPUB，确认代码块可横向滚动且不撑破页面'],
  ['自动阅读', '切换 5 档速度并开启自动阅读，确认平滑滚动/翻页节奏变化且点击可暂停'],
  ['朗读定时', '开启朗读并设置睡眠定时，确认到时自动暂停']
];

let devices = [];
try {
  const out = execFileSync('hdc', ['list', 'targets'], { encoding: 'utf8', timeout: 5000 });
  devices = out.split(/\r?\n/).map(s => s.trim()).filter(Boolean);
} catch (_) {
  devices = ['(hdc 不可用或未连接设备)'];
}

console.log('DuskGlowReader L3 on-device checklist');
console.log('Devices: ' + devices.join(', '));
console.log('');
for (let i = 0; i < CHECKS.length; i++) {
  console.log(`${i + 1}. [ ] ${CHECKS[i][0]}：${CHECKS[i][1]}`);
}
console.log('\nRun `node scripts/verify.cjs --build` first, then install the unsigned HAP on the device.');
