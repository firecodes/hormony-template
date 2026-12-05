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