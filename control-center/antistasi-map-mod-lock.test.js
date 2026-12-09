'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const mapManifest = require('./antistasi-map-compat-manifest');
const modLock = require('./antistasi-mod-lock');
const sd = require('./antistasi-scenario-document');
const api = require('./antistasi-scenario-document-api');
const worldReader = require('./antistasi-campaign-catalog');

const SOURCE = { version: '12.0.3', tag: 'v12.0.3', commit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' };
let worldCatalog;
async function pinned() { if (!worldCatalog) { worldCatalog = await worldReader.loadCatalog(); assert.equal(worldCatalog.ready, true, worldCatalog.message); } return worldCatalog; }
function nativeRows(catalog) { return catalog.worlds.map(w => ({ worldId: w.worldId, terrainId: w.worldId.toLowerCase(), missionClass: w.missionClass, supportMode: 'native-a3u', requiredMods: [], sourceEvidence: { pinned: true }, reasons: [] })); }
const farabad = { worldId: 'Farabad', terrainId: 'farabad', missionClass: 'WA_Antistasi_Farabad', supportMode: 'war-architect-extension', requiredMods: [{ id: '@Farabad', workshopId: '1234567890' }], sourceEvidence: { terrain: 'unverified' }, reasons: ['Custom terrain; extension mission not built.'] };
function load(manifest) { return mapManifest.validateMapCompatManifest(manifest, { sha256: 'e'.repeat(64) }); }

test('missing, malformed or foreign-source manifests fail closed', () => {
  const missing = mapManifest.loadMapCompatManifest({ manifestPath: path.join(os.tmpdir(), `absent-${process.pid}-${Date.now()}.json`) });
  assert.equal(missing.ready, false); assert.equal(missing.status, 'manifest-missing');
  assert.equal(mapManifest.resolveWorld(missing, null, 'Altis').blockers[0].code, 'MAP_MANIFEST_UNAVAILABLE');
  const base = { schemaVersion: 1, source: SOURCE, worlds: [farabad] };
  assert.throws(() => load({ ...base, schemaVersion: 2 }), /schemaVersion=1/);
  assert.throws(() => load({ ...base, source: { ...SOURCE, tag: 'v12.0.4' } }), /не совпадает/);
  assert.throws(() => load({ ...base, worlds: [] }), /пуст/);
  assert.throws(() => load({ ...base, worlds: [farabad, { ...farabad }] }), /повторяется/);
  assert.throws(() => load({ ...base, worlds: [{ ...farabad, supportMode: 'native' }] }), /supportMode/);
  assert.throws(() => load({ ...base, worlds: [{ ...farabad, supportMode: 'blocked', reasons: [] }] }), /причину/);
  assert.throws(() => load({ ...base, worlds: [{ ...farabad, sourceEvidence: null }] }), /sourceEvidence/);
  assert.throws(() => load({ ...base, worlds: [{ ...farabad, requiredMods: ['bad;mod'] }] }), /идентификатор мода/);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-map-manifest-'));
  try {
    fs.writeFileSync(path.join(dir, 'm.json'), '{ broken');
    assert.equal(mapManifest.loadMapCompatManifest({ manifestPath: path.join(dir, 'm.json') }).status, 'manifest-invalid-json');
    fs.writeFileSync(path.join(dir, 'm.json'), JSON.stringify(base));
    const ok = mapManifest.loadMapCompatManifest({ manifestPath: path.join(dir, 'm.json') });
    assert.equal(ok.ready, true); assert.match(ok.sha256, /^[a-f0-9]{64}$/);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('manifest coverage covers every pinned native world plus Farabad, without a hardcoded count', async () => {
  const catalog = await pinned();
  assert(!catalog.worlds.some(w => /farabad/i.test(w.worldId)), 'Farabad is not a native A3U v12.0.3 world');
  const full = load({ schemaVersion: 1, source: SOURCE, worlds: [...nativeRows(catalog), farabad] });
  const coverage = mapManifest.manifestCoverage(full, catalog);
  assert.equal(coverage.status, 'complete');
  assert.equal(coverage.manifestWorlds, catalog.worlds.length + 1);
  assert.equal(coverage.counts['native-a3u'], catalog.worlds.length);
  assert.deepEqual(coverage.extraWorlds, [{ worldId: 'Farabad', supportMode: 'war-architect-extension' }]);
  const options = mapManifest.mapOptions(full, catalog);
  assert.equal(options.length, full.worlds.length, 'UI offers every manifest world');
  assert.equal(options.filter(o => o.launchable).length, catalog.worlds.length);
  const f = options.find(o => o.worldId === 'Farabad');
  assert.equal(f.launchable, false); assert.deepEqual(f.blockers, ['MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED']); assert.deepEqual(f.requiredMods, ['@Farabad']);

  const dropped = catalog.worlds[Math.floor(catalog.worlds.length / 2)].worldId;
  const partial = mapManifest.manifestCoverage(load({ schemaVersion: 1, source: SOURCE, worlds: [...nativeRows(catalog).filter(w => w.worldId !== dropped), farabad] }), catalog);
  assert.equal(partial.status, 'incomplete'); assert.deepEqual(partial.missingPinnedWorlds, [dropped]);
});

test('a manifest cannot promote Farabad or a mismatched mission class to native A3U', async () => {
  const catalog = await pinned();
  const rows = nativeRows(catalog); rows[0] = { ...rows[0], missionClass: 'Forged_Class' };
  const m = load({ schemaVersion: 1, source: SOURCE, worlds: [...rows, { ...farabad, supportMode: 'native-a3u' }] });
  assert.equal(mapManifest.resolveWorld(m, catalog, 'Farabad').blockers[0].code, 'NATIVE_WORLD_NOT_IN_PINNED_CATALOG');
  assert.equal(mapManifest.resolveWorld(m, catalog, rows[0].worldId).blockers[0].code, 'NATIVE_MISSION_CLASS_MISMATCH');
  const coverage = mapManifest.manifestCoverage(m, catalog);
  assert.equal(coverage.status, 'incomplete');
  assert.deepEqual(coverage.downgradedNative.map(d => d.worldId).sort(), ['Farabad', rows[0].worldId].sort());
  const blocked = load({ schemaVersion: 1, source: SOURCE, worlds: [{ ...farabad, supportMode: 'blocked', missionClass: null }] });
  assert.deepEqual(mapManifest.resolveWorld(blocked, catalog, 'Farabad').blockers[0].reasons, farabad.reasons);
});

test('map compat API reports manifest status, coverage and options from injected loaders', async () => {
  const catalog = await pinned();
  const missing = await api.mapCompat({ loadMapManifest: () => ({ ready: false, status: 'manifest-missing', message: 'нет' }), loadWorldCatalog: async () => catalog });
  assert.equal(missing.manifest.status, 'manifest-missing'); assert.deepEqual(missing.options, []); assert.equal(missing.coverage.status, 'unavailable');
  const m = load({ schemaVersion: 1, source: SOURCE, worlds: [...nativeRows(catalog), farabad] });
  const ready = await api.mapCompat({ loadMapManifest: () => m, loadWorldCatalog: async () => catalog });
  assert.equal(ready.coverage.status, 'complete'); assert.equal(ready.options.length, m.worlds.length);
});

test('per-world mod lock blocks missing, conflicting and unlisted mods with exact codes', () => {
  const policy = { requiredMods: ['@RHSUSAF'], allowedMods: ['@ace', '@Suppress'], conflicts: [{ a: '@ace', b: '@Suppress', reason: 'дублируют подавление' }], unlistedMods: 'block' };
  const lock = modLock.buildModLock({ worldId: 'Altis', manifestWorld: { requiredMods: [{ id: '@CUP Terrains - Core' }] }, worldPolicy: policy, aiMode: 'native' });
  assert.deepEqual(lock.requiredMods, ['@Antistasi Ultimate - Mod', '@CBA_A3', '@CUP Terrains - Core', '@RHSUSAF']);
  const base = ['H:/A3/!Workshop/@CBA_A3', 'H:/A3/!Workshop/@Antistasi Ultimate - Mod', 'H:/A3/!Workshop/@CUP Terrains - Core'];
  assert.equal(modLock.preflightModLock(lock, [...base, '@RHSUSAF', '@ace']).status, 'pass');
  const r = modLock.preflightModLock(lock, [...base, '@ace', '@Suppress', '@Other']);
  assert.equal(r.status, 'blocked');
  assert.deepEqual(r.blockers.map(b => b.code).sort(), ['MOD_CONFLICT', 'MOD_NOT_ALLOWED_FOR_WORLD', 'MOD_REQUIRED_MISSING'].sort());
  assert.deepEqual(r.blockers.find(b => b.code === 'MOD_CONFLICT').modIds, ['@ace', '@Suppress']);
  assert.equal(r.blockers.find(b => b.code === 'MOD_NOT_ALLOWED_FOR_WORLD').modId, '@Other');
  assert.equal(r.blockers.find(b => b.code === 'MOD_REQUIRED_MISSING').modId, '@RHSUSAF');
  assert.equal(modLock.preflightModLock(lock, null).blockers[0].code, 'MODLINE_NOT_PROVIDED');
  assert.equal(modLock.preflightModLock(lock, [...base, '@RHSUSAF', '@rhsusaf']).blockers[0].code, 'MODLINE_INVALID_OR_DUPLICATE');
  const open = modLock.buildModLock({ worldId: 'Altis', worldPolicy: { ...policy, unlistedMods: 'allow' }, aiMode: 'native' });
  assert.equal(modLock.preflightModLock(open, [...base.slice(0, 2), '@RHSUSAF', '@Other']).status, 'pass');
  const contradictory = modLock.buildModLock({ worldId: 'Altis', worldPolicy: { requiredMods: ['@ace', '@Suppress'], allowedMods: [], conflicts: policy.conflicts, unlistedMods: 'block' } });
  assert(modLock.preflightModLock(contradictory, [...base.slice(0, 2), '@ace', '@Suppress']).blockers.some(b => b.code === 'MOD_POLICY_REQUIRES_CONFLICTING_PAIR'));
});

test('compile applies only the selected world policy and manifest-required mods', async () => {
  const catalog = await pinned();
  const m = load({ schemaVersion: 1, source: SOURCE, worlds: [...nativeRows(catalog).map(w => w.worldId === 'Altis' ? { ...w, requiredMods: ['@CUP Terrains - Core'] } : w), farabad] });
  const doc = sd.blank();
  doc.world = { worldId: 'Altis', missionClass: catalog.worlds.find(w => w.worldId === 'Altis').missionClass };
  doc.mods.perWorld.Tanoa = { requiredMods: ['@OnlyForTanoa'], allowedMods: [], conflicts: [], unlistedMods: 'block' };
  doc.mods.perWorld.Altis = { requiredMods: [], allowedMods: ['@ace'], conflicts: [], unlistedMods: 'block' };
  const compiled = await sd.compileScenarioDocument(doc, { loadMapManifest: () => m, modline: ['@CBA_A3', '@Antistasi Ultimate - Mod', '@ace'] });
  assert.deepEqual(compiled.modLock.manifestRequiredMods, ['@CUP Terrains - Core']);
  assert(!compiled.modLock.requiredMods.includes('@OnlyForTanoa'));
  assert(compiled.blockers.some(b => b.code === 'MOD_REQUIRED_MISSING' && b.modId === '@CUP Terrains - Core'));
  const far = sd.blank(); far.world = { worldId: 'Farabad', missionClass: 'WA_Antistasi_Farabad' };
  const fc = await sd.compileScenarioDocument(far, { loadMapManifest: () => m, modline: [] });
  assert.equal(fc.world.supportMode, 'war-architect-extension'); assert.equal(fc.world.launchable, false);
  assert(fc.blockers.some(b => b.code === 'MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED'));
  assert(fc.modLock.requiredMods.includes('@Farabad'));
  assert.equal(fc.legacyDrafts, null, 'no A3U v1 drafts for a non-native world');
});

test('scenario documents reject malformed per-world mod policies', () => {
  const doc = sd.blank();
  for (const bad of [{ requiredMods: ['C:/full/path/@x'], allowedMods: [], conflicts: [], unlistedMods: 'block' }, { requiredMods: [], allowedMods: [], conflicts: [], unlistedMods: 'warn' }, { requiredMods: ['@a', '@A'], allowedMods: [], conflicts: [], unlistedMods: 'block' }, { requiredMods: [], allowedMods: [], conflicts: [{ a: '@a', b: '@b' }], unlistedMods: 'block' }]) {
    const d = structuredClone(doc); d.mods.perWorld.Altis = bad;
    assert.throws(() => sd.validateStructure(d));
  }
  const proto = JSON.parse(JSON.stringify(doc).replace('"perWorld":{}', '"perWorld":{"__proto__":{"requiredMods":[],"allowedMods":[],"conflicts":[],"unlistedMods":"block"}}'));
  assert.throws(() => sd.validateStructure(proto), /некорректный worldId/);
});
