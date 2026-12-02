#!/usr/bin/env node
/**
 * 从 Forever 数据库 (wowforever.wclbox.com) 抓物品中文名。
 *
 * 为什么不用 1.12 名库: Forever 改过一些物品名 (例: 2454 在 1.12 叫
 * "弱效力量药剂", Forever 叫"初级力量药剂"), 用同版本数据库才和客户端一致。
 *
 * 输入: WOWGoldMaker/ProfData.lua 里出现的全部产物/材料 ID (+ itemnames_zh.txt 已有的 ID)
 * 输出: tools/data/itemnames_forever.txt, 每行 "物品ID\t中文名"
 *
 * 支持断点续抓: 输出文件里已有的 ID 会跳过。
 * 用法: node tools/fetch_itemnames_forever.js [最多抓几个, 用于试跑]
 */
const fs = require('fs');
const path = require('path');

const ROOT = 'D:/works/wow/WOWGoldMaker';
const PROF = path.join(ROOT, 'WOWGoldMaker/ProfData.lua');
const ZH_OLD = path.join(ROOT, 'tools/data/itemnames_zh.txt');
const OUT = path.join(ROOT, 'tools/data/itemnames_forever.txt');

const BASE = 'https://wowforever.wclbox.com/wupin/';
const CONCURRENCY = 4;
const TIMEOUT_MS = 20000;
const LIMIT = Number(process.argv[2] || 0);

// ---------------------------------------------------------------- 收集 ID
const src = fs.readFileSync(PROF, 'utf8');
const ids = new Set();
for (const m of src.matchAll(/item = (\d+)/g)) ids.add(+m[1]);
for (const m of src.matchAll(/mats = \{([^}]*)\}/g)) {
  for (const n of m[1].matchAll(/(\d+),/g)) ids.add(+n[1]);
}
if (fs.existsSync(ZH_OLD)) {
  for (const line of fs.readFileSync(ZH_OLD, 'utf8').split('\n')) {
    const id = (line.split('\t')[0] || '').trim();
    if (/^\d+$/.test(id)) ids.add(+id);
  }
}

// ---------------------------------------------------------------- 已有结果
const got = new Map();
if (fs.existsSync(OUT)) {
  for (const line of fs.readFileSync(OUT, 'utf8').split('\n')) {
    const p = line.split('\t');
    if (p[0] && p[1]) got.set(+p[0], p[1].trim());
  }
}

let todo = [...ids].filter((id) => !got.has(id)).sort((a, b) => a - b);
if (LIMIT > 0) todo = todo.slice(0, LIMIT);
console.log('物品 ID 总数 %d, 已有 %d, 本次抓 %d', ids.size, got.size, todo.length);

// ---------------------------------------------------------------- 抓取
function parseName(html) {
  const m = html.match(/<title>([^<]*)<\/title>/);
  if (!m) return null;
  const t = m[1].trim().replace(/\s*-\s*新手盒子.*$/, '');
  // 形如: 初级力量药剂（物品 2454）
  const mm = t.match(/^(.+?)（物品\s*\d+）$/);
  return mm ? mm[1].trim() : null;
}

async function fetchOne(id) {
  for (let attempt = 0; attempt < 3; attempt++) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
    try {
      const res = await fetch(BASE + id, {
        signal: ctrl.signal,
        headers: { 'User-Agent': 'Mozilla/5.0' },
      });
      clearTimeout(timer);
      if (!res.ok) throw new Error('HTTP ' + res.status);
      const name = parseName(await res.text());
      if (!name) throw new Error('标题里没有物品名');
      return name;
    } catch (e) {
      clearTimeout(timer);
      if (attempt === 2) {
        console.error('失败 %d: %s', id, e.message);
        return null;
      }
      await new Promise((r) => setTimeout(r, 700 * (attempt + 1)));
    }
  }
}

function save() {
  const lines = [...got.entries()]
    .sort((a, b) => a[0] - b[0])
    .map(([id, name]) => id + '\t' + name);
  fs.writeFileSync(OUT, lines.join('\n') + '\n', 'utf8');
}

(async () => {
  let i = 0, added = 0, savedAt = 0;
  async function worker() {
    while (i < todo.length) {
      const id = todo[i++];
      const name = await fetchOne(id);
      if (name) {
        got.set(id, name);
        added++;
      }
      if (++savedAt >= 50) {
        savedAt = 0;
        save();
        console.log('进度 %d/%d (新增 %d)', i, todo.length, added);
      }
      await new Promise((r) => setTimeout(r, 120));
    }
  }
  await Promise.all(Array.from({ length: CONCURRENCY }, worker));
  save();
  console.log('完成: 本次新增 %d, 累计 %d', added, got.size);
})();
