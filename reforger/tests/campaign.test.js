'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const campaign = require('../campaign/campaign');

function fresh(mapId = 'everon', options = {}) {
  return campaign.createCampaign({mapId, capabilities: ['infantry', 'transport', 'engineer', 'signals'], ...options});
}
function complete(state, operationId, eventId = `complete:${operationId}`) {
  state = campaign.selectOperation(state, operationId);
  return campaign.resolveOperation(state, operationId, {outcome: 'success', eventId});
}
function progressTo(state, count) {
  for (let number = 1; number <= count; number++) state = complete(state, `main-0${number}`);
  return state;
}
// Synthetic test-only resource names. These are never shipped as game prefab bindings.
const rifleman = {id: 'fixture.rifleman', title: 'Fixture rifleman', factionId: 'US', category: 'infantry', prefab: '{1111111111111111}Tests/FixtureRifleman.et', price: 60, available: true, serverVerified: true};
const tank = {...rifleman, id: 'fixture.armor', title: 'Fixture armor', category: 'armor', prefab: '{2222222222222222}Tests/FixtureArmor.et', price: 240};

test('four isolated theaters have sergeant SOF profile and nine pending squad slots', () => {
  for (const mapId of ['everon', 'arland', 'kolguyev', 'takistan']) {
    const state = fresh(mapId);
    assert.equal(state.phase, 'hold');
    assert.deepEqual(state.player, {rank: 'SERGEANT', service: 'SOF'});
    assert.equal(state.squad.length, 9);
    assert.equal(new Set(state.squad.map(member => member.slot)).size, 9);
    assert.ok(state.squad.every(member => member.bindingStatus === 'pending-entity-spawn'));
    assert.ok(state.worldBindingStatus.includes('pending'));
    assert.equal(Object.keys(state.towns).length, 3);
  }
});

test('data uses verified smoke IDs without presenting them as custom campaign missions', () => {
  const maps = campaign.definition.maps;
  assert.equal(maps.everon.smokeScenarioId, '{59AD59368755F41A}Missions/21_GM_Eden.conf');
  assert.equal(maps.arland.smokeScenarioId, '{2BBBE828037C6F4B}Missions/22_GM_Arland.conf');
  assert.equal(maps.kolguyev.smokeScenarioId, '{F45C6C15D31252E6}Missions/27_GM_Cain.conf');
  assert.equal(maps.takistan.workshopId, '615EEBD9BDFEEE9B');
  assert.equal(maps.takistan.smokeScenarioId, '{AE093AC2115FA23D}Missions/Takistan_Gamemaster.conf');
  assert.equal(maps.takistan.dependencies.length, 2);
  assert.ok(Object.values(maps).every(map => map.smokeScenarioPurpose.includes('not this campaign')));
});

test('story cannot skip prerequisites and main rewards are granted only for active success', () => {
  const state = fresh();
  assert.throws(() => campaign.selectOperation(state, 'main-02'), /unavailable/);
  assert.throws(() => campaign.resolveOperation(state, 'main-01', {outcome: 'success', eventId: 'not-active'}), /not active/);
  const selected = campaign.selectOperation(state, 'main-01', {townId: 'west_port'});
  assert.equal(selected.supplies, state.supplies);
  const completed = campaign.resolveOperation(selected, 'main-01', {outcome: 'success', eventId: 'story-one'});
  assert.equal(completed.supplies, state.supplies + 160);
  assert.equal(completed.towns.west_port.reputation, state.towns.west_port.reputation + 5);
  assert.equal(state.operations['main-01'].status, 'available');
  assert.equal(state.revision, 0);
});

test('story phases change at confirmed milestones and preserve free side operations after finale', () => {
  let state = progressTo(fresh(), 3);
  assert.equal(state.phase, 'hold');
  state = complete(state, 'main-04');
  assert.equal(state.phase, 'reinforcements');
  state = complete(state, 'main-05');
  assert.equal(state.phase, 'liberation');
  state = complete(state, 'main-06');
  state = complete(state, 'main-07');
  state = complete(state, 'main-08');
  assert.equal(state.phase, 'secured');
  const side = campaign.createSideOperation(state, 'route_recon');
  state = complete(side.state, side.operationId);
  assert.equal(state.phase, 'secured');
  campaign.validateState(state);
});

test('exact event retries are idempotent, new completion IDs cannot double reward', () => {
  const selected = campaign.selectOperation(fresh(), 'main-01');
  const once = campaign.resolveOperation(selected, 'main-01', {outcome: 'success', eventId: 'reward-1'});
  const duplicate = campaign.resolveOperation(once, 'main-01', {outcome: 'success', eventId: 'reward-1'});
  assert.deepEqual(duplicate, once);
  assert.throws(() => campaign.resolveOperation(once, 'main-01', {outcome: 'success', eventId: 'reward-2'}), /not active/);
  assert.throws(() => campaign.resolveOperation(once, 'main-02', {outcome: 'success', eventId: 'reward-1'}), /reused/);
  assert.throws(() => campaign.selectOperation(once, 'main-01'), /unavailable/);
});

test('failure grants no reward and permits deliberate retry with a fresh result event', () => {
  let state = campaign.selectOperation(fresh(), 'main-01');
  state = campaign.resolveOperation(state, 'main-01', {outcome: 'failure', eventId: 'failed-1'});
  assert.equal(state.supplies, 300);
  assert.equal(state.phase, 'hold');
  state = campaign.selectOperation(state, 'main-01');
  state = campaign.resolveOperation(state, 'main-01', {outcome: 'success', eventId: 'retry-1'});
  assert.equal(state.supplies, 460);
  assert.equal(state.operations['main-01'].attempts, 2);
});

test('side templates instantiate separate operations and require confirmed capabilities', () => {
  assert.ok(campaign.definition.sideOperations.length >= 10);
  let state = fresh();
  assert.throws(() => campaign.createSideOperation(state, 'radar_sabotage'), /unavailable capability/);
  const first = campaign.createSideOperation(state, 'medical_aid', {townId: 'central_market'});
  state = complete(first.state, first.operationId, 'aid-1');
  const second = campaign.createSideOperation(state, 'medical_aid', {townId: 'central_market'});
  assert.notEqual(first.operationId, second.operationId);
  state = complete(second.state, second.operationId, 'aid-2');
  assert.equal(state.supplies, 440);
  assert.equal(state.towns.central_market.reputation, 32);
  assert.equal(state.operations['main-01'].status, 'available');
});

test('one active operation can be abandoned to select another without reward', () => {
  let state = campaign.selectOperation(fresh(), 'main-01');
  const side = campaign.createSideOperation(state, 'route_recon');
  state = side.state;
  assert.throws(() => campaign.selectOperation(state, side.operationId), /another operation/);
  state = campaign.abandonOperation(state, 'main-01');
  state = campaign.selectOperation(state, side.operationId);
  assert.equal(state.activeOperationId, side.operationId);
  assert.equal(state.supplies, 300);
});

test('town reputation is local, bounded and protected against repeated events', () => {
  const original = fresh();
  const state = campaign.adjustReputation(original, 'east_garrison', 200, {eventId: 'help-east'});
  assert.equal(state.towns.east_garrison.reputation, 100);
  assert.equal(state.towns.west_port.reputation, original.towns.west_port.reputation);
  assert.deepEqual(campaign.adjustReputation(state, 'east_garrison', 200, {eventId: 'help-east'}), state);
  assert.throws(() => campaign.adjustReputation(state, 'west_crossing', 10, {eventId: 'wrong-map'}), /unknown town/);
  assert.throws(() => campaign.adjustReputation(state, 'east_garrison', 1, {eventId: 'help-east'}), /reused/);
});

test('awareness controls game targeting uncertainty and strikes need installed capabilities', () => {
  let state = fresh();
  const low = campaign.assessExposure(state, {townId: 'east_garrison', dwellSeconds: 900, visibleToCivilians: true});
  state = campaign.adjustAwareness(state, 85, {eventId: 'observed', source: 'enemy-observer'});
  const high = campaign.assessExposure(state, {townId: 'east_garrison', dwellSeconds: 900, visibleToCivilians: true});
  assert.ok(high.positionUncertaintyM < low.positionUncertaintyM);
  assert.ok(high.civilianReportProbability > low.civilianReportProbability);
  assert.equal(high.airStrikeEligible, false);
  assert.equal(high.cruiseStrikeEligible, false);
  assert.equal(campaign.assessExposure(state, {townId: 'east_garrison', dwellSeconds: 900}).civilianReportProbability, 0);
  let equipped = fresh('everon', {capabilities: ['enemy_artillery', 'enemy_air_support', 'enemy_cruise_missiles']});
  equipped = campaign.adjustAwareness(equipped, 85, {eventId: 'equipped-observed'});
  const threat = campaign.assessExposure(equipped);
  assert.equal(threat.bombardmentEligible, true);
  assert.equal(threat.airStrikeEligible, true);
  assert.equal(threat.cruiseStrikeEligible, true);
});

test('catalog excludes unavailable, unverified and enemy entries and keeps declared categories', () => {
  const registry = [rifleman, tank,
    {...rifleman, id: 'enemy', factionId: 'USSR'},
    {...rifleman, id: 'missing', available: false},
    {...rifleman, id: 'unverified', serverVerified: false},
    {...tank, id: 'fixture.mlrs', category: 'mlrs', title: 'Fixture MLRS'}];
  const catalog = campaign.buildPurchaseCatalog(fresh(), registry);
  assert.equal(catalog.length, 3);
  assert.equal(catalog.find(item => item.id === 'fixture.mlrs').category, 'mlrs');
  assert.equal(catalog.find(item => item.id === rifleman.id).unlocked, true);
  assert.equal(catalog.find(item => item.id === tank.id).unlocked, false);
  assert.throws(() => campaign.buildPurchaseCatalog(fresh(), [{...rifleman, category: 'random'}]), /category/);
  assert.throws(() => campaign.buildPurchaseCatalog(fresh(), [rifleman, rifleman]), /duplicate/);
});

test('server coalition mapping can include additional mod factions without fixed list truncation', () => {
  const state = fresh('everon', {coalitionFactionIds: ['US', 'MOD_WESTERN_PARTNER']});
  const catalog = campaign.buildPurchaseCatalog(state, [rifleman, {...rifleman, id: 'fixture.partner', factionId: 'MOD_WESTERN_PARTNER'}]);
  assert.equal(catalog.length, 2);
});

test('purchase requires affordability and phase, reserves once, and preserves exact prefab', () => {
  const state = fresh();
  assert.throws(() => campaign.reservePurchase(state, [tank], tank.id, {orderId: 'tank-early'}), /locked/);
  assert.throws(() => campaign.reservePurchase(state, [rifleman], rifleman.id, {orderId: 'too-many', quantity: 6}), /insufficient/);
  const reserved = campaign.reservePurchase(state, [rifleman], rifleman.id, {orderId: 'squad-fill', quantity: 2});
  assert.equal(reserved.supplies, 180);
  assert.equal(reserved.purchases['squad-fill'].prefab, rifleman.prefab);
  assert.equal(reserved.purchases['squad-fill'].status, 'reserved');
  assert.deepEqual(campaign.reservePurchase(reserved, [rifleman], rifleman.id, {orderId: 'squad-fill', quantity: 2}), reserved);
  assert.throws(() => campaign.reservePurchase(reserved, [rifleman], rifleman.id, {orderId: 'squad-fill', quantity: 1}), /reused/);
  const phaseTwo = progressTo(state, 4);
  assert.equal(campaign.reservePurchase(phaseTwo, [tank], tank.id, {orderId: 'tank-arrived'}).purchases['tank-arrived'].status, 'reserved');
});

test('spawn failure refunds reservation once, successful receipt keeps the debit', () => {
  const reserved = campaign.reservePurchase(fresh(), [rifleman], rifleman.id, {orderId: 'order-1'});
  const refunded = campaign.settlePurchase(reserved, 'order-1', {success: false, receiptId: 'spawn-failed'});
  assert.equal(refunded.supplies, 300);
  assert.equal(refunded.purchases['order-1'].status, 'refunded');
  assert.deepEqual(campaign.settlePurchase(refunded, 'order-1', {success: false, receiptId: 'spawn-failed'}), refunded);
  assert.throws(() => campaign.settlePurchase(refunded, 'order-1', {success: false, receiptId: 'refund-again'}), /already settled/);
  const fulfilled = campaign.settlePurchase(reserved, 'order-1', {success: true, receiptId: 'spawn-ok'});
  assert.equal(fulfilled.supplies, 240);
  assert.equal(fulfilled.purchases['order-1'].status, 'fulfilled');
  assert.throws(() => campaign.settlePurchase(fulfilled, 'order-1', {success: false, receiptId: 'incorrect-refund'}), /already settled/);
});

test('versioned save roundtrip retains reservations and idempotency history', () => {
  let state = complete(fresh('takistan'), 'main-01');
  state = campaign.reservePurchase(state, [rifleman], rifleman.id, {orderId: 'pending-spawn'});
  const text = campaign.serializeCampaign(state);
  const restored = campaign.restoreCampaign(text, {expectedMapId: 'takistan', expectedCampaignId: 'takistan:default'});
  assert.deepEqual(restored, state);
  assert.equal(restored.purchases['pending-spawn'].status, 'reserved');
  assert.deepEqual(campaign.resolveOperation(restored, 'main-01', {outcome: 'success', eventId: 'complete:main-01'}), restored);
  assert.equal(campaign.settlePurchase(restored, 'pending-spawn', {success: false, receiptId: 'reconcile-after-restart'}).supplies, 460);
});

test('cross-map saves, unsupported versions and malformed balances are rejected', () => {
  const state = fresh('arland');
  const text = campaign.serializeCampaign(state);
  assert.throws(() => campaign.restoreCampaign(text, {expectedMapId: 'everon'}), /another map/);
  assert.throws(() => campaign.restoreCampaign(text, {expectedCampaignId: 'arland:another'}), /another campaign/);
  assert.throws(() => campaign.restoreCampaign(JSON.stringify({...state, version: 2})), /unsupported/);
  assert.throws(() => campaign.restoreCampaign(JSON.stringify({...state, supplies: -1})), /supplies/);
  assert.throws(() => campaign.restoreCampaign('{oops'), /malformed/);
  assert.throws(() => campaign.restoreCampaign(JSON.stringify({...state, phase: 'liberation'})), /milestones/);
});

test('invalid event and payload inputs cannot partially change state', () => {
  const state = fresh();
  const before = campaign.serializeCampaign(state);
  assert.throws(() => campaign.adjustAwareness(state, Number.NaN, {eventId: 'bad'}), /delta/);
  assert.throws(() => campaign.adjustReputation(state, 'west_port', 2, {eventId: '__proto__'}), /event id/);
  assert.throws(() => campaign.reservePurchase(state, [{...rifleman, price: -1}], rifleman.id, {orderId: 'bad-price'}), /price/);
  assert.equal(campaign.serializeCampaign(state), before);
});

test('save validation rejects an active story shortcut or a side counter that would reuse a rewarded ID', () => {
  const shortcut = fresh();
  shortcut.operations['main-08'].status = 'active';
  shortcut.activeOperationId = 'main-08';
  assert.throws(() => campaign.restoreCampaign(JSON.stringify(shortcut)), /another phase/);
  const skipped = fresh();
  skipped.operations['main-02'].status = 'active';
  skipped.activeOperationId = 'main-02';
  assert.throws(() => campaign.restoreCampaign(JSON.stringify(skipped)), /prerequisites/);
  const side = campaign.createSideOperation(fresh(), 'route_recon');
  const completed = complete(side.state, side.operationId);
  completed.nextSideOperation = 1;
  assert.throws(() => campaign.restoreCampaign(JSON.stringify(completed)), /overwrite/);
});
