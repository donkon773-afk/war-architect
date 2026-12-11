'use strict';
/* 11.12.2026: убирает из индексов фото, отбракованные tools/photo-blocklist.js, а у пехоты ещё и
 * снимки, которые не прошли бы новый фильтр армии (страна в имени файла, не старше 1990 года).
 * Записи, разделявшие тот же файл, удаляются вместе с ним; сам файл стирается, если на него
 * больше никто не ссылается. Потом обычный запуск fetch-vehicle-photos.js докачает замену.
 * node tools/photo-purge.js [--dry-run] */
const fs = require('node:fs');
const path = require('node:path');
const { blockedFile, plainName } = require('./photo-blocklist');
const { fitsArmy } = require('./photo-infantry');
const common = require('./photo-common');
const ROOT = path.join(__dirname, '..', 'data');
const SETS = { vehicle: 'vehicle-photos', realworld: 'realworld-photos', infantry: 'infantry-photos' };
function commonsTitle(row) { try { return plainName(decodeURIComponent(String(row?.commonsUrl || '').split('File:')[1] || '')); } catch { return ''; } }
function purge(set, dryRun, log) {
  const dir = path.join(ROOT, SETS[set]), file = path.join(dir, 'index.json');
  if (!fs.existsSync(file)) return { set, removed: [] };
  const index = JSON.parse(fs.readFileSync(file, 'utf8')), badFiles = new Map();
  for (const [id, row] of Object.entries(index)) {
    if (!row?.file) continue;
    const title = commonsTitle(row);
    const reason = blockedFile(title) ? 'чёрный список'
      : set === 'infantry' && row.matchedBy !== 'category' && !fitsArmy({ name: title }, id.split('|')[0]) ? 'не та армия или эпоха' : null;
    if (reason) badFiles.set(row.file, (badFiles.get(row.file) || reason) + '');
  }
  const removed = [];
  for (const [id, row] of Object.entries(index)) if (row?.file && badFiles.has(row.file)) { removed.push(id); delete index[id]; }
  for (const [rel, reason] of badFiles) {
    log(set + ': ' + rel + ' — ' + reason);
    const still = Object.values(index).some(r => r?.file === rel), abs = path.join(dir, rel);
    if (!dryRun && !still && path.resolve(abs).startsWith(path.resolve(dir) + path.sep) && fs.existsSync(abs)) fs.unlinkSync(abs);
  }
  if (!dryRun && removed.length) common.savePhotoIndex(dir, index);
  return { set, files: badFiles.size, removed };
}
if (require.main === module) {
  const dryRun = process.argv.includes('--dry-run');
  const out = Object.keys(SETS).map(set => purge(set, dryRun, console.log));
  for (const r of out) console.log(r.set + ': файлов ' + (r.files || 0) + ', записей ' + r.removed.length + (dryRun ? ' (пробный прогон)' : ''));
}
module.exports = { purge, commonsTitle };
