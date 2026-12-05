# AGENTS.md — HarmonyOS 一多（一次开发，多端部署）Skill 使用约定

> 本文件放在**鸿蒙项目根目录**，随仓库提交。CodeBuddy CN / ZCode / Claude Code 等 Agent 每轮会话都会读取它，
> 用于强制「命中一多需求 → 走 Skill 路由 → 不凭通用经验乱改代码」。
> Skill 本体是实体目录，位于 `.codebuddy/skills/`，同样随仓库提交，团队成员 clone 即用，**无需任何人本地安装、无需 bash**。

## 1. 触发范围（命中任一关键词即必须走本节流程）

多设备适配 / 一多 / 断点 / 响应式布局 / 自适应布局 / 折叠屏 / 悬停态 / 分屏 /
安全区·避让区 / 横竖屏·自然方向 / 硬件能力 / WebView·H5 适配 /
Flutter 适配 / RNOH 适配 / ArkUI 布局适配 / 相机适配。

命中后**禁止**直接凭通用经验改代码，必须：先做齐装检查 → 读入口 SKILL.md → 由入口路由到领域 SKILL.md → 按领域指令执行。

## 2. Skill 位置与清单

| 角色 | 目录名 | 覆盖范围 |
|---|---|---|
| 入口 | `harmonyos-one-multi` | 意图识别、阶段判定、场景路由、齐装校验 |
| 领域 | `harmonyos-ui-multi` | 原生 ArkUI 布局 / 断点 / 安全区 / 折展 / 横竖屏 |
| 领域 | `harmonyos-camera-multi` | 相机取流（扫码 / 拍照录像 / 旋转镜像 / 花屏） |
| 领域 | `harmonyos-h5-multi` | WebView/H5 响应式、动态 REM、ArkTS 联动 |
| 领域 | `harmonyos-flutter-multi` | Flutter 多设备适配 |
| 领域 | `harmonyos-rn-multi` | React Native（RNOH）多设备布局 |
| 领域 | `harmonyos-workflow-multi` | 工程级全流程编排（五步闭环） |

- 项目级路径：`.codebuddy/skills/<skill-name>/SKILL.md`（**实体目录，必须入库**）
- 用户级路径：`%USERPROFILE%\.codebuddy\skills\<skill-name>\SKILL.md`（个人补充，不入库）
- 源仓库：`https://github.com/PigBomber/one-mutil-pull`
- **禁止**用 junction / symbolic link 挂载 skill：Windows 建符号链接需管理员或开发人员模式，且链接目标不随仓库分发，会造成成员行为不一致。

## 3. 齐装检查（会话首次命中一多需求时执行，不依赖 shell）

优先由 Agent 用文件工具逐个核验上表 7 个目录下的 `SKILL.md` 是否存在，输出「齐装 / 缺失」清单。
人工核验等价命令：

    node scripts\check-skills.js

- 输出 `OK: all 7 skills installed` → 进入第 5 节路由；
- 出现 `MISSING` / `LINKED` / `NAME-MISMATCH` → **停止编码**，先按第 4 节修复，修复后重跑检查。

## 4. 缺失或上游更新时的安装（Windows 主路径，不需要 bash）

    node scripts\install-one-multi.js
    node scripts\install-one-multi.js --only=harmonyos-h5-multi
    node scripts\install-one-multi.js --ref=main
    node scripts\install-one-multi.js --dry-run

流程：脚本把源仓库 clone/pull 到 `.cache\one-mutil-pull`（**该目录不入库**），再把技能目录
**实体复制**进 `.codebuddy\skills\`。执行者必须 `git diff .codebuddy\skills` 审查后再提交，
并注明来源 commit；其他人 `git pull` 即同步，**不需要跑任何命令**。

若脚本提示某领域「本仓未找到源」，说明需要云端回退，此时才用 Git Bash 执行：

    bash .cache/one-mutil-pull/scripts/remote_load.sh all

（默认 Matrix 注册表，可用 `--base-url` 指定静态 zip 源；离线/内网环境必须预先 mirror，否则回退失败。）

## 5. 命中领域时的路由规则

1. 先读入口 `.codebuddy/skills/harmonyos-one-multi/SKILL.md`，由入口做意图识别、阶段判定与场景路由；
2. 再加载命中的领域 `SKILL.md` 并按其指令执行，**不得跳过入口自行实现**；
3. 关键词 → 领域对照：
   - ArkUI 布局、断点、窗口尺寸、折叠态、避让区、横竖屏 → `harmonyos-ui-multi`
   - 相机取流、扫码、拍照录像、旋转镜像、花屏 → `harmonyos-camera-multi`
   - WebView/H5 响应式、动态 REM、ArkTS 联动 → `harmonyos-h5-multi`
   - Flutter 页面适配 → `harmonyos-flutter-multi`
   - RNOH（React Native）页面适配 → `harmonyos-rn-multi`
   - 工程级全流程编排、批量适配与验证 → `harmonyos-workflow-multi`
4. 一次需求命中多个领域时，按入口 skill 的编排顺序串行执行，逐个领域产出改动清单。

## 6. 执行约束（红线）

- 断点判断只基于**窗口宽度/断点**，禁止用设备型号字符串做分支；
- H5 纵向断点按 Web 侧「**宽高比**」书写，不可照抄 HarmonyOS 侧「高宽比」定义（两者互为倒数）；
- CSS 里的 px 会按 DPR 换算，与 HarmonyOS 的 vp 视觉等效，无需为鸿蒙单独改写；
- `resize` / 窗口变化监听必须加防抖，避免频繁重排；
- 动态 rem 只负责整体缩放，不承担布局结构变化（单列↔双栏、侧栏显隐仍靠断点 + 媒体查询）；
- ArkTS↔H5 桥接必须收敛为协议门面（`module / action / payload / callbackId` + 白名单 + 统一错误码），
  禁止逐个裸挂 `payNow()`、`getToken()` 这类方法；
- `runJavaScript` 回传若响应本身已是 JSON 字符串，必须再 `stringify` 一次；H5 调 proxy 期间不得同步反向调 `runJavaScript`；
- Cookie / LocalStorage 登录态同步必须显式给出方案，不能假设自动生效；
- 改动前先输出**将修改的文件清单与理由**，等待确认后再写代码；
- 不要直接编辑 `.codebuddy\skills\` 下的技能内容后提交（下次更新会被覆盖）；
  需要定制时改源仓库或 fork 后用 `--ref` 指向自己的分支；
- 本仓仅含上述 6 个领域 skill，`multi-form-test-pipeline`、`python-hypium`、`ux-judge`
  **尚未发布到现网**，不要假设其存在或调用它们。

## 7. 完成定义（缺一不可）

1. `node scripts\check-skills.js` 输出 OK；
2. DevEco Studio 构建 0 error（或命令行 `hvigorw assembleHap --mode module -p product=default` 构建成功）；
3. 适配点清单：`文件:行 → 适配手段`；
4. 未在真机/多设备验证的项与风险说明。

`arkts_check` 零错误与构建成功只保证语法与构建闭环；折叠屏开合、悬停态、分屏拖拽表现**必须真机实测**，不得以构建通过代替。

## 8. 仓库卫生约定

`.gitignore` 必须忽略 `.cache/`，且**不得**忽略 `.codebuddy/skills/`；
`.gitattributes` 必须统一 `*.md` 为 LF，避免 Windows 成员间 CRLF/LF 抖动。具体见本仓库根目录的 `.gitignore` 与 `.gitattributes`。

## 9. 自测闭环（强制，禁止人工点运行）
- 任何代码/资源/配置改动后，必须执行 `node scripts\hm-selftest.js`，
  由 Agent 自行完成规范检查→编译→装机→启动→取证→判定，不得要求用户在
  DevEco Studio 手动点击 Run。
- 失败时 Agent 自行读 .selftest\report.json 与 hilog.txt 定位根因、修复后重跑，
  连续 3 轮未通过才停下汇报，汇报必须带失败步骤与关键日志。
- 需要人工的例外仅限：设备未授权、签名材料缺失、折叠开合/悬停等无法命令模拟的
  形态复核；提出时必须写明具体卡点与所需操作。
- 危险命令禁令：禁止 force push、禁止 rm -rf 工程外路径、禁止修改签名私钥文件。