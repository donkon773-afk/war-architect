"use strict";
/* 02.11.2026: the mod catalog follows the installed mods by itself.
 * Every check compares the mods on disk (Workshop folders and !Workshop) with the catalog
 * (dist/mod-assets.json): new, removed and updated mods (addons folder or PBO change). When anything
 * differs and Arma is not running, tools/sync-arma3-install.js runs in the background; the catalogs
 * reload by file time, so the pickers show the new units and vehicles without a restart, and removed
 * mods disappear from them. The conflict report (mod-conflicts.js) is refreshed after each sync.
 * Checks: 20 s after the centre starts, every 10 minutes, and on GET /api/mods. */
const fs = require("node:fs"), path = require("node:path"), cp = require("node:child_process");
const root = path.resolve(__dirname, ".."), dist = path.join(root, "dist");
const stateFile = path.join(dist, "mod-watch.json"), logFile = path.join(__dirname, "logs", "catalog-sync.log");
let job = null, lastCheck = null, timer = null;

function armaRoot() { return JSON.parse(fs.readFileSync(path.join(root, "tools", "warlords-launch.json"), "utf8").replace(/^﻿/, "")).armaRoot; }
function readJson(file) { try { return JSON.parse(fs.readFileSync(file, "utf8").replace(/^﻿/, "")); } catch { return null; } }
const norm = p => path.resolve(String(p || "")).toLowerCase();

// Cheap fingerprint: addons folder time, PBO count and total size (no PBO is opened).
function onDisk() {
  delete require.cache[require.resolve("../tools/arma3-mod-sources")];
  return require("../tools/arma3-mod-sources").discover(armaRoot()).map(s => {
    let size = 0, newest = 0;
    for (const f of s.pboNames || []) { try { const st = fs.statSync(path.join(s.addonDir, f)); size += st.size; newest = Math.max(newest, st.mtimeMs); } catch { /* removed meanwhile */ } }
    return { name: s.name, path: s.path, workshopId: s.workshopId || "", stamp: `${(s.pboNames || []).length}:${size}:${Math.round(newest)}` };
  });
}

function check() {
  const catalog = readJson(path.join(dist, "mod-assets.json")), state = readJson(stateFile) || {};
  const disk = onDisk(), known = new Map((catalog?.mods || []).map(m => [norm(m.path), m]));
  const stamps = new Map((state.mods || []).map(m => [norm(m.path), m.stamp]));
  const added = disk.filter(m => !known.has(norm(m.path)));
  const removed = [...known.values()].filter(m => !disk.some(d => norm(d.path) === norm(m.path)));
  // updated only counts once a fingerprint was recorded after a sync
  const updated = stamps.size ? disk.filter(m => known.has(norm(m.path)) && stamps.has(norm(m.path)) && stamps.get(norm(m.path)) !== m.stamp) : [];
  lastCheck = { checkedAt: new Date().toISOString(), catalogScannedAt: catalog?.scannedAt || null, installed: disk.length, indexed: known.size,
    added: added.map(m => m.name), removed: removed.map(m => m.name), updated: updated.map(m => m.name), stale: !catalog || added.length + removed.length + updated.length > 0 };
  return lastCheck;
}

function gameRunning() {
  try { return /arma3(_x64)?\.exe/i.test(cp.execFileSync("tasklist", ["/FI", "IMAGENAME eq arma3_x64.exe", "/NH"], { windowsHide: true, encoding: "utf8", timeout: 5000 })); } catch { return false; }
}

function sync(reason = "вручную") {
  if (job) return status();
  fs.mkdirSync(path.dirname(logFile), { recursive: true });
  const fd = fs.openSync(logFile, "w");
  fs.writeSync(fd, `${new Date().toISOString()} обновление каталога: ${reason}\n`);
  const child = cp.spawn(process.execPath, [path.join(root, "tools", "sync-arma3-install.js")], { cwd: root, windowsHide: true, stdio: ["ignore", fd, fd] });
  fs.closeSync(fd);
  job = { startedAt: new Date().toISOString(), reason, pid: child.pid };
  child.on("exit", code => {
    const finished = { ...job, finishedAt: new Date().toISOString(), code };
    job = null;
    if (code === 0) {
      try { fs.writeFileSync(stateFile, JSON.stringify({ syncedAt: finished.finishedAt, mods: onDisk() }, null, 1)); } catch { /* next sync retries */ }
      try { const r = require("./mod-conflicts").report(); fs.writeFileSync(path.join(dist, "mod-conflicts.json"), JSON.stringify(r, null, 1)); } catch { /* report is optional */ }
      try { require("./campaign-equipment").reset?.(); } catch { /* not loaded in this process */ }
    }
    try { check(); } catch { /* disk busy */ }
    lastSync = finished;
  });
  return status();
}
let lastSync = null;

function status() {
  return { ...(lastCheck || {}), syncing: !!job, job, lastSync, log: fs.existsSync(logFile) ? fs.readFileSync(logFile, "utf8").split(/\r?\n/).filter(Boolean).slice(-6) : [] };
}

function tick() {
  try {
    const c = check();
    if (c.stale && !job && !gameRunning()) sync(`новые: ${c.added.length}, удалены: ${c.removed.length}, обновлены: ${c.updated.length}`);
  } catch (e) { lastCheck = { ...(lastCheck || {}), error: e.message }; }
}

function startAuto({ firstDelayMs = 20000, everyMs = 600000 } = {}) {
  if (timer || process.env.WA_NO_MOD_WATCH === "1") return;
  setTimeout(tick, firstDelayMs).unref();
  timer = setInterval(tick, everyMs); timer.unref();
}

function conflicts() {
  const cached = readJson(path.join(dist, "mod-conflicts.json"));
  const catalog = readJson(path.join(dist, "mod-assets.json"));
  if (cached && catalog && cached.scannedAt === catalog.scannedAt) return cached;
  const r = require("./mod-conflicts").report(catalog);
  try { fs.writeFileSync(path.join(dist, "mod-conflicts.json"), JSON.stringify(r, null, 1)); } catch { /* read-only is fine */ }
  return r;
}

// GET /api/mods: catalog state (checked now) + conflicts; POST /api/mods/sync: rebuild the catalog now.
function overview() {
  let c;
  try { c = check(); } catch (e) { c = { error: e.message }; }
  const report = conflicts(), catalog = readJson(path.join(dist, "mod-assets.json")) || { mods: [] };
  const mods = catalog.mods.map(m => ({ name: m.name, path: m.path, workshopId: m.workshopId || "", conflicts: report.byMod[m.name] || [] })).sort((a, b) => b.conflicts.length - a.conflicts.length || a.name.localeCompare(b.name));
  return { ...status(), ...c, mods, conflicts: report.conflicts };
}

module.exports = { check, sync, status, overview, startAuto, conflicts };
