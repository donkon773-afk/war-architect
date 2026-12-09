'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { createCampaignService, validateCampaignRequest, campaignErrorReply, PRICES, MAX_CATALOG_ENTRIES, MAX_PURCHASE_ENTRIES, MAX_RESPONSE_BYTES } = require('../bridge/campaign-service');
const { createServer, parseArgs } = require('../bridge/server');

const RESOURCE = '{0123456789ABCDEF}Prefabs/Vehicles/Car.et';
const RESOURCE_TWO = '{FEDCBA9876543210}Prefabs/Characters/Rifleman.et';
const request = (action, requestId, extra = {}) => ({ requestId, sessionId: 'native-session', mapId: 'everon', action,
  factionId: '', operationId: '', eventId: '', eventType: '', targetId: '', entryId: '', prefab: '', reservationId: '', receiptId: '', spawned: false, quantity: 0, catalog: [], ...extra });
const registered = (extra = {}) => ({ id: 'us-car', name: 'US Car', factionId: 'US', category: 'cars', prefab: RESOURCE, ...extra });
const configured = (extra = {}) => ({ id: 'us-car', title: 'US Car', factionId: 'US', category: 'cars', prefab: RESOURCE, price: 200, available: true, serverVerified: true, ...extra });

async function temporary(t, options = {}) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'reforger-campaign-test-'));
  t.after(async () => {
    assert.equal(path.dirname(path.resolve(root)), path.resolve(os.tmpdir()));
    assert.match(path.basename(root), /^reforger-campaign-test-/);
    await fs.rm(root, { recursive: true, force: true });
  });
  return { root, service: createCampaignService({ storageDir: root, ...options }) };
}
async function expectCode(task, code) { await assert.rejects(task, error => error.code === code); }

test('native flat DTO initializes four usable side tasks and preserves faction, map and rank', async t => {
  const { service } = await temporary(t);
  const result = await service.handle(request('INIT', 'init', { factionId: 'AU' }));
  assert.equal(result.ok, true);
  assert.equal(result.state.supplies, 300);
  assert.equal(result.state.rank, 'SERGEANT');
  assert.equal(result.state.service, 'SOF');
  assert.equal(result.state.factionId, 'AU');
  assert.match(result.state.lore, /Австралийский/);
  assert.equal(result.operations.length, 12);
  const side = result.operations.filter(op => op.kind === 'side');
  assert.equal(side.length, 4);
  assert.deepEqual(new Set(side.map(op => op.objectiveType)), new Set(['recon', 'clear', 'rescue', 'defend']));
  assert.ok(side.every(op => op.available && op.targetId === op.id));
  assert.equal(result.catalog.length, 0);
  assert.deepEqual(result.reservation, { id: '', entryId: '', prefab: '', quantity: 0, cost: 0, status: '' });
  await expectCode(service.handle(request('INIT', 'change-faction', { factionId: 'UK' })), 'FACTION_CONFLICT');
});

test('world events award template rewards exactly once and replace completed side objectives', async t => {
  const { service } = await temporary(t);
  const init = await service.handle(request('INIT', 'init'));
  const op = init.operations.find(op => op.kind === 'side');
  await service.handle(request('SELECT_OPERATION', 'select', { operationId: op.id }));
  const event = request('WORLD_EVENT', 'resolve', { operationId: op.id, targetId: op.id, eventId: 'world-1', eventType: 'OBJECTIVE_COMPLETED' });
  const done = await service.handle(event);
  assert.equal(done.state.supplies, 300 + op.reward);
  assert.equal(done.state.activeOperationId, '');
  assert.equal(done.operations.filter(op => op.kind === 'side').length, 4);
  assert.ok(!done.operations.some(item => item.id === op.id));
  assert.deepEqual(await service.handle(event), done);
  const replay = await service.handle({ ...event, requestId: 'resolve-retry-new-http-id' });
  assert.equal(replay.state.supplies, done.state.supplies);
  await expectCode(service.handle({ ...event, requestId: 'tamper', eventType: 'OBJECTIVE_FAILED' }), 'CAMPAIGN_RULE_REJECTED');
  assert.throws(() => validateCampaignRequest({ ...event, reward: 99999 }));
});

test('failed native objective gives no reward, can retry, and rejects old failure event during new attempt', async t => {
  const { service } = await temporary(t);
  await service.handle(request('INIT', 'init'));
  await service.handle(request('SELECT_OPERATION', 'select', { operationId: 'main-01' }));
  const event = request('WORLD_EVENT', 'fail', { operationId: 'main-01', eventId: 'death-1', eventType: 'OBJECTIVE_FAILED' });
  const failed = await service.handle(event);
  assert.equal(failed.state.supplies, 300);
  assert.equal(failed.operations.find(op => op.id === 'main-01').status, 'failed');
  await service.handle(request('SELECT_OPERATION', 'retry', { operationId: 'main-01' }));
  await expectCode(service.handle({ ...event, requestId: 'late-failure' }), 'STALE_EVENT');
  const done = await service.handle({ ...event, requestId: 'completed', eventId: 'completion-2', eventType: 'OBJECTIVE_COMPLETED' });
  assert.equal(done.state.supplies, 460);
});

test('active operation and story prerequisites govern phase progression through all eight operations', async t => {
  const { service } = await temporary(t);
  await service.handle(request('INIT', 'init'));
  await expectCode(service.handle(request('WORLD_EVENT', 'fake', { operationId: 'main-01', eventId: 'fake', eventType: 'OBJECTIVE_COMPLETED' })), 'OPERATION_NOT_ACTIVE');
  await expectCode(service.handle(request('SELECT_OPERATION', 'skip', { operationId: 'main-05' })), 'CAMPAIGN_RULE_REJECTED');
  const phases = ['hold', 'hold', 'hold', 'reinforcements', 'liberation', 'liberation', 'liberation', 'secured'];
  for (let i = 1; i <= 8; i++) {
    const operationId = `main-0${i}`;
    await service.handle(request('SELECT_OPERATION', `select-${i}`, { operationId }));
    const result = await service.handle(request('WORLD_EVENT', `done-${i}`, { operationId, eventId: `event-${i}`, eventType: 'OBJECTIVE_COMPLETED' }));
    assert.equal(result.state.phase, phases[i - 1]);
  }
});

test('native catalog registration uses coalition whitelist and server prices; no fake prefab or supplied rewards', async t => {
  const { service } = await temporary(t);
  await service.handle(request('INIT', 'init'));
  const result = await service.handle(request('REGISTER_CATALOG', 'reg', { catalog: [registered(), registered({ id: 'us-armor', category: 'armor', prefab: RESOURCE_TWO })] }));
  assert.equal(result.catalog.find(entry => entry.id === 'us-car').cost, PRICES.cars);
  assert.equal(result.catalog.find(entry => entry.id === 'us-car').unlocked, true);
  assert.equal(result.catalog.find(entry => entry.id === 'us-armor').unlocked, false);
  assert.equal(result.catalog.find(entry => entry.id === 'us-armor').available, false);
  for (const entry of [registered({ factionId: 'USSR' }), registered({ prefab: 'Fake.et' }), registered({ prefab: '{0123456789ABCDEF}../Bad.et' }), registered({ price: 1 }), registered({ serverVerified: true })]) {
    await assert.rejects(service.handle(request('REGISTER_CATALOG', 'bad', { catalog: [entry] })));
  }
  await expectCode(service.handle(request('REGISTER_CATALOG', 'rebind', { catalog: [registered({ prefab: RESOURCE_TWO })] })), 'CATALOG_ID_CONFLICT');
  await expectCode(service.handle(request('REGISTER_CATALOG', 'dupe', { catalog: [registered(), registered()] })), 'DUPLICATE_CATALOG_ID');
});

test('configured coalition extends installed catalog without trusting factions from HTTP', async t => {
  const { service, root } = await temporary(t, { coalitionFactionIds: ['US', 'RHS_USAF'] });
  await service.handle(request('INIT', 'init'));
  const registeredResult = await service.handle(request('REGISTER_CATALOG', 'rhs', { catalog: [registered({ factionId: 'RHS_USAF' })] }));
  assert.equal(registeredResult.catalog[0].factionId, 'RHS_USAF');
  const restored = createCampaignService({ storageDir: root, coalitionFactionIds: ['US', 'RHS_USAF'] });
  assert.equal((await restored.handle(request('STATE', 'state'))).catalog[0].factionId, 'RHS_USAF');
  assert.throws(() => validateCampaignRequest(request('INIT', 'hack', { coalitionFactionIds: ['USSR'] })));
  assert.deepEqual(parseArgs(['--coalition', 'US,RHS_USAF']).coalitionFactionIds, ['US', 'RHS_USAF']);
  assert.throws(() => parseArgs(['--coalition', 'US,US']));
});

test('parallel purchase reservations cannot overspend; exact spawn receipt is required and failure refunds once', async t => {
  const { service } = await temporary(t, { catalogProvider: () => [configured()] });
  await service.handle(request('INIT', 'init'));
  const results = await Promise.allSettled(['a', 'b'].map(requestId => service.handle(request('RESERVE_PURCHASE', requestId, { entryId: 'us-car', quantity: 1 }))));
  assert.equal(results.filter(item => item.status === 'fulfilled').length, 1);
  const reserved = results.find(item => item.status === 'fulfilled').value;
  assert.equal(reserved.state.supplies, 100);
  assert.equal(reserved.reservation.prefab, RESOURCE);
  assert.equal(reserved.state.pendingPurchaseCount, 1);
  const settlement = request('SETTLE_PURCHASE', 'settle', { reservationId: reserved.reservation.id, entryId: 'us-car', prefab: RESOURCE, quantity: 1, spawned: false, receiptId: 'spawn-1' });
  await expectCode(service.handle({ ...settlement, requestId: 'bad-prefab', prefab: RESOURCE_TWO }), 'SPAWN_RECEIPT_MISMATCH');
  await expectCode(service.handle({ ...settlement, requestId: 'bad-count', quantity: 2 }), 'SPAWN_RECEIPT_MISMATCH');
  const refund = await service.handle(settlement);
  assert.equal(refund.state.supplies, 300);
  assert.equal(refund.reservation.status, 'refunded');
  assert.equal(refund.state.pendingPurchaseCount, 0);
  const replay = await service.handle({ ...settlement, requestId: 'settle-retry' });
  assert.equal(replay.state.supplies, 300);
  await expectCode(service.handle({ ...settlement, requestId: 'double-settle', spawned: true }), 'CAMPAIGN_RULE_REJECTED');
});

test('successful settlement consumes supply once and reservation retry survives service restart', async t => {
  const { service, root } = await temporary(t, { catalogProvider: () => [configured({ price: 35, category: 'infantry', prefab: RESOURCE_TWO })] });
  await service.handle(request('INIT', 'init'));
  const buy = request('RESERVE_PURCHASE', 'buy', { entryId: 'us-car', quantity: 9 });
  await expectCode(service.handle(buy), 'CAMPAIGN_RULE_REJECTED');
  buy.quantity = 2;
  const reserved = await service.handle(buy);
  const restarted = createCampaignService({ storageDir: root });
  assert.deepEqual(await restarted.handle(buy), reserved);
  const settled = await restarted.handle(request('SETTLE_PURCHASE', 'settle', { entryId: 'us-car', reservationId: reserved.reservation.id, quantity: 2, prefab: RESOURCE_TWO, receiptId: 'spawned-2', spawned: true }));
  assert.equal(settled.state.supplies, 230);
  assert.equal(settled.reservation.status, 'fulfilled');
  const files = await fs.readdir(root);
  assert.equal(files.filter(name => name.endsWith('.tmp')).length, 0);
  assert.equal(files.filter(name => name.endsWith('.json')).length, 1);
});

test('map/session save isolation, duplicate init serialization and request-id conflicts', async t => {
  const { service, root } = await temporary(t);
  const init = request('INIT', 'init');
  const results = await Promise.all([service.handle(init), service.handle(init)]);
  assert.deepEqual(results[0], results[1]);
  await expectCode(service.handle({ ...init, factionId: 'UK' }), 'REQUEST_ID_CONFLICT');
  await service.handle(request('INIT', 'init', { mapId: 'takistan' }));
  await service.handle(request('INIT', 'init', { sessionId: 'second-session' }));
  assert.equal((await fs.readdir(root)).length, 3);
  const restarted = createCampaignService({ storageDir: root });
  assert.equal((await restarted.handle(request('STATE', 'state', { mapId: 'takistan' }))).state.mapId, 'takistan');
  await expectCode(restarted.handle(request('STATE', 'unknown', { sessionId: 'missing' })), 'SESSION_NOT_INITIALIZED');
});

test('corrupted persisted save is not silently reset or overwritten', async t => {
  const { service, root } = await temporary(t);
  await service.handle(request('INIT', 'init'));
  const file = path.join(root, (await fs.readdir(root))[0]);
  const corrupt = '{invalid';
  await fs.writeFile(file, corrupt);
  await expectCode(service.handle(request('INIT', 'retry-init')), 'SAVE_INVALID');
  assert.equal(await fs.readFile(file, 'utf8'), corrupt);
});

test('catalog registration keeps 32 per batch and configurable session bounds with default 2048', async t => {
  assert.equal(MAX_CATALOG_ENTRIES, 2048);
  assert.equal(MAX_RESPONSE_BYTES, 2 * 1024 * 1024);
  const { service, root } = await temporary(t, { maxCatalogEntries: 40 });
  await service.handle(request('INIT', 'init'));
  await expectCode(service.handle(request('REGISTER_CATALOG', 'oversize', { catalog: Array.from({ length: 33 }, (_, i) => registered({ id: `entry-${i}` })) })), 'CATALOG_BATCH_LIMIT');
  await service.handle(request('REGISTER_CATALOG', 'batch-1', { catalog: Array.from({ length: 32 }, (_, i) => registered({ id: `entry-${i}` })) }));
  await service.handle(request('REGISTER_CATALOG', 'batch-2', { catalog: Array.from({ length: 8 }, (_, i) => registered({ id: `entry-${32 + i}` })) }));
  const state = await service.handle(request('CATALOG', 'catalog'));
  assert.equal(state.catalog.length, 40);
  await expectCode(service.handle(request('REGISTER_CATALOG', 'overflow', { catalog: [registered({ id: 'entry-40' })] })), 'CATALOG_LIMIT');
  const restarted = createCampaignService({ storageDir: root, maxCatalogEntries: 40 });
  assert.equal((await restarted.handle(request('STATE', 'restored'))).catalog.length, 40);
});

test('building and camp are hold-phase purchases with server prices and exact resource recovery fields', async t => {
  const { service, root } = await temporary(t);
  await service.handle(request('INIT', 'init'));
  const catalog = [
    registered({ id: 'BUILD_CAMP', name: 'Лагерь', category: 'camp' }),
    registered({ id: 'BUILD_SANDBAG', name: 'Мешки', category: 'building', prefab: RESOURCE_TWO }),
    registered({ id: 'BUILD_M2', name: 'M2', category: 'static' })
  ];
  const result = await service.handle(request('REGISTER_CATALOG', 'buildings', { catalog }));
  assert.equal(result.state.phase, 'hold');
  assert.ok(result.catalog.every(item => item.unlocked));
  assert.equal(result.catalog.find(item => item.id === 'BUILD_CAMP').cost, 100);
  assert.equal(result.catalog.find(item => item.id === 'BUILD_SANDBAG').cost, 70);
  assert.equal(result.catalog.find(item => item.id === 'BUILD_M2').cost, 110);
  const camp = await service.handle(request('RESERVE_PURCHASE', 'reserve-camp', { entryId: 'BUILD_CAMP', quantity: 1 }));
  const built = await service.handle(request('SETTLE_PURCHASE', 'settle-camp', { reservationId: camp.reservation.id, entryId: 'BUILD_CAMP', prefab: RESOURCE, quantity: 1, receiptId: 'camp-spawned', spawned: 1 }));
  const building = await service.handle(request('RESERVE_PURCHASE', 'reserve-building', { entryId: 'BUILD_SANDBAG', quantity: 1 }));
  const refunded = await service.handle(request('SETTLE_PURCHASE', 'settle-building', { reservationId: building.reservation.id, entryId: 'BUILD_SANDBAG', prefab: RESOURCE_TWO, quantity: 1, receiptId: 'building-failed', spawned: 0 }));
  const pending = await service.handle(request('RESERVE_PURCHASE', 'reserve-m2', { entryId: 'BUILD_M2', quantity: 1 }));
  const restarted = createCampaignService({ storageDir: root });
  const restored = await restarted.handle(request('INIT', 'recovery'));
  assert.equal(restored.purchases.length, 3);
  assert.equal(restored.reservation.id, '');
  assert.deepEqual(restored.purchases.find(item => item.id === camp.reservation.id), { id: camp.reservation.id, entryId: 'BUILD_CAMP', prefab: RESOURCE, category: 'camp', quantity: 1, cost: 100, status: 'fulfilled' });
  assert.equal(restored.purchases.find(item => item.id === building.reservation.id).status, 'refunded');
  assert.equal(restored.purchases.find(item => item.id === pending.reservation.id).status, 'reserved');
  assert.equal(restored.state.supplies, 90);
  assert.equal(built.purchases[0].status, 'fulfilled');
  assert.equal(refunded.purchases[1].status, 'refunded');
  assert.deepEqual(campaignErrorReply('error').purchases, []);
});

test('purchase history cap rejects only new reservations and never truncates recovery or blocks settlement', async t => {
  assert.equal(MAX_PURCHASE_ENTRIES, 512);
  const { service } = await temporary(t, { maxPurchaseEntries: 2, catalogProvider: () => [configured({ price: 1 })] });
  await service.handle(request('INIT', 'init'));
  const first = await service.handle(request('RESERVE_PURCHASE', 'buy-1', { entryId: 'us-car', quantity: 1 }));
  await service.handle(request('RESERVE_PURCHASE', 'buy-2', { entryId: 'us-car', quantity: 1 }));
  await expectCode(service.handle(request('RESERVE_PURCHASE', 'buy-3', { entryId: 'us-car', quantity: 1 })), 'PURCHASE_HISTORY_LIMIT');
  const settled = await service.handle(request('SETTLE_PURCHASE', 'settle-full', { entryId: 'us-car', reservationId: first.reservation.id, prefab: RESOURCE, quantity: 1, receiptId: 'refund-full', spawned: false }));
  assert.equal(settled.purchases.length, 2);
  assert.deepEqual(settled.purchases.map(item => item.status), ['refunded', 'reserved']);
  assert.equal((await service.handle(request('STATE', 'full-state'))).purchases.length, 2);
  const retry = await service.handle(request('RESERVE_PURCHASE', 'buy-1', { entryId: 'us-car', quantity: 1 }));
  assert.equal(retry.reservation.id, first.reservation.id);
});

test('pre-extension save and cached response migrate purchases field without resetting campaign state', async t => {
  const { service, root } = await temporary(t, { catalogProvider: () => [configured({ price: 1 })] });
  const init = request('INIT', 'old-init');
  await service.handle(init);
  const bought = await service.handle(request('RESERVE_PURCHASE', 'old-buy', { entryId: 'us-car', quantity: 1 }));
  const file = path.join(root, (await fs.readdir(root))[0]);
  const priorFormat = JSON.parse(await fs.readFile(file, 'utf8'));
  for (const entry of priorFormat.requests) delete entry.response.purchases;
  await fs.writeFile(file, JSON.stringify(priorFormat));
  const restarted = createCampaignService({ storageDir: root });
  const replay = await restarted.handle(request('RESERVE_PURCHASE', 'old-buy', { entryId: 'us-car', quantity: 1 }));
  assert.equal(replay.purchases.length, 1);
  assert.equal(replay.purchases[0].id, bought.reservation.id);
  assert.equal(replay.state.supplies, 299);
  assert.equal((await restarted.handle(request('STATE', 'new-state'))).state.supplies, 299);
});

test('state towns expose persisted per-town reputation with fixed empty error DTO and legacy replay migration', async t => {
  const { service, root } = await temporary(t);
  const init = request('INIT', 'town-init');
  const created = await service.handle(init);
  assert.deepEqual(created.state.towns, [
    { id: 'west_port', reputation: 35 }, { id: 'central_market', reputation: 0 }, { id: 'east_garrison', reputation: -35 }
  ]);
  const file = path.join(root, (await fs.readdir(root))[0]);
  const saved = JSON.parse(await fs.readFile(file, 'utf8'));
  saved.campaign.towns.west_port.reputation = 47;
  for (const entry of saved.requests) delete entry.response.state.towns;
  await fs.writeFile(file, JSON.stringify(saved));
  const restarted = createCampaignService({ storageDir: root });
  const current = await restarted.handle(request('STATE', 'town-state'));
  assert.equal(current.state.towns.find(town => town.id === 'west_port').reputation, 47);
  assert.equal(current.state.towns.find(town => town.id === 'east_garrison').reputation, -35);
  assert.deepEqual((await restarted.handle(init)).state.towns, current.state.towns);
  assert.deepEqual(campaignErrorReply('error').state.towns, []);
});

test('mock HTTP campaign runs without LLM and rejects browser, non-JSON and model-like reward requests', async t => {
  const { root } = await temporary(t);
  let llmCalls = 0;
  const server = createServer({ campaignStorageDir: root, interpret: () => { llmCalls++; throw new Error('Should not run'); } });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => { server.closeAllConnections?.(); await new Promise(resolve => server.close(resolve)); });
  const url = `http://127.0.0.1:${server.address().port}/v1/campaign`;
  const post = (body, headers = {}) => fetch(url, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body) });
  assert.equal((await post(request('INIT', 'init'))).status, 200);
  const response = await post(request('STATE', 'state'));
  assert.equal((await response.json()).operations.length, 12);
  assert.equal((await post(request('STATE', 'origin'), { origin: 'http://localhost' })).status, 403);
  assert.equal((await post(request('STATE', 'type'), { 'content-type': 'text/plain' })).status, 415);
  const illegal = await post(request('WORLD_EVENT', 'reward', { reward: 9999 }));
  assert.equal(illegal.status, 400);
  const rejected = await illegal.json();
  assert.equal(rejected.ok, false);
  assert.deepEqual(rejected.operations, []);
  assert.equal(rejected.state.activeOperationId, '');
  assert.equal(llmCalls, 0);
});
