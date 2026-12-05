#!/usr/bin/env node
'use strict';
/**
 * 安装 / 更新 HarmonyOS 一多技能集到 .codebuddy/skills（实体拷贝，团队共享）
 * 源仓库：https://github.com/PigBomber/one-mutil-pull
 *
 * 用法（Windows / Linux / macOS 通用，依赖 git + node，不需要 bash）：
 *   node scripts/install-one-multi.js
 *   node scripts/install-one-multi.js --only=harmonyos-h5-multi
 *   node scripts/install-one-multi.js --ref=main
 *   node scripts/install-one-multi.js --dry-run
 *
 * 说明：
 *   - 技能以**实体目录**落地，随项目提交，团队成员 clone 即用；
 *   - 刻意不使用 junction / symbolic link：Windows 建符号链接需管理员或开发人员模式，
 *     且链接目标不随仓库分发，会造成成员行为不一致；
 *   - 执行完后必须 `git diff .codebuddy/skills` 审查并提交，注明来源 commit。
 */
const fs = require('fs');
const path = require('path');
const cp = require('child_process');

const REPO_URL = 'https://github.com/PigBomber/one-mutil-pull';
const CACHE_DIR = path.join('.cache', 'one-mutil-pull');
const DEST_ROOT = path.join('.codebuddy', 'skills');

const ENTRY = 'harmonyos-one-multi';
const DOMAINS = [
  'harmonyos-ui-multi',
  'harmonyos-camera-multi',
  'harmonyos-h5-multi',
  'harmonyos-flutter-multi',
  'harmonyos-rn-multi',
  'harmonyos-workflow-multi'
];
const ALL = [ENTRY].concat(DOMAINS);

const args = process.argv.slice(2);
const getOpt = (name, def) => {
  const hit = args.find(a => a.startsWith('--' + name + '='));
  return hit ? hit.split('=')[1] : def;
};
const ref = getOpt('ref', 'main');
const only = getOpt('only', null);
const dryRun = args.includes('--dry-run');

function ensureCache() {
  if (!fs.existsSync(path.join(CACHE_DIR, '.git'))) {
    console.log('[clone] ' + REPO_URL + ' -> ' + CACHE_DIR);
    cp.execSync('git clone --depth 1 --branch ' + ref + ' ' + REPO_URL + ' "' + CACHE_DIR + '"', { stdio: 'inherit' });
  } else {
    console.log('[pull] ' + CACHE_DIR + ' @ ' + ref);
    cp.execSync('git -C "' + CACHE_DIR + '" fetch --depth 1 origin ' + ref, { stdio: 'inherit' });
    cp.execSync('git -C "' + CACHE_DIR + '" checkout -f FETCH_HEAD', { stdio: 'inherit' });
  }
}

/** 入口 SKILL.md 位于仓库根；领域技能位于与根同层的同名目录 */
function findSrc(name) {
  if (name === ENTRY && fs.existsSync(path.join(CACHE_DIR, 'SKILL.md'))) return CACHE_DIR;
  const p = path.join(CACHE_DIR, name);
  return fs.existsSync(path.join(p, 'SKILL.md')) ? p : null;
}

function listFiles(dir, base, out) {
  base = base || dir;
  out = out || [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (e.name === '.git' || e.name === 'node_modules') continue;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) listFiles(full, base, out);
    else out.push(path.relative(base, full).split(path.sep).join('/'));
  }
  return out;
}

function installSkill(name) {
  const src = findSrc(name);
  if (!src) { console.warn('[skip] 本仓未找到该领域源：' + name); return false; }
  const dst = path.join(DEST_ROOT, name);
  // 入口技能位于仓库根，需排除根级无关文件（README、scripts、.git* 等）
  let files = listFiles(src);
  if (name === ENTRY) {
    // 入口技能位于仓库根：只取 SKILL.md 及随附的 references/、assets/，
    // 排除 README、.git*、仓库级 scripts/（本方案用 Node 安装器替代 remote_load.sh）
    files = files.filter(f =>
      f === 'SKILL.md' || f.startsWith('references/') || f.startsWith('assets/')
    );
    if (!files.includes('SKILL.md')) files = ['SKILL.md'];
  }
  if (dryRun) { console.log('[dry-run] ' + name + ': ' + files.length + ' files -> ' + dst); return true; }

  fs.rmSync(dst, { recursive: true, force: true });
  fs.mkdirSync(dst, { recursive: true });
  for (const f of files) {
    const d = path.join(dst, f);
    fs.mkdirSync(path.dirname(d), { recursive: true });
    fs.copyFileSync(path.join(src, f), d);
  }
  console.log('[ok] ' + name + ' (' + files.length + ' files) -> ' + dst);
  return true;
}

function verifyNames(targets) {
  for (const name of targets) {
    const md = path.join(DEST_ROOT, name, 'SKILL.md');
    if (!fs.existsSync(md)) continue;
    const m = fs.readFileSync(md, 'utf8').match(/^name:\s*(\S+)/m);
    if (m && m[1] !== name) {
      console.warn('[warn] ' + name + ': frontmatter name=' + m[1] + ' 与目录名不一致（CodeBuddy 按目录名加载，需对齐）');
    }
  }
}

function main() {
  const targets = only ? [only] : ALL;
  ensureCache();
  fs.mkdirSync(DEST_ROOT, { recursive: true });

  let miss = 0;
  for (const name of targets) if (!installSkill(name)) miss++;
  if (!dryRun) verifyNames(targets);

  console.log(miss
    ? '\n完成，但有 ' + miss + ' 个领域缺失：该领域需云端回退（Git Bash 跑 remote_load.sh）或预先 mirror。'
    : '\n完成：全部技能已实体安装到 ' + DEST_ROOT);
  if (!dryRun) console.log('下一步：git add .codebuddy/skills AGENTS.md .gitignore .gitattributes scripts && 审查 git diff 后提交');
  process.exit(miss ? 1 : 0);
}
main();
