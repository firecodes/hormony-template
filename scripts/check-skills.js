#!/usr/bin/env node
'use strict';
/**
 * 齐装检查：node scripts/check-skills.js
 * 三项判定：文件存在 / 必须是实体目录（拒绝 junction、symlink）/ frontmatter name 与目录名一致
 * 退出码：0 通过；1 不通过（AGENTS.md 第 3 节据此决定是否停止编码）
 */
const fs = require('fs'), path = require('path');
const DEST = path.join('.codebuddy', 'skills');
const ALL = [
  'harmonyos-one-multi',
  'harmonyos-ui-multi', 'harmonyos-camera-multi', 'harmonyos-h5-multi',
  'harmonyos-flutter-multi', 'harmonyos-rn-multi', 'harmonyos-workflow-multi'
];

let bad = 0;
for (const name of ALL) {
  const dir = path.join(DEST, name), md = path.join(dir, 'SKILL.md');
  if (!fs.existsSync(md)) { console.log('MISSING: ' + name); bad++; continue; }
  let st = null;
  try { st = fs.lstatSync(dir); } catch (e) { st = null; }
  if (st && st.isSymbolicLink()) { console.log('LINKED(应为实体目录): ' + name); bad++; continue; }
  const m = fs.readFileSync(md, 'utf8').match(/^name:\s*(\S+)/m);
  if (m && m[1] !== name) { console.log('NAME-MISMATCH: ' + name + ' != ' + m[1]); bad++; continue; }
  const refDir = path.join(dir, 'references');
  const extra = fs.existsSync(refDir) ? ' (含 references/)' : '';
  console.log('OK: ' + name + extra);
}
console.log(bad ? '\n未通过：' + bad + ' 项问题' : '\nOK: all 7 skills installed (实体目录)');
process.exit(bad ? 1 : 0);
