'use strict';

// HTTP-facing helpers for ScenarioDocument v2. Legacy records are read
// through their own stores and never written. Compile performs no network
// calls: node ids are checked against the saved node list only.

const fs = require('node:fs');
const path = require('node:path');
const scenario = require('./antistasi-scenario-document');
const mapManifest = require('./antistasi-map-compat-manifest');

function fail(message, statusCode = 400) { const e = new Error(message); e.statusCode = statusCode; throw e; }
function plain(value) { return value && typeof value === 'object' && !Array.isArray(value); }

function deps(overrides = {}) {
  return {
    core: overrides.core || require('./core'),
    store: overrides.store || require('./antistasi-scenario-document-store'),
    campaignDrafts: overrides.campaignDrafts || require('./antistasi-campaign-draft-store'),
    worldDrafts: overrides.worldDrafts || require('./antistasi-world-selection-store'),
    missionPresets: overrides.missionPresets || require('./antistasi-mission-preset-store'),
    loadCampaignCatalog: overrides.loadCampaignCatalog || require('./antistasi-campaign-source-catalog').loadCampaignCatalog,
    loadWorldCatalog: overrides.loadWorldCatalog || require('./antistasi-campaign-catalog').loadCatalog,
    loadMapManifest: overrides.loadMapManifest || mapManifest.loadMapCompatManifest,
    resolveProjectRoot: overrides.resolveProjectRoot || require('./antistasi-project-path').resolveAntistasiRoot,
    readWorkshopIds: overrides.readWorkshopIds || readWorkshopIds
  };
}

async function importFromSaved(input, overrides) {
  if (!plain(input)) fail('Импорт: ожидается объект со ссылками на сохранённые записи.');
  const allowed = ['campaignDraft', 'worldSelectionDraft', 'missionPreset', 'controlPreset'];
  if (Object.keys(input).some(k => !allowed.includes(k)) || !Object.keys(input).length) fail(`Импорт: допустимы только ${allowed.join(', ')}.`);
  const d = deps(overrides), sources = {};
  const id = (ref, name) => { if (!plain(ref) || typeof ref.id !== 'string') fail(`${name}: нужен id сохранённой записи.`); return ref.id; };
  if (input.campaignDraft) sources.campaignDraft = await d.campaignDrafts.get(id(input.campaignDraft, 'campaignDraft'));
  if (input.worldSelectionDraft) sources.worldSelectionDraft = await d.worldDrafts.get(id(input.worldSelectionDraft, 'worldSelectionDraft'));
  if (input.missionPreset) sources.missionPreset = d.missionPresets.get(id(input.missionPreset, 'missionPreset'));
  if (input.controlPreset) {
    const name = input.controlPreset?.name, presets = d.core.load().presets || {};
    if (typeof name !== 'string' || !Object.hasOwn(presets, name)) fail('Пресет запуска не найден.', 404);
    sources.controlPreset = { name, value: presets[name] };
  }
  return scenario.importLegacy(sources);
}

function launcherModline(overrides) {
  const { core } = deps(overrides);
  const file = path.join(core.projects.antistasi, 'tools', 'antistasi-launch.json');
  if (!fs.existsSync(file)) return null;
  const mods = core.read(file).mods;
  return Array.isArray(mods) ? mods : null;
}

// Reads `publishedid` from each absolute modline folder's meta.cpp (read-only,
// size-capped). Unreadable folders are simply skipped; the preflight then
// falls back to folder names and stays fail-closed.
function readWorkshopIds(modline, fsImpl = fs) {
  const out = {};
  for (const entry of Array.isArray(modline) ? modline.slice(0, 1024) : []) {
    if (typeof entry !== 'string' || !path.isAbsolute(entry)) continue;
    const leaf = mapManifest.normalizeModId(entry);
    if (!leaf) continue;
    try {
      const file = path.join(entry, 'meta.cpp');
      if (fsImpl.statSync(file).size > 65536) continue;
      const m = /publishedid\s*=\s*(\d{3,20})\s*;/i.exec(fsImpl.readFileSync(file, 'utf8'));
      if (m) out[mapManifest.modKey(leaf)] = m[1];
    } catch { /* folder without meta.cpp */ }
  }
  return out;
}

async function compile(input, overrides) {
  if (!plain(input) || !plain(input.document)) fail('Компиляция: ожидается { document, modline? | useLauncherModline? }.');
  const d = deps(overrides);
  let modline = null, modlineSource = 'none';
  if (Array.isArray(input.modline)) { modline = input.modline; modlineSource = 'request'; }
  else if (input.useLauncherModline === true) { modline = launcherModline(overrides); modlineSource = modline ? 'launcher' : 'launcher-missing'; }
  const nodes = (d.core.load().nodes || []).map(n => ({ id: n.id, label: n.label }));
  const result = await scenario.compileScenarioDocument(input.document, { nodes, modline, modlineWorkshopIds: modline ? d.readWorkshopIds(modline) : {}, loadCampaignCatalog: d.loadCampaignCatalog, loadWorldCatalog: d.loadWorldCatalog, loadMapManifest: d.loadMapManifest, ...(overrides?.compileDeps || {}) });
  result.modPreflight.modlineSource = modlineSource;
  return result;
}

// Validation without saving: structure first, then the pinned A3U catalog.
// Always answers 200 so the editor can list every problem.
async function validate(input, overrides) {
  const d = deps(overrides);
  let doc;
  try { doc = scenario.validateStructure(input); }
  catch (error) { return { valid: false, stage: 'structure', error: error.message, issues: [] }; }
  const catalog = await d.loadCampaignCatalog();
  const issues = scenario.catalogIssues(doc, catalog);
  return issues.length ? { valid: false, stage: 'catalog', error: 'Документ не проходит проверку по каталогу A3U.', issues } : { valid: true, stage: 'catalog', issues: [], id: doc.id, revision: doc.revision };
}

async function mapCompat(overrides) {
  const d = deps(overrides);
  const [manifest, worldCatalog] = await Promise.all([Promise.resolve(d.loadMapManifest()), d.loadWorldCatalog()]);
  return {
    manifest: { ready: !!manifest.ready, status: manifest.status, message: manifest.message || '', sha256: manifest.sha256 || null, source: manifest.source || null, warnings: manifest.warnings || [] },
    coverage: mapManifest.manifestCoverage(manifest, worldCatalog),
    options: mapManifest.mapOptions(manifest, worldCatalog)
  };
}

function nodeProfiles(overrides) {
  return (deps(overrides).core.load().nodes || []).map(n => ({ id: n.id, label: n.label }));
}

// Which NeroAI 5.0 [Antistasi] checkout the launch would use. `inUse` is the
// folder core resolved when the panel started; a mismatch means the panel
// must be restarted before a launch picks up the new folder.
function projectPath(overrides) {
  const d = deps(overrides), resolved = d.resolveProjectRoot(), inUse = d.core.projects.antistasi;
  const modline = resolved.ready && path.resolve(inUse) === path.resolve(resolved.root) ? launcherModline(overrides) : null;
  return { ...resolved, inUse, restartRequired: resolved.ready && path.resolve(inUse) !== path.resolve(resolved.root), launcherModCount: Array.isArray(modline) ? modline.length : null };
}

const GET_ROUTES = new Set(['/api/antistasi-scenario-documents', '/api/antistasi-scenario-document', '/api/antistasi-scenario-document-blank', '/api/antistasi-map-compat', '/api/antistasi-ai-nodes', '/api/antistasi-project-path']);
const POST_ROUTES = new Set(['/api/antistasi-scenario-document', '/api/antistasi-scenario-document-validate', '/api/antistasi-scenario-document-import', '/api/antistasi-scenario-document-export', '/api/antistasi-scenario-document-compile']);

// Single entry point for server.js. Returns null for paths it does not own.
async function handleRoute({ method, pathname, query = new URLSearchParams(), body = null }, overrides) {
  const routes = method === 'GET' ? GET_ROUTES : method === 'POST' ? POST_ROUTES : null;
  if (!routes || !routes.has(pathname)) return null;
  const d = deps(overrides);
  try {
    let result;
    if (method === 'GET') {
      if (pathname === '/api/antistasi-scenario-documents') result = d.store.list();
      else if (pathname === '/api/antistasi-scenario-document') result = d.store.get(query.get('id'));
      else if (pathname === '/api/antistasi-scenario-document-blank') result = scenario.blank();
      else if (pathname === '/api/antistasi-map-compat') result = await mapCompat(overrides);
      else if (pathname === '/api/antistasi-ai-nodes') result = nodeProfiles(overrides);
      else result = projectPath(overrides);
    } else {
      if (pathname === '/api/antistasi-scenario-document') result = await d.store.save(body);
      else if (pathname === '/api/antistasi-scenario-document-validate') result = await validate(body, overrides);
      else if (pathname === '/api/antistasi-scenario-document-import') result = await importFromSaved(body, overrides);
      else if (pathname === '/api/antistasi-scenario-document-export') result = scenario.exportLegacy(body);
      else result = await compile(body, overrides);
    }
    return { status: 200, body: result };
  } catch (error) {
    return { status: error.statusCode || 400, body: { error: error.message, issues: error.issues || [] } };
  }
}

module.exports = { GET_ROUTES, POST_ROUTES, importFromSaved, launcherModline, readWorkshopIds, compile, validate, mapCompat, nodeProfiles, projectPath, handleRoute };
