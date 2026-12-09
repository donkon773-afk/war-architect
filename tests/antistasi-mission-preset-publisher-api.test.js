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
const { publishSavedMissionPreset } = require('../control-center/antistasi-mission-preset-publisher-api');

const SESSION_ID = 'b9789bb1aeb647939551668be0f189a6';

async function fixture(t) {
  const campaignCatalog = await campaignReader.loadCampaignCatalog();
  const worldCatalog = await worldReader.loadCatalog();
  assert.equal(campaignCatalog.ready, true, campaignCatalog.message);
  assert.equal(worldCatalog.ready, true, worldCatalog.message);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-preset-publisher-api-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const campaigns = createCampaignStore(path.join(dir, 'campaigns'), async () => campaignCatalog);
  const worlds = createWorldStore(path.join(dir, 'worlds'), async () => worldCatalog);
  const presets = createPresetStore(path.join(dir, 'presets'));

  const campaign = campaigns.blank(campaignCatalog);
  for (const side of ['Occ', 'Inv', 'Reb', 'Civ', 'Riv']) {
    campaign.factionTemplates[side] = campaignCatalog.factionTemplates[side].find(item => !item.maps?.length || item.maps.includes('Altis')).key;
  }
  campaign.a3uParams.gameMode = campaignCatalog.campaignParams.find(item => item.key === 'gameMode').values[1];
  const savedCampaign = await campaigns.save(campaign);
  const world = worlds.blank(worldCatalog);
  const selected = worldCatalog.worlds.find(item => item.worldId === 'Altis');
  world.selection = {
    worldId: selected.worldId, missionClass: selected.missionClass, title: selected.title,
    dependencies: {
      addonConfigRequiredAddons: selected.dependencies.addonConfigRequiredAddons,
      missionAddons: selected.dependencies.missionAddons,
      missionAddonsAuto: selected.dependencies.missionAddonsAuto,
      localPboScan: selected.dependencies.localPboScan
    },
    scanAvailability: selected.availability,
    missionProvenance: selected.provenance
  };
  const savedWorld = await worlds.save(world);
  const preset = await createSavedMissionPreset({
    campaignDraft: { id: savedCampaign.id, revision: savedCampaign.revision },
    worldSelectionDraft: { id: savedWorld.id, revision: savedWorld.revision }
  }, { getCampaignDraft: campaigns.get, getWorldSelectionDraft: worlds.get, save: presets.save });
  return { campaigns, worlds, presets, savedCampaign, savedWorld, preset };
}

function request(preset, sessionId = SESSION_ID) {
  return { missionPresetId: preset.id, presetRevision: preset.revision, sessionId };
}

test('publishes only after exact preset/source fingerprints and rebuilt package fields match', async t => {
  const f = await fixture(t), calls = [];
  const result = { status: 'pending-ack', packageId: 'package-123', sessionId: SESSION_ID };
  const verifyRunningSession = async () => true;
  const realBuilder = require('../control-center/antistasi-campaign-package').buildAntistasiCampaignPackage;
  const expectedPackage = await realBuilder({ campaignDraft: f.savedCampaign, worldSelectionDraft: f.savedWorld });
  const actual = await publishSavedMissionPreset(request(f.preset), {
    getMissionPreset: f.presets.get,
    getCampaignDraft: f.campaigns.get,
    getWorldSelectionDraft: f.worlds.get,
    publishSavedCampaignPackage: async (input, options) => {
      calls.push({ input, options });
      const pkg = await options.buildSavedCampaignPackage({ campaignDraft: input.campaignDraft, worldSelectionDraft: input.worldSelectionDraft });
      assert.deepEqual(pkg.target, expectedPackage.target);
      assert.deepEqual(pkg.a3aSaveDataFields, expectedPackage.a3aSaveDataFields);
      return result;
    },
    publishOptions: { verifyRunningSession }
  });
  assert.equal(actual, result);
  assert.equal(calls.length, 1);
  assert.deepEqual(calls[0].input, {
    campaignDraft: { id: f.savedCampaign.id, revision: f.savedCampaign.revision },
    worldSelectionDraft: { id: f.savedWorld.id, revision: f.savedWorld.revision },
    sessionId: SESSION_ID
  });
  assert.equal(calls[0].options.verifyRunningSession, verifyRunningSession);
});

test('rejects stale preset/source revisions, hashes, and package drift with 409 before publisher', async t => {
  const f = await fixture(t);
  let publishCalls = 0;
  const options = {
    getMissionPreset: f.presets.get,
    getCampaignDraft: f.campaigns.get,
    getWorldSelectionDraft: f.worlds.get,
    publishSavedCampaignPackage: async () => { publishCalls++; return { status: 'pending-ack' }; }
  };
  await assert.rejects(() => publishSavedMissionPreset({ ...request(f.preset), presetRevision: 99 }, options), error => error.statusCode === 409);

  await assert.rejects(() => publishSavedMissionPreset(request(f.preset), {
    ...options,
    getCampaignDraft: async id => ({ ...(await f.campaigns.get(id)), a3uParams: { ...f.savedCampaign.a3uParams, gameMode: 999 } })
  }), error => error.statusCode === 409 && /fingerprint differs/.test(error.message));

  await assert.rejects(() => publishSavedMissionPreset(request(f.preset), {
    ...options,
    buildCampaignPackage: async input => {
      const real = await require('../control-center/antistasi-campaign-package').buildAntistasiCampaignPackage(input);
      return { ...real, target: { ...real.target, worldId: 'DifferentWorld' } };
    }
  }), error => error.statusCode === 409 && /differs from the saved mission preset/.test(error.message));
  assert.equal(publishCalls, 0);
});

test('requires exact request keys and propagates the existing session publisher refusal unchanged', async t => {
  const f = await fixture(t);
  await assert.rejects(() => publishSavedMissionPreset({ ...request(f.preset), launch: true }, {}), /must contain exactly/);
  const refusal = Object.assign(new Error('running_session_not_verified'), { statusCode: 409, code: 'running_session_not_verified' });
  await assert.rejects(() => publishSavedMissionPreset(request(f.preset), {
    getMissionPreset: f.presets.get,
    getCampaignDraft: f.campaigns.get,
    getWorldSelectionDraft: f.worlds.get,
    publishSavedCampaignPackage: async () => { throw refusal; }
  }), error => error === refusal && error.statusCode === 409);
});
