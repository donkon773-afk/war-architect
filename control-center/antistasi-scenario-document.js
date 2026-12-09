'use strict';

// Antistasi ScenarioDocument v2: the single authoring source of truth in
// Control Center. Antistasi Ultimate v12.0.3 keeps ownership of economy,
// garrisons, native spawn/despawn and the campaign save; the runtime campaign
// save stays a separate truth and is never read or written here.
//
// v1 campaign drafts, world-selection drafts, mission presets and Control
// Center launch presets are imported read-only and kept verbatim under
// `legacy`, so exporting an unchanged document returns them byte-for-byte
// (canonical JSON). Nothing in this module writes files.

const crypto = require('node:crypto');
const campaignSource = require('./antistasi-campaign-source-catalog');
const worldSource = require('./antistasi-campaign-catalog');
const mapManifest = require('./antistasi-map-compat-manifest');
const modLock = require('./antistasi-mod-lock');
const campaignDraftStore = require('./antistasi-campaign-draft-store');
const worldDraftStore = require('./antistasi-world-selection-store');

const SCHEMA_ID = 'war-architect.antistasi-scenario-document';
const VERSION = 2;
const SIDES = Object.freeze(['Occ', 'Inv', 'Reb', 'Riv', 'Civ']);
const A3U_PIN = Object.freeze({ mod: 'Antistasi Ultimate', workshopId: '3020755032', version: '12.0.3', gitTag: 'v12.0.3', gitCommit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' });
const OWNERSHIP = Object.freeze({ economy: 'a3u-native', garrisons: 'a3u-native', spawnDespawn: 'a3u-native', persistentSave: 'a3u-native', runtimeCampaignSave: 'a3u-separate-truth' });
const AI_MODES = Object.freeze(['native', 'one-llm', 'two-llm']);
const LAUNCH_MODE = Object.freeze({ native: 'native', 'one-llm': 'single', 'two-llm': 'dual' });
const EXTENSION_NAMESPACES = Object.freeze(['bases', 'radar', 'airDefense', 'artillery', 'cruiseMissiles', 'ballisticMissiles', 'aircraft', 'dynamicSpawn']);
const PERFORMANCE_FIELDS = Object.freeze({
  maxLlmRequestsPerMinute: { min: 1, max: 120, default: 6 },
  maxPendingLlmRequests: { min: 1, max: 2, default: 1 },
  snapshotIntervalSec: { min: 5, max: 300, default: 30 },
  maxTrackedContacts: { min: 0, max: 512, default: 128 },
  maxExtensionPlansPerSide: { min: 0, max: 32, default: 4 },
  serverFpsFloor: { min: 5, max: 60, default: 20 }
});
const TOP_KEYS = Object.freeze(['schemaId', 'schemaVersion', 'id', 'revision', 'status', 'createdAt', 'updatedAt', 'title', 'a3u', 'ownership', 'world', 'sides', 'a3uParams', 'ai', 'mods', 'performance', 'extensions', 'legacy']);
const LEGACY_KEYS = Object.freeze(['campaignDraft', 'worldSelectionDraft', 'missionPreset', 'controlPreset', 'imports']);
const MAX_DOCUMENT_BYTES = 4 * 1024 * 1024;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const IDENT = /^[A-Za-z_][A-Za-z0-9_]*$/;
const PARAM_KEY = /^[A-Za-z0-9_(),]{1,160}$/;
const NODE_ID = /^[A-Za-z0-9_-]{1,80}$/;

function fail(message, statusCode = 400, extra = {}) { const e = new Error(message); e.statusCode = statusCode; Object.assign(e, extra); throw e; }
function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(k => [k, stable(value[k])]));
  return value;
}
function canonicalJson(value) { return JSON.stringify(stable(value)); }
function sha256(value) { return crypto.createHash('sha256').update(value).digest('hex'); }
function equalJson(a, b) { return canonicalJson(a) === canonicalJson(b); }
function plainObject(value) { return value && typeof value === 'object' && !Array.isArray(value); }
function exact(value, name, keys) {
  if (!plainObject(value)) fail(`${name}: ожидается объект.`);
  const extra = Object.keys(value).filter(k => !keys.includes(k)), missing = keys.filter(k => !Object.hasOwn(value, k));
  if (extra.length || missing.length) fail(`${name}: поля не соответствуют ScenarioDocument v2${extra.length ? `; лишние: ${extra.join(', ')}` : ''}${missing.length ? `; нет: ${missing.join(', ')}` : ''}.`);
}
function str(value, name, max, { allowEmpty = false } = {}) {
  if (typeof value !== 'string' || value.length > max || /[\u0000-\u001f]/.test(value) || (!allowEmpty && !value.trim())) fail(`${name}: некорректная строка (до ${max} символов).`);
  return value;
}
function timestamp(value, name) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) || new Date(value).toISOString() !== value) fail(`${name}: ожидается UTC timestamp.`);
  return value;
}
function modIdList(list, name) {
  if (!Array.isArray(list) || list.length > 512) fail(`${name}: ожидается массив до 512 модов.`);
  const out = list.map((v, i) => { const id = mapManifest.normalizeModId(v); if (!id || id !== v) fail(`${name}[${i}]: некорректный идентификатор мода (имя папки, без пути).`); return id; });
  if (new Set(out.map(mapManifest.modKey)).size !== out.length) fail(`${name}: мод повторяется.`);
  return out;
}

// Opaque draft entries for not-yet-implemented systems. Any attempt to mark
// an entry live is rejected: these namespaces never actuate anything.
function draftEntry(value, name, depth = 0) {
  if (depth > 6) fail(`${name}: слишком глубокая вложенность.`);
  if (value === null || typeof value === 'boolean') return value;
  if (typeof value === 'number') { if (!Number.isFinite(value)) fail(`${name}: число должно быть конечным.`); return value; }
  if (typeof value === 'string') return str(value, name, 2000, { allowEmpty: true });
  if (Array.isArray(value)) { if (value.length > 256) fail(`${name}: слишком длинный массив.`); return value.map((v, i) => draftEntry(v, `${name}[${i}]`, depth + 1)); }
  if (!plainObject(value)) fail(`${name}: неподдерживаемое значение.`);
  if (Object.keys(value).length > 64) fail(`${name}: слишком много полей.`);
  if ((Object.hasOwn(value, 'actuator') && value.actuator !== 'disabled') || value.live === true || value.dispatch === true || value.fire === true) fail(`${name}: live actuator запрещён — система пока только draft-only.`);
  return Object.fromEntries(Object.entries(value).map(([k, v]) => [str(k, `${name} key`, 80), draftEntry(v, `${name}.${k}`, depth + 1)]));
}

function validateProfile(value, name) {
  if (value === null) return null;
  exact(value, name, ['nodeId', 'model']);
  if (typeof value.nodeId !== 'string' || !NODE_ID.test(value.nodeId)) fail(`${name}.nodeId: некорректный узел.`);
  return { nodeId: value.nodeId, model: str(value.model, `${name}.model`, 200) };
}

// Structural validation; independent of catalogs so that imports and saved
// documents can always be read and diagnosed.
function validateStructure(input) {
  if (!plainObject(input)) fail('ScenarioDocument: ожидается JSON-объект.');
  if (Buffer.byteLength(JSON.stringify(input)) > MAX_DOCUMENT_BYTES) fail('ScenarioDocument больше 4 МБ.');
  exact(input, 'ScenarioDocument', TOP_KEYS);
  if (input.schemaId !== SCHEMA_ID || input.schemaVersion !== VERSION || input.status !== 'draft') fail('Неизвестный schemaId/schemaVersion/status ScenarioDocument.');
  if (typeof input.id !== 'string' || !UUID.test(input.id) || !Number.isInteger(input.revision) || input.revision < 0) fail('Некорректные id/revision ScenarioDocument.');
  timestamp(input.createdAt, 'createdAt'); timestamp(input.updatedAt, 'updatedAt');
  const title = str(input.title, 'title', 120);
  exact(input.a3u, 'a3u', Object.keys(A3U_PIN));
  if (!equalJson(input.a3u, A3U_PIN)) fail('a3u: документ привязан к другой версии Antistasi Ultimate; поддерживается только v12.0.3.');
  exact(input.ownership, 'ownership', Object.keys(OWNERSHIP));
  if (!equalJson(input.ownership, OWNERSHIP)) fail('ownership: экономика, гарнизоны, спавн/деспавн и сохранения остаются за A3U.');
  exact(input.world, 'world', ['worldId', 'missionClass']);
  const world = { worldId: input.world.worldId, missionClass: input.world.missionClass };
  if (world.worldId !== null && (typeof world.worldId !== 'string' || !IDENT.test(world.worldId) || world.worldId.length > 80)) fail('world.worldId: некорректный идентификатор.');
  if (world.missionClass !== null && (typeof world.missionClass !== 'string' || !IDENT.test(world.missionClass) || world.missionClass.length > 120)) fail('world.missionClass: некорректный идентификатор.');
  if (world.worldId === null && world.missionClass !== null) fail('world.missionClass задан без worldId.');
  exact(input.sides, 'sides', ['factionTemplates']);
  exact(input.sides.factionTemplates, 'sides.factionTemplates', SIDES);
  const factionTemplates = {};
  for (const side of SIDES) {
    const key = input.sides.factionTemplates[side];
    if (key !== null && (typeof key !== 'string' || !/^[A-Za-z0-9_]{1,120}$/.test(key))) fail(`sides.factionTemplates.${side}: некорректный ключ шаблона.`);
    factionTemplates[side] = key;
  }
  if (!plainObject(input.a3uParams) || Object.keys(input.a3uParams).length > 512) fail('a3uParams: ожидается объект параметров.');
  const a3uParams = {};
  for (const [key, value] of Object.entries(input.a3uParams)) {
    if (!PARAM_KEY.test(key) || key === '__proto__') fail(`a3uParams: некорректный ключ ${key}.`);
    if (typeof value !== 'number' || !Number.isFinite(value)) fail(`a3uParams.${key}: ожидается число.`);
    a3uParams[key] = value;
  }
  exact(input.ai, 'ai', ['mode', 'profiles', 'temperature', 'maxTokens']);
  if (!AI_MODES.includes(input.ai.mode)) fail(`ai.mode: ожидается ${AI_MODES.join(' | ')}.`);
  exact(input.ai.profiles, 'ai.profiles', ['strategy', 'tactical']);
  if (!Number.isFinite(input.ai.temperature) || input.ai.temperature < 0 || input.ai.temperature > 1.5) fail('ai.temperature: от 0 до 1.5.');
  if (!Number.isInteger(input.ai.maxTokens) || input.ai.maxTokens < 256 || input.ai.maxTokens > 4096) fail('ai.maxTokens: 256–4096.');
  const ai = { mode: input.ai.mode, profiles: { strategy: validateProfile(input.ai.profiles.strategy, 'ai.profiles.strategy'), tactical: validateProfile(input.ai.profiles.tactical, 'ai.profiles.tactical') }, temperature: input.ai.temperature, maxTokens: input.ai.maxTokens };
  exact(input.mods, 'mods', ['perWorld']);
  if (!plainObject(input.mods.perWorld) || Object.keys(input.mods.perWorld).length > 4096) fail('mods.perWorld: ожидается объект по worldId.');
  const perWorld = {};
  for (const [worldId, policy] of Object.entries(input.mods.perWorld)) {
    if (!IDENT.test(worldId) || worldId === '__proto__') fail(`mods.perWorld: некорректный worldId ${worldId}.`);
    exact(policy, `mods.perWorld.${worldId}`, ['requiredMods', 'allowedMods', 'conflicts', 'unlistedMods']);
    if (!['block', 'allow'].includes(policy.unlistedMods)) fail(`mods.perWorld.${worldId}.unlistedMods: block | allow.`);
    if (!Array.isArray(policy.conflicts) || policy.conflicts.length > 512) fail(`mods.perWorld.${worldId}.conflicts: ожидается массив.`);
    const conflicts = policy.conflicts.map((c, i) => {
      exact(c, `mods.perWorld.${worldId}.conflicts[${i}]`, ['a', 'b', 'reason']);
      const [a, b] = modIdList([c.a, c.b], `mods.perWorld.${worldId}.conflicts[${i}]`);
      return { a, b, reason: str(c.reason, `mods.perWorld.${worldId}.conflicts[${i}].reason`, 300, { allowEmpty: true }) };
    });
    perWorld[worldId] = { requiredMods: modIdList(policy.requiredMods, `mods.perWorld.${worldId}.requiredMods`), allowedMods: modIdList(policy.allowedMods, `mods.perWorld.${worldId}.allowedMods`), conflicts, unlistedMods: policy.unlistedMods };
  }
  exact(input.performance, 'performance', ['status', 'enforcement', 'values']);
  if (input.performance.status !== 'draft-only' || input.performance.enforcement !== 'not-enforced') fail('performance: бюджет пока только draft-only и не применяется.');
  exact(input.performance.values, 'performance.values', Object.keys(PERFORMANCE_FIELDS));
  const values = {};
  for (const [key, spec] of Object.entries(PERFORMANCE_FIELDS)) {
    const v = input.performance.values[key];
    if (!Number.isInteger(v) || v < spec.min || v > spec.max) fail(`performance.values.${key}: целое ${spec.min}–${spec.max}.`);
    values[key] = v;
  }
  exact(input.extensions, 'extensions', EXTENSION_NAMESPACES);
  const extensions = {};
  for (const ns of EXTENSION_NAMESPACES) {
    const e = input.extensions[ns];
    exact(e, `extensions.${ns}`, ['status', 'actuator', 'planned', 'notes', 'entries']);
    if (e.status !== 'draft-only' || e.actuator !== 'disabled') fail(`extensions.${ns}: система не реализована; допустимо только status=draft-only и actuator=disabled.`);
    if (typeof e.planned !== 'boolean') fail(`extensions.${ns}.planned: ожидается boolean.`);
    if (!Array.isArray(e.entries) || e.entries.length > 256) fail(`extensions.${ns}.entries: ожидается массив до 256 записей.`);
    extensions[ns] = { status: 'draft-only', actuator: 'disabled', planned: e.planned, notes: str(e.notes, `extensions.${ns}.notes`, 2000, { allowEmpty: true }), entries: e.entries.map((x, i) => plainObject(x) ? draftEntry(x, `extensions.${ns}.entries[${i}]`) : fail(`extensions.${ns}.entries[${i}]: ожидается объект.`)) };
  }
  exact(input.legacy, 'legacy', LEGACY_KEYS);
  for (const key of ['campaignDraft', 'worldSelectionDraft', 'missionPreset']) if (input.legacy[key] !== null && !plainObject(input.legacy[key])) fail(`legacy.${key}: ожидается объект или null.`);
  if (input.legacy.controlPreset !== null) { exact(input.legacy.controlPreset, 'legacy.controlPreset', ['name', 'value']); str(input.legacy.controlPreset.name, 'legacy.controlPreset.name', 60); if (!plainObject(input.legacy.controlPreset.value)) fail('legacy.controlPreset.value: ожидается объект.'); }
  if (!Array.isArray(input.legacy.imports) || input.legacy.imports.length > 64) fail('legacy.imports: ожидается массив.');
  const imports = input.legacy.imports.map((r, i) => {
    exact(r, `legacy.imports[${i}]`, ['kind', 'id', 'revision', 'sha256']);
    if (!LEGACY_KEYS.slice(0, 4).includes(r.kind) || (r.id !== null && typeof r.id !== 'string') || (r.revision !== null && !Number.isInteger(r.revision)) || typeof r.sha256 !== 'string' || !/^[a-f0-9]{64}$/.test(r.sha256)) fail(`legacy.imports[${i}]: некорректная запись импорта.`);
    return { kind: r.kind, id: r.id, revision: r.revision, sha256: r.sha256 };
  });
  return {
    schemaId: SCHEMA_ID, schemaVersion: VERSION, id: input.id.toLowerCase(), revision: input.revision, status: 'draft', createdAt: input.createdAt, updatedAt: input.updatedAt, title,
    a3u: { ...A3U_PIN }, ownership: { ...OWNERSHIP }, world, sides: { factionTemplates }, a3uParams, ai, mods: { perWorld }, performance: { status: 'draft-only', enforcement: 'not-enforced', values }, extensions,
    legacy: { campaignDraft: structuredClone(input.legacy.campaignDraft), worldSelectionDraft: structuredClone(input.legacy.worldSelectionDraft), missionPreset: structuredClone(input.legacy.missionPreset), controlPreset: structuredClone(input.legacy.controlPreset), imports }
  };
}

// Catalog-dependent checks. Returns a list of issues instead of throwing so
// compile can report every blocker at once.
function catalogIssues(doc, campaignCatalog) {
  const issues = [];
  if (!campaignCatalog?.ready) return [{ code: 'CAMPAIGN_CATALOG_UNAVAILABLE', status: campaignCatalog?.status || 'unknown' }];
  for (const side of SIDES) {
    const key = doc.sides.factionTemplates[side];
    if (key !== null && !campaignCatalog.factionTemplates[side].some(t => t.key === key)) issues.push({ code: 'FACTION_TEMPLATE_UNKNOWN', side, factionTemplate: key });
  }
  const params = new Map(campaignCatalog.campaignParams.map(p => [p.key, p]));
  for (const [key, value] of Object.entries(doc.a3uParams)) {
    const p = params.get(key);
    if (!p) issues.push({ code: campaignCatalog.blockedParamKeys.includes(key) ? 'PARAM_BLOCKED' : 'PARAM_UNKNOWN', key });
    else if (!p.values.some(v => Object.is(v, value))) issues.push({ code: 'PARAM_VALUE_INVALID', key, value });
  }
  return issues;
}

function validateDocument(input, campaignCatalog) {
  const doc = validateStructure(input);
  const issues = catalogIssues(doc, campaignCatalog);
  if (issues.length) fail(`ScenarioDocument не проходит проверку по каталогу A3U: ${issues.map(i => i.code + (i.key ? `:${i.key}` : i.side ? `:${i.side}` : '')).join(', ')}.`, 422, { issues });
  return doc;
}

function blank({ now = new Date().toISOString(), id = crypto.randomUUID(), title = 'Новый сценарий Antistasi' } = {}) {
  return {
    schemaId: SCHEMA_ID, schemaVersion: VERSION, id, revision: 0, status: 'draft', createdAt: now, updatedAt: now, title,
    a3u: { ...A3U_PIN }, ownership: { ...OWNERSHIP }, world: { worldId: null, missionClass: null },
    sides: { factionTemplates: Object.fromEntries(SIDES.map(s => [s, null])) }, a3uParams: {},
    ai: { mode: 'native', profiles: { strategy: null, tactical: null }, temperature: 0.9, maxTokens: 900 },
    mods: { perWorld: {} },
    performance: { status: 'draft-only', enforcement: 'not-enforced', values: Object.fromEntries(Object.entries(PERFORMANCE_FIELDS).map(([k, s]) => [k, s.default])) },
    extensions: Object.fromEntries(EXTENSION_NAMESPACES.map(ns => [ns, { status: 'draft-only', actuator: 'disabled', planned: false, notes: '', entries: [] }])),
    legacy: { campaignDraft: null, worldSelectionDraft: null, missionPreset: null, controlPreset: null, imports: [] }
  };
}

function importRecord(kind, value) {
  return { kind, id: typeof value?.id === 'string' ? value.id : null, revision: Number.isInteger(value?.revision) ? value.revision : null, sha256: sha256(canonicalJson(value)) };
}

// Builds an unsaved v2 document from any combination of old records. Inputs
// are cloned and never modified; the caller decides whether to save.
function importLegacy({ campaignDraft = null, worldSelectionDraft = null, missionPreset = null, controlPreset = null } = {}, options = {}) {
  const doc = blank(options);
  if (missionPreset !== null) {
    if (!plainObject(missionPreset) || missionPreset.schemaId !== 'war-architect.antistasi-mission-preset' || missionPreset.schemaVersion !== 1) fail('Импорт: mission preset должен быть schema v1.');
    const sel = missionPreset.selections || {};
    if (sel.world?.worldId) doc.world = { worldId: sel.world.worldId, missionClass: sel.world.missionClass ?? null };
    for (const side of SIDES) if (Object.hasOwn(sel.factionTemplates || {}, side)) doc.sides.factionTemplates[side] = sel.factionTemplates[side];
    Object.assign(doc.a3uParams, sel.a3uParams || {});
    doc.legacy.missionPreset = structuredClone(missionPreset); doc.legacy.imports.push(importRecord('missionPreset', missionPreset));
  }
  if (campaignDraft !== null) {
    if (!plainObject(campaignDraft) || campaignDraft.schemaId !== 'war-architect.antistasi-campaign-draft' || campaignDraft.schemaVersion !== 1) fail('Импорт: campaign draft должен быть schema v1.');
    for (const side of SIDES) doc.sides.factionTemplates[side] = campaignDraft.factionTemplates?.[side] ?? null;
    doc.a3uParams = { ...doc.a3uParams, ...(campaignDraft.a3uParams || {}) };
    doc.legacy.campaignDraft = structuredClone(campaignDraft); doc.legacy.imports.push(importRecord('campaignDraft', campaignDraft));
  }
  if (worldSelectionDraft !== null) {
    if (!plainObject(worldSelectionDraft) || worldSelectionDraft.schemaId !== 'war-architect.antistasi-world-selection-draft' || worldSelectionDraft.schemaVersion !== 1) fail('Импорт: world-selection draft должен быть schema v1.');
    if (worldSelectionDraft.selection) doc.world = { worldId: worldSelectionDraft.selection.worldId, missionClass: worldSelectionDraft.selection.missionClass };
    doc.legacy.worldSelectionDraft = structuredClone(worldSelectionDraft); doc.legacy.imports.push(importRecord('worldSelectionDraft', worldSelectionDraft));
  }
  if (controlPreset !== null) {
    if (!plainObject(controlPreset) || typeof controlPreset.name !== 'string' || !plainObject(controlPreset.value)) fail('Импорт: launch preset передаётся как { name, value }.');
    const v = controlPreset.value;
    if (v.scenario !== 'antistasi') fail('Импорт: launch preset не относится к Antistasi.');
    doc.ai.mode = v.mode === 'dual' ? 'two-llm' : v.mode === 'single' ? 'one-llm' : v.mode === 'native' ? 'native' : fail(`Импорт: режим ${v.mode} не поддерживается для Antistasi.`);
    if (v.primaryNode && v.primaryModel) doc.ai.profiles.strategy = { nodeId: v.primaryNode, model: v.primaryModel };
    if (v.secondaryNode && v.secondaryModel) doc.ai.profiles.tactical = { nodeId: v.secondaryNode, model: v.secondaryModel };
    if (Number.isFinite(v.temperature)) doc.ai.temperature = v.temperature;
    if (Number.isInteger(v.maxTokens)) doc.ai.maxTokens = v.maxTokens;
    doc.legacy.controlPreset = { name: controlPreset.name, value: structuredClone(v) }; doc.legacy.imports.push(importRecord('controlPreset', controlPreset.value));
  }
  return validateStructure(doc);
}

// Reverse mapping. Unchanged fields return the original record verbatim; a
// changed field yields an updated copy marked `changed` that the user must
// save through the old store (with its own revision check).
function exportLegacy(input) {
  const doc = validateStructure(input), out = {};
  const c = doc.legacy.campaignDraft;
  if (c) {
    const same = equalJson(c.factionTemplates, doc.sides.factionTemplates) && equalJson(c.a3uParams || {}, doc.a3uParams);
    out.campaignDraft = { changed: !same, value: same ? structuredClone(c) : { ...structuredClone(c), factionTemplates: { ...doc.sides.factionTemplates }, a3uParams: { ...doc.a3uParams } } };
  }
  const w = doc.legacy.worldSelectionDraft;
  if (w) {
    const same = (w.selection?.worldId ?? null) === doc.world.worldId && (w.selection?.missionClass ?? null) === doc.world.missionClass;
    out.worldSelectionDraft = same ? { changed: false, value: structuredClone(w) } : { changed: true, value: null, reason: 'Карта изменена: создайте новый world-selection draft по текущему каталогу.' };
  }
  const p = doc.legacy.controlPreset;
  if (p) {
    const v = structuredClone(p.value), next = { ...v, mode: LAUNCH_MODE[doc.ai.mode] }, defaults = blank().ai;
    for (const key of ['temperature', 'maxTokens']) if (Object.hasOwn(v, key) || doc.ai[key] !== defaults[key]) next[key] = doc.ai[key];
    if (doc.ai.profiles.strategy) Object.assign(next, { primaryNode: doc.ai.profiles.strategy.nodeId, primaryModel: doc.ai.profiles.strategy.model });
    if (doc.ai.profiles.tactical) Object.assign(next, { secondaryNode: doc.ai.profiles.tactical.nodeId, secondaryModel: doc.ai.profiles.tactical.model });
    const same = equalJson(next, v);
    out.controlPreset = { changed: !same, value: { name: p.name, value: same ? v : next } };
  }
  if (doc.legacy.missionPreset) out.missionPreset = { changed: false, value: structuredClone(doc.legacy.missionPreset), note: 'Mission preset v1 неизменяем; новый preset создаётся из сохранённых draft-ревизий.' };
  return out;
}

// AI plan: never performs network calls. Endpoint reachability and the real
// completion check remain the launcher's job (tools/check-brains.js).
function aiPlan(doc, nodes) {
  const blockers = [], endpoints = [];
  const roles = doc.ai.mode === 'native' ? [] : doc.ai.mode === 'one-llm' ? ['strategy'] : ['strategy', 'tactical'];
  for (const role of roles) {
    const profile = doc.ai.profiles[role];
    if (!profile) { blockers.push({ code: 'AI_PROFILE_MISSING', role }); continue; }
    if (!Array.isArray(nodes) || !nodes.some(n => n.id === profile.nodeId)) blockers.push({ code: 'AI_ENDPOINT_PROFILE_UNKNOWN', role, nodeId: profile.nodeId });
    endpoints.push({ role, nodeId: profile.nodeId, model: profile.model });
  }
  const launchSelection = { scenario: 'antistasi', mode: LAUNCH_MODE[doc.ai.mode], temperature: doc.ai.temperature, maxTokens: doc.ai.maxTokens };
  if (doc.ai.mode !== 'native' && doc.ai.profiles.strategy) Object.assign(launchSelection, { primaryNode: doc.ai.profiles.strategy.nodeId, primaryModel: doc.ai.profiles.strategy.model });
  if (doc.ai.mode === 'two-llm' && doc.ai.profiles.tactical) Object.assign(launchSelection, { secondaryNode: doc.ai.profiles.tactical.nodeId, secondaryModel: doc.ai.profiles.tactical.model });
  return { mode: doc.ai.mode, llmRequired: doc.ai.mode !== 'native', bridgeRequired: doc.ai.mode !== 'native', llmCallsDuringCompile: 0, endpoints, launchSelection, blockers };
}

function v1Candidates(doc, campaignCatalog, worldCatalog, now) {
  const campaign = { ...campaignDraftStore.blank(campaignCatalog), createdAt: now, updatedAt: now, factionTemplates: { ...doc.sides.factionTemplates }, a3uParams: { ...doc.a3uParams } };
  const world = worldDraftStore.blank(worldCatalog), selected = worldCatalog.worlds.find(w => w.worldId === doc.world.worldId);
  world.createdAt = now; world.updatedAt = now;
  world.selection = { worldId: selected.worldId, missionClass: selected.missionClass, title: selected.title, dependencies: { addonConfigRequiredAddons: selected.dependencies.addonConfigRequiredAddons, missionAddons: selected.dependencies.missionAddons, missionAddonsAuto: selected.dependencies.missionAddonsAuto, localPboScan: selected.dependencies.localPboScan }, scanAvailability: selected.availability, missionProvenance: selected.provenance };
  return { campaignDraft: campaignDraftStore.validateDraft(campaign, campaignCatalog), worldSelectionDraft: worldDraftStore.validateDraft(world, worldCatalog) };
}

async function compileScenarioDocument(input, deps = {}) {
  const doc = validateStructure(input);
  const [campaignCatalog, worldCatalog, manifest] = await Promise.all([
    (deps.loadCampaignCatalog || campaignSource.loadCampaignCatalog)(),
    (deps.loadWorldCatalog || worldSource.loadCatalog)(),
    Promise.resolve((deps.loadMapManifest || mapManifest.loadMapCompatManifest)())
  ]);
  const blockers = [...catalogIssues(doc, campaignCatalog)];
  if (!worldCatalog?.ready) blockers.push({ code: 'WORLD_CATALOG_UNAVAILABLE', status: worldCatalog?.status || 'unknown' });
  let world = null;
  if (!doc.world.worldId) blockers.push({ code: 'WORLD_NOT_SELECTED' });
  else {
    world = mapManifest.resolveWorld(manifest, worldCatalog, doc.world.worldId);
    blockers.push(...world.blockers);
    if (world.missionClass && doc.world.missionClass && world.missionClass !== doc.world.missionClass) blockers.push({ code: 'MISSION_CLASS_MISMATCH', document: doc.world.missionClass, manifest: world.missionClass });
    const missing = world.pinnedWorld?.dependencies.localPboScan.missingFromLocalPboScan || [];
    if (missing.length) blockers.push({ code: 'WORLD_DEPENDENCIES_MISSING_FROM_LOCAL_SCAN', worldId: world.worldId, addonIds: missing });
  }
  for (const side of SIDES) {
    const key = doc.sides.factionTemplates[side];
    if (key === null) { blockers.push({ code: 'FACTION_TEMPLATE_NOT_SELECTED', side }); continue; }
    const template = campaignCatalog?.ready ? campaignCatalog.factionTemplates[side].find(t => t.key === key) : null;
    if (template?.maps?.length && doc.world.worldId && !template.maps.includes(doc.world.worldId)) blockers.push({ code: 'FACTION_MAP_INELIGIBLE', side, factionTemplate: key, worldId: doc.world.worldId });
  }
  const ai = aiPlan(doc, deps.nodes);
  blockers.push(...ai.blockers);
  const lock = modLock.buildModLock({ worldId: doc.world.worldId, manifestWorld: world, worldPolicy: doc.world.worldId ? doc.mods.perWorld[doc.world.worldId] || null : null, aiMode: doc.ai.mode });
  const modPreflight = modLock.preflightModLock(lock, deps.modline ?? null, { workshopIds: deps.modlineWorkshopIds || {} });
  blockers.push(...modPreflight.blockers);
  const effectiveParams = campaignCatalog?.ready ? Object.fromEntries(campaignCatalog.campaignParams.map(p => [p.key, Object.hasOwn(doc.a3uParams, p.key) ? doc.a3uParams[p.key] : p.defaultValue])) : null;
  let legacyDrafts = null;
  if (campaignCatalog?.ready && worldCatalog?.ready && world?.pinnedWorld && !blockers.some(b => b.code.startsWith('FACTION') || b.code.startsWith('PARAM'))) {
    try { legacyDrafts = v1Candidates(doc, campaignCatalog, worldCatalog, deps.now || new Date().toISOString()); }
    catch (error) { blockers.push({ code: 'V1_DRAFT_CANDIDATE_INVALID', message: error.message }); }
  }
  return {
    schemaId: 'war-architect.antistasi-scenario-compile', schemaVersion: 1,
    documentRef: { id: doc.id, revision: doc.revision, sha256: sha256(canonicalJson(doc)) },
    status: blockers.length ? 'blocked' : 'ready', blockers,
    a3u: { ...A3U_PIN }, ownership: { ...OWNERSHIP },
    mapManifest: { status: manifest?.status || 'unknown', sha256: manifest?.sha256 || null, source: manifest?.source || null },
    world: world ? { worldId: world.worldId, terrainId: world.terrainId || null, missionClass: world.missionClass || null, supportMode: world.supportMode, launchable: world.launchable, reasons: world.reasons || [] } : null,
    factionTemplates: { ...doc.sides.factionTemplates },
    effectiveParams, overrideCount: Object.keys(doc.a3uParams).length,
    ai, modLock: lock, modPreflight,
    performance: structuredClone(doc.performance),
    extensions: Object.fromEntries(EXTENSION_NAMESPACES.map(ns => [ns, { status: 'draft-only', actuator: 'disabled', planned: doc.extensions[ns].planned, entryCount: doc.extensions[ns].entries.length }])),
    liveActuators: [],
    legacyDrafts,
    delivery: { status: 'not-delivered', gate: 'user-runtime-acceptance-required' }
  };
}

module.exports = {
  SCHEMA_ID, VERSION, SIDES, A3U_PIN, OWNERSHIP, AI_MODES, LAUNCH_MODE, EXTENSION_NAMESPACES, PERFORMANCE_FIELDS, TOP_KEYS, LEGACY_KEYS,
  canonicalJson, validateStructure, catalogIssues, validateDocument, blank, importLegacy, exportLegacy, aiPlan, compileScenarioDocument
};
