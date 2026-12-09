'use strict';

const crypto = require('node:crypto');
const campaignSource = require('./antistasi-campaign-source-catalog');
const campaignDraftStore = require('./antistasi-campaign-draft-store');
const worldCatalogReader = require('./antistasi-campaign-catalog');
const worldDraftStore = require('./antistasi-world-selection-store');

const FORMAT = 'war-architect-antistasi-campaign-package-v1';
const A3U_SAVEDATA_FACTION_ORDER = Object.freeze(['Occ', 'Inv', 'Reb', 'Civ', 'Riv']);
const NATIVE_SETUP_FIELDS = Object.freeze(['name', 'startPos', 'useNewNamespace']);

function fail(message) { throw new Error(message); }

function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  }
  return value;
}

function canonicalJson(value) { return JSON.stringify(stable(value)); }
function sha256(value) { return crypto.createHash('sha256').update(value).digest('hex'); }

function requireSavedRevision(draft, name) {
  if (!Number.isInteger(draft?.revision) || draft.revision < 1) {
    fail(`${name} must be saved at revision 1 or later before package creation.`);
  }
}

function resolveFactionSelections(draft, campaignCatalog, worldId) {
  const resolved = {};
  for (const side of A3U_SAVEDATA_FACTION_ORDER) {
    const key = draft.factionTemplates[side];
    if (typeof key !== 'string' || !key) fail(`Faction template for ${side} is not selected.`);
    const template = campaignCatalog.factionTemplates[side].find(item => item.key === key);
    if (!template) fail(`Faction template ${key} is not in the pinned source catalog for ${side}.`);
    if (template.maps && template.maps.length > 0 && !template.maps.includes(worldId)) {
      fail(`Faction template ${key} explicitly excludes world ${worldId}.`);
    }
    resolved[side] = {
      key: template.key,
      source: template.source,
      requiredAddons: template.requiredAddons,
      mapRestriction: template.maps && template.maps.length ? template.maps : null,
      climateRestriction: template.climate && template.climate.length ? template.climate : null,
      runtimeAvailability: 'not-checked; requires server A3A_setup_loadedPatches and A3U map-climate checks'
    };
  }
  return resolved;
}

function buildParams(draft, campaignCatalog) {
  const selected = draft.a3uParams;
  const params = campaignCatalog.campaignParams.map(param => {
    const value = Object.hasOwn(selected, param.key) ? selected[param.key] : param.defaultValue;
    if (typeof value !== 'number' || !Number.isFinite(value) || !param.values.some(allowed => Object.is(allowed, value))) {
      fail(`A3U parameter ${param.key} is not an allowed pinned source enum value.`);
    }
    return [param.key, value];
  });
  return params;
}

function revisionRef(draft) {
  return { id: draft.id, revision: draft.revision, sha256: sha256(canonicalJson(draft)) };
}

async function buildAntistasiCampaignPackage(input, options = {}) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) fail('Input must be a campaign package object.');
  const keys = Object.keys(input);
  if (keys.length !== 2 || !keys.includes('campaignDraft') || !keys.includes('worldSelectionDraft')) {
    fail('Input fields must be exactly campaignDraft and worldSelectionDraft.');
  }

  const loadCampaignCatalog = options.loadCampaignCatalog || campaignSource.loadCampaignCatalog;
  const loadWorldCatalog = options.loadWorldCatalog || worldCatalogReader.loadCatalog;
  const [campaignCatalog, worldCatalog] = await Promise.all([loadCampaignCatalog(), loadWorldCatalog()]);
  if (!campaignCatalog?.ready || !worldCatalog?.ready) {
    fail(`Pinned A3U catalogs unavailable (campaign=${campaignCatalog?.status || 'unknown'}, world=${worldCatalog?.status || 'unknown'}).`);
  }

  const campaignDraft = campaignDraftStore.validateDraft(input.campaignDraft, campaignCatalog);
  const worldSelectionDraft = worldDraftStore.validateDraft(input.worldSelectionDraft, worldCatalog);
  requireSavedRevision(campaignDraft, 'Campaign draft');
  requireSavedRevision(worldSelectionDraft, 'World-selection draft');
  if (!worldSelectionDraft.selection) fail('World-selection draft has no selected A3U mission.');

  const world = worldSelectionDraft.selection;
  if (world.scanAvailability?.missionFilePresentInInstalledMapsPbo !== true || world.scanAvailability?.evidence !== 'scan-evidence-only') {
    fail('Selected world lacks pinned installed mission-file scan evidence.');
  }
  if (world.dependencies.localPboScan.missingFromLocalPboScan.length > 0) {
    fail(`Selected world has mission patches missing from the local PBO scan: ${world.dependencies.localPboScan.missingFromLocalPboScan.join(', ')}.`);
  }

  const factions = resolveFactionSelections(campaignDraft, campaignCatalog, world.worldId);
  const factionArray = A3U_SAVEDATA_FACTION_ORDER.map(side => factions[side].key);
  const params = buildParams(campaignDraft, campaignCatalog);

  // These four fields are the campaign-specific portion assembled by A3U's
  // setup dialog. Other new-game fields (HQ marker position, name and namespace
  // choice) require a live setup context and are deliberately not fabricated.
  const a3aSaveDataFields = {
    startType: 'new',
    factions: factionArray,
    addonVics: [],
    DLC: [],
    params
  };

  const payload = {
    format: FORMAT,
    status: 'validated-unapplied',
    target: {
      workshopId: campaignCatalog.target.workshopId || '3020755032',
      version: campaignCatalog.target.version,
      sourceCommit: campaignCatalog.target.gitCommit,
      worldId: world.worldId,
      missionClass: world.missionClass
    },
    catalogPins: {
      campaign: campaignCatalog.catalogRef,
      worlds: worldCatalog.catalogRef
    },
    drafts: {
      campaign: revisionRef(campaignDraft),
      worldSelection: revisionRef(worldSelectionDraft)
    },
    a3aSaveDataFields,
    fieldEvidence: {
      factionOrder: A3U_SAVEDATA_FACTION_ORDER,
      factionSource: 'A3A_fnc_setupFactionsTab getFactions: [Occ, Inv, Reb, Civ, Riv]',
      paramsSource: 'A3A_fnc_setupParamsTab getParams: [[configName, lbValue], ...]; omitted selectors are filled from pinned A3U defaults',
      addonVicsAndDlc: 'Explicit empty selections; campaign draft schema does not store optional addon/DLC content.',
      unappliedA3aSetupFields: NATIVE_SETUP_FIELDS,
      runtimeGates: [
        'A3A_setup_loadedPatches faction availability is not checked by this source-only builder.',
        'A3U runtime map climate and mission setup state are not checked.',
        'A3A_fnc_startGame has not consumed this payload.'
      ]
    }
  };

  const packageSha256 = sha256(canonicalJson(payload));
  return { ...payload, packageSha256 };
}

module.exports = {
  FORMAT,
  A3U_SAVEDATA_FACTION_ORDER,
  buildAntistasiCampaignPackage,
  canonicalJson
};
