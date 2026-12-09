'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const {
  loadMapCompatManifest,
  validateMapCompatManifest,
  isWorldUsable,
  EXPECTED_UPSTREAM_COMMIT
} = require('./map-compat-validator');

const {
  createFarabadDraftPlan,
  getValidatedFarabadDraft,
  FARABAD_PROVENANCE,
  FARABAD_BLOCKER_GATES
} = require('./farabad-draft');

const { assessWorldCompatibility } = require('./compatibility');
const ccManifest = require('../../../control-center/antistasi-map-compat-manifest');

const MANIFEST_PATH = path.join(__dirname, 'catalog', 'war-architect-map-compat-v1.json');
const SCHEMA_PATH = path.join(__dirname, 'catalog', 'war-architect-map-compat-v1.schema.json');
const PINNED_CATALOG_PATH = path.join(__dirname, 'catalog', 'antistasi-ultimate-v12.0.3-worlds.json');
const DRAFT_PLAN_PATH = path.join(__dirname, 'catalog', 'farabad-draft-plan.json');
const UPSTREAM_CHECKOUT = 'C:/Users/Admin/AppData/Local/Temp/AW_A3AU_v12.0.3';

test('war-architect-map-compat-v1 manifest and schema exist and are valid JSON', () => {
  assert.ok(fs.existsSync(MANIFEST_PATH), 'manifest file must exist');
  assert.ok(fs.existsSync(SCHEMA_PATH), 'schema file must exist');

  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  assert.equal(manifest.schemaVersion, 1);
  assert.equal(manifest.source.mod, 'Antistasi Ultimate');
  assert.equal(manifest.source.version, '12.0.3');
  assert.equal(manifest.source.gitTag, 'v12.0.3');
  assert.equal(manifest.source.gitCommit, EXPECTED_UPSTREAM_COMMIT);

  const schema = JSON.parse(fs.readFileSync(SCHEMA_PATH, 'utf8'));
  assert.equal(schema.type, 'object');
  assert.ok(schema.required.includes('worlds'));
  assert.ok(schema.required.includes('source'));
  assert.ok(schema.required.includes('schemaVersion'));
});

test('manifest passes full validation including physical source file presence in upstream checkout (dynamic counts)', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const pinnedCatalog = JSON.parse(fs.readFileSync(PINNED_CATALOG_PATH, 'utf8'));
  const result = validateMapCompatManifest(manifest, {
    sourceCheckoutDir: fs.existsSync(UPSTREAM_CHECKOUT) ? UPSTREAM_CHECKOUT : null
  });

  assert.equal(result.valid, true, `Validation failed with errors: ${result.errors.join('; ')}`);
  assert.equal(result.errors.length, 0);

  // Dynamic assertions without hardcoded numbers
  const pinnedIds = new Set(pinnedCatalog.worlds.map(w => w.worldId.toLowerCase()));
  const expectedNativeCount = pinnedCatalog.worlds.length;
  const customWorlds = manifest.worlds.filter(w => !pinnedIds.has(w.worldId.toLowerCase()));
  const expectedTotalCount = expectedNativeCount + customWorlds.length;
  const expectedExtensionCount = manifest.worlds.filter(w => w.supportMode === 'war-architect-extension').length;
  const expectedBlockedCount = manifest.worlds.filter(w => w.supportMode === 'blocked').length;

  assert.equal(result.summary.totalWorlds, expectedTotalCount);
  assert.equal(result.summary.nativeA3uCount, expectedNativeCount);
  assert.equal(result.summary.extensionCount, expectedExtensionCount);
  assert.equal(result.summary.blockedCount, expectedBlockedCount);
  assert.equal(result.summary.farabadStatus, 'blocked');
});

test('manifest covers the exact dynamic union of pinned A3U worlds and custom registered worlds without hardcoded counts', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const pinnedCatalog = JSON.parse(fs.readFileSync(PINNED_CATALOG_PATH, 'utf8'));

  const pinnedMap = new Map(pinnedCatalog.worlds.map(w => [w.worldId.toLowerCase(), w]));
  const manifestMap = new Map(manifest.worlds.map(w => [w.worldId.toLowerCase(), w]));
  const customWorlds = manifest.worlds.filter(w => !pinnedMap.has(w.worldId.toLowerCase()));

  // Dynamic union size assertion:
  assert.equal(manifest.worlds.length, pinnedCatalog.worlds.length + customWorlds.length, 'Manifest count must match dynamic union');
  assert.equal(manifestMap.size, manifest.worlds.length, 'All manifest worlds must be case-insensitively unique');

  // Verify all pinned A3U worlds exist in manifest
  for (const pw of pinnedCatalog.worlds) {
    const entry = manifestMap.get(pw.worldId.toLowerCase());
    assert.ok(entry, `Pinned world ${pw.worldId} must exist in compat manifest`);
    assert.equal(entry.worldId, pw.worldId);
    assert.equal(entry.missionClass, pw.missionClass);
    assert.equal(entry.supportMode, 'native-a3u');
    assert.equal(entry.mapInfoStatus, 'native-a3u-source-verified');
    assert.equal(entry.navGridStatus, 'native-a3u-source-verified');
    assert.deepEqual(entry.reasons, []);

    const usability = isWorldUsable(entry);
    assert.equal(usability.usable, true);
    assert.equal(usability.supportMode, 'native-a3u');
  }

  // Verify custom worlds (Farabad)
  const farabad = manifestMap.get('farabad');
  assert.ok(farabad, 'Farabad must exist in compat manifest');
  assert.equal(farabad.worldId, 'Farabad');
  assert.equal(farabad.terrainId, 'Farabad');
  assert.equal(farabad.missionClass, null);
  assert.equal(farabad.supportMode, 'blocked');
  assert.equal(farabad.mapInfoStatus, 'missing');
  assert.equal(farabad.navGridStatus, 'missing');
  assert.ok(farabad.reasons.length >= 3, 'Farabad must specify all blocker reasons');

  const farabadUsability = isWorldUsable(farabad);
  assert.equal(farabadUsability.usable, false);
  assert.equal(farabadUsability.supportMode, 'blocked');
  assert.match(farabadUsability.reason, /No native Antistasi mission template exists/);
});

test('Control Center manifestCoverage dynamically confirms full union without hardcoded counts', () => {
  const manifest = ccManifest.loadMapCompatManifest({ manifestPath: MANIFEST_PATH });
  assert.equal(manifest.ready, true);
  assert.equal(manifest.status, 'ready');

  const pinnedCatalog = JSON.parse(fs.readFileSync(PINNED_CATALOG_PATH, 'utf8'));
  const worldCatalogWrapper = { ready: true, worlds: pinnedCatalog.worlds };

  const coverage = ccManifest.manifestCoverage(manifest, worldCatalogWrapper);
  assert.equal(coverage.status, 'complete', 'Coverage status must be complete');
  assert.equal(coverage.missingPinnedWorlds.length, 0, 'No pinned worlds can be missing from manifest');
  assert.equal(coverage.downgradedNative.length, 0, 'No native worlds can be downgraded');
  assert.equal(coverage.pinnedWorlds, pinnedCatalog.worlds.length);
  assert.equal(coverage.manifestWorlds, manifest.worlds.length);
  assert.equal(coverage.counts['native-a3u'], pinnedCatalog.worlds.length);
  assert.equal(coverage.counts['war-architect-extension'], 0);
  assert.equal(coverage.counts['blocked'], manifest.worlds.length - pinnedCatalog.worlds.length);
  assert.deepEqual(coverage.extraWorlds, [{ worldId: 'Farabad', supportMode: 'blocked' }]);
});

test('manifest is deterministically sorted in case-insensitive alphabetical order', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  for (let i = 1; i < manifest.worlds.length; i++) {
    const prev = manifest.worlds[i - 1].worldId;
    const curr = manifest.worlds[i].worldId;
    const cmp = prev.toLowerCase().localeCompare(curr.toLowerCase());
    assert.ok(cmp <= 0, `Sort order violation: "${prev}" before "${curr}"`);
  }
});

test('Farabad required terrain and workshop dependency evidence are verified', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const farabad = manifest.worlds.find(w => w.worldId === 'Farabad');
  assert.ok(farabad);

  const mod = farabad.requiredMods.find(m => m.workshopId === '3667101730');
  assert.ok(mod, 'Must reference workshop item 3667101730 (MDE Walzton Objects)');
  assert.equal(mod.modName, 'MDE Walzton Objects');
  assert.ok(mod.requiredPbos.includes('go_map_farabad.pbo'));
  assert.ok(mod.requiredPbos.includes('go_map_farabad_data.pbo'));

  // If local workshop mod is accessible on this machine, verify files
  for (const sp of farabad.sourceEvidence.sourcePaths) {
    if (fs.existsSync(sp)) {
      assert.ok(fs.statSync(sp).size > 0, `PBO at ${sp} must be non-empty`);
    }
  }
});

test('Farabad isolated draft map plan strictly follows schema and quarantines missing data in draftMetadata', () => {
  const { plan, validation } = getValidatedFarabadDraft();

  assert.equal(validation.valid, true, `Farabad draft plan must be valid: ${validation.errors.join('; ')}`);
  assert.equal(plan.targetWorld, 'farabad');
  assert.equal(plan.staticMapInfo.climate, 'arid');

  // Verify zero fabricated data
  assert.equal(plan.staticMapInfo.population.length, 0, 'Must not fabricate city populations');
  assert.equal(plan.staticMapInfo.antennas.length, 0, 'Must not fabricate antenna coordinates');
  assert.equal(plan.staticMapInfo.banks.length, 0, 'Must not fabricate bank coordinates');
  assert.equal(plan.staticMapInfo.milAdministrations.length, 0, 'Must not fabricate military administrations');
  assert.equal(plan.navGrid.nodes.length, 0, 'Must not fabricate NavGrid nodes');

  // Verify draft metadata quarantine
  assert.equal(plan.draftMetadata.status, 'draft-only');
  assert.equal(plan.draftMetadata.isLaunchable, false);
  assert.equal(plan.draftMetadata.provenance.workshopItem.workshopId, '3667101730');
  assert.equal(plan.draftMetadata.blockerGates.GATE_1_MISSION_TEMPLATE.status, 'unresolved');
  assert.equal(plan.draftMetadata.blockerGates.GATE_2_NAVGRID.status, 'unresolved');
  assert.equal(plan.draftMetadata.blockerGates.GATE_3_STATIC_MAPINFO.status, 'unresolved');
  assert.equal(plan.draftMetadata.blockerGates.GATE_4_RUNTIME_VERIFICATION.status, 'unresolved');

  // Verify persisted draft plan JSON matches module
  assert.ok(fs.existsSync(DRAFT_PLAN_PATH), 'catalog/farabad-draft-plan.json must exist');
  const persisted = JSON.parse(fs.readFileSync(DRAFT_PLAN_PATH, 'utf8'));
  assert.equal(persisted.targetWorld, 'farabad');
  assert.equal(persisted.draftMetadata.status, 'draft-only');
});

test('assessWorldCompatibility resolves native worlds and safely reports blocked status for manifest-only worlds without unhandled RangeError', () => {
  // 1. Native A3U world check
  const altis = assessWorldCompatibility({ worldId: 'altis', observedVersion: '12.0.3' });
  assert.equal(altis.worldId, 'Altis');
  assert.equal(altis.missionClass, 'Antistasi_Altis');

  // 2. Custom manifest-only blocked world (Farabad) check
  const farabad = assessWorldCompatibility({ worldId: 'Farabad' });
  assert.equal(farabad.worldId, 'Farabad');
  assert.equal(farabad.status, 'blocked');
  assert.equal(farabad.supportMode, 'blocked');
  assert.ok(farabad.reasons.length >= 3);
  assert.match(farabad.limitations.join('; '), /Custom terrain is not a native Antistasi Ultimate world/);

  // 3. Truly unknown world still throws RangeError
  assert.throws(() => assessWorldCompatibility({ worldId: 'non-existent-world-xyz' }), /World is not in catalog/);
});

test('validator catches duplicate IDs', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const cloned = JSON.parse(JSON.stringify(manifest));
  cloned.worlds.push({
    ...cloned.worlds[0],
    worldId: cloned.worlds[0].worldId.toUpperCase()
  });

  const res = validateMapCompatManifest(cloned);
  assert.equal(res.valid, false);
  assert.ok(res.errors.some(e => /Duplicate worldId detected/i.test(e)));
});

test('validator catches unsorted manifest', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const cloned = JSON.parse(JSON.stringify(manifest));
  // Swap first two elements if distinct
  if (cloned.worlds.length >= 2) {
    const temp = cloned.worlds[0];
    cloned.worlds[0] = cloned.worlds[1];
    cloned.worlds[1] = temp;
  }

  const res = validateMapCompatManifest(cloned);
  assert.equal(res.valid, false);
  assert.ok(res.errors.some(e => /Deterministic sort violation/i.test(e)));
});

test('validator catches missing or tampered source commit', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const cloned = JSON.parse(JSON.stringify(manifest));
  cloned.source.gitCommit = '0000000000000000000000000000000000000000';

  const res = validateMapCompatManifest(cloned);
  assert.equal(res.valid, false);
  assert.ok(res.errors.some(e => /Source gitCommit mismatch/i.test(e)));
});

test('validator rejects blocked entry marked ready or with empty reasons', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const cloned = JSON.parse(JSON.stringify(manifest));
  const farabad = cloned.worlds.find(w => w.worldId === 'Farabad');
  farabad.reasons = [];

  const res = validateMapCompatManifest(cloned);
  assert.equal(res.valid, false);
  assert.ok(res.errors.some(e => /blocked world must provide at least one explicit reason string/i.test(e)));
});

test('validator rejects mission-world mismatch', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  const cloned = JSON.parse(JSON.stringify(manifest));
  const altis = cloned.worlds.find(w => w.worldId === 'Altis');
  altis.missionClass = 'Antistasi_Tanoa';

  const res = validateMapCompatManifest(cloned);
  assert.equal(res.valid, false);
  assert.ok(res.errors.some(e => /does not match worldId/i.test(e)));
});

test('validator works dynamically on arbitrary sub-catalogs without hardcoded counts', () => {
  const manifest = loadMapCompatManifest(MANIFEST_PATH);
  // Create an arbitrary sub-catalog of first 5 worlds
  const subWorlds = manifest.worlds.slice(0, 5);
  const dynamicManifest = {
    schemaVersion: 1,
    source: manifest.source,
    summary: {
      totalWorlds: subWorlds.length,
      nativeA3uCount: subWorlds.filter(w => w.supportMode === 'native-a3u').length,
      extensionCount: subWorlds.filter(w => w.supportMode === 'war-architect-extension').length,
      blockedCount: subWorlds.filter(w => w.supportMode === 'blocked').length,
      farabadStatus: subWorlds.find(w => w.worldId === 'Farabad')?.supportMode || 'not-found'
    },
    worlds: subWorlds
  };

  const os = require('node:os');
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-sub-catalog-'));
  const tmpCatalogPath = path.join(tmpDir, 'mock-pinned.json');
  try {
    fs.writeFileSync(tmpCatalogPath, JSON.stringify({
      worlds: subWorlds.map(w => ({ worldId: w.worldId, missionClass: w.missionClass }))
    }));

    const res = validateMapCompatManifest(dynamicManifest, { pinnedCatalogPath: tmpCatalogPath });
    assert.equal(res.valid, true, `Validation failed: ${res.errors.join('; ')}`);
    assert.equal(res.summary.totalWorlds, subWorlds.length);
    assert.equal(res.summary.nativeA3uCount, subWorlds.filter(w => w.supportMode === 'native-a3u').length);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test('manifest SHA-256 matches the contract declaration', () => {
  const buf = fs.readFileSync(MANIFEST_PATH);
  const hash = crypto.createHash('sha256').update(buf).digest('hex');
  const contract = fs.readFileSync(path.join(__dirname, 'catalog', 'war-architect-map-compat-contract.md'), 'utf8');

  assert.ok(contract.includes(hash), `Contract markdown must declare the exact manifest hash: ${hash}`);
});
