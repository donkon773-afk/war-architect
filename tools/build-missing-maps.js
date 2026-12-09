"use strict";
/* 02.11.2026: interactive maps for every installed terrain that has none yet.
 * For each world of dist/worlds.json without control-center/data/map-tiles/<id>/background.json:
 *   1. tools/extract-map-background.js <id>          satellite layer from the terrain PBO
 *   2. tools/map-assets/build-background.py manifest  map tiles
 * then tools/map-assets/build-all-vector-maps.js <ids…>: roads, buildings, walls, power lines from the WRP
 * and the 8K overview. One map failing never stops the others. Same steps as «Собрать карту» in the editor.
 * Usage: node tools/build-missing-maps.js [ids…]   (Arma should be closed: heavy file I/O) */
const fs = require("node:fs"), path = require("node:path"), { execFileSync } = require("node:child_process");
const root = path.resolve(__dirname, ".."), tiles = path.join(root, "control-center", "data", "map-tiles");
const only = process.argv.slice(2);
const worlds = JSON.parse(fs.readFileSync(path.join(root, "dist", "worlds.json"), "utf8")).worlds.map(w => w.id);
const missing = worlds.filter(id => (!only.length || only.includes(id)) && !fs.existsSync(path.join(tiles, id, "background.json")));
const report = [];
const run = (cmd, args, timeout) => execFileSync(cmd, args, { cwd: root, encoding: "utf8", windowsHide: true, timeout, maxBuffer: 1 << 24 });
console.log("Карт без подложки: " + missing.length + (missing.length ? " — " + missing.join(", ") : ""));
for (const id of missing) {
  const t = Date.now();
  try {
    run(process.execPath, [path.join(root, "tools", "extract-map-background.js"), id], 300000);
    run("python", [path.join(root, "tools", "map-assets", "build-background.py"), path.join(tiles, id, "source.json")], 900000);
    report.push({ id, background: true, s: Math.round((Date.now() - t) / 1000) });
    console.log("подложка готова: " + id);
  } catch (e) {
    report.push({ id, background: false, error: String(e.stderr || e.message).trim().split(/\r?\n/).slice(-3).join(" ").slice(0, 400) });
    console.log("подложка не собрана: " + id + " — " + report.at(-1).error);
  }
}
const ready = report.filter(r => r.background).map(r => r.id);
if (ready.length) {
  try { console.log(run(process.execPath, [path.join(root, "tools", "map-assets", "build-all-vector-maps.js"), ...ready], 6 * 3600000)); }
  catch (e) { console.log("векторный слой: " + String(e.stderr || e.message).slice(-600)); }
}
fs.writeFileSync(path.join(root, "dist", "missing-maps-build.json"), JSON.stringify({ builtAt: new Date().toISOString(), report }, null, 2));
console.log(JSON.stringify(report));
