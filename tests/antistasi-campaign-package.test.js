'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const campaignCatalogReader = require('../control-center/antistasi-campaign-source-catalog');
const worldCatalogReader = require('../control-center/antistasi-campaign-catalog');
const { createStore: createCampaignStore } = require('../control-center/antistasi-campaign-draft-store');
const { createStore: createWorldStore } = require('../control-center/antistasi-world-selection-store');
const { buildAntistasiCampaignPackage, FORMAT } = require('../control-center/antistasi-campaign-package');

async function setupDrafts(t) {
  const campaignCatalog = await campaignCatalogReader.loadCampaignCatalog();
  const worldCatalog = await worldCatalogReader.loadCatalog();
  assert.equal(campaignCatalog.ready, true, campaignCatalog.message);
  assert.equal(worldCatalog.ready, true, worldCatalog.message);
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-campaign-package-'));
  t.after(() => fs.rmSync(tempDir, { recursive: true, force: true }));
  const campaignStore = createCampaignStore(path.join(tempDir, 'campaign'), async () => campaignCatalog);
  const worldStore = createWorldStore(path.join(tempDir, 'world'), async () => worldCatalog);

  const campaignDraft = campaignStore.blank(campaignCatalog);
  for (const side of ['Occ', 'Inv', 'Reb', 'Civ', 'Riv']) {
    const compatible = campaignCatalog.factionTemplates[side].find(item => !item.maps || item.maps.length === 0 || item.maps.includes('Altis'));
    assert.ok(compatible, `Need a source template for ${side} with no explicit Altis exclusion.`);
    campaignDraft.factionTemplates[side] = compatible.key;
  }
  const mode = campaignCatalog.campaignParams.find(param => param.key === 'gameMode');
  campaignDraft.a3uParams.gameMode = mode.values[1];
  const savedCampaignDraft = await campaignStore.save(campaignDraft);

  const worldDraft = worldStore.blank(worldCatalog);
  const altis = worldCatalog.worlds.find(item => item.worldId === 'Altis');
  assert.ok(altis);
  worldDraft.selection = {
    worldId: altis.worldId,
    missionClass: altis.missionClass,
    title: altis.title,
    dependencies: {
      addonConfigRequiredAddons: altis.dependencies.addonConfigRequiredAddons,
      missionAddons: altis.dependencies.missionAddons,
      missionAddonsAuto: altis.dependencies.missionAddonsAuto,
      localPboScan: altis.dependencies.localPboScan
    },
    scanAvailability: altis.availability,
    missionProvenance: altis.provenance
  };
  const savedWorldDraft = await worldStore.save(worldDraft);
  return { campaignCatalog, worldCatalog, savedCampaignDraft, savedWorldDraft };
}

test('builds hash-pinned unapplied A3U save-data campaign fields from saved drafts', async t => {
  const { campaignCatalog, worldCatalog, savedCampaignDraft, savedWorldDraft } = await setupDrafts(t);
  const result = await buildAntistasiCampaignPackage({ campaignDraft: savedCampaignDraft, worldSelectionDraft: savedWorldDraft });

  assert.equal(result.format, FORMAT);
  assert.equal(result.status, 'validated-unapplied');
  assert.equal(result.target.worldId, 'Altis');
  assert.equal(result.target.missionClass, 'Antistasi_Altis');
  assert.equal(result.catalogPins.campaign.catalogSha256, campaignCatalog.catalogRef.catalogSha256);
  assert.equal(result.catalogPins.worlds.catalogSha256, worldCatalog.catalogRef.catalogSha256);
  assert.equal(result.drafts.campaign.revision, savedCampaignDraft.revision);
  assert.equal(result.drafts.worldSelection.revision, savedWorldDraft.revision);
  assert.match(result.drafts.campaign.sha256, /^[a-f0-9]{64}$/);
  assert.match(result.drafts.worldSelection.sha256, /^[a-f0-9]{64}$/);
  assert.deepEqual(result.a3aSaveDataFields.factions, [
    savedCampaignDraft.factionTemplates.Occ,
    savedCampaignDraft.factionTemplates.Inv,
    savedCampaignDraft.factionTemplates.Reb,
    savedCampaignDraft.factionTemplates.Civ,
    savedCampaignDraft.factionTemplates.Riv
  ]);
  assert.deepEqual(result.a3aSaveDataFields.addonVics, []);
  assert.deepEqual(result.a3aSaveDataFields.DLC, []);
  assert.equal(result.a3aSaveDataFields.params.length, campaignCatalog.campaignParams.length);
  assert.deepEqual(result.a3aSaveDataFields.params.find(([key]) => key === 'gameMode'), ['gameMode', savedCampaignDraft.a3uParams.gameMode]);
  for (const param of campaignCatalog.campaignParams) {
    const pair = result.a3aSaveDataFields.params.find(([key]) => key === param.key);
    assert.deepEqual(pair, [param.key, Object.hasOwn(savedCampaignDraft.a3uParams, param.key) ? savedCampaignDraft.a3uParams[param.key] : param.defaultValue]);
  }
  assert.deepEqual(result.fieldEvidence.unappliedA3aSetupFields, ['name', 'startPos', 'useNewNamespace']);
  assert.ok(result.fieldEvidence.runtimeGates.some(value => value.includes('A3A_setup_loadedPatches')));
  assert.match(result.packageSha256, /^[a-f0-9]{64}$/);
  const { packageSha256, ...body } = result;
  const { canonicalJson } = require('../control-center/antistasi-campaign-package');
  assert.equal(packageSha256, require('node:crypto').createHash('sha256').update(canonicalJson(body)).digest('hex'));
});

test('rejects unsaved draft revisions, unselected factions and stale catalogs', async t => {
  const { campaignCatalog, worldCatalog, savedCampaignDraft, savedWorldDraft } = await setupDrafts(t);
  const unsaved = structuredClone(savedCampaignDraft); unsaved.revision = 0;
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: unsaved, worldSelectionDraft: savedWorldDraft }), /must be saved at revision/);

  const missingFaction = structuredClone(savedCampaignDraft); missingFaction.factionTemplates.Inv = null;
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: missingFaction, worldSelectionDraft: savedWorldDraft }), /Faction template for Inv is not selected/);

  const alteredCatalog = { ...campaignCatalog, catalogRef: { ...campaignCatalog.catalogRef, catalogSha256: '0'.repeat(64) } };
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: savedCampaignDraft, worldSelectionDraft: savedWorldDraft }, {
    loadCampaignCatalog: async () => alteredCatalog,
    loadWorldCatalog: async () => worldCatalog
  }), /hash\/version\/source mismatch/);
});

test('rejects unsupported params, map-restricted factions, incomplete map scan and unknown input fields', async t => {
  const { campaignCatalog, worldCatalog, savedCampaignDraft, savedWorldDraft } = await setupDrafts(t);
  const blockedParam = structuredClone(savedCampaignDraft); blockedParam.a3uParams.A3A_flagGarageBlock = 1;
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: blockedParam, worldSelectionDraft: savedWorldDraft }), /blocked or absent/);

  const excludedFaction = structuredClone(savedCampaignDraft);
  const sourceExcluded = campaignCatalog.factionTemplates.Occ.find(item => item.maps?.length && !item.maps.includes('Altis'));
  assert.ok(sourceExcluded);
  excludedFaction.factionTemplates.Occ = sourceExcluded.key;
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: excludedFaction, worldSelectionDraft: savedWorldDraft }), /explicitly excludes world Altis/);

  const incompleteWorld = structuredClone(savedWorldDraft);
  incompleteWorld.selection.dependencies.localPboScan.missingFromLocalPboScan = ['someMissingPatch'];
  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: savedCampaignDraft, worldSelectionDraft: incompleteWorld }), /do not match current catalog/);

  await assert.rejects(() => buildAntistasiCampaignPackage({ campaignDraft: savedCampaignDraft, worldSelectionDraft: savedWorldDraft, launch: true }), /exactly campaignDraft and worldSelectionDraft/);
});
