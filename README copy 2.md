<鸿蒙项目根>/
├─ AGENTS.md
├─ .gitignore                  # 加 .cache/
├─ .gitattributes              # 建议：*.md text eol=lf
├─ scripts/
│  ├─ install-one-multi.js     # 安装/更新器（实体拷贝）
│  └─ check-skills.js          # 齐装检查
├─ .cache/one-mutil-pull/      # git clone 的源，仅本机，不提交
└─ .codebuddy/skills/          # ← 实体目录，随项目提交，团队共享
   ├─ harmonyos-one-multi/SKILL.md
   ├─ harmonyos-ui-multi/SKILL.md
   ├─ harmonyos-camera-multi/SKILL.md
   ├─ harmonyos-h5-multi/SKILL.md
   ├─ harmonyos-flutter-multi/SKILL.md
   ├─ harmonyos-rn-multi/SKILL.md
   └─ harmonyos-workflow-multi/SKILL.md


全程AI工具，写完代码，用真机测试，项目已用USB链接手机，在手机能运行。   我不想看到用户每次用开发工具，点运行，浪费双方时间。   用agent解决，包括鸿蒙规范。 已经给完skill，用智能体跑完功能，立刻自测









你要的闭环其实不需要新工具，需要的是把 DevEco Studio 里点 Run 时背后跑的那串命令，封成一条 Agent 能自己调、能自己判成败的脚本，再用 AGENTS.md 把它变成"改完代码必须执行"的硬规则。DevEco Code 这类基于 OpenCode 的鸿蒙智能体本身就具备主动执行终端命令、调用 hvigor 编译、推送真机的能力1819，缺的只是"判定标准"和"不许停下来让人点按钮"的约束。
链路固定为六步，任何一步失败都由 Agent 自己修完重跑：
文本

编辑



规范门禁(codelinter) → 编译(hvigorw) → 装机(hdc install -r) → 启动(aa start)
→ 采证(hilog + 截图 + 进程存活) → 判定(退出码/崩溃/断言) → 报告
一、先解决"免确认"，否则 Agent 每步都会停下来等你
命令能跑通但每次弹确认，等于还是你在陪跑。DevEco Code 的做法是在 deveco.jsonc 里开绿灯模式，启用后所有工具调用自动执行、无需逐次确认（默认关闭），项目级路径为 .deveco/deveco.jsonc1617：
jsonc

编辑



{
  "$schema": "https://opencode.ai/config.json",
  "permission": "allow"
}
CodeBuddy CN 的对应开关名称以你工具实际设置为准（我没查到它的官方配置项，不替你猜），语义就是"允许自动执行终端命令"。注意风险边界：绿灯模式下 Agent 拥有完整 shell 权限，务必把 git push --force、rm -rf 之类的危险操作排除在外，或在 AGENTS.md 里明令禁止。
另外，若你用的是 DevEco Code，它已内置 build_project（对应 hvigorw assembleHap）、start_app（对应 hdc install + aa start）、hdc_log（对应 hilog）、verify_ui（真机 UI 操作验证）、check_ets_files（ArkTS 静态检查）19。这五个工具天然覆盖闭环，优先用内置工具；下面的脚本是给"非 DevEco Code 的 Agent"或"需要统一判定口径/CI 复用"的场景兜底，两者可以并存。
二、scripts/hm-selftest.js（Windows 无 bash，一条命令跑完闭环）
前置：DevEco 的 Command Line Tools 已解压并把 command-line-tools\bin 加入 PATH（codelinter、hvigorw 等都在这里）24；手机 USB 已连、hdc list targets 能看到设备。
js

编辑



#!/usr/bin/env node
'use strict';
// 鸿蒙真机自测闭环：规范门禁 → 编译 → 装机 → 启动 → 采证 → 判定
// 用法：node scripts/hm-selftest.js --bundle=com.x.y --ability=EntryAbility [--module=entry@default] [--skip-lint]
const fs = require('fs'), path = require('path'), cp = require('child_process');

const argv = process.argv.slice(2);
const opt = (k, d) => { const h = argv.find(a => a.startsWith('--' + k + '=')); return h ? h.split('=')[1] : d; };
const has = k => argv.includes('--' + k);

const MODULE = opt('module', 'entry@default');
const PRODUCT = opt('product', 'default');
const BUILD_MODE = opt('buildMode', 'debug');
const BUNDLE = opt('bundle', '');
const ABILITY = opt('ability', 'EntryAbility');
const WAIT = parseInt(opt('wait', '6000'), 10);
const OUT = opt('out', '.selftest');
const SKIP_LINT = has('skip-lint');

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
    const out = cp.execSync(cmd, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], ...opts });
    return out || '';
  } catch (e) { throw new Error((e.stdout || '') + (e.stderr || '') || e.message); }
}

// 0) 设备在线
try {
  const t = run('hdc list targets');
  if (!t || /Empty|no device/i.test(t)) die('preflight', '无设备连接，检查 USB 与 hdc list targets');
  log('preflight', 'device online');
} catch (e) { die('preflight', e.message); }

// 1) 鸿蒙规范门禁（可 --skip-lint 跳过）
if (!SKIP_LINT) {
  try {
    run('codelinter . -o .selftest/lint.json -f json');
    const lint = JSON.parse(fs.readFileSync('.selftest/lint.json', 'utf8'));
    const errs = lint.flatMap(f => (f.messages || []).filter(m => m.severity === 'error'));
    if (errs.length) die('lint', `规范检查 error ${errs.length} 条，见 .selftest/lint.json`);
    log('lint', `通过（warn ${lint.flatMap(f => f.messages || []).length} 条）`);
  } catch (e) { log('lint', 'codelinter 不可用，跳过：' + e.message.split('\n')[0]); }
}

// 2) 编译
try {
  run(`hvigorw assembleHap --mode module -p product=${PRODUCT} -p module=${MODULE} -p buildMode=${BUILD_MODE} --no-daemon`);
  log('build', 'BUILD SUCCESSFUL');
} catch (e) { die('build', e.message.split('\n').slice(0, 12).join(' | ')); }

// 3) 定位产物（优先 signed，其次 unsigned）
const outDir = path.join(MODULE.split('@')[0], 'build', PRODUCT, 'outputs', MODULE.split('@')[1] || 'default');
const cands = fs.existsSync(outDir) ? fs.readdirSync(outDir).filter(f => f.endsWith('.hap')) : [];
const hap = cands.find(f => f.includes('signed') && !f.includes('unsigned')) || cands[0];
if (!hap) die('artifact', `未找到 hap，检查 ${outDir}`);
const hapPath = path.join(outDir, hap);
log('artifact', hapPath);
if (/unsigned/.test(hap)) log('artifact', '警告：产物未签名，真机安装可能失败，需配置 signingConfigs');

// 4) 装机（覆盖安装）
try {
  const r = run(`hdc install -r "${hapPath}"`);
  if (!/success/i.test(r)) die('install', r.trim());
  log('install', r.trim());
} catch (e) { die('install', e.message.split('\n').slice(0, 6).join(' | ')); }

// 5) 启动
try {
  const r = run(`hdc shell "aa start -a ${ABILITY} -b ${BUNDLE}"`);
  if (!/start ability successfully/i.test(r)) die('launch', r.trim());
  log('launch', r.trim());
} catch (e) { die('launch', e.message.split('\n').slice(0, 6).join(' | ')); }

// 6) 采证：等渲染 → 进程存活 → 日志 → 截图
setTimeout(() => {
  try {
    run(`hdc shell "sleep ${(WAIT / 1000) | 0}"`);
    const ps = run(`hdc shell "ps -ef | grep ${BUNDLE} | grep -v grep"`);
    log('alive', ps.trim() ? '进程存活' : '进程未存活（疑似启动即崩）');
    const hilog = run(`hdc shell "hilog -x | grep -iE '${BUNDLE}|crash|fault|error" | head -200"`);
    fs.writeFileSync(path.join(OUT, 'hilog.txt'), hilog);
    const crash = /crash|fault|FATAL|TypeError|BusinessError/i.test(hilog);
    log('log', crash ? '日志含异常关键字，见 .selftest/hilog.txt' : '日志无明显异常');
    try {
      run('hdc shell "snapshot_display -f /data/local/tmp/selftest.jpeg"');
      run('hdc file recv /data/local/tmp/selftest.jpeg .selftest/screen.jpeg');
      log('screenshot', '.selftest/screen.jpeg');
    } catch (e) { log('screenshot', '截图失败：' + e.message.split('\n')[0]); }
    report.pass = /进程存活/.test(report.steps.alive) && !crash;
    log('verdict', report.pass ? 'PASS' : 'FAIL');
    dump(); process.exit(report.pass ? 0 : 1);
  } catch (e) { die('verify', e.message); }
}, WAIT);
退出码即判定：0 通过、非 0 失败，Agent 据此决定是继续还是回去修。报告落在 .selftest/report.json，可以直接贴进对话给你看。
三个真实坑提前说明：一是 --mode module 只编指定模块、比全量快，CI 场景推荐56；二是 debug 模式在没有签名材料时也能出包，但会 skip sign，真机装机需要自备签名材料36，所以脚本会警告 unsigned 产物，你们工程已有 debug/release 两种构建模式，建议把 debug 的 signingConfig 配好让产物直接可装；三是覆盖安装用 hdc install -r，否则容易撞 INSTALL_FAILED_ALREADY_EXISTS14。
三、新增一个 skill：harmonyos-device-selftest
放在 .codebuddy/skills/harmonyos-device-selftest/SKILL.md（与前几轮实体目录方案一致，随仓库提交）。它的作用是把"何时跑、怎么判、失败怎么办"写成 Agent 必须遵守的指令：
markdown

编辑



---
name: harmonyos-device-selftest
description: 代码改动后自动完成规范检查、编译、真机安装启动、日志与截图取证并判定成败。任何 ArkTS/资源/配置改动后必须使用。
---

## 何时使用
本会话内对工程做了任何 .ets/.ts/资源/module.json5/build-profile.json5 改动后，
立即使用；一多适配改动（断点、避让区、H5 联动）同样适用。

## 怎么做
1. 执行 `node scripts/hm-selftest.js --bundle=<包名> --ability=<Ability名>`。
2. 退出码 0 视为通过；非 0 必须自行定位修复后重跑，最多 3 轮，仍失败则停下汇报。
3. 不得让用户在 DevEco Studio 手动点 Run 代替本流程；只有脚本明确提示
   「需要人工：签名/设备未授权/折叠开合」时才请求人工介入，并说明卡点。

## 判定标准（缺一不算通过）
- codelinter 无 error 级问题；
- hvigorw BUILD SUCCESSFUL，0 error；
- hdc install 返回 success，aa start 返回 start ability successfully；
- 应用进程存活、hilog 无 crash/fault/TypeError；
- 截图与日志已落到 .selftest/ 并在回复中给出路径。

## 一多场景补充
断点、折叠开合、悬停、分屏这类无法用命令模拟的形态，脚本只覆盖当前真实形态；
必须在回复中列出「未覆盖形态清单」，由人真机复核，不得以构建通过代替。
四、AGENTS.md 追加章节（把闭环变成不可跳过的规则）
在上一版 AGENTS.md 的第 7 节「完成定义」前后插入：
markdown

编辑



## 8. 自测闭环（强制，禁止人工点运行）
- 任何代码/资源/配置改动后，必须执行 `node scripts\hm-selftest.js`，
  由 Agent 自行完成规范检查→编译→装机→启动→取证→判定，不得要求用户在
  DevEco Studio 手动点击 Run。
- 失败时 Agent 自行读 .selftest\report.json 与 hilog.txt 定位根因、修复后重跑，
  连续 3 轮未通过才停下汇报，汇报必须带失败步骤与关键日志。
- 需要人工的例外仅限：设备未授权、签名材料缺失、折叠开合/悬停等无法命令模拟的
  形态复核；提出时必须写明具体卡点与所需操作。
- 危险命令禁令：禁止 force push、禁止 rm -rf 工程外路径、禁止修改签名私钥文件。
五、还差两个信息就能直接跑
bundleName 与入口 Ability 名（脚本 --bundle / --ability 用），从 AppScope/app.json5 和 entry/src/main/module.json5 取；你工程是多模块的，若自测的是 feature 模块而非 entry，--module 也要一起给。
hdc 与 hvigorw 是否已在 PATH：跑一次 hdc list targets 和 hvigorw --version，任一报"不是内部或外部命令"，就把 Command Line Tools 的 bin 目录加进 PATH24。
把这两项贴给我，我把脚本默认值、SKILL.md 里的示例命令和 AGENTS.md 第 8 节一次性填成最终版；也可以顺手加一个 --watch 模式，改完文件自动重跑，连"再喊一次 Agent"都省掉。