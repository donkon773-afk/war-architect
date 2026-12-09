'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const net = require('node:net');
const { createHash } = require('node:crypto');
const { spawn } = require('node:child_process');
const { createWorldService, validateSnapshot, validateWorldRequest, emptySnapshot, emptyEquipment } = require('../bridge/world-service');
const { createServer, parseArgs } = require('../bridge/server');

const PREFAB = '{0123456789ABCDEF}Prefabs/Characters/US/Rifleman.et';
const OTHER = '{FEDCBA9876543210}Prefabs/Structures/Camp.et';
const entity = (extra = {}) => ({ id: 'squad-1', prefab: PREFAB, kind: 'squad', name: 'Медик', position: [123.5, 10, 400], angles: [0, 180, 0], health: 0.8, alive: 1, teamId: 1, orderAction: 'HOLD', orderPosition: [120, 10, 400], reservationId: '', ...extra });
const snapshot = (extra = {}) => ({ ...emptySnapshot(), playerPosition: [100, 10, 300], playerAngles: [0, 90, 0], playerHealth: 0.9,
  entities: [entity(), entity({ id: 'camp-1', prefab: OTHER, kind: 'camp', name: 'Западный лагерь', reservationId: 'purchase-1', teamId: 0, alive: 0, health: 0, orderAction: 'NONE' })],
  operationId: 'main-04', operationKind: 'defend', operationPosition: [1000, 20, 1200], operationSeconds: 100,
  holdSeconds: 30, rescueFollowing: 0, basePosition: [90, 10, 290], worldTime: 1234.5, buildSerial: 7,
  towns: [{ id: 'west_port', reputation: 42, reportedCooldown: 12 }], airNextSeconds: 270, campaignRevision: 15,
  stocks: [{ entityId: 'camp-1', itemPrefab: PREFAB, quantity: 3 }], ...extra });
const request = (action = 'SAVE', requestId = 'save-1', extra = {}) => ({ requestId, sessionId: 'AW2038-everon', mapId: 'everon', action, expectedRevision: 0, snapshot: action === 'SAVE' ? snapshot() : emptySnapshot(), ...extra });
const expectCode = (promise, code) => assert.rejects(promise, error => error.code === code);
const RIFLE = '{1000000000000001}Prefabs/Weapons/Rifles/Rifle.et';
const MAGAZINE = '{1000000000000002}Prefabs/Weapons/Magazines/Magazine.et';
const BACKPACK = '{1000000000000003}Prefabs/Items/Backpack.et';
const ROCKET = '{2000000000000001}Prefabs/Weapons/Ammo/Rocket_HE.et';
const POD = '{2000000000000002}Prefabs/Weapons/Launchers/Pod.et';
const item = (extra = {}) => ({ id: 'I0', parentId: 'ROOT', storageIndex: 0, slotId: -1, prefab: BACKPACK, ammoCount: -1, ...extra });
const muzzle = (extra = {}) => ({ index: 0, ammoCount: 13, magazinePrefab: MAGAZINE, chambered: [1, 0], fireMode: 2, ...extra });
const weapon = (extra = {}) => ({ ownerId: 'ROOT', prefab: RIFLE, ordinal: 0, muzzles: [muzzle()], ...extra });
const tank = (extra = {}) => ({ managerIndex: 0, index: 0, tankId: 10, litres: 0, ...extra });
const equipment = (extra = {}) => ({ ...emptyEquipment(), captured: true, ...extra });
const armament = (extra = {}) => ({ type: 'WCS_PROJECTILE_QUEUE', ownerId: 'ROOT', prefab: POD, ordinal: 0, projectiles: ['', ROCKET, ''], ...extra });
const carriedEquipment = () => equipment({
  items: [
    item({ id: 'pack', slotId: 0 }),
    item({ id: 'pouch', parentId: 'pack', slotId: 0 }),
    item({ id: 'spare', parentId: 'pouch', slotId: 0, prefab: MAGAZINE, ammoCount: 7 }),
    item({ id: 'rifle', slotId: 1, prefab: RIFLE }),
    item({ id: 'loaded', parentId: 'rifle', slotId: 0, prefab: MAGAZINE, ammoCount: 13 })
  ],
  weapons: [weapon({ ownerId: 'rifle' })], activeWeaponId: 'rifle'
});

async function temporary(t) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'reforger-world-test-'));
  t.after(async () => {
    assert.equal(path.dirname(path.resolve(root)), path.resolve(os.tmpdir()));
    assert.match(path.basename(root), /^reforger-world-test-/);
    await fs.rm(root, { recursive: true, force: true });
  });
  return { root, service: createWorldService({ storageDir: root }) };
}

test('LOAD missing has a complete fixed empty DTO and does not create a world save', async t => {
  const { root, service } = await temporary(t);
  const result = await service.handle(request('LOAD', 'load'));
  assert.equal(result.ok, true);
  assert.equal(result.worldExists, false);
  assert.equal(result.revision, 0);
  assert.deepEqual(result.snapshot, emptySnapshot());
  assert.deepEqual(await fs.readdir(root), []);
  assert.equal(parseArgs(['--world-state-dir', root]).worldStorageDir, root);
});

test('SAVE acknowledgement and restart LOAD preserve owned entities, tombstones, orders, camps and objective progress', async t => {
  const { root, service } = await temporary(t);
  const input = request();
  const result = await service.handle(input);
  assert.equal(result.worldExists, true);
  assert.equal(result.revision, 1);
  assert.deepEqual(result.snapshot, emptySnapshot());
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(input.snapshot));
  assert.equal(loaded.snapshot.entities[0].alive, true);
  assert.equal(loaded.snapshot.entities[1].alive, false);
  assert.equal(loaded.snapshot.entities[1].reservationId, 'purchase-1');
  assert.equal(loaded.snapshot.holdSeconds, 30);
  assert.equal(loaded.snapshot.campaignRevision, 15);
  assert.deepEqual(loaded.snapshot.stocks, input.snapshot.stocks);
});

test('optimistic revision allows only one concurrent writer and rejected stale save leaves data intact', async t => {
  const { service } = await temporary(t);
  const results = await Promise.allSettled([
    service.handle(request('SAVE', 'a', { snapshot: snapshot({ buildSerial: 8 }) })),
    service.handle(request('SAVE', 'b', { snapshot: snapshot({ buildSerial: 9 }) }))
  ]);
  assert.equal(results.filter(item => item.status === 'fulfilled').length, 1);
  assert.equal(results.find(item => item.status === 'rejected').reason.code, 'WORLD_REVISION_CONFLICT');
  const before = await service.handle(request('LOAD', 'before'));
  await expectCode(service.handle(request('SAVE', 'stale')), 'WORLD_REVISION_CONFLICT');
  const after = await service.handle(request('LOAD', 'after'));
  assert.equal(after.revision, before.revision);
  assert.deepEqual(after.snapshot, before.snapshot);
});

test('same request retries idempotently across restart and after a newer save; changed contents conflict', async t => {
  const { root, service } = await temporary(t);
  const original = request();
  const pair = await Promise.all([service.handle(original), service.handle(original)]);
  assert.deepEqual(pair[0], pair[1]);
  await service.handle(request('SAVE', 'save-2', { expectedRevision: 1, snapshot: snapshot({ buildSerial: 8 }) }));
  const restarted = createWorldService({ storageDir: root });
  assert.deepEqual(await restarted.handle(original), pair[0]);
  assert.equal((await restarted.handle(request('LOAD', 'latest'))).revision, 2);
  await expectCode(restarted.handle({ ...original, snapshot: snapshot({ playerHealth: 0.4 }) }), 'REQUEST_ID_CONFLICT');
});

test('each successful replacement retains the previous validated snapshot as atomic backup', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request());
  const name = (await fs.readdir(root)).find(name => name.endsWith('.json'));
  const firstBytes = await fs.readFile(path.join(root, name), 'utf8');
  await service.handle(request('SAVE', 'save-2', { expectedRevision: 1, snapshot: snapshot({ worldTime: 5000 }) }));
  assert.equal(await fs.readFile(path.join(root, `${name}.bak`), 'utf8'), firstBytes);
  assert.equal(JSON.parse(await fs.readFile(path.join(root, name), 'utf8')).revision, 2);
  assert.equal((await fs.readdir(root)).filter(name => name.endsWith('.tmp')).length, 0);
});

test('corrupt primary is preserved along with good backup and never overwritten by SAVE', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request());
  await service.handle(request('SAVE', 'save-2', { expectedRevision: 1 }));
  const name = (await fs.readdir(root)).find(name => name.endsWith('.json'));
  const file = path.join(root, name);
  const backup = await fs.readFile(`${file}.bak`, 'utf8');
  await fs.writeFile(file, '{broken');
  await expectCode(service.handle(request('LOAD', 'load-corrupt')), 'WORLD_SAVE_INVALID');
  await expectCode(service.handle(request('SAVE', 'overwrite-corrupt', { expectedRevision: 2 })), 'WORLD_SAVE_INVALID');
  assert.equal(await fs.readFile(file, 'utf8'), '{broken');
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), backup);
});

test('a missing primary with a backup fails explicitly rather than silently creating an empty world', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request());
  await service.handle(request('SAVE', 'save-2', { expectedRevision: 1 }));
  const name = (await fs.readdir(root)).find(name => name.endsWith('.json'));
  await fs.unlink(path.join(root, name));
  await expectCode(service.handle(request('LOAD', 'load')), 'WORLD_PRIMARY_MISSING');
  await expectCode(service.handle(request('SAVE', 'reinitialize')), 'WORLD_PRIMARY_MISSING');
});

test('maps and sessions stay isolated and path traversal cannot create a save path', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request());
  await service.handle(request('SAVE', 'save-1', { mapId: 'takistan', snapshot: snapshot({ buildSerial: 12 }) }));
  await service.handle(request('SAVE', 'save-1', { sessionId: 'another-session', snapshot: snapshot({ buildSerial: 13 }) }));
  assert.equal((await fs.readdir(root)).length, 3);
  assert.equal((await service.handle(request('LOAD', 'load', { mapId: 'takistan' }))).snapshot.buildSerial, 12);
  assert.equal((await service.handle(request('LOAD', 'load', { sessionId: 'another-session' }))).snapshot.buildSerial, 13);
  await assert.rejects(service.handle(request('SAVE', 'bad', { sessionId: '../../escape' })));
  assert.ok((await fs.readdir(root)).every(name => /^[a-f0-9]{64}\.json$/.test(name)));
});

test('strict snapshot validation rejects forged budgets, malformed resources, duplicate entities, nonfinite vectors and unknown enums', () => {
  for (const bad of [
    snapshot({ supplies: 99999 }), snapshot({ buildCredits: 500 }), snapshot({ schemaVersion: 2 }),
    snapshot({ playerPosition: [0, 1] }), snapshot({ playerPosition: [Infinity, 0, 1] }), snapshot({ playerPosition: [1000001, 0, 0] }),
    snapshot({ playerHealth: 2 }), snapshot({ entities: [entity(), entity()] }),
    snapshot({ entities: [entity({ prefab: 'Prefabs/Unknown.et' })] }), snapshot({ entities: [entity({ prefab: '{0123456789ABCDEF}../Bad.et' })] }),
    snapshot({ entities: [entity({ kind: 'EXEC' })] }), snapshot({ entities: [entity({ orderAction: 'SCRIPT' })] }),
    snapshot({ entities: [entity({ alive: 'false' })] }), snapshot({ entities: [entity({ angles: [0, NaN, 0] })] }),
    snapshot({ stocks: [{ entityId: 'missing', itemPrefab: PREFAB, quantity: 2 }] }),
    snapshot({ towns: [{ id: 'town', reputation: 101, reportedCooldown: 0 }] }),
    snapshot({ entities: Array.from({ length: 513 }, (_, i) => entity({ id: `entity-${i}` })) })
  ]) assert.throws(() => validateSnapshot(bad));
  assert.throws(() => validateWorldRequest(request('SAVE', 'no-cas', { expectedRevision: undefined })));
  assert.throws(() => validateWorldRequest(request('DELETE', 'delete')));
});

test('512 entities plus stocks fit the fixed DTO; one extra entity is rejected', async t => {
  const { service } = await temporary(t);
  const large = snapshot({ entities: Array.from({ length: 512 }, (_, i) => entity({ id: `entity-${i}`, kind: i % 2 ? 'civilian' : 'enemy' })), stocks: [] });
  const result = await service.handle(request('SAVE', 'large', { snapshot: large }));
  assert.equal(result.ok, true);
  assert.equal((await service.handle(request('LOAD', 'load'))).snapshot.entities.length, 512);
});

test('equipment survives restart with nested containers, partial magazines, chambers and separate empty fuel tanks', async t => {
  const { root, service } = await temporary(t);
  const saved = snapshot({
    playerEquipment: carriedEquipment(), stocks: [],
    entities: [entity({ equipment: equipment({ fuelCaptured: 1, tanks: [tank(), tank({ index: 1, tankId: 11, litres: 12.75 })], weapons: [weapon({ muzzles: [muzzle({ ammoCount: 0, magazinePrefab: '', chambered: [0] })] })] }) })]
  });
  await service.handle(request('SAVE', 'equipment', { snapshot: saved }));
  const loaded = await createWorldService({ storageDir: root }).handle(request('LOAD', 'equipment-load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(saved));
  assert.equal(loaded.snapshot.playerEquipment.items.find(entry => entry.id === 'spare').parentId, 'pouch');
  assert.equal(loaded.snapshot.playerEquipment.items.find(entry => entry.id === 'spare').ammoCount, 7);
  assert.equal(loaded.snapshot.playerEquipment.weapons[0].muzzles[0].ammoCount, 13);
  assert.deepEqual(loaded.snapshot.playerEquipment.weapons[0].muzzles[0].chambered, [true, false]);
  assert.equal(loaded.snapshot.playerEquipment.activeWeaponId, 'rifle');
  assert.equal(loaded.snapshot.entities[0].equipment.tanks[0].litres, 0);
  assert.equal(loaded.snapshot.entities[0].equipment.tanks[1].litres, 12.75);
  assert.equal(loaded.snapshot.entities[0].equipment.weapons[0].muzzles[0].ammoCount, 0);
});

test('captured empty equipment differs from legacy uncaptured and participates in CAS and request identity', async t => {
  const { service } = await temporary(t);
  const input = request('SAVE', 'empty-equipment', { snapshot: snapshot({ playerEquipment: equipment({ captured: 1 }) }) });
  await service.handle(input);
  const loaded = await service.handle(request('LOAD', 'empty-load'));
  assert.deepEqual(loaded.snapshot.playerEquipment, equipment());
  assert.deepEqual(loaded.snapshot.entities[0].equipment, emptyEquipment());
  await expectCode(service.handle({ ...input, snapshot: snapshot() }), 'REQUEST_ID_CONFLICT');
  await expectCode(service.handle(request('SAVE', 'stale-inventory', { snapshot: snapshot({ playerEquipment: carriedEquipment() }) })), 'WORLD_REVISION_CONFLICT');
  assert.deepEqual((await service.handle(request('LOAD', 'empty-still'))).snapshot.playerEquipment.items, []);
  await service.handle(request('SAVE', 'gear-now', { expectedRevision: 1, snapshot: snapshot({ playerEquipment: carriedEquipment() }) }));
  assert.equal((await service.handle(request('LOAD', 'gear-loaded'))).snapshot.playerEquipment.items.length, 5);
});

test('pre-equipment schema1 saves load without rewriting and retain idempotent retries from the previous bridge', async t => {
  const { root, service } = await temporary(t);
  const input = request('SAVE', 'legacy-save');
  await service.handle(input);
  const name = (await fs.readdir(root)).find(name => name.endsWith('.json'));
  const file = path.join(root, name);
  const record = JSON.parse(await fs.readFile(file, 'utf8'));
  const oldRequest = validateWorldRequest(input);
  delete oldRequest.snapshot.playerEquipment;
  for (const entry of oldRequest.snapshot.entities) delete entry.equipment;
  record.snapshot = oldRequest.snapshot;
  record.requests[0].hash = createHash('sha256').update(JSON.stringify(oldRequest)).digest('hex');
  const legacyBytes = `${JSON.stringify(record)}\n`;
  await fs.writeFile(file, legacyBytes);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'legacy-load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(oldRequest.snapshot));
  assert.deepEqual(loaded.snapshot.playerEquipment, emptyEquipment());
  assert.ok(loaded.snapshot.entities.every(entry => !entry.equipment.captured));
  assert.equal((await restarted.handle(oldRequest)).revision, 1);
  assert.equal((await restarted.handle(input)).revision, 1);
  assert.equal(await fs.readFile(file, 'utf8'), legacyBytes);
  await expectCode(restarted.handle({ ...input, snapshot: snapshot({ playerEquipment: equipment() }) }), 'REQUEST_ID_CONFLICT');
  await restarted.handle(request('SAVE', 'new-equipment', { expectedRevision: 1, snapshot: snapshot({ playerEquipment: carriedEquipment() }) }));
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), legacyBytes);
});

test('equipment validation rejects cycles, missing or future parents, colliding slots and invalid owner references', () => {
  const invalidEquipment = [
    equipment({ items: [item({ parentId: 'missing' })] }),
    equipment({ items: [item({ parentId: 'I0' })] }),
    equipment({ items: [item({ id: 'A', parentId: 'B' }), item({ id: 'B', parentId: 'A' })] }),
    equipment({ items: [item({ id: 'A', parentId: 'B' }), item({ id: 'B' })] }),
    equipment({ items: [item({ id: 'ROOT' })] }),
    equipment({ items: [item(), item()] }),
    equipment({ items: [item({ id: 'A', slotId: 1 }), item({ id: 'B', slotId: 1 })] }),
    equipment({ items: Array.from({ length: 17 }, (_, i) => item({ id: `I${i}`, parentId: i ? `I${i - 1}` : 'ROOT' })) }),
    equipment({ activeWeaponId: 'missing' }), equipment({ activeWeaponId: 'ROOT' }),
    equipment({ weapons: [weapon({ ownerId: 'unknown' })] }),
    equipment({ weapons: [weapon(), weapon()] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle(), muzzle()] })] }),
    equipment({ fuelCaptured: true, tanks: [tank(), tank({ index: 1 })] }),
    equipment({ fuelCaptured: true, tanks: [tank(), tank({ tankId: 11 })] })
  ];
  for (const data of invalidEquipment) assert.throws(() => validateSnapshot(snapshot({ playerEquipment: data })), undefined, JSON.stringify(data));
  assert.throws(() => validateSnapshot(snapshot({ playerEquipment: equipment({ items: [item({ parentId: 'squad-1' })] }) })));
  assert.throws(() => validateSnapshot(snapshot({ entities: [entity({ equipment: equipment({ items: [item({ parentId: 'player-item' })] }) })], stocks: [], playerEquipment: equipment({ items: [item({ id: 'player-item' })] }) })));
  const depth16 = equipment({ items: Array.from({ length: 16 }, (_, i) => item({ id: `I${i}`, parentId: i ? `I${i - 1}` : 'ROOT' })) });
  assert.equal(validateSnapshot(snapshot({ playerEquipment: depth16 })).playerEquipment.items.length, 16);
});

test('equipment bounds reject malformed resources, negative ammunition, contradictory flags and oversized arrays', () => {
  const bad = [
    null, equipment({ captured: 'true' }), equipment({ unknown: 1 }),
    equipment({ captured: false, items: [item()] }), equipment({ captured: false, fuelCaptured: true }),
    equipment({ tanks: [tank()] }),
    equipment({ items: [item({ prefab: 'Prefabs/Item.et' })] }),
    equipment({ items: [item({ ammoCount: -2 })] }), equipment({ items: [item({ ammoCount: 1000001 })] }),
    equipment({ items: [item({ storageIndex: 256 })] }), equipment({ items: [item({ slotId: 65536 })] }),
    equipment({ items: Array.from({ length: 257 }, (_, i) => item({ id: `I${i}` })) }),
    equipment({ weapons: Array.from({ length: 65 }, (_, i) => weapon({ ordinal: i })) }),
    equipment({ weapons: [weapon({ muzzles: Array.from({ length: 33 }, (_, i) => muzzle({ index: i })) })] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle({ chambered: Array(129).fill(false) })] })] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle({ chambered: [2] })] })] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle({ ammoCount: -1 })] })] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle({ magazinePrefab: '../Magazine.et' })] })] }),
    equipment({ weapons: [weapon({ muzzles: [muzzle({ fireMode: 256 })] })] }),
    equipment({ fuelCaptured: true, tanks: [tank({ litres: -1 })] }),
    equipment({ fuelCaptured: true, tanks: [tank({ litres: Infinity })] }),
    equipment({ fuelCaptured: true, tanks: Array.from({ length: 33 }, (_, i) => tank({ index: i, tankId: i })) })
  ];
  for (const data of bad) assert.throws(() => validateSnapshot(snapshot({ playerEquipment: data })));
});

test('native rocket ejector saves 40 individual barrels, empty slots and selected barrel across restart', async t => {
  const { root, service } = await temporary(t);
  const rocketA = '{2000000000000001}Prefabs/Weapons/Ammo/Rocket_HE.et';
  const rocketB = '{2000000000000002}Prefabs/Weapons/Ammo/Rocket_Smoke.et';
  const projectiles = Array.from({ length: 40 }, (_, i) => i % 3 === 0 ? '' : i % 2 ? rocketA : rocketB);
  const rocketMuzzle = muzzle({ ammoCount: 26, magazinePrefab: '', chambered: projectiles.map(Boolean), barrelProjectiles: projectiles, currentBarrel: 17 });
  const saved = snapshot({ stocks: [], entities: [entity({ kind: 'purchase', equipment: equipment({ weapons: [weapon({ muzzles: [rocketMuzzle] })] }) })] });
  await service.handle(request('SAVE', 'rocket-barrels', { snapshot: saved }));
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'rocket-load'));
  assert.deepEqual(loaded.snapshot.entities[0].equipment.weapons[0].muzzles[0], rocketMuzzle);
  assert.equal(loaded.snapshot.entities[0].equipment.weapons[0].muzzles[0].barrelProjectiles[0], '');
  assert.equal((await restarted.handle(request('SAVE', 'rocket-barrels', { snapshot: saved }))).revision, 1);
  const changed = structuredClone(saved); changed.entities[0].equipment.weapons[0].muzzles[0].currentBarrel = 18;
  await expectCode(restarted.handle(request('SAVE', 'rocket-barrels', { snapshot: changed })), 'REQUEST_ID_CONFLICT');
});

test('explicit projectile arrays require exact resources, equal chamber length and a bounded selected barrel', () => {
  const rocket = '{2000000000000001}Prefabs/Weapons/Ammo/Rocket.et';
  const bad = [
    { barrelProjectiles: [rocket], currentBarrel: 0, chambered: [] },
    { barrelProjectiles: [rocket], currentBarrel: 1, chambered: [1] },
    { barrelProjectiles: [], currentBarrel: 0 },
    { barrelProjectiles: [null], currentBarrel: 0, chambered: [0] },
    { barrelProjectiles: ['Prefabs/Rocket.et'], currentBarrel: 0, chambered: [1] },
    { barrelProjectiles: ['{2000000000000001}../Rocket.et'], currentBarrel: 0, chambered: [1] },
    { barrelProjectiles: Array(129).fill(''), currentBarrel: 0, chambered: Array(129).fill(false) },
    { barrelProjectiles: Array(128).fill(''), currentBarrel: 128, chambered: Array(128).fill(false) },
    { currentBarrel: -2 }, { currentBarrel: 0.5 }, { barrelProjectiles: null }
  ];
  const asSnapshot = value => snapshot({ playerEquipment: equipment({ weapons: [weapon({ muzzles: [muzzle(value)] })] }) });
  for (const value of bad) assert.throws(() => validateSnapshot(asSnapshot(value)), undefined, JSON.stringify(value));
  const maximum = validateSnapshot(asSnapshot({ barrelProjectiles: Array(128).fill(''), currentBarrel: 127, chambered: Array(128).fill(false) }));
  assert.equal(maximum.playerEquipment.weapons[0].muzzles[0].barrelProjectiles.length, 128);
  const unselected = validateSnapshot(asSnapshot({ barrelProjectiles: ['', ''], currentBarrel: -1, chambered: [false, false] }));
  assert.equal(unselected.playerEquipment.weapons[0].muzzles[0].currentBarrel, -1);
  const legacy = validateSnapshot(asSnapshot({})).playerEquipment.weapons[0].muzzles[0];
  assert.deepEqual(legacy.barrelProjectiles, []); assert.equal(legacy.currentBarrel, -1);
});

test('version 0.3 equipment snapshots keep their exact bytes and prior retry fingerprints after barrel migration', async t => {
  const { root, service } = await temporary(t);
  const input = request('SAVE', 'v03-save', { snapshot: snapshot({ playerEquipment: { ...carriedEquipment(), fuelCaptured: true, tanks: [tank({ litres: 27 })] }, entities: [entity({ equipment: equipment({ weapons: [weapon()] }) })], stocks: [] }) });
  await service.handle(input);
  const file = path.join(root, (await fs.readdir(root)).find(name => name.endsWith('.json')));
  const record = JSON.parse(await fs.readFile(file, 'utf8'));
  const oldRequest = validateWorldRequest(input);
  const owners = [oldRequest.snapshot.playerEquipment, ...oldRequest.snapshot.entities.map(entity => entity.equipment)];
  for (const owner of owners) {
    delete owner.customArmamentsCaptured; delete owner.customArmaments;
    for (const savedTank of owner.tanks) delete savedTank.ownerId;
    for (const savedWeapon of owner.weapons) for (const savedMuzzle of savedWeapon.muzzles) {
      delete savedMuzzle.barrelProjectiles; delete savedMuzzle.currentBarrel;
    }
  }
  record.snapshot = oldRequest.snapshot;
  record.requests[0].hash = createHash('sha256').update(JSON.stringify(oldRequest)).digest('hex');
  const oldBytes = `${JSON.stringify(record)}\n`; await fs.writeFile(file, oldBytes);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'v03-load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(oldRequest.snapshot));
  assert.equal((await restarted.handle(oldRequest)).revision, 1);
  assert.equal((await restarted.handle(input)).revision, 1);
  assert.equal(await fs.readFile(file, 'utf8'), oldBytes);
  const modified = structuredClone(input);
  modified.snapshot.playerEquipment.weapons[0].muzzles[0].barrelProjectiles = ['', MAGAZINE];
  modified.snapshot.playerEquipment.weapons[0].muzzles[0].currentBarrel = 1;
  await expectCode(restarted.handle(modified), 'REQUEST_ID_CONFLICT');
  await restarted.handle({ ...modified, requestId: 'v04-save', expectedRevision: 1 });
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), oldBytes);
});

test('custom WCS queues retain mixed projectile types and empty slots for separate root and inventory owners after restart', async t => {
  const { root, service } = await temporary(t);
  const smoke = '{2000000000000003}Prefabs/Weapons/Ammo/Rocket_Smoke.et';
  const projectiles = Array.from({ length: 40 }, (_, i) => i % 3 === 0 ? '' : i % 2 ? ROCKET : smoke);
  const customEquipment = equipment({ customArmamentsCaptured: 1, customArmaments: [armament({ projectiles }), armament({ ownerId: 'pod', projectiles: ['', smoke] })], items: [item({ id: 'pod', prefab: POD })] });
  const input = request('SAVE', 'wcs-save', { snapshot: snapshot({ playerEquipment: customEquipment, entities: [entity({ equipment: equipment({ customArmamentsCaptured: true, customArmaments: [armament({ projectiles: [] })] }) })], stocks: [] }) });
  await service.handle(input);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'wcs-load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(input.snapshot));
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments[0].projectiles, projectiles);
  assert.equal(loaded.snapshot.playerEquipment.customArmaments[1].ownerId, 'pod');
  assert.deepEqual(loaded.snapshot.entities[0].equipment.customArmaments[0].projectiles, []);
  assert.equal((await restarted.handle(input)).revision, 1);
  const changed = structuredClone(input); changed.snapshot.playerEquipment.customArmaments[0].projectiles[0] = ROCKET;
  await expectCode(restarted.handle(changed), 'REQUEST_ID_CONFLICT');
  await expectCode(restarted.handle({ ...changed, requestId: 'wcs-stale' }), 'WORLD_REVISION_CONFLICT');
  assert.deepEqual((await restarted.handle(request('LOAD', 'wcs-still'))).snapshot.playerEquipment.customArmaments[0].projectiles, projectiles);
});

test('WCS dispensers retain partial and empty charge counts across restart alongside a queue on the same owner', async t => {
  const { root, service } = await temporary(t);
  const smoke = '{4000000000000001}Prefabs/Weapons/Ammo/Smoke.et';
  const saved = snapshot({ playerEquipment: equipment({ customArmamentsCaptured: true, customArmaments: [
    armament(), armament({ type: 'WCS_DISPENSER', projectiles: Array(5).fill(smoke) }),
    armament({ type: 'WCS_DISPENSER', ordinal: 1, projectiles: undefined })
  ] }) });
  const input = request('SAVE', 'smoke-save', { snapshot: saved });
  await service.handle(input);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'smoke-load'));
  assert.deepEqual(loaded.snapshot, validateSnapshot(saved));
  assert.equal(loaded.snapshot.playerEquipment.customArmaments[0].type, 'WCS_PROJECTILE_QUEUE');
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments[1].projectiles, Array(5).fill(smoke));
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments[2].projectiles, []);
  assert.equal((await restarted.handle(input)).revision, 1);
  const changed = structuredClone(input); changed.snapshot.playerEquipment.customArmaments[1].projectiles.pop();
  await expectCode(restarted.handle(changed), 'REQUEST_ID_CONFLICT');
  await restarted.handle({ ...changed, requestId: 'smoke-consumed', expectedRevision: 1 });
  assert.equal((await restarted.handle(request('LOAD', 'smoke-after'))).snapshot.playerEquipment.customArmaments[1].projectiles.length, 4);
});

test('dispenser validation rejects mixed resources, slot holes, unknown IDs and fields without changing queue semantics', () => {
  const smoke = '{4000000000000001}Prefabs/Weapons/Ammo/Smoke.et';
  const dispenser = (extra = {}) => armament({ type: 'WCS_DISPENSER', projectiles: [smoke], ...extra });
  const withStates = states => snapshot({ playerEquipment: equipment({ customArmamentsCaptured: true, customArmaments: states }) });
  const bad = [
    [dispenser({ projectiles: ['', smoke] })], [dispenser({ projectiles: [''] })], [dispenser({ projectiles: [smoke, ROCKET] })],
    [dispenser({ projectiles: ['Prefabs/Smoke.et'] })], [dispenser({ projectiles: Array(129).fill(smoke) })],
    [dispenser({ ownerId: 'absent' })], [dispenser({ type: 'WCS_SMOKE_UNKNOWN' })], [dispenser({ ammoCount: 5 })],
    [dispenser(), dispenser()], [dispenser({ projectiles: null })]
  ];
  for (const states of bad) assert.throws(() => validateSnapshot(withStates(states)));
  assert.equal(validateSnapshot(withStates([dispenser({ projectiles: Array(128).fill(smoke) })])).playerEquipment.customArmaments[0].projectiles.length, 128);
  assert.deepEqual(validateSnapshot(withStates([armament({ projectiles: ['', smoke, ROCKET] })])).playerEquipment.customArmaments[0].projectiles, ['', smoke, ROCKET]);
});

test('queue-only saves from before dispenser support keep exact bytes and retry identity without inventing smoke state', async t => {
  const { root, service } = await temporary(t);
  const input = request('SAVE', 'queue-only-old', { snapshot: snapshot({ playerEquipment: equipment({ customArmamentsCaptured: true, customArmaments: [armament()] }) }) });
  await service.handle(input);
  const file = path.join(root, (await fs.readdir(root)).find(name => name.endsWith('.json')));
  const before = await fs.readFile(file, 'utf8');
  const normalized = validateWorldRequest(input);
  assert.equal(JSON.parse(before).requests[0].hash, createHash('sha256').update(JSON.stringify(normalized)).digest('hex'));
  const restarted = createWorldService({ storageDir: root });
  assert.equal((await restarted.handle(input)).revision, 1);
  const loaded = await restarted.handle(request('LOAD', 'queue-only-load'));
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments, [armament()]);
  assert.equal(await fs.readFile(file, 'utf8'), before);
  const changed = structuredClone(input); changed.snapshot.playerEquipment.customArmaments.push(armament({ type: 'WCS_DISPENSER', projectiles: [] }));
  await expectCode(restarted.handle(changed), 'REQUEST_ID_CONFLICT');
});

test('vehicle and nested inventory fuel managers retain independent partial and empty tanks across restart', async t => {
  const { root, service } = await temporary(t);
  const jerrycan = '{3000000000000001}Prefabs/Items/Jerrycan.et';
  const gear = equipment({ items: [item({ id: 'storage' }), item({ id: 'can1', parentId: 'storage', prefab: jerrycan }), item({ id: 'can2', parentId: 'storage', prefab: jerrycan })],
    fuelCaptured: true, tanks: [tank({ ownerId: '', litres: 27 }), tank({ ownerId: 'can1', litres: 5 }), tank({ ownerId: 'can2', litres: 0 })] });
  const input = request('SAVE', 'nested-fuel', { snapshot: snapshot({ entities: [entity({ kind: 'purchase', equipment: gear })], stocks: [] }) });
  await service.handle(input);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'fuel-load'));
  assert.deepEqual(loaded.snapshot.entities[0].equipment.tanks, gear.tanks);
  assert.deepEqual(loaded.snapshot.entities[0].equipment.tanks.map(({ ownerId, litres }) => [ownerId, litres]), [['', 27], ['can1', 5], ['can2', 0]]);
  assert.equal((await restarted.handle(input)).revision, 1);
  const changed = structuredClone(input); changed.snapshot.entities[0].equipment.tanks[1].litres = 20;
  await expectCode(restarted.handle(changed), 'REQUEST_ID_CONFLICT');
  const rootLocal = validateSnapshot(snapshot({ playerEquipment: equipment({ fuelCaptured: true, tanks: [tank({ ownerId: 'ROOT', litres: 12 })] }) }));
  assert.equal(rootLocal.playerEquipment.tanks[0].ownerId, 'ROOT');
});

test('fuel owner identities reject unknown items and collisions within one owner but permit equal native indices on different owners', () => {
  const ownerItems = [item({ id: 'can1' }), item({ id: 'can2' })];
  const asSnapshot = tanks => snapshot({ playerEquipment: equipment({ items: ownerItems, fuelCaptured: true, tanks }) });
  const bad = [
    [tank({ ownerId: 'missing' })], [tank({ ownerId: 'squad-1' })], [tank({ ownerId: '../can1' })], [tank({ ownerId: null })],
    [tank({ ownerId: 'can1' }), tank({ ownerId: 'can1', tankId: 11 })],
    [tank({ ownerId: 'can1' }), tank({ ownerId: 'can1', index: 1 })]
  ];
  for (const tanks of bad) assert.throws(() => validateSnapshot(asSnapshot(tanks)));
  assert.equal(validateSnapshot(asSnapshot([tank({ ownerId: 'can1' }), tank({ ownerId: 'can2' })])).playerEquipment.tanks.length, 2);
  assert.equal(validateSnapshot(asSnapshot([tank()])).playerEquipment.tanks[0].ownerId, '');
});

test('pre-owner custom-armament saves retain their previous retry hash without erasing newly addressed fuel', async t => {
  const { root, service } = await temporary(t);
  const gear = equipment({ customArmamentsCaptured: true, customArmaments: [armament()], items: [item({ id: 'can' })], fuelCaptured: true, tanks: [tank({ litres: 27 })] });
  const input = request('SAVE', 'before-fuel-owner', { snapshot: snapshot({ playerEquipment: gear }) });
  await service.handle(input);
  const file = path.join(root, (await fs.readdir(root)).find(name => name.endsWith('.json')));
  const record = JSON.parse(await fs.readFile(file, 'utf8'));
  const oldRequest = validateWorldRequest(input);
  for (const owner of [oldRequest.snapshot.playerEquipment, ...oldRequest.snapshot.entities.map(entity => entity.equipment)]) for (const savedTank of owner.tanks) delete savedTank.ownerId;
  record.snapshot = oldRequest.snapshot; record.requests[0].hash = createHash('sha256').update(JSON.stringify(oldRequest)).digest('hex');
  const oldBytes = `${JSON.stringify(record)}\n`; await fs.writeFile(file, oldBytes);
  const restarted = createWorldService({ storageDir: root });
  assert.equal((await restarted.handle(oldRequest)).revision, 1);
  assert.equal((await restarted.handle(input)).revision, 1);
  const loaded = await restarted.handle(request('LOAD', 'before-fuel-load'));
  assert.equal(loaded.snapshot.playerEquipment.tanks[0].ownerId, '');
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments, gear.customArmaments);
  assert.equal(await fs.readFile(file, 'utf8'), oldBytes);
  const changed = structuredClone(input); changed.snapshot.playerEquipment.tanks[0].ownerId = 'can';
  await expectCode(restarted.handle(changed), 'REQUEST_ID_CONFLICT');
  await restarted.handle({ ...changed, requestId: 'addressed-fuel', expectedRevision: 1 });
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), oldBytes);
});

test('custom WCS validation rejects unknown owners/types, ambiguous identity and unsupported or oversized slot data', () => {
  const asSnapshot = data => snapshot({ playerEquipment: data });
  const custom = (value = {}) => equipment({ customArmamentsCaptured: true, customArmaments: [armament(value)] });
  const bad = [
    custom({ type: 'ARBITRARY_SCRIPT' }), custom({ ownerId: 'missing' }), custom({ prefab: 'Prefabs/Pod.et' }),
    custom({ ordinal: -1 }), custom({ ordinal: 256 }), custom({ ordinal: 0.5 }),
    custom({ projectiles: ['{2000000000000001}../Rocket.et'] }), custom({ projectiles: [null] }),
    custom({ projectiles: [1] }), custom({ projectiles: null }),
    custom({ projectiles: Array(129).fill('') }), custom({ arbitrary: true }),
    equipment({ customArmamentsCaptured: true, customArmaments: [armament(), armament()] }),
    equipment({ customArmamentsCaptured: true, customArmaments: Array.from({ length: 65 }, (_, ordinal) => armament({ ordinal })) }),
    equipment({ customArmamentsCaptured: false, customArmaments: [armament()] }),
    equipment({ captured: false, customArmamentsCaptured: true }),
    equipment({ customArmamentsCaptured: 'true' })
  ];
  for (const data of bad) assert.throws(() => validateSnapshot(asSnapshot(data)), undefined, JSON.stringify(data));
  const maximum = custom({ projectiles: Array(128).fill(''), ordinal: 255 });
  maximum.customArmaments = Array.from({ length: 64 }, (_, ordinal) => armament({ ordinal, projectiles: Array(128).fill('') }));
  assert.equal(validateSnapshot(asSnapshot(maximum)).playerEquipment.customArmaments.length, 64);
  const empty = validateSnapshot(asSnapshot(equipment({ customArmamentsCaptured: true, customArmaments: undefined }))).playerEquipment;
  assert.equal(empty.customArmamentsCaptured, true); assert.deepEqual(empty.customArmaments, []);
  assert.deepEqual(validateSnapshot(asSnapshot(custom({ projectiles: undefined }))).playerEquipment.customArmaments[0].projectiles, []);
  assert.throws(() => validateSnapshot(snapshot({ playerEquipment: custom(), entities: [entity({ equipment: custom({ ownerId: 'player-item' }) })], stocks: [] })));
});

test('pre-custom native barrel saves retain exact retry identity, while captured empty custom state is a real change', async t => {
  const { root, service } = await temporary(t);
  const input = request('SAVE', 'pre-custom-save', { snapshot: snapshot({ playerEquipment: equipment({ weapons: [weapon({ muzzles: [muzzle({ chambered: [true, false], barrelProjectiles: [ROCKET, ''], currentBarrel: 0 })] })] }) }) });
  await service.handle(input);
  const file = path.join(root, (await fs.readdir(root)).find(name => name.endsWith('.json')));
  const record = JSON.parse(await fs.readFile(file, 'utf8'));
  const oldRequest = validateWorldRequest(input);
  for (const owner of [oldRequest.snapshot.playerEquipment, ...oldRequest.snapshot.entities.map(entity => entity.equipment)]) {
    delete owner.customArmamentsCaptured; delete owner.customArmaments;
  }
  record.snapshot = oldRequest.snapshot; record.requests[0].hash = createHash('sha256').update(JSON.stringify(oldRequest)).digest('hex');
  const oldBytes = `${JSON.stringify(record)}\n`; await fs.writeFile(file, oldBytes);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'pre-custom-load'));
  assert.equal(loaded.snapshot.playerEquipment.customArmamentsCaptured, false);
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments, []);
  assert.deepEqual(loaded.snapshot.playerEquipment.weapons[0].muzzles[0].barrelProjectiles, [ROCKET, '']);
  assert.equal((await restarted.handle(oldRequest)).revision, 1);
  assert.equal((await restarted.handle(input)).revision, 1);
  assert.equal(await fs.readFile(file, 'utf8'), oldBytes);
  const nowCaptured = structuredClone(input); nowCaptured.snapshot.playerEquipment.customArmamentsCaptured = true;
  await expectCode(restarted.handle(nowCaptured), 'REQUEST_ID_CONFLICT');
  await restarted.handle({ ...nowCaptured, requestId: 'custom-empty', expectedRevision: 1 });
  assert.equal((await restarted.handle(request('LOAD', 'custom-empty-load'))).snapshot.playerEquipment.customArmamentsCaptured, true);
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), oldBytes);
});

test('corrupt custom queues and oversized saves preserve the prior primary and backup rather than dropping armament data', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request('SAVE', 'before-custom'));
  const valid = snapshot({ playerEquipment: equipment({ customArmamentsCaptured: true, customArmaments: [armament()] }) });
  await service.handle(request('SAVE', 'valid-custom', { expectedRevision: 1, snapshot: valid }));
  const file = path.join(root, (await fs.readdir(root)).find(name => name.endsWith('.json')));
  const before = await fs.readFile(file, 'utf8'), backup = await fs.readFile(`${file}.bak`, 'utf8');
  const longPrefab = `{2000000000000001}Prefabs/${'R'.repeat(340)}.et`;
  const large = snapshot({ playerEquipment: equipment({ customArmamentsCaptured: true, customArmaments: Array.from({ length: 64 }, (_, ordinal) => armament({ ordinal, projectiles: Array(128).fill(longPrefab) })) }) });
  await expectCode(service.handle(request('SAVE', 'too-large-custom', { expectedRevision: 2, snapshot: large })), 'WORLD_SAVE_LIMIT');
  assert.equal(await fs.readFile(file, 'utf8'), before); assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), backup);
  const corrupt = JSON.parse(before); corrupt.snapshot.playerEquipment.customArmaments[0].ownerId = 'unknown';
  const corruptBytes = JSON.stringify(corrupt); await fs.writeFile(file, corruptBytes);
  const restarted = createWorldService({ storageDir: root });
  await expectCode(restarted.handle(request('LOAD', 'bad-custom-load')), 'WORLD_SAVE_INVALID');
  await expectCode(restarted.handle(request('SAVE', 'replace-bad-custom', { expectedRevision: 2 })), 'WORLD_SAVE_INVALID');
  assert.equal(await fs.readFile(file, 'utf8'), corruptBytes); assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), backup);
});

test('the total 4096-item equipment budget spans player and all entities without truncation', async t => {
  const { service } = await temporary(t);
  const full = () => equipment({ items: Array.from({ length: 256 }, (_, i) => item({ id: `I${i}` })) });
  const large = snapshot({ playerEquipment: full(), entities: Array.from({ length: 15 }, (_, i) => entity({ id: `owner-${i}`, equipment: full() })), stocks: [] });
  await service.handle(request('SAVE', 'item-budget', { snapshot: large }));
  const loaded = await service.handle(request('LOAD', 'budget-load'));
  assert.equal(loaded.snapshot.playerEquipment.items.length + loaded.snapshot.entities.reduce((sum, entry) => sum + entry.equipment.items.length, 0), 4096);
  large.entities.push(entity({ id: 'overflow', equipment: equipment({ items: [item()] }) }));
  await expectCode(service.handle(request('SAVE', 'over-budget', { expectedRevision: 1, snapshot: large })), 'WORLD_ARRAY_LIMIT');
  assert.equal((await service.handle(request('LOAD', 'unchanged-budget'))).revision, 1);
});

test('a valid-JSON save with corrupt equipment is preserved, including its last good backup', async t => {
  const { root, service } = await temporary(t);
  await service.handle(request('SAVE', 'before-gear'));
  await service.handle(request('SAVE', 'gear', { expectedRevision: 1, snapshot: snapshot({ playerEquipment: carriedEquipment() }) }));
  const name = (await fs.readdir(root)).find(name => name.endsWith('.json'));
  const file = path.join(root, name);
  const backup = await fs.readFile(`${file}.bak`, 'utf8');
  const corrupt = JSON.parse(await fs.readFile(file, 'utf8'));
  corrupt.snapshot.playerEquipment.items[0].parentId = 'pouch';
  const corruptBytes = JSON.stringify(corrupt);
  await fs.writeFile(file, corruptBytes);
  const restarted = createWorldService({ storageDir: root });
  await expectCode(restarted.handle(request('LOAD', 'corrupt-gear')), 'WORLD_SAVE_INVALID');
  await expectCode(restarted.handle(request('SAVE', 'replace-corrupt-gear', { expectedRevision: 2 })), 'WORLD_SAVE_INVALID');
  assert.equal(await fs.readFile(file, 'utf8'), corruptBytes);
  assert.equal(await fs.readFile(`${file}.bak`, 'utf8'), backup);
});

test('durable completed/failed native outcome survives a later CAS save without adding campaign currency', async t => {
  const { root, service } = await temporary(t);
  const completed = snapshot({ operationResult: 'COMPLETED', campaignRevision: 15 });
  await service.handle(request('SAVE', 'physical-complete', { snapshot: completed }));
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'load'));
  assert.equal(loaded.snapshot.operationResult, 'COMPLETED');
  assert.equal(loaded.snapshot.operationId, 'main-04');
  assert.equal(loaded.snapshot.campaignRevision, 15);
  assert.equal(Object.hasOwn(loaded.snapshot, 'supplies'), false);
  const failed = snapshot({ operationResult: 'FAILED', campaignRevision: 15 });
  await expectCode(restarted.handle(request('SAVE', 'stale-result', { snapshot: failed })), 'WORLD_REVISION_CONFLICT');
  assert.equal((await restarted.handle(request('LOAD', 'still-complete'))).snapshot.operationResult, 'COMPLETED');
  await restarted.handle(request('SAVE', 'next-result', { expectedRevision: 1, snapshot: failed }));
  assert.equal((await restarted.handle(request('LOAD', 'now-failed'))).snapshot.operationResult, 'FAILED');
  assert.throws(() => validateSnapshot(snapshot({ operationResult: 'GRANT_REWARD' })));
  assert.throws(() => validateSnapshot(snapshot({ operationResult: 'COMPLETED', operationId: '' })));
});

test('an actual CLI bridge process can stop and restart with the same saved world', async t => {
  const { root } = await temporary(t);
  const probe = net.createServer();
  await new Promise(resolve => probe.listen(0, '127.0.0.1', resolve));
  const port = probe.address().port;
  await new Promise(resolve => probe.close(resolve));
  const endpoint = `http://127.0.0.1:${port}/v1/world`;
  let child = null;
  let childExit = null;
  async function stop() {
    if (!child) return;
    if (child.exitCode === null) child.kill('SIGTERM');
    await childExit;
    child = null;
  }
  t.after(stop);
  async function start() {
    child = spawn(process.execPath, [path.resolve(__dirname, '../bridge/server.js'), '--port', String(port), '--world-state-dir', root], { windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
    childExit = new Promise(resolve => child.once('exit', resolve));
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => { child.kill('SIGTERM'); reject(new Error('CLI bridge startup timeout')); }, 5000);
      let output = '';
      child.stdout.on('data', data => {
        output += data.toString();
        if (output.includes('Reforger bridge:')) { clearTimeout(timer); resolve(); }
      });
      child.once('error', error => { clearTimeout(timer); reject(error); });
      child.once('exit', () => { clearTimeout(timer); reject(new Error('CLI bridge exited before readiness')); });
    });
  }
  const post = body => fetch(endpoint, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
  await start();
  const saved = await post(request('SAVE', 'process-save', { snapshot: snapshot({ operationResult: 'COMPLETED', playerEquipment: carriedEquipment() }) }));
  assert.equal(saved.status, 200);
  await stop();
  await start();
  const loaded = await (await post(request('LOAD', 'process-load'))).json();
  assert.equal(loaded.worldExists, true);
  assert.equal(loaded.revision, 1);
  assert.equal(loaded.snapshot.entities[1].reservationId, 'purchase-1');
  assert.equal(loaded.snapshot.operationResult, 'COMPLETED');
  assert.deepEqual(loaded.snapshot.playerEquipment, validateSnapshot(snapshot({ playerEquipment: carriedEquipment() })).playerEquipment);
  await stop();
});

test('mock HTTP world endpoint supports restart persistence without LLM, enforces body bounds and browser restrictions', async t => {
  const { root } = await temporary(t);
  let llmCalls = 0;
  const server = createServer({ worldStorageDir: root, worldMaxBodyBytes: 8000, interpret: () => { llmCalls++; throw new Error('Unexpected model call'); } });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => { server.closeAllConnections?.(); await new Promise(resolve => server.close(resolve)); });
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = (body, headers = {}) => fetch(`${base}/v1/world`, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: typeof body === 'string' ? body : JSON.stringify(body) });
  assert.equal((await (await fetch(`${base}/health`)).json()).world, true);
  const savedEquipment = { ...carriedEquipment(), customArmamentsCaptured: true, customArmaments: [armament({ projectiles: ['', ROCKET, ROCKET, ''] })] };
  assert.equal((await post(request('SAVE', 'save-1', { snapshot: snapshot({ playerEquipment: savedEquipment }) }))).status, 200);
  const loaded = await (await post(request('LOAD', 'load'))).json();
  assert.equal(loaded.snapshot.entities.length, 2);
  assert.equal(loaded.snapshot.playerEquipment.items.find(entry => entry.id === 'loaded').ammoCount, 13);
  assert.equal(loaded.snapshot.playerEquipment.customArmamentsCaptured, true);
  assert.deepEqual(loaded.snapshot.playerEquipment.customArmaments[0].projectiles, ['', ROCKET, ROCKET, '']);
  assert.equal((await post(request('LOAD', 'origin'), { origin: 'http://localhost' })).status, 403);
  assert.equal((await post(request('LOAD', 'type'), { 'content-type': 'text/plain' })).status, 415);
  const corrupt = await post('{');
  assert.equal(corrupt.status, 400);
  assert.deepEqual((await corrupt.json()).snapshot, emptySnapshot());
  assert.equal((await post(' '.repeat(8001))).status, 413);
  const stale = await post(request('SAVE', 'stale'));
  assert.equal(stale.status, 409);
  assert.equal((await stale.json()).errorCode, 'WORLD_REVISION_CONFLICT');
  assert.equal(llmCalls, 0);
});

test('player body prefab is optional for legacy saves, persists exactly and rejects malformed resources', async t => {
  const legacy = snapshot();
  delete legacy.playerPrefab;
  assert.equal(validateSnapshot(legacy).playerPrefab, '');
  assert.equal(validateSnapshot({ ...snapshot(), playerPrefab: '' }).playerPrefab, '');
  const leader = '{EB4F847EEDFF4FCB}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_SL.et';
  assert.equal(validateSnapshot({ ...snapshot(), playerPrefab: leader }).playerPrefab, leader);
  for (const bad of ['Prefabs/NoGuid.et', '{EB4F847EEDFF4FCB}../escape.et', 7, '{EB4F847EEDFF4FCB}Prefabs/X.layout']) {
    assert.throws(() => validateSnapshot({ ...snapshot(), playerPrefab: bad }), error => error.code === 'INVALID_WORLD_PREFAB' || error.code === 'INVALID_WORLD_REQUEST');
  }
  const { root, service } = await temporary(t);
  const saved = await service.handle({ ...request('SAVE', 'save-leader'), snapshot: snapshot({ playerPrefab: leader }) });
  assert.equal(saved.ok, true);
  const restarted = createWorldService({ storageDir: root });
  const loaded = await restarted.handle(request('LOAD', 'load-leader'));
  assert.equal(loaded.snapshot.playerPrefab, leader);
});
