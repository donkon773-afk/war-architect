'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const sd = require('./antistasi-scenario-document');
const { createStore: createScenarioStore } = require('./antistasi-scenario-document-store');
const { createStore: createCampaignStore } = require('./antistasi-campaign-draft-store');
const { createStore: createWorldStore } = require('./antistasi-world-selection-store');
const api = require('./antistasi-scenario-document-api');
const campaignReader = require('./antistasi-campaign-source-catalog');
const worldReader = require('./antistasi-campaign-catalog');
const mapManifest = require('./antistasi-map-compat-manifest');
const core = require('./core');

let catalogs;
async function loadCatalogs() {
  if (!catalogs) {
    const [campaign, world] = await Promise.all([campaignReader.loadCampaignCatalog(), worldReader.loadCatalog()]);
    assert.equal(campaign.ready, true, campaign.message);
    assert.equal(world.ready, true, world.message);
    catalogs = { campaign, world };
  }
  return catalogs;
}
function tempDir(t, prefix) { const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix)); t.after(() => fs.rmSync(dir, { recursive: true, force: true })); return dir; }
function snapshotDir(dir) { if (!fs.existsSync(dir)) return {}; return Object.fromEntries(fs.readdirSync(dir).sort().map(n => [n, fs.readFileSync(path.join(dir, n), 'utf8')])); }

// Fixture manifest in the A20 contract shape: every pinned world plus a custom Farabad.
function manifestFixture(worldCatalog, extra = []) {
  return {
    schemaVersion: 1,
    source: { version: '12.0.3', tag: 'v12.0.3', commit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' },
    worlds: [
      ...worldCatalog.worlds.map(w => ({ worldId: w.worldId, terrainId: w.worldId.toLowerCase(), missionClass: w.missionClass, supportMode: 'native-a3u', requiredMods: [], sourceEvidence: { pinnedCatalog: 'antistasi-ultimate-v12.0.3-worlds.json' }, reasons: [] })),
      { worldId: 'Farabad', terrainId: 'farabad', missionClass: 'WA_Antistasi_Farabad', supportMode: 'war-architect-extension', requiredMods: ['@Farabad'], sourceEvidence: { terrain: 'workshop-unverified' }, reasons: ['Custom terrain: War Architect extension mission is not built yet.'] },
      ...extra
    ]
  };
}
function manifestLoader(manifest) { const loaded = mapManifest.validateMapCompatManifest(manifest, { sha256: 'f'.repeat(64) }); return () => loaded; }

async function readyDocument(mode = 'native') {
  const { campaign } = await loadCatalogs();
  const doc = sd.blank({ now: '2026-10-30T18:00:00.000Z' });
  for (const side of sd.SIDES) doc.sides.factionTemplates[side] = campaign.factionTemplates[side].find(t => !t.maps?.length || t.maps.includes('Altis')).key;
  const altis = catalogs.world.worlds.find(w => w.worldId === 'Altis');
  doc.world = { worldId: altis.worldId, missionClass: altis.missionClass };
  doc.ai.mode = mode;
  return doc;
}

test('schema JSON and module constants describe the same v2 contract', () => {
  const schema = JSON.parse(fs.readFileSync(path.join(__dirname, 'antistasi-scenario-document.schema.json'), 'utf8'));
  assert.deepEqual(schema.required, sd.TOP_KEYS);
  assert.equal(schema.properties.schemaVersion.const, 2);
  assert.deepEqual(schema.properties.ai.properties.mode.enum, sd.AI_MODES);
  assert.deepEqual(schema.properties.extensions.required, sd.EXTENSION_NAMESPACES);
  assert.deepEqual(schema.properties.performance.properties.values.required, Object.keys(sd.PERFORMANCE_FIELDS));
  assert.deepEqual(Object.fromEntries(Object.entries(schema.properties.a3u.properties).map(([k, v]) => [k, v.const])), sd.A3U_PIN);
  assert.deepEqual(Object.fromEntries(Object.entries(schema.properties.ownership.properties).map(([k, v]) => [k, v.const])), sd.OWNERSHIP);
  assert.equal(schema.$defs.draftOnlySystem.properties.actuator.const, 'disabled');
});

test('blank document round-trips through JSON and rejects unknown fields, foreign pins and ownership changes', () => {
  const doc = sd.blank();
  assert.deepEqual(sd.validateStructure(JSON.parse(JSON.stringify(doc))), doc);
  assert.throws(() => sd.validateStructure({ ...doc, extra: 1 }), /лишние: extra/);
  assert.throws(() => sd.validateStructure({ ...doc, a3u: { ...doc.a3u, version: '12.0.4' } }), /v12\.0\.3/);
  assert.throws(() => sd.validateStructure({ ...doc, ownership: { ...doc.ownership, garrisons: 'war-architect' } }), /остаются за A3U/);
  assert.throws(() => sd.validateStructure({ ...doc, schemaVersion: 1 }), /schemaVersion/);
});

test('extension namespaces stay draft-only and never accept a live actuator', async () => {
  const doc = sd.blank();
  for (const ns of sd.EXTENSION_NAMESPACES) {
    for (const patch of [{ actuator: 'live' }, { status: 'live' }, { entries: [{ live: true }] }, { entries: [{ actuator: 'enabled' }] }, { entries: [{ dispatch: true }] }, { entries: [{ fire: true }] }, { entries: ['x'] }]) {
      const bad = structuredClone(doc); Object.assign(bad.extensions[ns], patch);
      assert.throws(() => sd.validateStructure(bad), /draft-only|live actuator|ожидается объект/, `${ns} ${JSON.stringify(patch)}`);
    }
  }
  const planned = structuredClone(doc);
  planned.extensions.ballisticMissiles = { status: 'draft-only', actuator: 'disabled', planned: true, notes: 'Только замысел', entries: [{ site: 'north', rangeKm: 300, actuator: 'disabled' }] };
  const checked = sd.validateStructure(planned);
  assert.equal(checked.extensions.ballisticMissiles.entries[0].rangeKm, 300);
  const compiled = await sd.compileScenarioDocument(checked, { loadMapManifest: () => ({ ready: false, status: 'manifest-missing' }) });
  assert.deepEqual(compiled.liveActuators, []);
  for (const ns of sd.EXTENSION_NAMESPACES) assert.equal(compiled.extensions[ns].actuator, 'disabled');
});

test('all selectable A3U params are editable, blocked params stay unavailable', async () => {
  const { campaign } = await loadCatalogs();
  assert.equal(campaign.counts.selectableParams, 135);
  assert.equal(campaign.campaignParams.length, campaign.counts.selectableParams);
  const doc = sd.blank();
  for (const p of campaign.campaignParams) doc.a3uParams[p.key] = p.values.find(v => !Object.is(v, p.defaultValue)) ?? p.defaultValue;
  assert.equal(Object.keys(sd.validateDocument(doc, campaign).a3uParams).length, 135);
  const compiled = await sd.compileScenarioDocument(doc, { loadMapManifest: () => ({ ready: false, status: 'manifest-missing' }) });
  assert.equal(Object.keys(compiled.effectiveParams).length, campaign.counts.selectableParams);
  assert.deepEqual(compiled.effectiveParams, doc.a3uParams);
  for (const key of campaign.blockedParamKeys) {
    const blocked = sd.blank(); blocked.a3uParams[key] = 1;
    assert.throws(() => sd.validateDocument(blocked, campaign), error => error.issues.some(i => i.code === 'PARAM_BLOCKED' && i.key === key));
  }
  const forged = sd.blank(); forged.a3uParams[campaign.campaignParams[0].key] = 987654;
  assert.throws(() => sd.validateDocument(forged, campaign), error => error.issues[0].code === 'PARAM_VALUE_INVALID');
});

test('legacy drafts and launch presets migrate losslessly without rewriting or mutating the originals', async t => {
  const { campaign, world } = await loadCatalogs();
  const dir = tempDir(t, 'wa-scenario-migration-');
  const campaigns = createCampaignStore(path.join(dir, 'campaign-drafts'), async () => campaign);
  const worlds = createWorldStore(path.join(dir, 'world-selection-drafts'), async () => world);
  const draft = campaigns.blank(campaign);
  for (const side of sd.SIDES) draft.factionTemplates[side] = campaign.factionTemplates[side].find(t => !t.maps?.length || t.maps.includes('Altis')).key;
  draft.a3uParams.gameMode = campaign.campaignParams.find(p => p.key === 'gameMode').values[1];
  const savedCampaign = await campaigns.save(draft);
  const w = worlds.blank(world), altis = world.worlds.find(x => x.worldId === 'Altis');
  w.selection = { worldId: altis.worldId, missionClass: altis.missionClass, title: altis.title, dependencies: { addonConfigRequiredAddons: altis.dependencies.addonConfigRequiredAddons, missionAddons: altis.dependencies.missionAddons, missionAddonsAuto: altis.dependencies.missionAddonsAuto, localPboScan: altis.dependencies.localPboScan }, scanAvailability: altis.availability, missionProvenance: altis.provenance };
  const savedWorld = await worlds.save(w);
  const controlPreset = { name: 'Antistasi · Mac', value: { scenario: 'antistasi', mode: 'single', primaryNode: 'mac', primaryModel: 'qwen3.5-9b', secondaryNode: 'mac', secondaryModel: 'qwen3.5-9b', temperature: 0.9, maxTokens: 900, profile: 'donko', map: 'Australia', dev: true, ace: true, parameters: {} } };
  const before = { campaign: snapshotDir(path.join(dir, 'campaign-drafts')), world: snapshotDir(path.join(dir, 'world-selection-drafts')) };
  const inputs = structuredClone({ campaignDraft: savedCampaign, worldSelectionDraft: savedWorld, controlPreset });

  const doc = sd.importLegacy(inputs);
  assert.deepEqual(inputs, { campaignDraft: savedCampaign, worldSelectionDraft: savedWorld, controlPreset }, 'import must not mutate inputs');
  assert.equal(doc.world.worldId, 'Altis');
  assert.equal(doc.ai.mode, 'one-llm');
  assert.deepEqual(doc.ai.profiles.strategy, { nodeId: 'mac', model: 'qwen3.5-9b' });
  assert.deepEqual(doc.legacy.imports.map(r => r.kind), ['campaignDraft', 'worldSelectionDraft', 'controlPreset']);

  const out = sd.exportLegacy(JSON.parse(JSON.stringify(doc)));
  assert.equal(out.campaignDraft.changed, false); assert.deepEqual(out.campaignDraft.value, savedCampaign);
  assert.equal(out.worldSelectionDraft.changed, false); assert.deepEqual(out.worldSelectionDraft.value, savedWorld);
  assert.equal(out.controlPreset.changed, false); assert.deepEqual(out.controlPreset.value, controlPreset);

  const edited = structuredClone(doc); edited.ai.mode = 'native'; edited.sides.factionTemplates.Civ = null;
  const changed = sd.exportLegacy(edited);
  assert.equal(changed.campaignDraft.changed, true); assert.equal(changed.campaignDraft.value.factionTemplates.Civ, null);
  assert.equal(changed.campaignDraft.value.revision, savedCampaign.revision, 'old revision kept so the v1 store enforces its own check');
  assert.equal(changed.controlPreset.value.value.mode, 'native');
  assert.deepEqual(edited.legacy.campaignDraft, savedCampaign, 'verbatim legacy copy is kept after edits');

  const scenarios = createScenarioStore(path.join(dir, 'scenario-documents'), async () => campaign);
  const saved = await scenarios.save(doc);
  assert.equal(saved.revision, 1);
  assert.deepEqual(scenarios.get(saved.id).legacy, doc.legacy);
  await assert.rejects(() => scenarios.save(doc), error => error.statusCode === 409);
  assert.deepEqual(snapshotDir(path.join(dir, 'campaign-drafts')), before.campaign, 'v1 campaign drafts untouched');
  assert.deepEqual(snapshotDir(path.join(dir, 'world-selection-drafts')), before.world, 'v1 world drafts untouched');
  assert.deepEqual(fs.readdirSync(dir).sort(), ['campaign-drafts', 'scenario-documents', 'world-selection-drafts']);
});

test('drafts pinned to an older catalog still import read-only; mission presets are kept verbatim', () => {
  const stale = { schemaId: 'war-architect.antistasi-campaign-draft', schemaVersion: 1, id: '11111111-1111-4111-8111-111111111111', revision: 3, status: 'draft', createdAt: '2026-10-01T00:00:00.000Z', updatedAt: '2026-10-01T00:00:00.000Z', catalogRef: { catalogId: 'antistasi-ultimate-campaign-source-catalog', schemaVersion: 1, catalogSha256: '0'.repeat(64) }, sourceEvidence: 'source-only', runtimeAvailability: 'unknown', factionTemplates: { Occ: null, Inv: null, Reb: null, Riv: null, Civ: null }, a3uParams: {}, futureField: { kept: true } };
  const preset = { schemaId: 'war-architect.antistasi-mission-preset', schemaVersion: 1, id: '22222222-2222-4222-8222-222222222222', revision: 1, selections: { world: { worldId: 'Altis', missionClass: 'Antistasi_Altis' }, factionTemplates: {}, a3uParams: { gameMode: 1 } }, presetSha256: 'a'.repeat(64) };
  const doc = sd.importLegacy({ campaignDraft: stale, missionPreset: preset });
  assert.deepEqual(doc.legacy.campaignDraft, stale);
  assert.deepEqual(doc.legacy.missionPreset, preset);
  const out = sd.exportLegacy(doc);
  assert.deepEqual(out.missionPreset.value, preset);
  assert.equal(out.campaignDraft.value.futureField.kept, true);
  assert.throws(() => sd.importLegacy({ campaignDraft: { ...stale, schemaVersion: 2 } }), /schema v1/);
  assert.throws(() => sd.importLegacy({ controlPreset: { name: 'W', value: { scenario: 'warlords', mode: 'single' } } }), /не относится к Antistasi/);
});

test('import API reads saved records through the v1 stores only', async t => {
  const { campaign } = await loadCatalogs();
  const dir = tempDir(t, 'wa-scenario-api-');
  const campaigns = createCampaignStore(path.join(dir, 'c'), async () => campaign);
  const saved = await campaigns.save(campaigns.blank(campaign));
  const presets = { 'Antistasi · Mac': { scenario: 'antistasi', mode: 'dual', primaryNode: 'mac', primaryModel: 'a', secondaryNode: 'rtx', secondaryModel: 'b', temperature: 0.5, maxTokens: 1200 } };
  const doc = await api.importFromSaved({ campaignDraft: { id: saved.id }, controlPreset: { name: 'Antistasi · Mac' } }, { campaignDrafts: campaigns, core: { load: () => ({ presets, nodes: [] }) } });
  assert.equal(doc.ai.mode, 'two-llm');
  assert.deepEqual(doc.legacy.campaignDraft, saved);
  await assert.rejects(() => api.importFromSaved({ controlPreset: { name: 'missing' } }, { core: { load: () => ({ presets }) } }), error => error.statusCode === 404);
  await assert.rejects(() => api.importFromSaved({ other: {} }), /допустимы только/);
});

test('native AI compiles with no endpoint, no LLM call and no NeroAI controller', async t => {
  const { world } = await loadCatalogs();
  const realFetch = globalThis.fetch; let calls = 0;
  globalThis.fetch = async () => { calls++; throw Error('network must not be used'); };
  t.after(() => { globalThis.fetch = realFetch; });
  const doc = await readyDocument('native');
  doc.ai.profiles.strategy = { nodeId: 'stale-node', model: 'kept-for-round-trip' };
  const compiled = await sd.compileScenarioDocument(doc, { loadMapManifest: manifestLoader(manifestFixture(world)), modline: ['C:/Arma/!Workshop/@CBA_A3', 'C:/Arma/!Workshop/@Antistasi Ultimate - Mod'] });
  assert.equal(compiled.status, 'ready', JSON.stringify(compiled.blockers));
  assert.equal(compiled.ai.llmRequired, false); assert.equal(compiled.ai.bridgeRequired, false);
  assert.deepEqual(compiled.ai.endpoints, []);
  assert.deepEqual(compiled.ai.launchSelection, { scenario: 'antistasi', mode: 'native', temperature: 0.9, maxTokens: 900 });
  assert.equal(calls, 0);
  const withNero = await sd.compileScenarioDocument(doc, { loadMapManifest: manifestLoader(manifestFixture(world)), modline: ['@CBA_A3', '@Antistasi Ultimate - Mod', '@NeroAI_Antistasi'] });
  assert(withNero.blockers.some(b => b.code === 'MOD_SECOND_AI_CONTROLLER'));
  const state = { nodes: [], presets: {} };
  const config = core.makeConfig({ ...compiled.ai.launchSelection, profile: 'donko', map: 'Australia', dev: true, ace: true, parameters: {} }, state, { lmStudio: { model: 'x' }, transport: {}, endpoints: { stale: {} }, routing: { STRATEGY: ['stale'] } });
  assert.equal(config.nativeAI, true); assert.deepEqual(config.endpoints, {}); assert.deepEqual(config.routing, {});
  assert.throws(() => core.validate({ scenario: 'warlords', mode: 'native', profile: 'donko', map: 'Australia', temperature: 0.9, maxTokens: 900, dev: true, ace: true, parameters: {} }, state), /только для Antistasi/);
  assert.equal(calls, 0);
});

test('one-LLM and two-LLM produce exact endpoint profiles and launch selections without network calls', async t => {
  const { world } = await loadCatalogs();
  const realFetch = globalThis.fetch; let calls = 0;
  globalThis.fetch = async () => { calls++; throw Error('network must not be used'); };
  t.after(() => { globalThis.fetch = realFetch; });
  const nodes = [{ id: 'mac', label: 'Mac' }, { id: 'rtx', label: 'RTX' }];
  const modline = ['@CBA_A3', '@Antistasi Ultimate - Mod', '@NeroAI_Antistasi'];
  const load = manifestLoader(manifestFixture(world));
  const one = await readyDocument('one-llm');
  assert((await sd.compileScenarioDocument(one, { nodes, modline, loadMapManifest: load })).blockers.some(b => b.code === 'AI_PROFILE_MISSING' && b.role === 'strategy'));
  one.ai.profiles.strategy = { nodeId: 'mac', model: 'qwen' };
  one.ai.profiles.tactical = { nodeId: 'rtx', model: 'ignored-in-one-llm' };
  const c1 = await sd.compileScenarioDocument(one, { nodes, modline, loadMapManifest: load });
  assert.equal(c1.status, 'ready', JSON.stringify(c1.blockers));
  assert.deepEqual(c1.ai.endpoints, [{ role: 'strategy', nodeId: 'mac', model: 'qwen' }]);
  assert.equal(c1.ai.launchSelection.mode, 'single'); assert.equal(c1.ai.launchSelection.primaryNode, 'mac'); assert.equal(c1.ai.launchSelection.secondaryNode, undefined);
  const missingNero = await sd.compileScenarioDocument(one, { nodes, modline: modline.slice(0, 2), loadMapManifest: load });
  assert(missingNero.blockers.some(b => b.code === 'MOD_REQUIRED_MISSING' && b.modId === '@NeroAI_Antistasi'));

  const two = structuredClone(one); two.ai.mode = 'two-llm'; two.ai.profiles.tactical = null;
  assert((await sd.compileScenarioDocument(two, { nodes, modline, loadMapManifest: load })).blockers.some(b => b.code === 'AI_PROFILE_MISSING' && b.role === 'tactical'));
  two.ai.profiles.tactical = { nodeId: 'gone', model: 'm' };
  assert((await sd.compileScenarioDocument(two, { nodes, modline, loadMapManifest: load })).blockers.some(b => b.code === 'AI_ENDPOINT_PROFILE_UNKNOWN' && b.nodeId === 'gone'));
  two.ai.profiles.tactical = { nodeId: 'rtx', model: 'tactic' };
  const c2 = await sd.compileScenarioDocument(two, { nodes, modline, loadMapManifest: load });
  assert.equal(c2.status, 'ready', JSON.stringify(c2.blockers));
  assert.deepEqual(c2.ai.endpoints.map(e => e.role), ['strategy', 'tactical']);
  assert.equal(c2.ai.launchSelection.mode, 'dual'); assert.equal(c2.ai.launchSelection.secondaryNode, 'rtx');
  const state = { nodes: [{ id: 'mac', label: 'Mac', baseUrl: 'http://127.0.0.1:1234/v1' }, { id: 'rtx', label: 'RTX', baseUrl: 'http://127.0.0.1:1235/v1' }], presets: {} };
  const config = core.makeConfig({ ...c2.ai.launchSelection, profile: 'donko', map: 'Australia', dev: true, ace: true, parameters: {} }, state, { lmStudio: {}, transport: {} });
  assert.equal(config.endpoints.tactical.model, 'tactic'); assert.equal(config.lmStudio.model, 'qwen');
  assert.deepEqual(config.routing.STRATEGY, ['primary']); assert.deepEqual(config.routing.AUTONOMY, ['tactical', 'primary']);
  assert.equal(calls, 0);
});

test('compile emits v1 draft candidates for the existing preset pipeline and stays not-delivered', async () => {
  const { world } = await loadCatalogs();
  const compiled = await sd.compileScenarioDocument(await readyDocument('native'), { loadMapManifest: manifestLoader(manifestFixture(world)), modline: ['@CBA_A3', '@Antistasi Ultimate - Mod'] });
  assert.equal(compiled.legacyDrafts.campaignDraft.schemaVersion, 1);
  assert.equal(compiled.legacyDrafts.worldSelectionDraft.selection.worldId, 'Altis');
  assert.equal(compiled.legacyDrafts.campaignDraft.revision, 0);
  assert.deepEqual(compiled.delivery, { status: 'not-delivered', gate: 'user-runtime-acceptance-required' });
  assert.deepEqual(compiled.ownership, sd.OWNERSHIP);
});
