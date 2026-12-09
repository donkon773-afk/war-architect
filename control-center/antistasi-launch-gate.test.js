'use strict';

// Route/contract tests for the ScenarioDocument v2 launch gate (A19).
// server.js runs in a vm with a fake core, fake child_process (the launch
// helper is a recorded mock) and a fake fs; the gate itself runs for real
// against temp document stores, temp launcher settings, the pinned A3U
// catalogs and a temp map registry. No Arma, Steam, bridge, network or PBO
// build is started.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const cp = require('node:child_process');
const { EventEmitter } = require('node:events');
const sd = require('./antistasi-scenario-document');
const gateModule = require('./antistasi-launch-gate');
const mapManifest = require('./antistasi-map-compat-manifest');
const { createStore } = require('./antistasi-scenario-document-store');
const campaignReader = require('./antistasi-campaign-source-catalog');
const worldReader = require('./antistasi-campaign-catalog');

const SOURCE = { mod: 'Antistasi Ultimate', version: '12.0.3', gitTag: 'v12.0.3', gitCommit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' };
const A3U_REF = { workshopId: '3020755032', modName: 'Antistasi Ultimate', requiredPbos: ['maps.pbo', 'core.pbo'] };
const ARMA = 'H:\\A3';
const SETTINGS_MODS = [`${ARMA}\\!Workshop\\@CBA_A3`, `${ARMA}\\!Workshop\\@Antistasi Ultimate - Mod`, `${ARMA}\\@NeroAI_Antistasi`, `${ARMA}\\!Workshop\\@ace`];
const CURATOR = 'C:\\WA\\dist\\curator-candidates\\@NeroAI_Curator_test';
const EXTRAS = ['@NeroAI_Flight', '@NeroAI_Curator_test', '@ace'];
const NODES = [{ id: 'node-1', label: 'Узел 1', baseUrl: 'http://127.0.0.1:1/v1' }, { id: 'node-2', label: 'Узел 2', baseUrl: 'http://127.0.0.1:2/v1' }];

let catalogs;
async function loadCatalogs() {
  if (!catalogs) {
    const [campaign, world] = await Promise.all([campaignReader.loadCampaignCatalog(), worldReader.loadCatalog()]);
    assert.equal(campaign.ready, true, campaign.message); assert.equal(world.ready, true, world.message);
    catalogs = { campaign, world };
  }
  return catalogs;
}
function tempDir(t, prefix) { const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix)); t.after(() => fs.rmSync(dir, { recursive: true, force: true })); return dir; }
function registry(worldCatalog) {
  const worlds = [
    ...worldCatalog.worlds.map(w => ({ worldId: w.worldId, terrainId: w.worldId, missionClass: w.missionClass, supportMode: 'native-a3u', requiredMods: [{ ...A3U_REF }], sourceEvidence: { sourcePaths: [`A3A/addons/maps/${w.missionClass}.${w.worldId}/mission.sqm`], sourceCommit: SOURCE.gitCommit }, mapInfoStatus: 'native-a3u-source-verified', navGridStatus: 'native-a3u-source-verified', reasons: [] })),
    { worldId: 'Farabad', terrainId: 'Farabad', missionClass: null, supportMode: 'blocked', requiredMods: [{ workshopId: '3667101730', modName: 'MDE Walzton Objects', requiredPbos: ['go_map_farabad.pbo'] }], sourceEvidence: { sourcePaths: ['H:/A3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo'], sourceCommit: null }, mapInfoStatus: 'missing', navGridStatus: 'missing', reasons: ['No native Antistasi mission template.'] }
  ];
  return { schemaVersion: 1, source: SOURCE, summary: { totalWorlds: worlds.length, nativeA3uCount: worlds.length - 1, extensionCount: 0, blockedCount: 1, farabadStatus: 'blocked' }, worlds };
}

async function makeDoc({ worldId = 'Altis', mode = 'native', strategy = null, tactical = null, allowed = EXTRAS, title = 'Кампания' } = {}) {
  const { campaign, world } = await loadCatalogs();
  const doc = sd.blank({ title });
  for (const side of sd.SIDES) doc.sides.factionTemplates[side] = campaign.factionTemplates[side].find(t => !t.maps?.length || t.maps.includes('Altis')).key;
  const w = world.worlds.find(x => x.worldId === worldId);
  doc.world = { worldId, missionClass: w ? w.missionClass : null };
  doc.mods.perWorld[worldId] = { requiredMods: [], allowedMods: [...allowed], conflicts: [], unlistedMods: 'block' };
  doc.ai.mode = mode; doc.ai.profiles = { strategy, tactical };
  return doc;
}

// One fixture: temp document store, temp Antistasi root with launcher
// settings, temp map registry, fake core and a recording model probe.
async function fixture(t, { settings = { armaRoot: ARMA, mods: SETTINGS_MODS }, manifest = true, models = node => [{ id: `${node.id}-model` }] } = {}) {
  const docsDir = tempDir(t, 'wa-gate-docs-'), root = tempDir(t, 'wa-gate-root-'), regDir = tempDir(t, 'wa-gate-reg-');
  for (const d of ['tools', 'bridge']) fs.mkdirSync(path.join(root, d));
  fs.writeFileSync(path.join(root, 'tools', 'antistasi-launch.json'), JSON.stringify(settings));
  fs.writeFileSync(path.join(root, 'bridge', 'server.js'), '');
  const regFile = path.join(regDir, 'registry.json');
  if (manifest) fs.writeFileSync(regFile, JSON.stringify(registry((await loadCatalogs()).world)));
  const store = createStore(docsDir, campaignReader.loadCampaignCatalog);
  const probes = [], saves = [], writes = [];
  const state = { nodes: NODES, selected: {}, presets: {}, revision: 7 };
  const core = {
    project: 'C:\\test\\WA', projects: { warlords: 'C:\\test\\WA', antistasi: root },
    read: file => /neroai3\.config\.json$/.test(file) ? { lmStudio: {}, transport: {} } : /warlords-launch\.json$/.test(file) ? { armaRoot: ARMA, mods: [] } : /criteria-missions\.json$/.test(file) ? [] : JSON.parse(fs.readFileSync(file, 'utf8')),
    load: () => state,
    validate: s => { if (!['warlords', 'antistasi'].includes(s?.scenario) || !['single', 'dual', 'native', 'vanilla', 'tactical'].includes(s.mode)) throw new Error('Неизвестный сценарий или режим LLM.'); return { ...s }; },
    saveSelected: (s, name, opts) => { saves.push({ s, opts }); return { revision: 8 }; },
    models: async node => { probes.push(node.id); return models(node); },
    makeConfig: () => ({ lmStudio: {}, transport: {} }),
    atomic: (file, value) => writes.push({ file, value }),
    publicState: () => ({ missionNames: { Australia: 'Native Australia' } })
  };
  const overrides = { core, store, models: core.models, curatorMod: () => CURATOR, readWorkshopIds: () => ({}), loadMapManifest: () => mapManifest.loadMapCompatManifest({ manifestPath: regFile }) };
  return { docsDir, root, regFile, store, core, state, probes, saves, writes, overrides };
}

// server.js in a vm: real launchRoute/prepareAndLaunch, fake core, recorded
// mock launch helper (spawn) and recorded commands (execFile).
function loadServer(f, { gate, onGameCheck } = {}) {
  const runs = [], launches = [], errors = []; let gameChecks = 0;
  const execFile = (c, a, o, cb) => { runs.push({ command: c, args: a }); cb(null, '0', ''); };
  execFile[require('node:util').promisify.custom] = async (command, args) => {
    runs.push({ command, args });
    if (args.some(a => String(a).includes('Get-Process'))) { gameChecks++; await onGameCheck?.(gameChecks); }
    return { stdout: '0', stderr: '' };
  };
  const fakeFs = { ...fs, existsSync: () => true, mkdirSync: () => {}, openSync: () => 3, closeSync: () => {}, readFileSync: () => '', writeFileSync: (file, text) => errors.push({ file, text: String(text) }) };
  const boundGate = gate || { checkAntistasiLaunch: input => gateModule.checkAntistasiLaunch(input, f.overrides), assertGateCurrent: (g, s) => gateModule.assertGateCurrent(g, s, f.overrides), listLaunchDocuments: q => gateModule.listLaunchDocuments(q, f.overrides) };
  const req = name => {
    if (name === './core') return f.core;
    if (name === './antistasi-launch-gate') return boundGate;
    if (name === 'node:fs') return fakeFs;
    if (name === './operation-required-mods') return { resolve: () => { runs.push({ command: 'required-mods', args: [] }); return []; } };
    if (name === './warlords-editor') return { mods: () => ['C:\\test\\army-mod'] };
    if (name === 'node:child_process') return { execFile, spawn: (command, args) => { launches.push({ command, args }); const child = new EventEmitter(); child.kill = () => {}; queueMicrotask(() => child.emit('exit', 0)); return child; } };
    return require(name);
  };
  req.main = null;
  const mod = { exports: {} };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, 'server.js'), 'utf8'), { require: req, module: mod, __dirname, process, console, Buffer, URL, setTimeout, clearTimeout, queueMicrotask }, { filename: 'server.js' });
  return { server: mod.exports, runs, launches, errors, gameChecks: () => gameChecks };
}
const json = value => JSON.parse(JSON.stringify(value));
const request = f => f.writes.find(w => w.file.endsWith('launch-request.json'))?.value;
const packs = runs => runs.filter(r => r.args.includes('-OutputPbo'));
const base = { scenario: 'antistasi', map: 'Australia', mode: 'single', primaryNode: 'node-2', primaryModel: 'client-model', secondaryNode: 'node-2', secondaryModel: 'client-model-2', temperature: 0.5, maxTokens: 700, profile: 'donko', ace: true, dev: true, parameters: {}, army: {} };

async function assertBlocked(t, { setup, data, code, status = 409 }) {
  const f = await fixture(t, setup?.fixture || {});
  const ref = setup?.doc ? await setup.doc(f) : null;
  const s = loadServer(f);
  const r = await s.server.launchRoute(typeof data === 'function' ? data(ref) : data);
  assert.equal(r.status, status, JSON.stringify(r.body)); assert.equal(r.body.code, code, r.body.error);
  assert.equal(r.completion, undefined, 'no launch job was started');
  assert.equal(f.saves.length, 0, `${code}: saveSelected must not run`);
  assert.equal(f.writes.length, 0, `${code}: nothing written (config, request)`);
  assert.equal(s.launches.length, 0, `${code}: helper must not be reached`);
  assert.equal(packs(s.runs).length, 0, `${code}: no PBO build`);
  return { f, s, r };
}
async function savedRef(f, options) { const doc = await f.store.save(await makeDoc(options)); return { id: doc.id, revision: doc.revision }; }

test('every gate blocker stops /api/launch before saveSelected, prepareAndLaunch, PBO build and helper', async t => {
  const one = { mode: 'one-llm', strategy: { nodeId: 'node-1', model: 'node-1-model' } };
  const cases = [
    { name: 'no document chosen', data: { selected: base, revision: 7 }, code: 'SCENARIO_DOCUMENT_REQUIRED' },
    { name: 'client-supplied document JSON in ref', setup: { doc: f => savedRef(f) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: { ...ref, document: sd.blank() } }), code: 'SCENARIO_DOCUMENT_REF_INVALID', status: 400 },
    { name: 'document JSON beside the ref is ignored, missing ref still blocks', data: { selected: base, revision: 7, document: sd.blank() }, code: 'SCENARIO_DOCUMENT_REQUIRED' },
    { name: 'unsaved revision 0', data: { selected: base, revision: 7, scenarioDocument: { id: sd.blank().id, revision: 0 } }, code: 'SCENARIO_DOCUMENT_REF_INVALID', status: 400 },
    { name: 'unknown id', data: { selected: base, revision: 7, scenarioDocument: { id: '0b3f8c1e-1d2a-4c3b-9a8e-123456789abc', revision: 1 } }, code: 'SCENARIO_DOCUMENT_NOT_FOUND' },
    { name: 'stale revision', setup: { doc: async f => { const ref = await savedRef(f); await f.store.save(f.store.get(ref.id)); return ref; } }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_DOCUMENT_STALE' },
    { name: 'map registry missing', setup: { fixture: { manifest: false }, doc: f => savedRef(f) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'blocked world (Farabad)', setup: { doc: f => savedRef(f, { worldId: 'Farabad' }) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'mod lock: launcher extras not allowed for the world', setup: { doc: f => savedRef(f, { allowed: [] }) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'mod lock: required CBA missing from the launcher', setup: { fixture: { settings: { armaRoot: ARMA, mods: SETTINGS_MODS.slice(1) } }, doc: f => savedRef(f) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'launcher settings without armaRoot', setup: { fixture: { settings: { mods: SETTINGS_MODS } }, doc: f => savedRef(f) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'LAUNCHER_SETTINGS_INCOMPLETE' },
    { name: 'unknown node', setup: { doc: f => savedRef(f, { mode: 'one-llm', strategy: { nodeId: 'ghost', model: 'x' } }) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'two-LLM without a tactical profile', setup: { doc: f => savedRef(f, { mode: 'two-llm', strategy: one.strategy }) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' },
    { name: 'model not on the node', setup: { fixture: { models: () => [{ id: 'other' }] }, doc: f => savedRef(f, one) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'AI_MODEL_NOT_ON_NODE' },
    { name: 'endpoint down', setup: { fixture: { models: () => { throw new Error('ECONNREFUSED'); } }, doc: f => savedRef(f, one) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'AI_ENDPOINT_UNAVAILABLE' }
  ];
  for (const c of cases) await t.test(c.name, async t2 => {
    const { r } = await assertBlocked(t2, c);
    if (c.code === 'SCENARIO_PREFLIGHT_BLOCKED') assert(r.body.blockers.length > 0, 'blockers are reported');
  });
  const { r } = await assertBlocked(t, { setup: { doc: f => savedRef(f, { allowed: [] }) }, data: ref => ({ selected: base, revision: 7, scenarioDocument: ref }), code: 'SCENARIO_PREFLIGHT_BLOCKED' });
  assert.deepEqual([...new Set(r.body.blockers.map(b => b.code))], ['MOD_NOT_ALLOWED_FOR_WORLD']);
  assert.deepEqual(r.body.blockers.map(b => b.modId).sort(), ['@ace', '@NeroAI_Curator_test', '@NeroAI_Flight'].sort(), 'the gate compiles against the effective launcher modline, not only the settings file');
});

test('only the exact ready document reaches the mock helper; the request carries its ref and the effective modline', async t => {
  const f = await fixture(t), ref = await savedRef(f, { title: 'Altis native' });
  const s = loadServer(f);
  const r = await s.server.launchRoute({ selected: base, revision: 7, scenarioDocument: ref });
  assert.equal(r.status, 202, JSON.stringify(r.body));
  assert.deepEqual(json(r.body.scenarioDocument), { id: ref.id, revision: ref.revision, title: 'Altis native', worldId: 'Altis', aiMode: 'native' });
  await r.completion;
  assert.equal(s.errors.length, 0, s.errors.map(e => e.text).join('\n'));
  assert.equal(f.saves.length, 1); assert.equal(f.saves[0].opts.revision, 7);
  assert.equal(s.launches.length, 1, 'helper reached exactly once');
  const req = request(f);
  assert.deepEqual(json(req.scenarioDocument), { id: ref.id, revision: 1, sha256: req.scenarioDocument.sha256, worldId: 'Altis', aiMode: 'native' });
  assert.match(req.scenarioDocument.sha256, /^[a-f0-9]{64}$/);
  assert.deepEqual(json(req.expectedMods), [`${ARMA}\\!Workshop\\@CBA_A3`, `${ARMA}\\!Workshop\\@Antistasi Ultimate - Mod`, `${ARMA}\\!Workshop\\@ace`, CURATOR, `${ARMA}\\!Workshop\\@NeroAI_Flight`]);
  assert.equal(req.antistasiRoot, f.root);
});

test('a document saved again after the choice, during compile or before the helper is cut off', async t => {
  await t.test('newer revision on disk than the chosen one', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f);
    await f.store.save(f.store.get(ref.id));
    const s = loadServer(f), r = await s.server.launchRoute({ selected: base, revision: 7, scenarioDocument: ref });
    assert.equal(r.body.code, 'SCENARIO_DOCUMENT_STALE'); assert.equal(r.body.error.includes('ревизия 1, на диске 2'), true);
    assert.equal(f.saves.length + s.launches.length, 0);
  });
  await t.test('saved while it was being compiled', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f);
    const load = f.overrides.loadMapManifest;
    f.overrides.loadMapManifest = async () => { f.overrides.loadMapManifest = load; await f.store.save(f.store.get(ref.id)); return load(); };
    const s = loadServer(f), r = await s.server.launchRoute({ selected: base, revision: 7, scenarioDocument: ref });
    assert.equal(r.body.code, 'SCENARIO_DOCUMENT_STALE'); assert.equal(f.saves.length + s.launches.length, 0);
  });
  await t.test('saved after the gate but before the helper is written', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f);
    const s = loadServer(f, { onGameCheck: n => { if (n === 2) return f.store.save(f.store.get(ref.id)); } });
    const r = await s.server.launchRoute({ selected: base, revision: 7, scenarioDocument: ref });
    assert.equal(r.status, 202); await r.completion;
    assert.equal(s.launches.length, 0, 'helper not reached'); assert.equal(request(f), undefined, 'no launch request written');
    assert.match(s.errors.at(-1).text, /изменён после проверки/);
  });
  await t.test('map registry changes after the gate but before the helper is written', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f);
    const s = loadServer(f, { onGameCheck: n => { if (n === 2) fs.appendFileSync(f.regFile, '\n'); } });
    const r = await s.server.launchRoute({ selected: base, revision: 7, scenarioDocument: ref });
    assert.equal(r.status, 202); await r.completion;
    assert.equal(s.launches.length, 0, 'helper not reached'); assert.equal(request(f), undefined, 'no launch request written');
    assert.match(s.errors.at(-1).text, /preflight|карта|изменил/i);
  });
});

test('native, one-LLM and two-LLM documents map to their own launch modes and never mix', async t => {
  const one = { strategy: { nodeId: 'node-1', model: 'node-1-model' } }, two = { ...one, tactical: { nodeId: 'node-2', model: 'node-2-model' } };
  await t.test('native: no model probe, no NeroAI addon build, addon removed from the modline', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f, { mode: 'native' });
    const s = loadServer(f), r = await s.server.launchRoute({ selected: { ...base, mode: 'dual' }, revision: 7, scenarioDocument: ref });
    await r.completion;
    assert.deepEqual(f.probes, [], 'native never contacts a model endpoint');
    assert.equal(packs(s.runs).length, 0); assert.equal(s.launches.length, 1);
    assert.equal(f.saves[0].s.mode, 'native'); assert.equal(request(f).mode, 'native');
    assert(!request(f).expectedMods.some(m => /@NeroAI_Antistasi$/i.test(m)));
  });
  await t.test('one-LLM: document node/model win over the form; only the strategy node is probed', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f, { mode: 'one-llm', ...one });
    const s = loadServer(f), r = await s.server.launchRoute({ selected: { ...base, mode: 'dual' }, revision: 7, scenarioDocument: ref });
    await r.completion;
    assert.equal(s.errors.length, 0, s.errors.map(e => e.text).join('\n'));
    const saved = f.saves[0].s;
    assert.equal(saved.mode, 'single'); assert.equal(saved.primaryNode, 'node-1'); assert.equal(saved.primaryModel, 'node-1-model');
    assert.equal(saved.temperature, 0.9); assert.equal(saved.maxTokens, 900);
    assert.deepEqual(f.probes, ['node-1', 'node-1'], 'gate probe + existing launcher check, strategy node only');
    assert(packs(s.runs).some(r2 => r2.args.includes('NeroAI5.pbo')), 'existing NeroAI5 candidate build is kept');
    assert(request(f).expectedMods.includes(`${ARMA}\\@NeroAI_Antistasi`));
    assert.equal(s.launches.length, 1);
  });
  await t.test('two-LLM: both document nodes are probed and mode is dual', async t2 => {
    const f = await fixture(t2), ref = await savedRef(f, { mode: 'two-llm', ...two });
    const s = loadServer(f), r = await s.server.launchRoute({ selected: { ...base, mode: 'single' }, revision: 7, scenarioDocument: ref });
    await r.completion;
    const saved = f.saves[0].s;
    assert.equal(saved.mode, 'dual'); assert.equal(saved.secondaryNode, 'node-2'); assert.equal(saved.secondaryModel, 'node-2-model');
    assert.deepEqual([...f.probes].sort(), ['node-1', 'node-1', 'node-2', 'node-2']);
    assert.equal(s.launches.length, 1);
  });
});

test('Warlords keeps its previous launch path: no gate, client selection saved and launched as is', async t => {
  const f = await fixture(t);
  const forbidden = { checkAntistasiLaunch: () => { throw new Error('gate must not run for Warlords'); }, assertGateCurrent: () => { throw new Error('gate must not run for Warlords'); } };
  const s = loadServer(f, { gate: forbidden });
  const selected = { ...base, scenario: 'warlords', mode: 'single', primaryNode: 'node-1', primaryModel: 'node-1-model', useDesign: false, devMode: { enabled: false, features: {} } };
  const r = await s.server.launchRoute({ selected, revision: 7, scenarioDocument: { id: 'garbage' } });
  assert.equal(r.status, 202); assert.equal(r.body.scenarioDocument, undefined);
  await r.completion;
  assert.equal(s.errors.length, 0, s.errors.map(e => e.text).join('\n'));
  assert.deepEqual(f.saves[0].s, selected);
  assert.equal(s.launches.length, 1);
  const req = request(f);
  assert.equal(req.scenarioDocument, undefined); assert.equal(req.expectedMods, undefined);
  assert.deepEqual(Array.from(req.missionFiles), ['NeroAI_Warlords_Australia_RHS20.australia.pbo']);
});

test('prepareAndLaunch refuses Antistasi without a gate before checking the game or building anything', async t => {
  const f = await fixture(t), s = loadServer(f);
  await assert.rejects(s.server.prepareAndLaunch({ ...base, mode: 'native' }), /без пройденного gate/);
  assert.equal(s.runs.length, 0); assert.equal(s.launches.length, 0); assert.equal(f.writes.length, 0);
});

test('document list shows map, mode, revision and preflight status without probing models', async t => {
  const f = await fixture(t);
  const ready = await savedRef(f, { title: 'Готов', mode: 'one-llm', strategy: { nodeId: 'node-1', model: 'node-1-model' } });
  const blocked = await savedRef(f, { title: 'Фарабад', worldId: 'Farabad' });
  fs.writeFileSync(path.join(f.docsDir, '0b3f8c1e-1d2a-4c3b-9a8e-123456789abc.json'), '{broken');
  const list = await gateModule.listLaunchDocuments({ ace: true }, f.overrides);
  const byId = Object.fromEntries(list.rows.filter(r => r.id).map(r => [r.id, r]));
  assert.deepEqual([byId[ready.id].worldId, byId[ready.id].aiMode, byId[ready.id].launchMode, byId[ready.id].revision, byId[ready.id].status], ['Altis', 'one-llm', 'single', 1, 'ready']);
  assert.equal(byId[blocked.id].status, 'blocked'); assert(byId[blocked.id].blockers.length);
  assert(list.rows.some(r => r.status === 'unreadable'));
  assert.deepEqual(f.probes, [], 'list never contacts a model endpoint');
  assert.match(list.note, /игровая приёмка/);
  const noAce = await gateModule.listLaunchDocuments({ ace: false }, f.overrides);
  assert.equal(noAce.rows.find(r => r.id === ready.id).status, 'ready', 'ACE off removes @ace from the effective modline');
});

test('effective modline mirrors launch.ps1 (curator, flight, NeroAI addon by mode, ACE by checkbox)', () => {
  const settings = { armaRoot: ARMA, mods: [...SETTINGS_MODS, `${ARMA}\\!Workshop\\@NeroAI_Flight`] };
  const llm = gateModule.effectiveModline({ settings, aiMode: 'one-llm', ace: false, curatorMod: CURATOR });
  assert.deepEqual(llm, [SETTINGS_MODS[0], SETTINGS_MODS[1], SETTINGS_MODS[2], `${ARMA}\\!Workshop\\@NeroAI_Flight`, CURATOR]);
  const native = gateModule.effectiveModline({ settings: { armaRoot: ARMA, mods: SETTINGS_MODS.map(m => m.toUpperCase()) }, aiMode: 'native', ace: true, curatorMod: CURATOR });
  assert(!native.some(m => /@neroai_antistasi$/i.test(m)), 'native strips the addon case-insensitively');
  assert.equal(native.filter(m => /@ace$/i.test(m)).length, 1, 'ACE is not added twice');
  assert.throws(() => gateModule.effectiveModline({ settings: { armaRoot: ARMA, mods: [] }, aiMode: 'native', ace: true, curatorMod: '' }), e => e.code === 'LAUNCHER_MODLINE_INCOMPLETE');
});

test('UI sends only { id, revision }, skips the profile pre-save for Antistasi and drops the binding on a new revision', () => {
  const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
  assert(html.includes('scenarioDocument:{id:antistasiDocRef.id,revision:antistasiDocRef.revision}'));
  assert(!/scenarioDocument:\{[^}]*document/.test(html), 'no document JSON is sent to /api/launch');
  assert(html.includes("if(by('scenario').value!=='antistasi')await saveAll();await originalLaunch();"));
  assert(html.includes('if(anti&&!antistasiDocRef)throw new Error('), 'no local path launches Antistasi without a chosen revision');
  assert(html.includes('if(antistasiDocRef&&antistasiDocRef.id===e.data.id&&antistasiDocRef.revision!==e.data.revision)dropAntistasiDocRef('));
  assert(html.includes('if(!cur||cur.revision!==antistasiDocRef.revision)dropAntistasiDocRef('));
  assert(html.includes("if(r.status!=='ready')return message("), 'a blocked document cannot be chosen');
  const editor = fs.readFileSync(path.join(__dirname, 'antistasi-scenario-document-ui.js'), 'utf8');
  assert(editor.includes("notifySaved(doc); await loadList();"));
});

function powershell() {
  return [process.env.NEROAI_PWSH, 'C:/Program Files/PowerShell/7/pwsh.exe', path.join(process.env.USERPROFILE || '', '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')].find(p => p && fs.existsSync(p)) || 'powershell.exe';
}

test('launch.ps1 stops an Antistasi launch whose final modline differs from the gate (Warlords untouched)', t => {
  const source = fs.readFileSync(path.join(__dirname, 'launch.ps1'), 'utf8').replace(/^\uFEFF/, '');
  const start = source.indexOf('# 30.10 (A19) scenario-document-gate'), end = source.indexOf('# end scenario-document-gate');
  assert(start > 0 && end > start);
  assert(start > source.indexOf("if ($vanilla -and -not $request.vanillaLambs)"), 'checked after the final mod list is built');
  assert(end < source.indexOf('Copy-Item -LiteralPath $candidate'), 'checked before any addon copy');
  const block = source.slice(start, end), dir = tempDir(t, 'wa-gate-ps-'), mods = ['H:\\A3\\!Workshop\\@CBA_A3', 'H:\\A3\\@NeroAI_Antistasi'];
  const run = (requestValue, finalMods) => {
    const file = path.join(dir, 'gate.ps1');
    fs.writeFileSync(file, "$ErrorActionPreference='Stop'\n$request=@'\n" + JSON.stringify(requestValue) + "\n'@ | ConvertFrom-Json\n$mods=@(" + finalMods.map(m => "'" + m.replaceAll("'", "''") + "'").join(',') + ")\n" + block + "\n'GATE_OK'\n");
    const r = cp.spawnSync(powershell(), ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', file], { encoding: 'utf8', windowsHide: true, timeout: 60000 });
    return { ok: r.status === 0 && r.stdout.includes('GATE_OK'), out: r.stdout + r.stderr };
  };
  const ref = { id: '0b3f8c1e-1d2a-4c3b-9a8e-123456789abc', revision: 2 };
  assert(run({ scenario: 'antistasi', scenarioDocument: ref, expectedMods: [...mods].reverse().map(m => m.toLowerCase()) }, mods).ok, 'same set passes (order/case-insensitive)');
  const extra = run({ scenario: 'antistasi', scenarioDocument: ref, expectedMods: mods }, [...mods, 'H:\\A3\\!Workshop\\@Other']);
  assert(!extra.ok); assert.match(extra.out, /modline differs/);
  assert(!run({ scenario: 'antistasi', scenarioDocument: ref, expectedMods: mods.slice(0, 1) }, mods).ok);
  assert(!run({ scenario: 'antistasi', expectedMods: mods }, mods).ok, 'no document → no launch');
  assert(!run({ scenario: 'antistasi', scenarioDocument: ref, expectedMods: [] }, mods).ok);
  assert(run({ scenario: 'warlords' }, mods).ok, 'Warlords path is not gated');
});
