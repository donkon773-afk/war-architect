'use strict';
/* 09.12.2026: list every terrain WRP (>100 KB) in the game and mods with its size from the header,
 * and whether dist/worlds.json already knows it. Read-only. Usage: node tools/list-wrps.js */
const fs = require('node:fs'), path = require('node:path'), { indexEntries } = require('./read-pbo-entry'), { prefix } = require('./extract-map-background');
const root = path.resolve(__dirname, '..');
const launch = JSON.parse(fs.readFileSync(path.join(root, 'tools/warlords-launch.json'), 'utf8').replace(/^﻿/, '')), mods = require('../dist/mod-assets.json').mods;
const game = launch.armaRoot;
const dirs = [{ dir: path.join(game, 'Addons'), mod: 'Arma 3', modPath: '' }, ...fs.readdirSync(game, { withFileTypes: true }).filter(d => d.isDirectory() && !d.name.startsWith('!') && fs.existsSync(path.join(game, d.name, 'addons'))).map(d => ({ dir: path.join(game, d.name, 'addons'), mod: d.name, modPath: '' })), ...mods.map(m => ({ dir: path.join(m.path, 'addons'), mod: m.name, modPath: m.path }))];
const known = new Set(JSON.parse(fs.readFileSync(path.join(root, 'dist/worlds.json'), 'utf8')).worlds.map(w => (w.world || w.id).toLowerCase()));
const out = [], seen = new Set();
for (const s of dirs) {
  if (!fs.existsSync(s.dir)) continue;
  for (const f of fs.readdirSync(s.dir).filter(f => f.toLowerCase().endsWith('.pbo'))) {
    let entries; try { entries = indexEntries(path.join(s.dir, f)); } catch { continue; }
    for (const e of entries) {
      if (!/\.wrp$/i.test(e.name) || e.size < 100000) continue;
      const base = e.virtual.split('/').pop().replace(/\.wrp$/i, '');
      const key = e.virtual.toLowerCase(); if (seen.has(key)) continue; seen.add(key);
      let size = null, ver = null, fd;
      try { fd = fs.openSync(path.join(s.dir, f), 'r'); const h = prefix(fd, e); ver = h.toString('ascii', 0, 4) + h.readUInt32LE(4); size = h.readUInt32LE(12) * h.readFloatLE(28); } catch (err) { ver = 'err'; } finally { if (fd !== undefined) fs.closeSync(fd); }
      out.push({ base, known: known.has(base.toLowerCase()), mod: s.mod, modPath: s.modPath, pbo: path.join(s.dir, f), wrp: e.virtual, ver, size });
    }
  }
}
console.log(JSON.stringify(out));
