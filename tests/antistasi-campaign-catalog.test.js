'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const reader = require('../control-center/antistasi-campaign-catalog');
const { createStore } = require('../control-center/antistasi-world-selection-store');

const root = path.join(__dirname, '..');
const manifestPath = path.join(root, 'a3ue-extender', 'integration-manifest.json');
const catalogPath = reader.CATALOG_PATH;
const reportPath = path.join(path.dirname(catalogPath), 'local-pbo-scan-2026-10-28.json');
const sha256 = value => crypto.createHash('sha256').update(value).digest('hex');

test('loads the pinned 67-world catalog and keeps availability scan-only', async () => {
  const result = await reader.loadCatalog();
  assert.equal(result.ready, true, result.message);
  assert.equal(result.worlds.length, 67);
  assert.equal(result.catalogRef.workshopId, '3020755032');
  assert.equal(result.catalogRef.sourceVersion, '12.0.3');
  assert.equal(result.catalogRef.catalogSha256, '5e6080eeab7598bdc747e344fb95467829156d0efb819732892dc0244a941e95');
  assert.equal(result.catalogRef.localPboScanReportSha256, 'cb00626f12200b4c6d9c2ab02b5e5575668663a2da12f10ec6af3e94b2e96521');
  assert.equal(result.provenance.localPboPatchScan.worldsWithMissingFromLocalPboScan, 21);
  assert.equal(result.provenance.localPboPatchScan.uniqueMissingMissionPatchIdCount, 69);
  assert.match(result.historicalAggregateNote, /Earlier 46\/67 worlds and 124 IDs/);
  assert.equal(result.worlds[0].availability.evidence, 'scan-evidence-only');
  assert.equal(result.worlds[0].availability.missionFilePresentInInstalledMapsPbo, true);
  assert.equal(Object.hasOwn(result.worlds[0].availability, 'runtimeAvailability'), false);
  assert.ok(Array.isArray(result.worlds[0].dependencies.missionAddons));
  assert.ok(Array.isArray(result.worlds[0].dependencies.missionAddonsAuto));
});

test('missing catalog is a graceful not-ready result', async () => {
  const result = await reader.loadCatalog({ catalogPath: path.join(os.tmpdir(), `missing-${Date.now()}.json`), manifestPath });
  assert.equal(result.ready, false);
  assert.equal(result.status, 'missing-catalog');
});

test('catalog hash drift blocks the selector before parsing or reading the scan report', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-world-catalog-'));
  try {
    const drifted = fs.readFileSync(catalogPath, 'utf8') + '\n';
    const tempCatalog = path.join(dir, path.basename(catalogPath));
    fs.writeFileSync(tempCatalog, drifted);
    const result = await reader.loadCatalog({ catalogPath: tempCatalog, manifestPath });
    assert.equal(result.ready, false);
    assert.equal(result.status, 'catalog-hash-mismatch');
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('catalog version mismatch and absent dependency arrays fail closed', () => {
  const catalogRaw = fs.readFileSync(catalogPath);
  const reportRaw = fs.readFileSync(reportPath);
  const catalog = JSON.parse(catalogRaw);
  const report = JSON.parse(reportRaw);
  const base = { catalogSha256: sha256(catalogRaw), pinnedCatalogSha256: sha256(catalogRaw), pinnedReportSha256: sha256(reportRaw), actualReportSha256: sha256(reportRaw), scanReport: report };

  const wrongVersion = structuredClone(catalog);
  wrongVersion.target.version = '12.0.2';
  assert.throws(() => reader.validateCatalog(wrongVersion, base), /version\/workshop\/source mismatch/);

  const missingDependencies = structuredClone(catalog);
  missingDependencies.worlds[0].dependencies.missionAddonsAuto = null;
  assert.throws(() => reader.validateCatalog(missingDependencies, base), /missionAddonsAuto: ожидается список/);
});

test('scan-report hash pin mismatch blocks catalog validation', () => {
  const catalogRaw = fs.readFileSync(catalogPath);
  const reportRaw = fs.readFileSync(reportPath);
  const catalog = JSON.parse(catalogRaw), report = JSON.parse(reportRaw);
  assert.throws(() => reader.validateCatalog(catalog, {
    catalogSha256: sha256(catalogRaw), pinnedCatalogSha256: sha256(catalogRaw),
    pinnedReportSha256: '0'.repeat(64), actualReportSha256: sha256(reportRaw), scanReport: report
  }), /does not match integration-manifest pin/);
});

test('world choice persists as draft only and refuses catalog drift', async () => {
  const catalog = await reader.loadCatalog();
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-world-drafts-'));
  try {
    const store = createStore(tempDir, async () => catalog);
    const draft = store.blank(catalog);
    const world = catalog.worlds.find(item => item.worldId === 'Altis');
    draft.selection = {
      worldId: world.worldId, missionClass: world.missionClass, title: world.title,
      dependencies: {
        addonConfigRequiredAddons: world.dependencies.addonConfigRequiredAddons,
        missionAddons: world.dependencies.missionAddons,
        missionAddonsAuto: world.dependencies.missionAddonsAuto,
        localPboScan: world.dependencies.localPboScan
      },
      scanAvailability: world.availability,
      missionProvenance: world.provenance
    };
    const saved = await store.save(draft);
    assert.equal(saved.status, 'draft');
    assert.equal(saved.runtimeAvailability, 'unknown');
    assert.equal(saved.selection.worldId, 'Altis');
    assert.deepEqual(saved.selection.dependencies.missionAddonsAuto, world.dependencies.missionAddonsAuto);
    assert.equal(Object.hasOwn(saved, 'launch'), false);
    assert.equal((await store.get(saved.id)).revision, 1);

    const changedCatalog = { ...catalog, catalogRef: { ...catalog.catalogRef, catalogSha256: '0'.repeat(64) } };
    const driftStore = createStore(tempDir, async () => changedCatalog);
    await assert.rejects(() => driftStore.get(saved.id), /hash\/version\/source mismatch/);
    await assert.rejects(() => driftStore.save(saved), /hash\/version\/source mismatch/);
  } finally { fs.rmSync(tempDir, { recursive: true, force: true }); }
});
