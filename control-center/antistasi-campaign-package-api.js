'use strict';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function fail(message, statusCode = 400) {
  const error = new Error(message);
  error.statusCode = statusCode;
  throw error;
}

function exactObject(value, label, fields) {
  if (!value || typeof value !== 'object' || Array.isArray(value)
      || Object.keys(value).length !== fields.length
      || fields.some(field => !Object.hasOwn(value, field))
      || Object.keys(value).some(field => !fields.includes(field))) {
    fail(`${label} must contain exactly: ${fields.join(', ')}.`);
  }
}

function validateRef(value, label) {
  exactObject(value, label, ['id', 'revision']);
  if (typeof value.id !== 'string' || !uuid.test(value.id)
      || !Number.isInteger(value.revision) || value.revision < 1) {
    fail(`${label} must use a saved UUID and revision 1 or later.`);
  }
  return { id: value.id.toLowerCase(), revision: value.revision };
}

async function buildSavedCampaignPackage(input, options = {}) {
  exactObject(input, 'Campaign package request', ['campaignDraft', 'worldSelectionDraft']);
  const campaignRef = validateRef(input.campaignDraft, 'campaignDraft');
  const worldRef = validateRef(input.worldSelectionDraft, 'worldSelectionDraft');
  const getCampaignDraft = options.getCampaignDraft || require('./antistasi-campaign-draft-store').get;
  const getWorldSelectionDraft = options.getWorldSelectionDraft || require('./antistasi-world-selection-store').get;
  const buildPackage = options.buildPackage || require('./antistasi-campaign-package').buildAntistasiCampaignPackage;
  const [campaignDraft, worldSelectionDraft] = await Promise.all([
    getCampaignDraft(campaignRef.id),
    getWorldSelectionDraft(worldRef.id)
  ]);
  if (campaignDraft.revision !== campaignRef.revision) {
    fail('Campaign draft revision changed. Reload the saved draft and try again.', 409);
  }
  if (worldSelectionDraft.revision !== worldRef.revision) {
    fail('World-selection draft revision changed. Reload the saved draft and try again.', 409);
  }
  return buildPackage({ campaignDraft, worldSelectionDraft });
}

module.exports = { buildSavedCampaignPackage };
