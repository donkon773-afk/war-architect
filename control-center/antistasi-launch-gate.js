'use strict';

// 30.10 (A19): ScenarioDocument v2 gate for the ordinary Antistasi launch
// from the Control Center main panel. /api/launch for scenario=antistasi must
// name a saved document by { id, revision }; the document JSON itself is never
// accepted from the client. The server reloads the record, checks the
// revision, recompiles it against the pinned catalogs, the map registry and
// the effective launcher modline (the list launch.ps1 will actually pass to
// Arma), requires status=ready and only then derives the launch input.
// Everything here runs before any side effect (profile save, PBO build,
// helper). Native mode never contacts a model endpoint.

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const scenario = require('./antistasi-scenario-document');
const mapManifest = require('./antistasi-map-compat-manifest');

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const NERO_ADDON_FOLDER = '@NeroAI_Antistasi';
const LIST_LIMIT = 50;

function fail(code, message, extra = {}, statusCode = 409) { const e = new Error(message); e.statusCode = statusCode; e.code = code; Object.assign(e, extra); throw e; }
function plain(value) { return value && typeof value === 'object' && !Array.isArray(value); }
function docSha(doc) { return crypto.createHash('sha256').update(scenario.canonicalJson(doc)).digest('hex'); }
function once(load) { let p = null; return () => (p ||= Promise.resolve().then(load)); }

function deps(o = {}) {
  const core = o.core || require('./core');
  return {
    core,
    store: o.store || require('./antistasi-scenario-document-store'),
    models: o.models || (node => core.models(node)),
    curatorMod: o.curatorMod || (() => require('../tools/build-curator-addon').prepare().mod),
    readWorkshopIds: o.readWorkshopIds || require('./antistasi-scenario-document-api').readWorkshopIds,
    loadCampaignCatalog: o.loadCampaignCatalog || require('./antistasi-campaign-source-catalog').loadCampaignCatalog,
    loadWorldCatalog: o.loadWorldCatalog || require('./antistasi-campaign-catalog').loadCatalog,
    loadMapManifest: o.loadMapManifest || mapManifest.loadMapCompatManifest
  };
}

// Only { id, revision } is accepted: a `document` (or any other key) means
// the client tried to supply the record itself.
function parseRef(ref) {
  if (ref === undefined || ref === null) fail('SCENARIO_DOCUMENT_REQUIRED', 'Для запуска Antistasi выберите сохранённый ScenarioDocument и конкретную ревизию.');
  if (!plain(ref) || Object.keys(ref).sort().join(',') !== 'id,revision') fail('SCENARIO_DOCUMENT_REF_INVALID', 'Запуск принимает только ссылку { id, revision } на сохранённый ScenarioDocument; JSON документа из окна не принимается.', {}, 400);
  if (typeof ref.id !== 'string' || !UUID.test(ref.id) || !Number.isInteger(ref.revision) || ref.revision < 1) fail('SCENARIO_DOCUMENT_REF_INVALID', 'Некорректная ссылка на ScenarioDocument: нужен UUID и сохранённая ревизия ≥ 1.', {}, 400);
  return { id: ref.id.toLowerCase(), revision: ref.revision };
}

function loadDoc(store, id) {
  try { return store.get(id); }
  catch (error) { fail(error.statusCode === 404 ? 'SCENARIO_DOCUMENT_NOT_FOUND' : 'SCENARIO_DOCUMENT_UNREADABLE', error.statusCode === 404 ? 'Выбранный ScenarioDocument не найден на диске. Обновите список и выберите документ заново.' : `ScenarioDocument не читается: ${error.message}`); }
}

function launcherSettings(core) {
  const file = path.join(core.projects.antistasi, 'tools', 'antistasi-launch.json');
  if (!fs.existsSync(file)) fail('LAUNCHER_SETTINGS_MISSING', `Нет настроек запуска Antistasi: ${file}.`);
  try { return core.read(file); }
  catch (error) { fail('LAUNCHER_SETTINGS_UNREADABLE', `Настройки запуска Antistasi не читаются: ${error.message}`); }
}

// Mirrors launch.ps1 for scenario=antistasi: settings mods, then the curator
// candidate, NeroAI Flight, the NeroAI addon (removed in native mode) and ACE
// (added or removed by the checkbox). PowerShell -in/-ne compare
// case-insensitively, so this does too. The helper re-checks the final list
// against this one and stops on any difference.
function effectiveModline({ settings, aiMode, ace, curatorMod }) {
  const w = path.win32;
  if (!plain(settings) || typeof settings.armaRoot !== 'string' || !settings.armaRoot.trim() || !Array.isArray(settings.mods) || settings.mods.some(m => typeof m !== 'string' || !m.trim())) fail('LAUNCHER_SETTINGS_INCOMPLETE', 'В tools/antistasi-launch.json нет armaRoot или корректного списка mods; фактический modline не определён.');
  if (typeof curatorMod !== 'string' || !curatorMod.trim()) fail('LAUNCHER_MODLINE_INCOMPLETE', 'Не удалось определить папку аддона Zeus (curator), которую добавит помощник запуска.');
  if (typeof ace !== 'boolean') fail('LAUNCH_SELECTION_INVALID', 'Переключатель ACE должен быть true/false.', {}, 400);
  const has = (list, p) => list.some(m => m.toLowerCase() === p.toLowerCase());
  const leaf = p => w.basename(p).toLowerCase();
  let mods = [...settings.mods, curatorMod];
  const flight = w.join(settings.armaRoot, '!Workshop', '@NeroAI_Flight');
  if (!has(mods, flight)) mods.push(flight);
  const addon = w.join(settings.armaRoot, NERO_ADDON_FOLDER);
  if (aiMode === 'native') mods = mods.filter(m => leaf(m) !== NERO_ADDON_FOLDER.toLowerCase());
  else if (!has(mods, addon)) mods.push(addon);
  const acePath = w.join(settings.armaRoot, '!Workshop', '@ace');
  if (ace) { if (!has(mods, acePath)) mods.push(acePath); }
  else mods = mods.filter(m => leaf(m) !== '@ace');
  return mods;
}

async function compileFor(doc, { d, nodes, ace, loaders }) {
  const settings = launcherSettings(d.core);
  const modline = effectiveModline({ settings, aiMode: doc.ai.mode, ace, curatorMod: d.curatorMod() });
  const compiled = await scenario.compileScenarioDocument(doc, { nodes: nodes.map(n => ({ id: n.id, label: n.label })), modline, modlineWorkshopIds: d.readWorkshopIds(modline), ...loaders });
  compiled.modPreflight.modlineSource = 'launcher-effective';
  return { compiled, modline };
}

function blockerText(blockers) { return blockers.slice(0, 8).map(b => b.code + (b.modId ? `:${b.modId}` : b.worldId ? `:${b.worldId}` : b.role ? `:${b.role}` : b.side ? `:${b.side}` : '')).join(', ') + (blockers.length > 8 ? ` и ещё ${blockers.length - 8}` : ''); }

// Full gate. Returns the derived selection and a gate record; throws (with
// code/statusCode/blockers) on any problem. Performs no writes.
async function checkAntistasiLaunch({ selected, scenarioDocument } = {}, overrides) {
  const d = deps(overrides);
  const ref = parseRef(scenarioDocument);
  if (!plain(selected) || selected.scenario !== 'antistasi') fail('LAUNCH_SELECTION_INVALID', 'Gate ScenarioDocument применяется только к запуску Antistasi.', {}, 400);
  const doc = loadDoc(d.store, ref.id);
  if (doc.revision !== ref.revision) fail('SCENARIO_DOCUMENT_STALE', `ScenarioDocument «${doc.title}» изменён: выбрана ревизия ${ref.revision}, на диске ${doc.revision}. Выберите актуальную ревизию заново.`, { current: doc.revision });
  const nodes = d.core.load().nodes || [];
  const loaders = { loadCampaignCatalog: d.loadCampaignCatalog, loadWorldCatalog: d.loadWorldCatalog, loadMapManifest: d.loadMapManifest };
  const { compiled, modline } = await compileFor(doc, { d, nodes, ace: selected.ace, loaders });
  if (compiled.status !== 'ready') fail('SCENARIO_PREFLIGHT_BLOCKED', `Preflight ScenarioDocument «${doc.title}» не пройден: ${blockerText(compiled.blockers)}.`, { blockers: compiled.blockers });
  const sha256 = docSha(doc);
  // Defence in depth: the compile result must describe exactly this record.
  const consistent = compiled.documentRef.id === ref.id && compiled.documentRef.revision === ref.revision && compiled.documentRef.sha256 === sha256
    && compiled.mapManifest.status === 'ready' && compiled.world?.launchable === true && compiled.world.worldId === doc.world.worldId
    && compiled.modPreflight.status === 'pass' && compiled.modLock.worldId === doc.world.worldId && compiled.modLock.aiMode === doc.ai.mode
    && compiled.ai.mode === doc.ai.mode && compiled.ai.launchSelection.mode === scenario.LAUNCH_MODE[doc.ai.mode];
  if (!consistent) fail('SCENARIO_PREFLIGHT_INCONSISTENT', 'Результат preflight не совпадает с сохранённым документом (карта, мод-lock или режим ИИ). Запуск остановлен.');
  // One/two-LLM: the same model-list check the launcher already uses, done
  // here so a missing model stops the launch before the profile is saved.
  // Native has no endpoints, so nothing is contacted.
  for (const e of compiled.ai.endpoints) {
    const node = nodes.find(n => n.id === e.nodeId);
    if (!node) fail('AI_ENDPOINT_PROFILE_UNKNOWN', `Узел ${e.nodeId} из документа не найден.`);
    let list;
    try { list = await d.models(node); }
    catch (error) { fail('AI_ENDPOINT_UNAVAILABLE', `Узел «${node.label}» (${e.role}) не отвечает: ${error.message}`); }
    if (!Array.isArray(list) || !list.some(m => m.id === e.model)) fail('AI_MODEL_NOT_ON_NODE', `На узле «${node.label}» нет модели ${e.model} (${e.role}), указанной в документе.`);
  }
  // The record must not have changed while it was being compiled.
  const again = loadDoc(d.store, ref.id);
  if (again.revision !== ref.revision || docSha(again) !== sha256) fail('SCENARIO_DOCUMENT_STALE', 'ScenarioDocument сохранён заново во время проверки. Выберите актуальную ревизию.');
  const ls = compiled.ai.launchSelection;
  const selection = { ...selected, scenario: 'antistasi', mode: ls.mode, temperature: ls.temperature, maxTokens: ls.maxTokens };
  for (const key of ['primaryNode', 'primaryModel', 'secondaryNode', 'secondaryModel']) if (Object.hasOwn(ls, key)) selection[key] = ls[key];
  return {
    selection,
    gate: { documentId: ref.id, revision: ref.revision, sha256, title: doc.title, worldId: doc.world.worldId, missionClass: compiled.world.missionClass, aiMode: doc.ai.mode, launchMode: ls.mode, ace: selected.ace, expectedMods: modline, mapManifestSha256: compiled.mapManifest.sha256, compileStatus: 'ready' }
  };
}

// Final offline re-check after preparation and right before the helper is
// written: reload and recompile against the current catalogs and map registry,
// then require the same document, map, mode, registry hash and effective modline.
async function assertGateCurrent(gate, selection, overrides) {
  const d = deps(overrides);
  if (!plain(gate) || typeof gate.documentId !== 'string' || !Number.isInteger(gate.revision) || !Array.isArray(gate.expectedMods)) fail('SCENARIO_GATE_MISSING', 'Запуск Antistasi без пройденного gate ScenarioDocument запрещён.');
  const doc = loadDoc(d.store, gate.documentId);
  if (doc.revision !== gate.revision || docSha(doc) !== gate.sha256) fail('SCENARIO_DOCUMENT_STALE', 'ScenarioDocument изменён после проверки; запуск остановлен. Выберите актуальную ревизию.');
  if (selection?.scenario !== 'antistasi' || selection.mode !== scenario.LAUNCH_MODE[doc.ai.mode] || selection.mode !== gate.launchMode || selection.ace !== gate.ace) fail('SCENARIO_PREFLIGHT_INCONSISTENT', 'Параметры запуска не совпадают с проверенным ScenarioDocument.');
  const nodes = d.core.load().nodes || [];
  const loaders = { loadCampaignCatalog: d.loadCampaignCatalog, loadWorldCatalog: d.loadWorldCatalog, loadMapManifest: d.loadMapManifest };
  const { compiled, modline } = await compileFor(doc, { d, nodes, ace: selection.ace, loaders });
  if (compiled.status !== 'ready') fail('SCENARIO_PREFLIGHT_STALE', `Повторный preflight ScenarioDocument не пройден: ${blockerText(compiled.blockers)}. Повторите проверку.` , { blockers: compiled.blockers });
  if (compiled.documentRef.id !== gate.documentId || compiled.documentRef.revision !== gate.revision || compiled.documentRef.sha256 !== gate.sha256
    || compiled.world?.worldId !== gate.worldId || compiled.world?.missionClass !== gate.missionClass
    || compiled.ai.mode !== gate.aiMode || compiled.mapManifest.status !== 'ready' || compiled.mapManifest.sha256 !== gate.mapManifestSha256
    || compiled.modPreflight.status !== 'pass' || compiled.modLock.worldId !== gate.worldId || compiled.modLock.aiMode !== gate.aiMode) {
    fail('SCENARIO_PREFLIGHT_STALE', 'Каталог, карта или режим ИИ изменились после первоначальной проверки. Повторите preflight.', { blockers: [] });
  }
  if (modline.length !== gate.expectedMods.length || modline.some((m, i) => m.toLowerCase() !== String(gate.expectedMods[i]).toLowerCase())) fail('LAUNCHER_MODLINE_CHANGED', 'Список модов запуска изменился после проверки документа. Повторите запуск.');
  return true;
}

// Rows for the main panel: every saved document with its current offline
// preflight status (no model endpoint is contacted for the list).
async function listLaunchDocuments({ ace = true } = {}, overrides) {
  const d = deps(overrides);
  const nodes = d.core.load().nodes || [];
  const loaders = { loadCampaignCatalog: once(d.loadCampaignCatalog), loadWorldCatalog: once(d.loadWorldCatalog), loadMapManifest: once(d.loadMapManifest) };
  const rows = [];
  for (const row of d.store.list().slice(0, LIST_LIMIT)) {
    if (row.kind === 'storage-error') { rows.push({ fileName: row.fileName, status: 'unreadable', blockers: [row.code] }); continue; }
    const base = { id: row.id, revision: row.revision, title: row.title, worldId: row.worldId, aiMode: row.aiMode, launchMode: scenario.LAUNCH_MODE[row.aiMode], updatedAt: row.updatedAt };
    try {
      const doc = d.store.get(row.id);
      const { compiled } = await compileFor(doc, { d, nodes, ace, loaders });
      rows.push({ ...base, revision: doc.revision, status: compiled.status, blockers: compiled.blockers.map(b => b.code + (b.modId ? `:${b.modId}` : b.role ? `:${b.role}` : b.side ? `:${b.side}` : '')).slice(0, 12), blockerCount: compiled.blockers.length });
    } catch (error) { rows.push({ ...base, status: 'error', blockers: [error.code || 'PREFLIGHT_ERROR'], message: error.message }); }
  }
  return { rows, ace, limit: LIST_LIMIT, note: 'preflight-ready ≠ игровая приёмка: статус проверяет документ, каталог, реестр карт и список модов, но не запуск Arma.' };
}

module.exports = { parseRef, effectiveModline, checkAntistasiLaunch, assertGateCurrent, listLaunchDocuments, LIST_LIMIT };
