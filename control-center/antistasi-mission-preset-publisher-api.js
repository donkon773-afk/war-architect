'use strict';

const crypto = require('node:crypto');
const presetStore = require('./antistasi-mission-preset-store');
const campaignDraftStore = require('./antistasi-campaign-draft-store');
const worldDraftStore = require('./antistasi-world-selection-store');
const missionPreset = require('./antistasi-mission-preset');
const campaignPackage = require('./antistasi-campaign-package');

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const SHA256 = /^[a-f0-9]{64}$/i;

function fail(message, statusCode = 400) {
  const error = new Error(message);
  error.statusCode = statusCode;
  throw error;
}

function exactObject(value, label, keys) {
  if (!value || typeof value !== 'object' || Array.isArray(value)
      || Object.keys(value).length !== keys.length
      || keys.some(key => !Object.hasOwn(value, key))
      || Object.keys(value).some(key => !keys.includes(key))) {
    fail(`${label} must contain exactly: ${keys.join(', ')}.`);
  }
}

function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

function draftFingerprint(draft) {
  return sha256(campaignPackage.canonicalJson(draft));
}

function stale(message) { fail(message, 409); }

async function publishSavedMissionPreset(input, options = {}) {
  exactObject(input, 'Mission preset publish request', ['missionPresetId', 'presetRevision', 'sessionId']);
  if (typeof input.missionPresetId !== 'string' || !UUID.test(input.missionPresetId)
      || !Number.isInteger(input.presetRevision) || input.presetRevision < 1
      || typeof input.sessionId !== 'string' || !/^[a-f0-9]{32}$/.test(input.sessionId)) {
    fail('Mission preset publish request has an invalid ID, revision, or session ID.');
  }

  const getPreset = options.getMissionPreset || presetStore.get;
  let preset;
  try { preset = await getPreset(input.missionPresetId); }
  catch { stale('Saved mission preset is unavailable or invalid; reload it before publishing.'); }
  if (preset.id?.toLowerCase() !== input.missionPresetId.toLowerCase()
      || preset.revision !== input.presetRevision) stale('Mission preset revision changed; reload it before publishing.');

  const sourceRefs = preset.sourceRefs;
  const campaignRef = sourceRefs?.campaign, worldRef = sourceRefs?.worldSelection;
  const validRef = ref => ref && typeof ref === 'object' && UUID.test(ref.id || '')
    && Number.isInteger(ref.revision) && ref.revision >= 1 && SHA256.test(ref.sha256 || '');
  if (!validRef(campaignRef) || !validRef(worldRef)) stale('Mission preset source revision references are invalid.');

  const getCampaignDraft = options.getCampaignDraft || campaignDraftStore.get;
  const getWorldSelectionDraft = options.getWorldSelectionDraft || worldDraftStore.get;
  let campaignDraft, worldSelectionDraft;
  try {
    [campaignDraft, worldSelectionDraft] = await Promise.all([
      getCampaignDraft(campaignRef.id), getWorldSelectionDraft(worldRef.id)
    ]);
  } catch { stale('A source draft is unavailable or no longer matches its current catalog. Rebuild the preset.'); }

  if (campaignDraft.id?.toLowerCase() !== campaignRef.id.toLowerCase()
      || campaignDraft.revision !== campaignRef.revision
      || draftFingerprint(campaignDraft).toLowerCase() !== campaignRef.sha256.toLowerCase()) {
    stale('Campaign draft ID, revision, or fingerprint differs from the saved mission preset.');
  }
  if (worldSelectionDraft.id?.toLowerCase() !== worldRef.id.toLowerCase()
      || worldSelectionDraft.revision !== worldRef.revision
      || draftFingerprint(worldSelectionDraft).toLowerCase() !== worldRef.sha256.toLowerCase()) {
    stale('World-selection draft ID, revision, or fingerprint differs from the saved mission preset.');
  }

  const currentCatalogPins = { campaign: campaignDraft.catalogRef, worlds: worldSelectionDraft.catalogRef };
  if (campaignPackage.canonicalJson(currentCatalogPins) !== campaignPackage.canonicalJson(preset.catalogPins)
      || missionPreset.sourceFingerprint(currentCatalogPins) !== preset.sourceFingerprint) {
    stale('Pinned source catalog fingerprint differs from the saved mission preset. Rebuild the preset.');
  }

  const buildPackage = options.buildCampaignPackage || campaignPackage.buildAntistasiCampaignPackage;
  let pkg;
  try { pkg = await buildPackage({ campaignDraft, worldSelectionDraft }, options.buildPackageOptions || {}); }
  catch { stale('Current source data can no longer reproduce this mission preset. Rebuild the preset.'); }
  if (!pkg || campaignPackage.canonicalJson(pkg.catalogPins) !== campaignPackage.canonicalJson(preset.catalogPins)
      || campaignPackage.canonicalJson(pkg.target) !== campaignPackage.canonicalJson(preset.target)
      || campaignPackage.canonicalJson(pkg.a3aSaveDataFields) !== campaignPackage.canonicalJson(preset.missionFields)) {
    stale('Rebuilt campaign package differs from the saved mission preset. Publishing is blocked.');
  }

  // Keep the existing active local-host/session verification and publisher path authoritative.
  const publish = options.publishSavedCampaignPackage
    || require('./antistasi-campaign-publisher-api').publishSavedCampaignPackage;
  const publishRequest = {
    campaignDraft: { id: campaignRef.id, revision: campaignRef.revision },
    worldSelectionDraft: { id: worldRef.id, revision: worldRef.revision },
    sessionId: input.sessionId
  };
  const publishOptions = {
    ...(options.publishOptions || {}),
    // Bind the existing publisher to the exact package already compared above,
    // so it cannot rebuild from a changed draft between validation and inbox write.
    buildSavedCampaignPackage: async delegatedRequest => {
      exactObject(delegatedRequest, 'Delegated campaign package request', ['campaignDraft', 'worldSelectionDraft']);
      if (delegatedRequest.campaignDraft?.id?.toLowerCase() !== campaignRef.id.toLowerCase()
          || delegatedRequest.campaignDraft?.revision !== campaignRef.revision
          || delegatedRequest.worldSelectionDraft?.id?.toLowerCase() !== worldRef.id.toLowerCase()
          || delegatedRequest.worldSelectionDraft?.revision !== worldRef.revision) {
        stale('Publisher requested source drafts other than those pinned by the mission preset.');
      }
      return pkg;
    }
  };
  return publish(publishRequest, publishOptions);
}

module.exports = { publishSavedMissionPreset, draftFingerprint };
