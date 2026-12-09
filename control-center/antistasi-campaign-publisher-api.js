'use strict';

const { buildSavedCampaignPackage } = require('./antistasi-campaign-package-api');
const { createPublisher } = require('./antistasi-campaign-publisher');
const { listActiveSessions, resolveActiveSession } = require('./antistasi-campaign-runtime');

function fail(message, statusCode = 400) {
  const error = new Error(message);
  error.statusCode = statusCode;
  throw error;
}

function exactKeys(value, expected, label) {
  if (!value || typeof value !== 'object' || Array.isArray(value)
      || Object.keys(value).length !== expected.length
      || expected.some(key => !Object.hasOwn(value, key))
      || Object.keys(value).some(key => !expected.includes(key))) fail(`${label} must contain exactly: ${expected.join(', ')}.`);
}

function sessionId(value) {
  if (typeof value !== 'string' || !/^[a-f0-9]{32}$/.test(value)) fail('sessionId must be a 32-character session ID.');
  return value;
}

async function activeCampaignSessions(options = {}) {
  return listActiveSessions(options);
}

async function publishSavedCampaignPackage(input, options = {}) {
  exactKeys(input, ['campaignDraft', 'worldSelectionDraft', 'sessionId'], 'Publish request');
  const id = sessionId(input.sessionId);
  const pkg = await (options.buildSavedCampaignPackage || buildSavedCampaignPackage)(
    { campaignDraft: input.campaignDraft, worldSelectionDraft: input.worldSelectionDraft },
    options.packageOptions
  );
  const binding = await resolveActiveSession(id, options);
  const publisher = (options.createPublisher || createPublisher)({
    env: binding.env,
    verifyRunningSession: options.verifyRunningSession,
    ...(options.publisherOptions || {})
  });
  return publisher.publish(pkg, id);
}

async function campaignPackageStatus(input, options = {}) {
  exactKeys(input, ['packageId', 'sessionId'], 'Status request');
  const id = sessionId(input.sessionId);
  const binding = await resolveActiveSession(id, options);
  const publisher = (options.createPublisher || createPublisher)({
    env: binding.env,
    verifyRunningSession: options.verifyRunningSession,
    ...(options.publisherOptions || {})
  });
  return publisher.status(input.packageId);
}

module.exports = { activeCampaignSessions, campaignPackageStatus, publishSavedCampaignPackage };
