'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { emptySnapshot, emptyEquipment } = require('../bridge/world-service');
const { migrate, migrateSnapshot, ROLE_MAP, LEADER } = require('../tools/migrate-squad-marsoc');

const VANILLA = [...ROLE_MAP.keys()];
const PURCHASED = '{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et';
const BACKPACK = '{1000000000000003}Prefabs/Items/Backpack.et';
const gear = () => ({ ...emptyEquipment(), captured: true, items: [{ id: 'pack', parentId: 'ROOT', storageIndex: 0, slotId: 0, prefab: BACKPACK, ammoCount: -1 }] });
const member = (prefab, index, extra = {}) => ({ id: `E1-${index}`, prefab, kind: 'squad', name: index === 3 ? 'Рид — сапёр' : `Боец ${index}`, position: [index, 1, 2], angles: [0, 0, 0], health: 0.7, alive: true, teamId: 2, orderAction: 'HOLD', orderPosition: [5, 1, 5], reservationId: '', equipment: gear(), ...extra });
const world = () => ({ ...emptySnapshot(), playerPosition: [1, 2, 3], playerHealth: 0.9, playerEquipment: gear(),
  entities: [...VANILLA.map((prefab, i) => member(prefab, i + 1)), member(PURCHASED, 10, { reservationId: 'purchase-7' })] });
const sha = file => createHash('sha256').update(fs.readFileSync(file)).digest('hex');

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'reforger-migrate-test-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'player-world-saves'));
  fs.mkdirSync(path.join(root, 'player-saves'));
  const record = { schema: 'reforger-world-service', version: 1, mapId: 'arland', sessionId: 'AW2038-arland', revision: 7, snapshot: world(), requests: [{ id: 'old-1', hash: 'a'.repeat(64), revision: 7 }] };
  const key = createHash('sha256').update(JSON.stringify(['arland', 'AW2038-arland'])).digest('hex');
  fs.writeFileSync(path.join(root, 'player-world-saves', `${key}.json`), JSON.stringify(record));
  fs.writeFileSync(path.join(root, 'player-world-saves', `${key}.json.bak`), JSON.stringify(record));
  fs.writeFileSync(path.join(root, 'player-saves', 'campaign.json'), '{"supplies":420}');
  return { root, key };
}

test('only the nine original vanilla members change; ids, names, orders and purchased infantry are kept', () => {
  const { snapshot, changes } = migrateSnapshot(world());
  assert.equal(changes.length, 9);
  const original = world();
  for (const [i, entity] of snapshot.entities.slice(0, 9).entries()) {
    assert.equal(entity.prefab, ROLE_MAP.get(VANILLA[i]));
    assert.match(entity.prefab, /RHS_USMC_MARSOC/);
    assert.equal(entity.equipment.captured, false);
    for (const field of ['id', 'name', 'position', 'health', 'alive', 'teamId', 'orderAction', 'orderPosition']) assert.deepEqual(entity[field], original.entities[i][field]);
  }
  assert.equal(snapshot.entities[9].prefab, PURCHASED);
  assert.equal(snapshot.entities[9].equipment.captured, true);
  assert.equal(snapshot.playerPrefab, '');
  assert.equal(snapshot.playerEquipment.captured, true);
  assert.match(snapshot.entities[2].prefab, /MARSOC_Rifleman/);
  assert.equal(snapshot.entities[2].name, 'Рид — сапёр');
});

test('the player body changes only with an explicit opt-in', () => {
  const { snapshot, changes } = migrateSnapshot(world(), { includePlayer: true });
  assert.equal(snapshot.playerPrefab, LEADER);
  assert.equal(snapshot.playerEquipment.captured, false);
  assert.equal(changes.at(-1).id, 'PLAYER');
});

test('migration writes a separate slot, verifies it by LOAD, leaves sources byte-identical and never overwrites', async t => {
  const { root, key } = fixture(t);
  const sources = ['player-world-saves', 'player-saves'].flatMap(dir => fs.readdirSync(path.join(root, dir)).map(name => path.join(root, dir, name)));
  const before = sources.map(sha);
  const report = await migrate({ slot: 'marsoc', includePlayer: false, dryRun: false, sourceRoot: root, targetRoot: root });
  assert.equal(report.sourcesUnchanged, true);
  assert.equal(report.worlds[0].verifiedLoad, true);
  assert.deepEqual(sources.map(sha), before);
  const copy = JSON.parse(fs.readFileSync(path.join(root, 'player-world-saves-marsoc', `${key}.json`), 'utf8'));
  assert.deepEqual(copy.requests, []);
  assert.equal(copy.revision, 7);
  assert.equal(fs.existsSync(path.join(root, 'player-world-saves-marsoc', `${key}.json.bak`)), false);
  assert.equal(fs.readFileSync(path.join(root, 'player-saves-marsoc', 'campaign.json'), 'utf8'), '{"supplies":420}');
  await assert.rejects(migrate({ slot: 'marsoc', sourceRoot: root, targetRoot: root }), error => error.code === 'MIGRATION_REFUSED');
  const dry = await migrate({ slot: 'other', dryRun: true, sourceRoot: root, targetRoot: root });
  assert.equal(dry.dryRun, true);
  assert.equal(fs.existsSync(path.join(root, 'player-world-saves-other')), false);
});
