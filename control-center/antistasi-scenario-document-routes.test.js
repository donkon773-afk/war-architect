'use strict';

// End-to-end regression for the ScenarioDocument v2 routes server.js
// delegates to (handleRoute). No HTTP server, game or network is started:
// every store, loader and folder is a temp fixture or the read-only catalogs.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const sd = require('./antistasi-scenario-document');
const api = require('./antistasi-scenario-document-api');
const mapManifest = require('./antistasi-map-compat-manifest');
const modLock = require('./antistasi-mod-lock');
const model = require('./antistasi-scenario-document-model');
const { createStore } = require('./antistasi-scenario-document-store');
const campaignReader = require('./antistasi-campaign-source-catalog');
const worldReader = require('./antistasi-campaign-catalog');

const SOURCE = { version: '12.0.3', gitTag: 'v12.0.3', gitCommit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' };
const A3U_REF = { workshopId: '3020755032', modName: 'Antistasi Ultimate', requiredPbos: ['maps.pbo', 'core.pbo'] };
const FARABAD_REF = { workshopId: '3667101730', modName: 'MDE Walzton Objects', requiredPbos: ['go_map_farabad.pbo'] };
const BASE_MODLINE = ['H:/A3/!Workshop/@CBA_A3', 'H:/A3/!Workshop/@Antistasi Ultimate - Mod'];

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
function snapshot(dir) { return fs.existsSync(dir) ? Object.fromEntries(fs.readdirSync(dir).sort().map(n => [n, fs.readFileSync(path.join(dir, n), 'utf8')])) : {}; }

// Registry in the exact shape Antigravity ships (A20): Workshop-only mod refs
// with modName, gitTag/gitCommit, a summary block and Farabad blocked.
function antigravityManifest(worldCatalog, { farabad = {}, summary } = {}) {
  const worlds = [
    ...worldCatalog.worlds.map(w => ({ worldId: w.worldId, terrainId: w.worldId, missionClass: w.missionClass, supportMode: 'native-a3u', requiredMods: [{ ...A3U_REF }], sourceEvidence: { sourcePaths: [`A3A/addons/maps/${w.missionClass}.${w.worldId}/mission.sqm`], sourceCommit: SOURCE.gitCommit }, mapInfoStatus: 'native-a3u-source-verified', navGridStatus: 'native-a3u-source-verified', reasons: [] })),
    { worldId: 'Farabad', terrainId: 'Farabad', missionClass: null, supportMode: 'blocked', requiredMods: [{ ...FARABAD_REF }], sourceEvidence: { sourcePaths: ['H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo'], sourceCommit: null }, mapInfoStatus: 'missing', navGridStatus: 'missing', reasons: ['No native Antistasi mission template.', 'Missing NavGrid road navigation graph (navGrid.sqf).'], ...farabad }
  ];
  return { schemaVersion: 1, source: { mod: 'Antistasi Ultimate', ...SOURCE }, summary: summary || { totalWorlds: worlds.length, nativeA3uCount: worlds.length - 1, extensionCount: 0, blockedCount: 1, farabadStatus: 'blocked' }, worlds };
}
function writeManifest(dir, value, name = 'war-architect-map-compat-v1.json') { const file = path.join(dir, name); fs.writeFileSync(file, typeof value === 'string' ? value : JSON.stringify(value)); return () => mapManifest.loadMapCompatManifest({ manifestPath: file }); }

function fixture(t, { manifest = null, launcherMods = undefined } = {}) {
  const docs = tempDir(t, 'wa-sd-routes-docs-'), root = tempDir(t, 'wa-sd-routes-root-'), regDir = tempDir(t, 'wa-sd-routes-reg-');
  if (launcherMods !== undefined) { fs.mkdirSync(path.join(root, 'tools')); fs.writeFileSync(path.join(root, 'tools', 'antistasi-launch.json'), JSON.stringify({ mods: launcherMods })); }
  const core = { projects: { antistasi: root }, read: file => JSON.parse(fs.readFileSync(file, 'utf8')), load: () => ({ nodes: [{ id: 'node-1', label: 'Узел', apiKey: 'secret' }], presets: {} }) };
  const overrides = { core, store: createStore(docs, campaignReader.loadCampaignCatalog), loadMapManifest: manifest ? writeManifest(regDir, manifest) : () => ({ ready: false, status: 'manifest-missing', message: 'нет' }), resolveProjectRoot: () => ({ ready: true, root, source: 'test', checked: [] }) };
  const call = (method, pathname, body = null, query = '') => api.handleRoute({ method, pathname, query: new URLSearchParams(query), body }, overrides);
  return { docs, root, regDir, core, overrides, call };
}
async function readyDoc(worldId = 'Altis') {
  const { campaign, world } = await loadCatalogs();
  const doc = sd.blank();
  for (const side of sd.SIDES) doc.sides.factionTemplates[side] = campaign.factionTemplates[side].find(t => !t.maps?.length || t.maps.includes('Altis')).key;
  const w = world.worlds.find(x => x.worldId === worldId);
  doc.world = { worldId, missionClass: w ? w.missionClass : null };
  return doc;
}

test('create → save → list → load → edit → save keeps revisions and writes only the v2 directory', async t => {
  const f = fixture(t);
  const blank = await f.call('GET', '/api/antistasi-scenario-document-blank');
  assert.equal(blank.status, 200); assert.equal(blank.body.revision, 0);
  assert.deepEqual((await f.call('POST', '/api/antistasi-scenario-document-validate', blank.body)).body, { valid: true, stage: 'catalog', issues: [], id: blank.body.id, revision: 0 });
  assert.deepEqual(snapshot(f.docs), {}, 'validate never writes');
  const saved = await f.call('POST', '/api/antistasi-scenario-document', blank.body);
  assert.equal(saved.status, 200, JSON.stringify(saved.body)); assert.equal(saved.body.revision, 1);
  assert.deepEqual(Object.keys(snapshot(f.docs)), [`${blank.body.id}.json`]);
  const list = await f.call('GET', '/api/antistasi-scenario-documents');
  assert.deepEqual(list.body.map(r => [r.id, r.revision, r.aiMode]), [[blank.body.id, 1, 'native']]);
  const loaded = await f.call('GET', '/api/antistasi-scenario-document', null, `id=${blank.body.id}`);
  assert.equal(loaded.status, 200); assert.deepEqual(loaded.body, saved.body);
  const { campaign } = await loadCatalogs(), p = campaign.campaignParams[0];
  const edited = structuredClone(loaded.body); edited.title = 'Кампания Altis'; edited.a3uParams[p.key] = p.values.find(v => !Object.is(v, p.defaultValue));
  edited.world = { worldId: 'Altis', missionClass: 'Antistasi_Altis' }; edited.mods.perWorld.Altis = { requiredMods: ['@RHSUSAF'], allowedMods: ['@ace'], conflicts: [], unlistedMods: 'block' };
  const second = await f.call('POST', '/api/antistasi-scenario-document', edited);
  assert.equal(second.status, 200, JSON.stringify(second.body)); assert.equal(second.body.revision, 2); assert.equal(second.body.title, 'Кампания Altis');
  assert.equal(second.body.createdAt, saved.body.createdAt);
  assert.deepEqual((await f.call('GET', '/api/antistasi-scenario-document', null, `id=${blank.body.id}`)).body.mods.perWorld.Altis.requiredMods, ['@RHSUSAF']);
});

test('stale or forged revisions are rejected with 409 and leave the saved file untouched', async t => {
  const f = fixture(t);
  const first = (await f.call('POST', '/api/antistasi-scenario-document', sd.blank())).body;
  const stale = structuredClone(first);
  const newer = (await f.call('POST', '/api/antistasi-scenario-document', { ...structuredClone(first), title: 'Окно 1' })).body;
  const before = snapshot(f.docs);
  const conflict = await f.call('POST', '/api/antistasi-scenario-document', { ...stale, title: 'Окно 2' });
  assert.equal(conflict.status, 409); assert.match(conflict.body.error, /другом окне/);
  assert.deepEqual(snapshot(f.docs), before);
  assert.equal(newer.revision, 2);
  const forged = await f.call('POST', '/api/antistasi-scenario-document', { ...sd.blank(), revision: 5 });
  assert.equal(forged.status, 409); assert.match(forged.body.error, /revision 0/);
});

test('invalid documents are reported by validate and refused by save without touching disk', async t => {
  const f = fixture(t);
  const { campaign } = await loadCatalogs();
  const unknownField = { ...sd.blank(), surprise: true };
  const v1 = (await f.call('POST', '/api/antistasi-scenario-document-validate', unknownField)).body;
  assert.equal(v1.valid, false); assert.equal(v1.stage, 'structure');
  assert.equal((await f.call('POST', '/api/antistasi-scenario-document', unknownField)).status, 400);
  const badParam = sd.blank(); badParam.a3uParams[campaign.campaignParams[0].key] = 987654; badParam.sides.factionTemplates.Occ = 'NoSuchFaction';
  const v2 = (await f.call('POST', '/api/antistasi-scenario-document-validate', badParam)).body;
  assert.equal(v2.valid, false); assert.equal(v2.stage, 'catalog');
  assert.deepEqual(v2.issues.map(i => i.code).sort(), ['FACTION_TEMPLATE_UNKNOWN', 'PARAM_VALUE_INVALID']);
  const refused = await f.call('POST', '/api/antistasi-scenario-document', badParam);
  assert.equal(refused.status, 422); assert.deepEqual(refused.body.issues.map(i => i.code).sort(), ['FACTION_TEMPLATE_UNKNOWN', 'PARAM_VALUE_INVALID']);
  for (const bad of [null, [], 'text', { ...sd.blank(), ownership: { a3u: 'nobody' } }, { ...sd.blank(), extensions: { ...sd.blank().extensions, radar: { status: 'live', actuator: 'enabled', planned: true, notes: '', entries: [] } } }]) {
    assert.equal((await f.call('POST', '/api/antistasi-scenario-document', bad)).status, 400, JSON.stringify(bad)?.slice(0, 80));
    assert.equal((await f.call('POST', '/api/antistasi-scenario-document-validate', bad)).body.valid, false);
  }
  assert.deepEqual(snapshot(f.docs), {});
  assert.equal((await f.call('GET', '/api/antistasi-scenario-document', null, 'id=../../profiles')).status, 400);
  assert.equal((await f.call('GET', '/api/antistasi-scenario-document', null, `id=${sd.blank().id}`)).status, 404);
  assert.equal((await f.call('POST', '/api/antistasi-scenario-document-compile', { nope: true })).status, 400);
  assert.equal(await f.call('PUT', '/api/antistasi-scenario-document', {}), null);
  assert.equal(await f.call('GET', '/api/antistasi-plan'), null, 'routes it does not own fall through');
});

test('a corrupted file on disk is listed as a storage error and never rewritten', async t => {
  const f = fixture(t);
  const good = (await f.call('POST', '/api/antistasi-scenario-document', sd.blank())).body;
  const brokenId = sd.blank().id, brokenFile = path.join(f.docs, `${brokenId}.json`);
  fs.writeFileSync(brokenFile, '{ user data that must survive');
  const list = (await f.call('GET', '/api/antistasi-scenario-documents')).body;
  assert.deepEqual(list.map(r => r.kind === 'storage-error' ? r.code : r.id), [good.id, 'INVALID_JSON']);
  assert.equal((await f.call('GET', '/api/antistasi-scenario-document', null, `id=${brokenId}`)).status, 400);
  assert.equal((await f.call('POST', '/api/antistasi-scenario-document', { ...sd.blank(), id: brokenId })).status, 400);
  assert.equal(fs.readFileSync(brokenFile, 'utf8'), '{ user data that must survive');
});

test('project path route reports the verified folder, its modline and a stale-panel restart hint', async t => {
  const f = fixture(t, { launcherMods: [...BASE_MODLINE, 'H:/A3/!Workshop/@ace'] });
  const ok = (await f.call('GET', '/api/antistasi-project-path')).body;
  assert.equal(ok.ready, true); assert.equal(ok.root, f.root); assert.equal(ok.restartRequired, false); assert.equal(ok.launcherModCount, 3);
  f.overrides.resolveProjectRoot = () => ({ ready: true, root: path.join(f.root, 'moved'), source: 'env:WA_NEROAI_ANTISTASI_ROOT', checked: [] });
  const moved = (await f.call('GET', '/api/antistasi-project-path')).body;
  assert.equal(moved.restartRequired, true); assert.equal(moved.launcherModCount, null); assert.match(model.projectPathText(moved), /перезапустите панель/);
  f.overrides.resolveProjectRoot = () => require('./antistasi-project-path').resolveAntistasiRoot({ candidates: [{ root: path.join(f.root, 'absent'), source: 'legacy-sibling' }] });
  const none = (await f.call('GET', '/api/antistasi-project-path')).body;
  assert.equal(none.ready, false); assert.equal(none.status, 'antistasi-root-not-found');
  assert.deepEqual(none.checked[0].missing, [path.join('bridge', 'server.js'), path.join('tools', 'antistasi-launch.json'), 'AGENTS.md']);
});

test('compile uses the launcher modline of the resolved folder and fails closed without it', async t => {
  const { world } = await loadCatalogs();
  const doc = await readyDoc();
  const withList = fixture(t, { manifest: antigravityManifest(world), launcherMods: BASE_MODLINE });
  const r = (await withList.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, useLauncherModline: true })).body;
  assert.equal(r.status, 'ready', JSON.stringify(r.blockers)); assert.equal(r.modPreflight.modlineSource, 'launcher');
  assert.equal(r.mapManifest.status, 'ready');
  const noList = fixture(t, { manifest: antigravityManifest(world) });
  const blocked = (await noList.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, useLauncherModline: true })).body;
  assert.equal(blocked.modPreflight.modlineSource, 'launcher-missing'); assert(blocked.blockers.some(b => b.code === 'MODLINE_NOT_PROVIDED'));
  const none = (await noList.call('POST', '/api/antistasi-scenario-document-compile', { document: doc })).body;
  assert.equal(none.modPreflight.modlineSource, 'none'); assert.equal(none.status, 'blocked');
});

test('Workshop-only registry refs resolve to the pinned baseline folder instead of a false missing mod', async t => {
  const { world } = await loadCatalogs();
  const m = mapManifest.validateMapCompatManifest(antigravityManifest(world));
  const altis = m.worlds.find(w => w.worldId === 'Altis');
  assert.deepEqual(altis.requiredMods, [{ id: '3020755032', workshopId: '3020755032', name: 'Antistasi Ultimate' }], 'id falls back to workshopId, name to modName');
  const lock = modLock.buildModLock({ worldId: 'Altis', manifestWorld: altis, aiMode: 'native' });
  assert.deepEqual(lock.requiredMods, ['@Antistasi Ultimate - Mod', '@CBA_A3']);
  assert.deepEqual(lock.manifestRequiredMods, ['@Antistasi Ultimate - Mod']);
  assert.deepEqual(lock.requirements.find(r => r.id === '@Antistasi Ultimate - Mod').sources, ['baseline', 'manifest']);
  assert.equal(modLock.preflightModLock(lock, BASE_MODLINE).status, 'pass');
  const steamContent = modLock.preflightModLock(lock, ['C:/Steam/steamapps/workshop/content/107410/450814997', 'C:/Steam/steamapps/workshop/content/107410/3020755032']);
  assert.equal(steamContent.status, 'pass', JSON.stringify(steamContent.blockers));
  assert.deepEqual(steamContent.requirementMatches.map(x => x.by), ['alias', 'alias']);
  const missing = modLock.preflightModLock(lock, ['H:/A3/!Workshop/@CBA_A3']);
  assert.deepEqual(missing.blockers, [{ code: 'MOD_REQUIRED_MISSING', modId: '@Antistasi Ultimate - Mod', worldId: 'Altis', workshopId: '3020755032', name: 'Antistasi Ultimate' }]);
  assert.throws(() => mapManifest.validateMapCompatManifest({ ...antigravityManifest(world), worlds: [{ ...antigravityManifest(world).worlds[0], requiredMods: [{ workshopId: null, modName: 'x' }] }] }), /идентификатор мода/);
  assert.throws(() => mapManifest.validateMapCompatManifest({ ...antigravityManifest(world), worlds: [{ ...antigravityManifest(world).worlds[0], requiredMods: [{ workshopId: '12ab' }] }] }), /Workshop ID/);
});

test('Farabad stays blocked with its reasons; its terrain mod matches by evidence folder or meta.cpp Workshop ID', async t => {
  const { world } = await loadCatalogs();
  const f = fixture(t, { manifest: antigravityManifest(world) });
  const compat = (await f.call('GET', '/api/antistasi-map-compat')).body;
  const far = compat.options.find(o => o.worldId === 'Farabad');
  assert.equal(far.status, 'blocked'); assert.equal(far.launchable, false); assert.deepEqual(far.blockers, ['MAP_BLOCKED_BY_MANIFEST']);
  assert.equal(far.mapInfoStatus, 'missing'); assert.equal(far.navGridStatus, 'missing');
  assert.equal(far.requiredModRefs[0].folder, '@Walzton, USA Objects');
  assert.deepEqual(compat.coverage.extraWorlds, [{ worldId: 'Farabad', supportMode: 'blocked' }]);
  const doc = await readyDoc('Farabad');
  const byFolder = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: [...BASE_MODLINE, 'H:/A3/!Workshop/@Walzton, USA Objects'] })).body;
  assert.equal(byFolder.status, 'blocked'); assert.equal(byFolder.world.launchable, false);
  assert.deepEqual(byFolder.blockers.find(b => b.code === 'MAP_BLOCKED_BY_MANIFEST').reasons, ['No native Antistasi mission template.', 'Missing NavGrid road navigation graph (navGrid.sqf).']);
  assert(!byFolder.blockers.some(b => b.code.startsWith('MOD_')), JSON.stringify(byFolder.blockers));
  assert.equal(byFolder.legacyDrafts, null, 'no A3U v1 drafts for a blocked world');
  const renamed = [...BASE_MODLINE, 'H:/A3/!Workshop/@Farabad Terrain'];
  const unresolved = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: renamed })).body;
  assert.deepEqual(unresolved.blockers.filter(b => b.code.startsWith('MOD_')).map(b => [b.code, b.modId, b.workshopId]), [['MOD_REQUIRED_MISSING', '@Walzton, USA Objects', '3667101730'], ['MOD_NOT_ALLOWED_FOR_WORLD', '@Farabad Terrain', undefined]]);
  f.overrides.readWorkshopIds = list => { assert.deepEqual(list, renamed); return { '@farabad terrain': '3667101730' }; };
  const byMeta = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: renamed })).body;
  assert(!byMeta.blockers.some(b => b.code.startsWith('MOD_')), JSON.stringify(byMeta.blockers));
  assert.deepEqual(byMeta.modPreflight.requirementMatches.find(x => x.required === '@Walzton, USA Objects'), { required: '@Walzton, USA Objects', matchedMod: '@Farabad Terrain', by: 'workshopId' });
  for (const promoted of [{ supportMode: 'native-a3u', missionClass: 'Antistasi_Farabad' }, { supportMode: 'war-architect-extension', missionClass: 'WA_Farabad' }]) {
    const g = fixture(t, { manifest: antigravityManifest(world, { farabad: promoted }) });
    const o = (await g.call('GET', '/api/antistasi-map-compat')).body.options.find(x => x.worldId === 'Farabad');
    assert.notEqual(o.status, 'native-ready'); assert.equal(o.launchable, false);
  }
});

test('readWorkshopIds reads publishedid from meta.cpp of absolute modline folders only', t => {
  const dir = tempDir(t, 'wa-sd-meta-');
  const a = path.join(dir, '@Farabad Terrain'), b = path.join(dir, '@NoMeta'), c = path.join(dir, '@Huge');
  for (const d of [a, b, c]) fs.mkdirSync(d);
  fs.writeFileSync(path.join(a, 'meta.cpp'), 'protocol = 1;\r\npublishedid = 3667101730;\r\nname = "MDE Walzton Objects";\r\n');
  fs.writeFileSync(path.join(c, 'meta.cpp'), 'publishedid = 1111;' + ' '.repeat(70000));
  assert.deepEqual(api.readWorkshopIds([a, b, c, '@relative', 42, null]), { '@farabad terrain': '3667101730' });
  assert.deepEqual(api.readWorkshopIds(null), {});
});

test('per-world conflicts block the exact pair; a policy that requires both sides of a conflict is refused', async t => {
  const { world } = await loadCatalogs();
  const f = fixture(t, { manifest: antigravityManifest(world) });
  const doc = await readyDoc();
  doc.mods.perWorld.Altis = { requiredMods: [], allowedMods: ['@ace', '@Suppress'], conflicts: [{ a: '@ace', b: '@Suppress', reason: 'дублируют подавление' }], unlistedMods: 'block' };
  doc.mods.perWorld.Tanoa = { requiredMods: ['@OnlyTanoa'], allowedMods: [], conflicts: [], unlistedMods: 'block' };
  const r = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: [...BASE_MODLINE, '@ace', '@Suppress'] })).body;
  assert.deepEqual(r.blockers.filter(b => b.code.startsWith('MOD_')), [{ code: 'MOD_CONFLICT', modIds: ['@ace', '@Suppress'], reason: 'дублируют подавление', worldId: 'Altis' }]);
  assert(!r.modLock.requiredMods.includes('@OnlyTanoa'));
  doc.mods.perWorld.Altis.requiredMods = ['@ace', '@Suppress'];
  const contradictory = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: [...BASE_MODLINE, '@ace', '@Suppress'] })).body;
  assert(contradictory.blockers.some(b => b.code === 'MOD_POLICY_REQUIRES_CONFLICTING_PAIR'));
  doc.ai.mode = 'native';
  const second = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: { ...doc, mods: { perWorld: {} } }, modline: [...BASE_MODLINE, 'H:/A3/@NeroAI_Antistasi'] })).body;
  assert.deepEqual(second.blockers.filter(b => b.code.startsWith('MOD_')).map(b => b.code), ['MOD_SECOND_AI_CONTROLLER']);
});

test('missing, unreadable-JSON, foreign or malformed registries fail closed but keep the document editable', async t => {
  const { world } = await loadCatalogs();
  const good = antigravityManifest(world);
  const cases = [
    ['missing', null, 'manifest-missing'],
    ['broken JSON', '{ "schemaVersion": 1, ', 'manifest-invalid-json'],
    ['schema 2', { ...good, schemaVersion: 2 }, 'manifest-invalid'],
    ['foreign source', { ...good, source: { ...good.source, gitCommit: 'b'.repeat(40) } }, 'manifest-invalid'],
    ['duplicate world', { ...good, worlds: [...good.worlds, { ...good.worlds[0], worldId: good.worlds[0].worldId.toUpperCase() }] }, 'manifest-invalid'],
    ['blocked without reason', { ...good, worlds: good.worlds.map(w => w.worldId === 'Farabad' ? { ...w, reasons: [] } : w) }, 'manifest-invalid']
  ];
  const doc = await readyDoc();
  for (const [label, content, expected] of cases) {
    const regDir = tempDir(t, 'wa-sd-badreg-');
    const loader = content === null ? () => mapManifest.loadMapCompatManifest({ manifestPath: path.join(regDir, 'absent.json') }) : writeManifest(regDir, content);
    const f = fixture(t); f.overrides.loadMapManifest = loader;
    const compat = (await f.call('GET', '/api/antistasi-map-compat')).body;
    assert.equal(compat.manifest.ready, false, label); assert.equal(compat.manifest.status, expected, label);
    assert.deepEqual(compat.options, [], label); assert.equal(compat.coverage.status, 'unavailable', label);
    assert.match(model.manifestSummary(compat), /недоступен .*заблокированы/, label);
    const compiled = (await f.call('POST', '/api/antistasi-scenario-document-compile', { document: doc, modline: BASE_MODLINE })).body;
    assert.equal(compiled.status, 'blocked', label);
    assert.deepEqual(compiled.blockers.find(b => b.code === 'MAP_MANIFEST_UNAVAILABLE'), { code: 'MAP_MANIFEST_UNAVAILABLE', status: expected }, label);
    const saved = await f.call('POST', '/api/antistasi-scenario-document', doc);
    assert.equal(saved.status, 200, label); assert.equal(saved.body.world.worldId, 'Altis', `${label}: selection is kept`);
  }
  const stale = (await fixture(t, { manifest: { ...good, summary: { ...good.summary, totalWorlds: 999 } } }).call('GET', '/api/antistasi-map-compat')).body;
  assert.equal(stale.manifest.ready, true);
  assert.deepEqual(stale.manifest.warnings, [{ code: 'MANIFEST_SUMMARY_MISMATCH', field: 'totalWorlds', declared: 999, actual: good.worlds.length }]);
});

test('the live Antigravity registry (read-only) yields one distinct status per world and no false baseline blocker', async t => {
  const { world } = await loadCatalogs();
  const manifest = mapManifest.loadMapCompatManifest();
  if (!manifest.ready) {
    assert(['manifest-missing', 'manifest-invalid-json', 'manifest-invalid', 'manifest-read-error'].includes(manifest.status), manifest.status);
    t.diagnostic(`registry not ready: ${manifest.status} — ${manifest.message}`);
    return;
  }
  const options = mapManifest.mapOptions(manifest, world);
  assert.equal(options.length, manifest.worlds.length);
  for (const o of options) {
    assert(model.STATUS_ORDER.includes(o.status), `${o.worldId}: ${o.status}`);
    assert.equal(o.status === 'native-ready', o.launchable, `${o.worldId}: launchable only when native-ready`);
    if (o.status === 'native-ready') {
      const lock = modLock.buildModLock({ worldId: o.worldId, manifestWorld: manifest.worlds.find(w => w.worldId === o.worldId), aiMode: 'native' });
      const unknown = lock.requirements.filter(r => r.sources.includes('manifest') && !r.sources.includes('baseline'));
      const pf = modLock.preflightModLock(lock, [...BASE_MODLINE, ...unknown.map(r => r.id)]);
      assert.equal(pf.status, 'pass', `${o.worldId}: ${JSON.stringify(pf.blockers)}`);
    }
  }
  const far = options.find(o => o.worldId.toLowerCase() === 'farabad');
  if (far) { assert.notEqual(far.status, 'native-ready'); assert.equal(far.launchable, false); if (far.status === 'blocked') assert(far.reasons.length > 0); }
  const coverage = mapManifest.manifestCoverage(manifest, world);
  t.diagnostic(`registry ${manifest.sha256.slice(0, 12)}: ${JSON.stringify(model.statusCounts(options))}, coverage ${coverage.status}`);
});
