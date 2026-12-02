#!/usr/bin/env node
/**
 * 把 tools/data/itemnames_forever.txt 转成插件可直接加载的 Lua 表。
 *
 * 输入: tools/data/itemnames_forever.txt  (每行 "物品ID\t中文名")
 * 输出: WOWGoldMaker/ItemNamesForever.lua  (ns.ItemNamesForever[ID] = "中文名")
 *
 * 用法: node tools/gen_itemnames_lua.js
 */
const fs = require('fs');
const path = require('path');

const ROOT = 'D:/works/wow/WOWGoldMaker';
const SRC = path.join(ROOT, 'tools/data/itemnames_forever.txt');
const OUT = path.join(ROOT, 'WOWGoldMaker/ItemNamesForever.lua');

if (!fs.existsSync(SRC)) {
  console.error('找不到 ' + SRC + ' —— 先跑 tools/fetch_itemnames_forever.js');
  process.exit(1);
}

const rows = [];
for (const line of fs.readFileSync(SRC, 'utf8').split('\n')) {
  const p = line.split('\t');
  if (!p[0] || !p[1]) continue;
  const id = Number(p[0]);
  if (!Number.isFinite(id)) continue;
  const name = p[1].trim().replace(/\\/g, '\\\\').replace(/"/g, '\\"');
  if (name) rows.push([id, name]);
}
rows.sort((a, b) => a[0] - b[0]);

const out = [];
out.push('---------------------------------------------------------------------------');
out.push('-- WOWGoldMaker / ItemNamesForever.lua');
out.push('-- Forever 数据库物品中文名对照表。由 tools/gen_itemnames_lua.js 生成, 不要手改。');
out.push('-- 来源: https://wowforever.wclbox.com/wupin/<物品ID>');
out.push('-- 用途: 客户端还没回包时给专业列表/搜索兜底 (名字与 Forever 客户端一致)。');
out.push('---------------------------------------------------------------------------');
out.push('');
out.push('local ADDON, ns = ...');
out.push('');
out.push('ns.ItemNamesForever = {');
for (const [id, name] of rows) out.push('    [' + id + '] = "' + name + '",');
out.push('}');
out.push('');

fs.writeFileSync(OUT, out.join('\n'), 'utf8');
console.log('已生成 %s: %d 条', OUT, rows.length);
