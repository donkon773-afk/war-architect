'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const { createHash } = require('node:crypto');
const { stringifyEnfusionWorld } = require('../bridge/enfusion-json');
const { createServer } = require('../bridge/server');
const { createWorldService, emptySnapshot, emptyEquipment } = require('../bridge/world-service');

const prefab = '{1234567890ABCDEF}Prefabs/Vehicles/Vehicle.et';
const gear = () => ({ ...emptyEquipment(), captured: true, fuelCaptured: true, tanks: [
  { ownerId: '', managerIndex: 0, index: 0, tankId: 1, litres: 111 },
  { ownerId: '', managerIndex: 0, index: 1, tankId: 2, litres: 22.200000762939454 },
  { ownerId: '', managerIndex: 0, index: 2, tankId: 3, litres: 0 }
] });
const snapshot = () => ({ ...emptySnapshot(), playerPosition: [100, 1.25, -200], playerAngles: [0, 90, 0], playerHealth: 1, worldTime: 3600,
  operationPosition: [300, 0, 400], basePosition: [500, 0, 600], playerEquipment: gear(), operationSeconds: 20,
  entities: [{ id: 'vehicle', prefab, kind: 'purchase', name: 'BM21', reservationId: '', position: [10, 2, 30], angles: [0, 180, 0],
    health: 0, alive: false, teamId: 0, orderAction: 'HOLD', orderPosition: [40, 3, 60], equipment: gear() }] });

test('world float DTO fields use floating point tokens while counts, IDs and fractional precision retain their values', () => {
  const reply = { requestId: 'load', ok: true, revision: 1, snapshot: snapshot() };
  const canonical = JSON.stringify(reply);
  const wire = stringifyEnfusionWorld(reply);
  assert.deepEqual(JSON.parse(wire), reply);
  assert.equal(JSON.stringify(reply), canonical);
  for (const expected of ['"playerPosition":[100.0,1.25,-200.0]', '"playerAngles":[0.0,90.0,0.0]', '"playerHealth":1.0',
    '"worldTime":3600.0', '"operationPosition":[300.0,0.0,400.0]', '"basePosition":[500.0,0.0,600.0]',
    '"position":[10.0,2.0,30.0]', '"angles":[0.0,180.0,0.0]', '"health":0.0', '"orderPosition":[40.0,3.0,60.0]',
    '"litres":111.0', `"litres":${JSON.stringify(gear().tanks[1].litres)}`, '"litres":0.0', '"revision":1,', '"operationSeconds":20,', '"tankId":1,']) assert.ok(wire.includes(expected), expected);
  assert.equal((wire.match(/"litres":111\.0/g) || []).length, 2);
});

test('quoted JSON fragments, escaped strings and numeric fields outside the world float paths are never rewritten', () => {
  const note = '"litres":111, "health":0, path\\file\n"worldTime":3600';
  const reply = { requestId: note, message: note, litres: 111, health: 1, snapshot: { ...snapshot(), note, tanks: [{ litres: 111 }] } };
  const wire = stringifyEnfusionWorld(reply);
  assert.deepEqual(JSON.parse(wire), reply);
  assert.ok(wire.startsWith(`{"requestId":${JSON.stringify(note)}`));
  assert.ok(wire.includes('"litres":111,"health":1,'));
  assert.ok(wire.includes('"tanks":[{"litres":111}]'));
  assert.equal(stringifyEnfusionWorld({ snapshot: { worldTime: 1e21 } }), '{"snapshot":{"worldTime":1.0e+21}}');
  assert.equal(stringifyEnfusionWorld({ snapshot: { worldTime: 1e-7 } }), '{"snapshot":{"worldTime":1e-7}}');
});

test('HTTP LOAD preserves decimal fuel tokens without rewriting durable snapshot bytes or retry fingerprints', async t => {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), 'reforger-enfusion-json-'));
  t.after(async () => {
    assert.equal(path.dirname(path.resolve(directory)), path.resolve(os.tmpdir()));
    assert.match(path.basename(directory), /^reforger-enfusion-json-/);
    await fs.rm(directory, { recursive: true, force: true });
  });
  const service = createWorldService({ storageDir: directory });
  const input = { requestId: 'save', sessionId: 'AW2038-arland', mapId: 'arland', action: 'SAVE', expectedRevision: 0, snapshot: snapshot() };
  await service.handle(input);
  const file = path.join(directory, (await fs.readdir(directory)).find(name => name.endsWith('.json')));
  const before = await fs.readFile(file, 'utf8');
  assert.ok(before.includes('"litres":111,'));
  const recordBefore = JSON.parse(before);
  const server = createServer({ worldService: service });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => { server.closeAllConnections?.(); await new Promise(resolve => server.close(resolve)); });
  const endpoint = `http://127.0.0.1:${server.address().port}`;
  const response = await fetch(`${endpoint}/v1/world`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ ...input, requestId: 'load', action: 'LOAD' }) });
  assert.equal(response.status, 200);
  const wire = await response.text();
  assert.ok(wire.includes('"litres":111.0,'));
  assert.equal(JSON.parse(wire).snapshot.entities[0].equipment.tanks[0].litres, 111);
  assert.equal((await service.handle(input)).revision, 1);
  const after = await fs.readFile(file, 'utf8');
  assert.equal(after, before);
  assert.equal(JSON.parse(after).requests[0].hash, recordBefore.requests[0].hash);
  assert.equal(createHash('sha256').update(after).digest('hex'), createHash('sha256').update(before).digest('hex'));
  const health = await (await fetch(`${endpoint}/health`)).text();
  assert.ok(health.includes('"protocolVersion":1,'));
  assert.ok(!health.includes('"protocolVersion":1.0'));
});
