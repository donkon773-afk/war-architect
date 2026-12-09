'use strict';

const crypto = require('node:crypto');
const campaignSource = require('./antistasi-campaign-source-catalog');
const worldSource = require('./antistasi-campaign-catalog');
const campaignDraftStore = require('./antistasi-campaign-draft-store');
const worldDraftStore = require('./antistasi-world-selection-store');
const { buildAntistasiCampaignPackage, canonicalJson } = require('./antistasi-campaign-package');

const SCHEMA_ID = 'war-architect.antistasi-mission-preset';
const VERSION = 1;
function sha256(value) { return crypto.createHash('sha256').update(value).digest('hex'); }
function fail(message, statusCode = 400) { const e = new Error(message); e.statusCode = statusCode; throw e; }

function sourceFingerprint(catalogPins) {
  return sha256(canonicalJson({ campaign: catalogPins.campaign, worlds: catalogPins.worlds }));
}

async function buildMissionPreset(campaignDraft, worldSelectionDraft, options = {}) {
  const loadCampaignCatalog = options.loadCampaignCatalog || campaignSource.loadCampaignCatalog;
  const loadWorldCatalog = options.loadWorldCatalog || worldSource.loadCatalog;
  const [campaignCatalog, worldCatalog] = await Promise.all([loadCampaignCatalog(), loadWorldCatalog()]);
  const checkedCampaign = campaignDraftStore.validateDraft(campaignDraft, campaignCatalog);
  const checkedWorld = worldDraftStore.validateDraft(worldSelectionDraft, worldCatalog);
  if (!checkedWorld.selection) fail('World-selection draft has no selected A3U mission.', 422);
  const conflicts = [];
  const missing = checkedWorld.selection.dependencies.localPboScan.missingFromLocalPboScan;
  if (missing.length) conflicts.push({ code: 'WORLD_DEPENDENCIES_MISSING_FROM_LOCAL_SCAN', worldId: checkedWorld.selection.worldId, addonIds: missing });
  for (const side of ['Occ', 'Inv', 'Reb', 'Civ', 'Riv']) {
    const template = campaignCatalog.factionTemplates[side].find(item => item.key === checkedCampaign.factionTemplates[side]);
    if (template?.maps?.length && !template.maps.includes(checkedWorld.selection.worldId)) conflicts.push({ code: 'FACTION_MAP_INELIGIBLE', side, factionTemplate: template.key, worldId: checkedWorld.selection.worldId });
  }
  if (conflicts.length) {
    const error = new Error(`Mission preset has ${conflicts.length} source eligibility conflict(s).`);
    error.statusCode = 422; error.conflicts = conflicts; throw error;
  }
  const packaged = await buildAntistasiCampaignPackage({ campaignDraft, worldSelectionDraft }, options);
  const sourceRef = ref => ({ id: ref.id, revision: ref.revision, sha256: ref.sha256 });
  const body = {
    schemaId: SCHEMA_ID, schemaVersion: VERSION,
    id: crypto.randomUUID(), revision: 0, status: 'draft',
    createdAt: new Date().toISOString(), updatedAt: new Date().toISOString(),
    sourceEvidence: 'source-only', runtimeAvailability: 'unknown',
    sourceFingerprint: sourceFingerprint(packaged.catalogPins),
    sourceRefs: { campaign: sourceRef(packaged.drafts.campaign), worldSelection: sourceRef(packaged.drafts.worldSelection) },
    catalogPins: packaged.catalogPins,
    target: packaged.target,
    selections: {
      world: { worldId: packaged.target.worldId, missionClass: packaged.target.missionClass },
      factionTemplates: { ...checkedCampaign.factionTemplates },
      a3uParams: Object.fromEntries(packaged.a3aSaveDataFields.params)
    },
    missionFields: packaged.a3aSaveDataFields,
    eligibility: { status: 'source-eligible', conflicts: [] },
    delivery: { status: 'not-delivered', gate: 'user-runtime-acceptance-required' }
  };
  return { ...body, presetSha256: sha256(canonicalJson(body)) };
}

async function buildSavedMissionPreset(input, options = {}) {
  if (!input || typeof input !== 'object' || Array.isArray(input) || Object.keys(input).length !== 2 || !Object.hasOwn(input, 'campaignDraft') || !Object.hasOwn(input, 'worldSelectionDraft')) fail('Mission preset request must contain exactly campaignDraft and worldSelectionDraft.');
  const checkRef = (ref, label) => {
    if (!ref || typeof ref !== 'object' || Array.isArray(ref) || Object.keys(ref).length !== 2 || !Object.hasOwn(ref, 'id') || !Object.hasOwn(ref, 'revision') || typeof ref.id !== 'string' || !Number.isInteger(ref.revision) || ref.revision < 1) fail(`${label} must contain a saved id and revision.`);
    return { id: ref.id, revision: ref.revision };
  };
  const campaignRef = checkRef(input.campaignDraft, 'campaignDraft');
  const worldRef = checkRef(input.worldSelectionDraft, 'worldSelectionDraft');
  const getCampaign = options.getCampaignDraft || campaignDraftStore.get;
  const getWorld = options.getWorldSelectionDraft || worldDraftStore.get;
  const [campaignDraft, worldSelectionDraft] = await Promise.all([getCampaign(campaignRef.id), getWorld(worldRef.id)]);
  if (campaignDraft.revision !== campaignRef.revision || worldSelectionDraft.revision !== worldRef.revision) fail('A source draft revision changed; reload both drafts before creating a preset.', 409);
  return buildMissionPreset(campaignDraft, worldSelectionDraft, options);
}

module.exports = { SCHEMA_ID, VERSION, sourceFingerprint, buildMissionPreset, buildSavedMissionPreset };
