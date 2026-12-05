#!/usr/bin/env node
'use strict';
// 鸿蒙真机自测闭环：规范门禁 → 编译 → 装机 → 启动 → 采证 → 判定
// 用法：node scripts/hm-selftest.js --bundle=com.x.y --ability=EntryAbility [--module=main@default] [--skip-lint]
// 说明：本机未把 hdc/hvigorw 加入 PATH，脚本按 DEVECO_HOME 自动定位工具。
const fs = require('fs'), path = require('path'), cp = require('child_process');

const argv = process.argv.slice(2);
const opt = (k, d) => { const h = argv.find(a => a.startsWith('--' + k + '=')); return h ? h.split('=')[1] : d; };
const has = k => argv.includes('--' + k);

const MODULE = opt('module', 'main@default');
const PRODUCT = opt('product', 'default');
const BUILD_MODE = opt('buildMode', 'debug');
// 未显式传 --bundle 时，从 AppScope/app.json5 读取真实 bundleName，避免 aa start 参数为空。
function detectBundle() {
  const p = path.join(__dirname, '..', 'AppScope', 'app.json5');
  if (!fs.existsSync(p)) return '';
  const text = fs.readFileSync(p, 'utf8').replace(/\/\/.*$/gm, '');
  const m = text.match(/"bundleName"\s*:\s*"([^"]+)"/);
  return m ? m[1] : '';
}
const BUNDLE = opt('bundle', detectBundle());
const ABILITY = opt('ability', 'EntryAbility');
const WAIT = parseInt(opt('wait', '6000'), 10);
const OUT = opt('out', '.selftest');
const SKIP_LINT = has('skip-lint');

const DEVECO_HOME = process.env.DEVECO_HOME || 'D:\\Program Files\\Huawei\\DevEco Studio';
const HDC = path.join(DEVECO_HOME, 'sdk', 'default', 'openharmony', 'toolchains', 'hdc.exe');
const HVIGORW = path.join(DEVECO_HOME, 'tools', 'hvigor', 'bin', 'hvigorw.bat');
const ENV = { ...process.env, DEVECO_SDK_HOME: path.join(DEVECO_HOME, 'sdk'), NODE_OPTIONS: '' };
const q = p => '"' + p + '"';

const report = { ts: new Date().toISOString(), module: MODULE, bundle: BUNDLE, steps: {}, pass: false };
const log = (s, m) => { console.log(`[${s}] ${m}`); report.steps[s] = m; };
const die = (s, m) => { log('FAIL', `${s}: ${m}`); report.pass = false; dump(); process.exit(1); };
function dump() {
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, 'report.json'), JSON.stringify(report, null, 2));
  console.log('\n===== 自测报告 =====\n' + JSON.stringify(report, null, 2));
}
function run(cmd, opts = {}) {
  console.log('$ ' + cmd);
  try {
    return cp.execSync(cmd, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: ENV, ...opts }) || '';
  } catch (e) { throw new Error((e.stdout || '') + (e.stderr || '') || e.message); }
}
function collectHsp(dir, out, depth) {
  if (!fs.existsSync(dir) || depth > 6) return;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (['.git', 'oh_modules', 'node_modules', '.cache'].includes(e.name)) continue;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) collectHsp(full, out, depth + 1);
    else if (e.name.endsWith('-signed.hsp')) out.push(full);
  }
}

// 0) 设备在线
try {
  const t = run(q(HDC) + ' list targets');
  if (!t || /Empty|no device/i.test(t)) die('preflight', '无设备连接，检查 USB 与 hdc list targets');
  log('preflight', 'device online: ' + t.trim());
} catch (e) { die('preflight', e.message); }

// 1) 鸿蒙规范门禁（可 --skip-lint 跳过；codelinter 不在 PATH 时自动跳过）
if (!SKIP_LINT) {
  try {
    run('codelinter . -o .selftest/lint.json -f json');
    const lint = JSON.parse(fs.readFileSync('.selftest/lint.json', 'utf8'));
    const errs = lint.flatMap(f => (f.messages || []).filter(m => m.severity === 'error'));
    if (errs.length) die('lint', `规范检查 error ${errs.length} 条，见 .selftest/lint.json`);
    log('lint', `通过（warn ${lint.flatMap(f => f.messages || []).length} 条）`);
  } catch (e) { log('lint', 'codelinter 不可用，跳过：' + e.message.split('\n')[0]); }
}

// 2) 编译：先刷新运行时依赖 HSP（这些是 main 的运行时依赖，缺任意一个 install 都会报
//    "dependent module does not exist"），再编 HAP。纯 HAR（type/constant/util 等）随 HAP 一起编译。
try {
  const hspModules = ['network@default', 'home@default', 'personal@default', 'shop@default', 'map@default'];
  for (const m of hspModules) {
    run(`${q(HVIGORW)} assembleHsp --mode module -p product=${PRODUCT} -p module=${m} --no-daemon`);
  }
  run(`${q(HVIGORW)} assembleHap --mode module -p product=${PRODUCT} -p module=${MODULE} -p buildMode=${BUILD_MODE} --no-daemon`);
  log('build', 'BUILD SUCCESSFUL');
} catch (e) { die('build', e.message.split('\n').slice(-12).join(' | ')); }

// 3) 定位产物（优先 signed，其次 unsigned）
const moduleName = MODULE.split('@')[0];
const target = MODULE.split('@')[1] || 'default';
const outDir = path.join(moduleName, 'build', PRODUCT, 'outputs', target);
const cands = fs.existsSync(outDir) ? fs.readdirSync(outDir).filter(f => f.endsWith('.hap')) : [];
const hap = cands.find(f => f.includes('signed') && !f.includes('unsigned')) || cands[0];
if (!hap) die('artifact', `未找到 hap，检查 ${outDir}`);
const hapPath = path.join(outDir, hap);
log('artifact', hapPath);
if (/unsigned/.test(hap)) log('artifact', '警告：产物未签名，真机安装可能失败，需配置 signingConfigs');

const hsps = [];
collectHsp('.', hsps, 0);
const order = ['network', 'home', 'personal', 'map', 'shop'];
const sorted = order.map(n => hsps.find(f => f.includes(path.sep + n + path.sep))).filter(Boolean);
const rest = hsps.filter(f => !sorted.includes(f));
const installList = sorted.concat(rest).concat([hapPath]);

// 4) 装机：逐个按依赖顺序安装，避免 hdc 并发处理导致依赖缺失
try {
  let msg = '';
  for (const f of installList) {
    const r = run(`${q(HDC)} install -r ${q(f)}`);
    if (/error:/i.test(r)) die('install', `${f}: ${r.trim().replace(/\s+/g, ' ')}`);
    msg += path.basename(f) + ' ';
  }
  log('install', msg.trim());
} catch (e) { die('install', e.message.split('\n').slice(0, 6).join(' | ')); }

// 5) 启动
try {
  const r = run(`${q(HDC)} shell "aa start -a ${ABILITY} -b ${BUNDLE}"`);
  if (!/start ability successfully/i.test(r)) die('launch', r.trim());
  log('launch', r.trim());
} catch (e) { die('launch', e.message.split('\n').slice(0, 6).join(' | ')); }

// 6) 采证：等渲染 → 进程存活 → 日志 → 截图
setTimeout(() => {
  try {
    const ps = run(`${q(HDC)} shell "ps -ef | grep ${BUNDLE} | grep -v grep"`);
    log('alive', ps.trim() ? '进程存活' : '进程未存活（疑似启动即崩）');
    const hilog = run(`${q(HDC)} shell "hilog -x | grep -iE '${BUNDLE}|crash|fault|error' | head -200"`);
    fs.mkdirSync(OUT, { recursive: true });
    fs.writeFileSync(path.join(OUT, 'hilog.txt'), hilog);
    const fatalLines = hilog.split('\n').filter(l => l.includes(BUNDLE) && /\b(crash|fault|FATAL)\b|TypeError|BusinessError/i.test(l));
    const crash = fatalLines.length > 0;
    log('log', crash ? '应用日志含异常关键字 ' + fatalLines.length + ' 条，见 .selftest/hilog.txt' : '应用日志无明显异常');
    try {
      run(`${q(HDC)} shell "snapshot_display -f /data/local/tmp/selftest.jpeg"`);
      run(`${q(HDC)} file recv /data/local/tmp/selftest.jpeg ${q(path.join(OUT, 'screen.jpeg'))}`);
      log('screenshot', path.join(OUT, 'screen.jpeg'));
    } catch (e) { log('screenshot', '截图失败：' + e.message.split('\n')[0]); }
    report.pass = /进程存活/.test(report.steps.alive) && !crash;
    log('verdict', report.pass ? 'PASS' : 'FAIL');
    dump(); process.exit(report.pass ? 0 : 1);
  } catch (e) { die('verify', e.message); }
}, WAIT);
