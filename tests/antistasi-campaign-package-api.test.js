'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { buildSavedCampaignPackage } = require('../control-center/antistasi-campaign-package-api');

const campaignId = '5cfdc37e-b81e-4a53-a72c-476aa9f459b1';
const worldId = 'e5b47e49-2269-4b36-bc6c-fcc96d508b0a';

test('API loads by exact saved IDs, enforces current revisions, then builds server-side', async () => {
  const calls = [];
  const output = { format: 'war-architect-antistasi-campaign-package-v1', status: 'validated-unapplied', packageSha256: 'a'.repeat(64) };
  const result = await buildSavedCampaignPackage({
    campaignDraft: { id: campaignId, revision: 3 },
    worldSelectionDraft: { id: worldId, revision: 2 }
  }, {
    getCampaignDraft: async id => { calls.push(['campaign', id]); return { id, revision: 3 }; },
    getWorldSelectionDraft: async id => { calls.push(['world', id]); return { id, revision: 2 }; },
    buildPackage: async input => { calls.push(['build', input]); return output; }
  });

  assert.equal(result, output);
  assert.deepEqual(calls.map(call => call.slice(0, 2)), [
    ['campaign', campaignId], ['world', worldId],
    ['build', { campaignDraft: { id: campaignId, revision: 3 }, worldSelectionDraft: { id: worldId, revision: 2 } }]
  ]);
});

test('API rejects unsaved references, unknown fields, and a stale saved revision', async () => {
  await assert.rejects(() => buildSavedCampaignPackage({
    campaignDraft: { id: campaignId, revision: 0 },
    worldSelectionDraft: { id: worldId, revision: 1 }
  }), /revision 1 or later/);
  await assert.rejects(() => buildSavedCampaignPackage({
    campaignDraft: { id: campaignId, revision: 1, json: {} },
    worldSelectionDraft: { id: worldId, revision: 1 }
  }), /exactly: id, revision/);
  await assert.rejects(() => buildSavedCampaignPackage({
    campaignDraft: { id: campaignId, revision: 1 },
    worldSelectionDraft: { id: worldId, revision: 1 }
  }, {
    getCampaignDraft: async id => ({ id, revision: 2 }),
    getWorldSelectionDraft: async id => ({ id, revision: 1 }),
    buildPackage: () => assert.fail('stale refs must not reach builder')
  }), error => error.statusCode === 409 && /revision changed/.test(error.message));
});
