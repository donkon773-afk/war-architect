'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {validateCampaignRequest} = require('../bridge/campaign-service');

test('real Enfusion JsonApiStruct INIT uses numeric bool and omits empty arrays', () => {
  const request = {requestId:'AW-91493-1',sessionId:'AW2038-arland',mapId:'arland',action:'INIT',factionId:'US',operationId:'',eventId:'',eventType:'',targetId:'',entryId:'',prefab:'',reservationId:'',receiptId:'',quantity:0,spawned:0};
  const parsed = validateCampaignRequest(request);
  assert.equal(parsed.spawned, false);
  assert.deepEqual(parsed.catalog, []);
  assert.equal(validateCampaignRequest({...request,spawned:1}).spawned, true);
  for (const invalid of [2,-1,'false','true',null]) assert.throws(() => validateCampaignRequest({...request,spawned:invalid}));
});
