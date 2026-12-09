'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const catalogReader = require('../control-center/antistasi-campaign-source-catalog');
const { createStore } = require('../control-center/antistasi-campaign-draft-store');

test('loads pinned source-only faction and typed parameter catalog', async () => {
  const catalog = await catalogReader.loadCampaignCatalog();
  assert.equal(catalog.ready, true, catalog.message);
  assert.equal(catalog.sourceOnly, true);
  assert.equal(catalog.catalogRef.catalogSha256, '421650a904877d7f85ef3d20337fdaab27bee210d416c50c9419c86df1d6ca4d');
  assert.deepEqual(Object.fromEntries(Object.entries(catalog.factionTemplates).map(([side, items]) => [side, items.length])), { Occ: 122, Inv: 79, Reb: 58, Riv: 36, Civ: 29 });
  assert.equal(catalog.campaignParams.length, 135);
  assert.equal(catalog.blockedParamKeys.length, 3);
  assert.ok(catalog.blockedParamKeys.includes('A3A_flagGarageBlock'));
  assert.equal(catalog.runtimeGates.runtimeAvailability, 'unknown');
  assert.match(catalog.runtimeGates.factionTemplates, /A3A_setup_loadedPatches/);
  assert.ok(catalog.campaignParams.every(param => param.values.every(value => typeof value === 'number')));
});

test('missing campaign catalog and SHA drift fail closed', async () => {
  const missing = await catalogReader.loadCampaignCatalog({ catalogPath: path.join(os.tmpdir(), `missing-campaign-${Date.now()}.json`) });
  assert.equal(missing.ready, false);
  assert.equal(missing.status, 'missing-campaign-catalog');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-campaign-catalog-'));
  try {
    const driftedPath = path.join(dir, 'catalog.json');
    fs.writeFileSync(driftedPath, fs.readFileSync(catalogReader.CATALOG_PATH, 'utf8') + '\n');
    const mismatch = await catalogReader.loadCampaignCatalog({ catalogPath: driftedPath });
    assert.equal(mismatch.ready, false);
    assert.equal(mismatch.status, 'campaign-catalog-hash-mismatch');
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('catalog validator rejects unsupported version and unpinned digests', () => {
  const bytes = fs.readFileSync(catalogReader.CATALOG_PATH);
  const catalog = JSON.parse(bytes);
  const digest = require('node:crypto').createHash('sha256').update(bytes).digest('hex');
  assert.throws(() => catalogReader.validateCampaignCatalog(catalog, { catalogSha256: digest, pinnedSha256: '0'.repeat(64) }), /SHA-256 mismatch/);
  const wrongVersion = structuredClone(catalog); wrongVersion.target.version = '12.0.2';
  assert.throws(() => catalogReader.validateCampaignCatalog(wrongVersion, { catalogSha256: digest, pinnedSha256: digest }), /version\/source mismatch/);
});

test('campaign draft saves typed source choices only and blocks ambiguous/invalid values', async () => {
  const catalog = await catalogReader.loadCampaignCatalog();
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-campaign-drafts-'));
  try {
    const store = createStore(tempDir, async () => catalog);
    const draft = store.blank(catalog);
    for (const side of ['Occ', 'Inv', 'Reb', 'Riv', 'Civ']) draft.factionTemplates[side] = catalog.factionTemplates[side][0].key;
    const param = catalog.campaignParams.find(item => item.key === 'gameMode');
    draft.a3uParams.gameMode = param.values[1];
    const saved = await store.save(draft);
    assert.equal(saved.status, 'draft');
    assert.equal(saved.sourceEvidence, 'source-only');
    assert.equal(saved.runtimeAvailability, 'unknown');
    assert.equal(typeof saved.a3uParams.gameMode, 'number');
    assert.equal(Object.hasOwn(saved, 'launch'), false);
    assert.equal((await store.get(saved.id)).revision, 1);

    const blocked = store.blank(catalog); blocked.a3uParams['EGVAR(ultimate,allowLockpickKits)'] = 1;
    await assert.rejects(() => store.save(blocked), /blocked or absent/);
    const invalidEnum = store.blank(catalog); invalidEnum.a3uParams.gameMode = 99;
    await assert.rejects(() => store.save(invalidEnum), /source-defined numeric enum/);
    const wrongSide = store.blank(catalog); wrongSide.factionTemplates.Inv = catalog.factionTemplates.Occ[0].key;
    await assert.rejects(() => store.save(wrongSide), /not in current source catalog for Inv/);

    const driftCatalog = { ...catalog, catalogRef: { ...catalog.catalogRef, catalogSha256: '0'.repeat(64) } };
    await assert.rejects(() => createStore(tempDir, async () => driftCatalog).get(saved.id), /hash\/version\/source mismatch/);
  } finally { fs.rmSync(tempDir, { recursive: true, force: true }); }
});
