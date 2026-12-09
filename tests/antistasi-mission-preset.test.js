'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const campaignReader = require('../control-center/antistasi-campaign-source-catalog');
const worldReader = require('../control-center/antistasi-campaign-catalog');
const { createStore: createCampaignStore } = require('../control-center/antistasi-campaign-draft-store');
const { createStore: createWorldStore } = require('../control-center/antistasi-world-selection-store');
const { createStore: createPresetStore } = require('../control-center/antistasi-mission-preset-store');
const { createSavedMissionPreset } = require('../control-center/antistasi-mission-preset-api');

async function fixtures(t) {
  const campaignCatalog = await campaignReader.loadCampaignCatalog();
  const worldCatalog = await worldReader.loadCatalog();
  assert.equal(campaignCatalog.ready, true, campaignCatalog.message);
  assert.equal(worldCatalog.ready, true, worldCatalog.message);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'antistasi-mission-preset-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const campaigns = createCampaignStore(path.join(dir, 'campaigns'), async () => campaignCatalog);
  const worlds = createWorldStore(path.join(dir, 'worlds'), async () => worldCatalog);
  const presets = createPresetStore(path.join(dir, 'presets'));
  const campaign = campaigns.blank(campaignCatalog);
  for (const side of ['Occ', 'Inv', 'Reb', 'Civ', 'Riv']) {
    campaign.factionTemplates[side] = campaignCatalog.factionTemplates[side].find(item => !item.maps?.length || item.maps.includes('Altis')).key;
  }
  const gameMode = campaignCatalog.campaignParams.find(p => p.key === 'gameMode');
  campaign.a3uParams.gameMode = gameMode.values[1];
  const savedCampaign = await campaigns.save(campaign);
  const world = worlds.blank(worldCatalog), selected = worldCatalog.worlds.find(w => w.worldId === 'Altis');
  world.selection = {
    worldId: selected.worldId, missionClass: selected.missionClass, title: selected.title,
    dependencies: { addonConfigRequiredAddons: selected.dependencies.addonConfigRequiredAddons, missionAddons: selected.dependencies.missionAddons, missionAddonsAuto: selected.dependencies.missionAddonsAuto, localPboScan: selected.dependencies.localPboScan },
    scanAvailability: selected.availability, missionProvenance: selected.provenance
  };
  const savedWorld = await worlds.save(world);
  return { dir, campaignCatalog, worldCatalog, savedCampaign, savedWorld, campaigns, worlds, presets };
}

test('creates one versioned source-only preset with stable refs, eligibility, and runtime delivery gate', async t => {
  const f = await fixtures(t);
  const preset = await createSavedMissionPreset({
    campaignDraft: { id: f.savedCampaign.id, revision: f.savedCampaign.revision },
    worldSelectionDraft: { id: f.savedWorld.id, revision: f.savedWorld.revision }
  }, {
    getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get,
    save: f.presets.save
  });
  assert.equal(preset.schemaId, 'war-architect.antistasi-mission-preset');
  assert.equal(preset.schemaVersion, 1);
  assert.equal(preset.revision, 1);
  assert.equal(preset.sourceRefs.campaign.revision, f.savedCampaign.revision);
  assert.equal(preset.sourceRefs.worldSelection.revision, f.savedWorld.revision);
  assert.match(preset.sourceRefs.campaign.sha256, /^[a-f0-9]{64}$/);
  assert.match(preset.sourceFingerprint, /^[a-f0-9]{64}$/);
  assert.equal(preset.sourceFingerprint, require('../control-center/antistasi-mission-preset').sourceFingerprint(preset.catalogPins));
  assert.equal(preset.target.worldId, 'Altis');
  assert.equal(Object.keys(preset.selections.a3uParams).length, f.campaignCatalog.campaignParams.length);
  assert.equal(preset.eligibility.status, 'source-eligible');
  assert.deepEqual(preset.eligibility.conflicts, []);
  assert.equal(preset.delivery.status, 'not-delivered');
  assert.equal(preset.runtimeAvailability, 'unknown');
  assert.deepEqual(f.presets.get(preset.id), preset);
  assert.equal(f.presets.list()[0].sourceFingerprint, preset.sourceFingerprint);
  assert.equal(preset.presetSha256, require('../control-center/antistasi-mission-preset-store').validate(preset).presetSha256);
});

test('rejects stale source revisions, map faction conflicts, and non-catalog values', async t => {
  const f = await fixtures(t);
  const request = { campaignDraft: { id: f.savedCampaign.id, revision: f.savedCampaign.revision }, worldSelectionDraft: { id: f.savedWorld.id, revision: f.savedWorld.revision } };
  await assert.rejects(() => createSavedMissionPreset({ ...request, campaignDraft: { ...request.campaignDraft, revision: 99 } }, { getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get, save: f.presets.save }), error => error.statusCode === 409);

  const incompatible = structuredClone(f.savedCampaign);
  const restricted = f.campaignCatalog.factionTemplates.Occ.find(item => item.maps?.length && !item.maps.includes('Altis'));
  incompatible.factionTemplates.Occ = restricted.key;
  await assert.rejects(() => require('../control-center/antistasi-mission-preset').buildMissionPreset(incompatible, f.savedWorld), error => error.statusCode === 422 && error.conflicts.some(c => c.code === 'FACTION_MAP_INELIGIBLE'));

  const forged = structuredClone(f.savedCampaign); forged.a3uParams.gameMode = 999;
  await assert.rejects(() => require('../control-center/antistasi-mission-preset').buildMissionPreset(forged, f.savedWorld), /source-defined numeric enum/);
});

test('preset writes use optimistic revision checks and tampering is detected', async t => {
  const f = await fixtures(t);
  const saved = await createSavedMissionPreset({ campaignDraft: { id: f.savedCampaign.id, revision: 1 }, worldSelectionDraft: { id: f.savedWorld.id, revision: 1 } }, { getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get, save: f.presets.save });
  const stale = structuredClone(saved);
  assert.equal(f.presets.save(structuredClone(saved)).revision, 2);
  assert.throws(() => f.presets.save(stale), /changed elsewhere/);
  const file = path.join(f.dir, 'presets', `${saved.id}.json`);
  const edited = JSON.parse(fs.readFileSync(file, 'utf8'));
  edited.target.worldId = 'ForgedWorld';
  fs.writeFileSync(file, JSON.stringify(edited));
  assert.throws(() => f.presets.get(saved.id), /content fingerprint mismatch/);
});

test('preset list keeps valid siblings visible when a JSON file is corrupt and preserves every file', async t => {
  const f = await fixtures(t);
  const saved = await createSavedMissionPreset({ campaignDraft: { id: f.savedCampaign.id, revision: 1 }, worldSelectionDraft: { id: f.savedWorld.id, revision: 1 } }, { getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get, save: f.presets.save });
  const corruptName = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa.json';
  const corruptPath = path.join(f.dir, 'presets', corruptName);
  const corruptBytes = '{ malformed json';
  fs.writeFileSync(corruptPath, corruptBytes);

  const rows = f.presets.list();
  assert.ok(rows.some(row => row.id === saved.id && row.revision === 1), 'valid sibling remains listed');
  const issue = rows.find(row => row.kind === 'storage-error');
  assert.equal(issue.storageError.fileName, corruptName);
  assert.equal(issue.storageError.code, 'INVALID_JSON');
  assert.ok(issue.storageError.message.length <= 200);
  assert.equal(fs.readFileSync(corruptPath, 'utf8'), corruptBytes, 'listing must not delete or rewrite corrupt data');
  assert.equal(fs.existsSync(path.join(f.dir, 'presets', `${saved.id}.json`)), true);
});

test('preset list rejects UUID filename and record ID mismatch without hiding valid records or deleting either file', async t => {
  const f = await fixtures(t);
  const saved = await createSavedMissionPreset({ campaignDraft: { id: f.savedCampaign.id, revision: 1 }, worldSelectionDraft: { id: f.savedWorld.id, revision: 1 } }, { getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get, save: f.presets.save });
  const mismatchedId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const originalPath = path.join(f.dir, 'presets', `${saved.id}.json`);
  const mismatchPath = path.join(f.dir, 'presets', `${mismatchedId}.json`);
  const originalBytes = fs.readFileSync(originalPath, 'utf8');
  fs.writeFileSync(mismatchPath, originalBytes);

  const rows = f.presets.list();
  assert.ok(rows.some(row => row.id === saved.id && row.revision === 1));
  assert.equal(rows.find(row => row.kind === 'storage-error')?.storageError?.code, 'ID_FILENAME_MISMATCH');
  assert.throws(() => f.presets.get(mismatchedId), /does not match its UUID filename/);
  assert.equal(fs.readFileSync(originalPath, 'utf8'), originalBytes);
  assert.equal(fs.readFileSync(mismatchPath, 'utf8'), originalBytes);
});

test('preset list caps diagnostic rows and reports how many were omitted', async t => {
  const f = await fixtures(t);
  const saved = await createSavedMissionPreset({ campaignDraft: { id: f.savedCampaign.id, revision: 1 }, worldSelectionDraft: { id: f.savedWorld.id, revision: 1 } }, { getCampaignDraft: f.campaigns.get, getWorldSelectionDraft: f.worlds.get, save: f.presets.save });
  const badPaths = [];
  for (let i = 1; i <= 25; i++) {
    const tail = String(i).padStart(12, '0');
    const name = `aaaaaaaa-aaaa-4aaa-8aaa-${tail}.json`;
    const file = path.join(f.dir, 'presets', name);
    fs.writeFileSync(file, '{'); badPaths.push(file);
  }
  const rows = f.presets.list();
  const errors = rows.filter(row => row.kind === 'storage-error');
  assert.ok(rows.some(row => row.id === saved.id));
  assert.equal(errors.length, 20);
  assert.equal(errors.at(-1).storageError.code, 'ERROR_LIMIT_REACHED');
  assert.equal(errors.at(-1).storageError.message, '6 additional invalid files were omitted.');
  assert.ok(badPaths.every(file => fs.existsSync(file)));
});
