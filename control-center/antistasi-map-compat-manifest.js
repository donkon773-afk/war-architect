'use strict';

// Reader for the A20 map-compatibility registry produced in
// a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json.
// Control Center only reads this file. The world list is taken from the
// manifest itself; no world count is pinned here.

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const MANIFEST_PATH = path.join(__dirname, '..', 'a3ue-extender', 'addons', 'maps', 'catalog', 'war-architect-map-compat-v1.json');
const A3U_SOURCE = Object.freeze({ version: '12.0.3', tag: 'v12.0.3', commit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' });
const SUPPORT_MODES = Object.freeze(['native-a3u', 'war-architect-extension', 'blocked']);
const IDENT = /^[A-Za-z_][A-Za-z0-9_]*$/;
const MOD_ID = /^[^\u0000-\u001f"\\/;<>|?*]{1,160}$/;
const MAX_WORLDS = 4096;
// Workshop items whose local folder is fixed by the pinned A3U setup. A
// registry entry naming one of these resolves to the same baseline folder.
const KNOWN_WORKSHOP_FOLDERS = Object.freeze({ '3020755032': '@Antistasi Ultimate - Mod', '450814997': '@CBA_A3' });
const WORKSHOP_FOLDER = /(?:^|[\\/])!Workshop[\\/](@[^\\/]+)/i;

function bad(message) { throw Error(message); }
function sha256(data) { return crypto.createHash('sha256').update(data).digest('hex'); }
function text(value, field, max = 300) {
  if (typeof value !== 'string' || !value.trim() || value.length > max || /[\u0000-\u001f]/.test(value)) bad(`${field}: ожидается непустая строка до ${max} символов.`);
  return value;
}

// Mod identity is the folder leaf or a declared id, compared case-insensitively.
function normalizeModId(value) {
  if (typeof value !== 'string') return null;
  const leaf = value.trim().replace(/[\\/]+$/, '').split(/[\\/]/).pop();
  return leaf && MOD_ID.test(leaf) ? leaf : null;
}
function modKey(id) { return id.toLowerCase(); }

// Mod refs may be a folder name or an object. The A20 registry identifies
// mods by Workshop item ({ workshopId, modName, id? }); `id` falls back to the
// Workshop ID and `name` to `modName`. A local folder is attached later only
// when the evidence names it unambiguously (see readWorld).
function readModRef(entry, field) {
  if (typeof entry === 'string') {
    const id = normalizeModId(entry);
    if (!id) bad(`${field}: некорректный идентификатор мода.`);
    return { id };
  }
  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) bad(`${field}: мод должен быть строкой или объектом с id.`);
  if (entry.workshopId !== undefined && entry.workshopId !== null && (typeof entry.workshopId !== 'string' || !/^\d{3,20}$/.test(entry.workshopId))) bad(`${field}.workshopId: ожидается числовой Workshop ID строкой.`);
  const id = normalizeModId(entry.id ?? entry.workshopId);
  if (!id) bad(`${field}.id: некорректный идентификатор мода.`);
  const ref = { id };
  if (typeof entry.workshopId === 'string') ref.workshopId = entry.workshopId;
  const name = entry.name ?? entry.modName;
  if (name !== undefined && name !== null) ref.name = text(name, `${field}.name`, 200);
  return ref;
}

function readSource(source) {
  if (!source || typeof source !== 'object' || Array.isArray(source)) bad('source: отсутствует блок version/tag/commit.');
  const version = text(source.version, 'source.version', 40);
  const tag = text(source.tag ?? source.gitTag, 'source.tag', 80);
  const commit = text(source.commit ?? source.gitCommit, 'source.commit', 80);
  if (!/^[a-f0-9]{40}$/.test(commit)) bad('source.commit: ожидается 40-символьный git commit.');
  return { version, tag, commit };
}

function readWorld(world, index) {
  const at = `worlds[${index}]`;
  if (!world || typeof world !== 'object' || Array.isArray(world)) bad(`${at}: ожидается объект.`);
  const worldId = text(world.worldId, `${at}.worldId`, 80);
  if (!IDENT.test(worldId)) bad(`${at}.worldId: недопустимый идентификатор.`);
  const terrainId = text(world.terrainId, `${at}.terrainId`, 120);
  if (!SUPPORT_MODES.includes(world.supportMode)) bad(`${at}.supportMode: ожидается ${SUPPORT_MODES.join(' | ')}.`);
  let missionClass = null;
  if (world.missionClass !== null && world.missionClass !== undefined) {
    missionClass = text(world.missionClass, `${at}.missionClass`, 120);
    if (!IDENT.test(missionClass)) bad(`${at}.missionClass: недопустимый идентификатор.`);
  }
  if (world.supportMode !== 'blocked' && !missionClass) bad(`${at}.missionClass: обязателен для ${world.supportMode}.`);
  if (!Array.isArray(world.requiredMods) || world.requiredMods.length > 512) bad(`${at}.requiredMods: ожидается массив.`);
  const requiredMods = world.requiredMods.map((m, n) => readModRef(m, `${at}.requiredMods[${n}]`));
  if (new Set(requiredMods.map(m => modKey(m.id))).size !== requiredMods.length) bad(`${at}.requiredMods: мод повторяется.`);
  if (!world.sourceEvidence || typeof world.sourceEvidence !== 'object' || Array.isArray(world.sourceEvidence)) bad(`${at}.sourceEvidence: ожидается объект доказательств.`);
  if (!Array.isArray(world.reasons) || world.reasons.length > 64) bad(`${at}.reasons: ожидается массив строк.`);
  const reasons = world.reasons.map((r, n) => text(r, `${at}.reasons[${n}]`, 600));
  if (world.supportMode === 'blocked' && !reasons.length) bad(`${at}: заблокированная карта должна указывать причину.`);
  // A Workshop-only ref gets a local folder only when the evidence names
  // exactly one !Workshop folder and exactly one ref still lacks a folder.
  const paths = Array.isArray(world.sourceEvidence.sourcePaths) ? world.sourceEvidence.sourcePaths.filter(p => typeof p === 'string') : [];
  const folders = [...new Set(paths.map(p => WORKSHOP_FOLDER.exec(p)?.[1]).filter(Boolean).map(normalizeModId).filter(Boolean))];
  const unresolved = requiredMods.filter(m => !m.id.startsWith('@') && !(m.workshopId && KNOWN_WORKSHOP_FOLDERS[m.workshopId]));
  if (folders.length === 1 && unresolved.length === 1) unresolved[0].folder = folders[0];
  const status = (value, name) => value === undefined || value === null ? null : text(value, `${at}.${name}`, 120);
  return {
    worldId, terrainId, missionClass, supportMode: world.supportMode, requiredMods,
    sourceEvidence: structuredClone(world.sourceEvidence), reasons,
    mapInfoStatus: status(world.mapInfoStatus, 'mapInfoStatus'), navGridStatus: status(world.navGridStatus, 'navGridStatus'),
    title: typeof world.title === 'string' && world.title.trim() && world.title.length <= 240 ? world.title : worldId
  };
}

function validateMapCompatManifest(manifest, { sha256: digest = null } = {}) {
  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)) bad('Manifest: ожидается JSON-объект.');
  if (manifest.schemaVersion !== 1) bad('Manifest: поддерживается только schemaVersion=1.');
  const source = readSource(manifest.source);
  if (source.version !== A3U_SOURCE.version || source.tag !== A3U_SOURCE.tag || source.commit !== A3U_SOURCE.commit) bad(`Manifest: источник ${source.version}/${source.tag}/${source.commit} не совпадает с pinned A3U ${A3U_SOURCE.version}/${A3U_SOURCE.tag}.`);
  if (!Array.isArray(manifest.worlds) || !manifest.worlds.length || manifest.worlds.length > MAX_WORLDS) bad('Manifest: список worlds пуст или слишком велик.');
  const worlds = manifest.worlds.map(readWorld), seen = new Set();
  for (const w of worlds) {
    const key = w.worldId.toLowerCase();
    if (seen.has(key)) bad(`Manifest: worldId ${w.worldId} повторяется.`);
    seen.add(key);
  }
  return { ready: true, status: 'ready', schemaVersion: 1, source, sha256: digest, worlds, warnings: summaryWarnings(manifest.summary, worlds) };
}

// The optional `summary` block is informational. Counts always come from
// worlds[]; a stale summary is reported, never trusted.
function summaryWarnings(summary, worlds) {
  if (!summary || typeof summary !== 'object' || Array.isArray(summary)) return [];
  const actual = { totalWorlds: worlds.length, nativeA3uCount: worlds.filter(w => w.supportMode === 'native-a3u').length, extensionCount: worlds.filter(w => w.supportMode === 'war-architect-extension').length, blockedCount: worlds.filter(w => w.supportMode === 'blocked').length };
  return Object.entries(actual).filter(([k, v]) => summary[k] !== undefined && summary[k] !== v).map(([field, value]) => ({ code: 'MANIFEST_SUMMARY_MISMATCH', field, declared: summary[field], actual: value }));
}

function loadMapCompatManifest({ manifestPath = MANIFEST_PATH } = {}) {
  let raw;
  try { raw = fs.readFileSync(manifestPath); }
  catch (error) {
    if (error.code === 'ENOENT') return { ready: false, status: 'manifest-missing', message: 'Реестр совместимости карт (A20) ещё не создан; запуск любой карты заблокирован.', path: path.basename(manifestPath) };
    return { ready: false, status: 'manifest-read-error', message: `Реестр карт не читается: ${error.message}` };
  }
  const digest = sha256(raw);
  let parsed;
  try { parsed = JSON.parse(raw.toString('utf8').replace(/^﻿/, '')); }
  catch (error) { return { ready: false, status: 'manifest-invalid-json', message: `Реестр карт: некорректный JSON (${error.message}).`, sha256: digest }; }
  try { return validateMapCompatManifest(parsed, { sha256: digest }); }
  catch (error) { return { ready: false, status: 'manifest-invalid', message: error.message, sha256: digest }; }
}

// A world is launch-eligible only when the manifest says native-a3u AND the
// pinned A3U worlds catalog has the same worldId + missionClass. Anything the
// manifest calls native but the pinned catalog does not know (e.g. a custom
// terrain such as Farabad) is downgraded to blocked.
function resolveWorld(manifest, worldCatalog, worldId) {
  if (!manifest?.ready) return { worldId, launchable: false, supportMode: 'unknown', blockers: [{ code: 'MAP_MANIFEST_UNAVAILABLE', status: manifest?.status || 'unknown' }] };
  const entry = manifest.worlds.find(w => w.worldId.toLowerCase() === String(worldId || '').toLowerCase());
  if (!entry) return { worldId, launchable: false, supportMode: 'unknown', blockers: [{ code: 'MAP_NOT_IN_MANIFEST', worldId }] };
  const blockers = [];
  const pinned = worldCatalog?.ready ? worldCatalog.worlds.find(w => w.worldId === entry.worldId) : null;
  if (entry.supportMode === 'blocked') blockers.push({ code: 'MAP_BLOCKED_BY_MANIFEST', worldId: entry.worldId, reasons: entry.reasons });
  else if (entry.supportMode === 'war-architect-extension') blockers.push({ code: 'MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED', worldId: entry.worldId, reasons: entry.reasons });
  else if (!worldCatalog?.ready) blockers.push({ code: 'PINNED_WORLD_CATALOG_UNAVAILABLE', status: worldCatalog?.status || 'unknown' });
  else if (!pinned) blockers.push({ code: 'NATIVE_WORLD_NOT_IN_PINNED_CATALOG', worldId: entry.worldId });
  else if (pinned.missionClass !== entry.missionClass) blockers.push({ code: 'NATIVE_MISSION_CLASS_MISMATCH', worldId: entry.worldId, manifest: entry.missionClass, pinned: pinned.missionClass });
  return { worldId: entry.worldId, terrainId: entry.terrainId, missionClass: entry.missionClass, supportMode: entry.supportMode, requiredMods: entry.requiredMods, reasons: entry.reasons, sourceEvidence: entry.sourceEvidence, pinnedWorld: pinned || null, launchable: blockers.length === 0, blockers };
}

// Every pinned native A3U world must appear in the manifest; extra worlds
// (custom terrains) are listed separately. Counts come from the inputs.
function manifestCoverage(manifest, worldCatalog) {
  if (!manifest?.ready || !worldCatalog?.ready) return { status: 'unavailable', manifestStatus: manifest?.status || 'unknown', worldCatalogStatus: worldCatalog?.status || 'unknown', missingPinnedWorlds: [], extraWorlds: [], downgradedNative: [] };
  const byId = new Map(manifest.worlds.map(w => [w.worldId.toLowerCase(), w]));
  const pinnedIds = new Set(worldCatalog.worlds.map(w => w.worldId.toLowerCase()));
  const missingPinnedWorlds = worldCatalog.worlds.filter(w => !byId.has(w.worldId.toLowerCase())).map(w => w.worldId);
  const extraWorlds = manifest.worlds.filter(w => !pinnedIds.has(w.worldId.toLowerCase())).map(w => ({ worldId: w.worldId, supportMode: w.supportMode }));
  const downgradedNative = manifest.worlds.filter(w => w.supportMode === 'native-a3u').map(w => resolveWorld(manifest, worldCatalog, w.worldId)).filter(r => !r.launchable).map(r => ({ worldId: r.worldId, codes: r.blockers.map(b => b.code) }));
  const counts = Object.fromEntries(SUPPORT_MODES.map(mode => [mode, manifest.worlds.filter(w => w.supportMode === mode).length]));
  return { status: missingPinnedWorlds.length || downgradedNative.length ? 'incomplete' : 'complete', manifestWorlds: manifest.worlds.length, pinnedWorlds: worldCatalog.worlds.length, counts, missingPinnedWorlds, extraWorlds, downgradedNative };
}

// One status per world so the UI never shows a downgraded or blocked map as
// ready: native-ready | native-downgraded | extension-not-implemented | blocked.
function worldStatus(entry, resolved) {
  if (entry.supportMode === 'blocked') return 'blocked';
  if (entry.supportMode === 'war-architect-extension') return 'extension-not-implemented';
  return resolved.launchable ? 'native-ready' : 'native-downgraded';
}

function mapOptions(manifest, worldCatalog) {
  if (!manifest?.ready) return [];
  return manifest.worlds.map(w => {
    const r = resolveWorld(manifest, worldCatalog, w.worldId);
    return { worldId: w.worldId, title: w.title, terrainId: w.terrainId, missionClass: w.missionClass, supportMode: w.supportMode, status: worldStatus(w, r), requiredMods: w.requiredMods.map(m => m.id), requiredModRefs: w.requiredMods.map(m => ({ ...m })), mapInfoStatus: w.mapInfoStatus, navGridStatus: w.navGridStatus, reasons: w.reasons, launchable: r.launchable, blockers: r.blockers.map(b => b.code) };
  }).sort((a, b) => a.worldId.localeCompare(b.worldId));
}

module.exports = { MANIFEST_PATH, A3U_SOURCE, SUPPORT_MODES, KNOWN_WORKSHOP_FOLDERS, worldStatus, normalizeModId, modKey, validateMapCompatManifest, loadMapCompatManifest, resolveWorld, manifestCoverage, mapOptions };
