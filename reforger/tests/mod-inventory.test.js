'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { scanInstalled, resolveClosure, parseProject, indexAddon, decodeInstalledDatabase, inspectResource, EXTERNAL_IDS } = require('../tools/mod-inventory');
const { encodeDatabase } = require('../tools/asset-build-rdb');

const A = '1111111111111111', B = '2222222222222222', C = '3333333333333333', D = '4444444444444444';
const addon = (id, dependencies = [], suffix = '') => ({ id, dependencies, name: id, projectId: id, path: `/fixture/${id}${suffix}` });
function temporary(t) {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'reforger-mod-inventory-'));
  t.after(() => {
    assert.equal(path.dirname(path.resolve(directory)), path.resolve(os.tmpdir()));
    assert.match(path.basename(directory), /^reforger-mod-inventory-/);
    fs.rmSync(directory, { recursive: true, force: true });
  });
  return directory;
}

test('dependency closure orders a shared dependency once before consumers and excludes source-managed/base projects', () => {
  const inventory = { addons: [addon(A, [B, C, EXTERNAL_IDS[0]]), addon(B, [D]), addon(C, [D, EXTERNAL_IDS[2]]), addon(D)] };
  const before = JSON.stringify(inventory);
  const closure = resolveClosure(inventory, [A, C, A]);
  assert.equal(closure.ok, true);
  assert.deepEqual(closure.orderedIds, [D, B, C, A]);
  assert.equal(new Set(closure.orderedIds).size, 4);
  assert.deepEqual(closure.externalIds, [EXTERNAL_IDS[0], EXTERNAL_IDS[2]].sort());
  assert.equal(JSON.stringify(inventory), before);
});

test('transitive missing dependencies block the requested root and identify the immediate consumer', () => {
  const closure = resolveClosure({ addons: [addon(A, [B]), addon(B, [C])] }, [A]);
  assert.equal(closure.ok, false);
  assert.deepEqual(closure.missing, [{ id: C, requiredBy: B }]);
  assert.deepEqual(closure.orderedIds, [B, A]);
  const absent = resolveClosure({ addons: [] }, [D]);
  assert.deepEqual(absent.missing, [{ id: D, requiredBy: '' }]);
});

test('duplicate GUID installations fail closed instead of silently choosing an arbitrary dependency', () => {
  const closure = resolveClosure({ addons: [addon(A, [B]), addon(B), addon(B, [], '-copy')] }, [A]);
  assert.equal(closure.ok, false);
  assert.equal(closure.ambiguous.length, 1);
  assert.deepEqual(closure.ambiguous[0], { id: B, paths: [`/fixture/${B}`, `/fixture/${B}-copy`] });
  assert.ok(!closure.orderedIds.includes(B));
});

test('dependency cycles are reported without recursion failure, while an unrelated root remains usable', () => {
  const inventory = { addons: [addon(A, [B]), addon(B, [C]), addon(C, [A]), addon(D)] };
  const cycle = resolveClosure(inventory, [A]);
  assert.equal(cycle.ok, false);
  assert.deepEqual(cycle.cycles, [[A, B, C, A]]);
  assert.equal(resolveClosure(inventory, [D]).ok, true);
  assert.throws(() => resolveClosure(inventory, ['../addons']), /exact project GUIDs/);
});

test('project scan uses declared GUIDs, retains duplicates for diagnostics and rejects malformed dependency data', t => {
  const root = temporary(t);
  const project = `GameProject {\n ID "VehiclePack"\n GUID "${A}"\n TITLE "Vehicle Pack"\n Dependencies {\n "${B.toLowerCase()}" // required\n "${B}"\n }\n}`;
  for (const folder of ['renamed-folder', 'duplicate-folder']) {
    fs.mkdirSync(path.join(root, folder));
    fs.writeFileSync(path.join(root, folder, 'addon.gproj'), project);
  }
  fs.mkdirSync(path.join(root, 'broken'));
  fs.writeFileSync(path.join(root, 'broken', 'addon.gproj'), `GameProject {\n GUID "${C}"\n Dependencies { "not-a-guid" }\n}`);
  const scanned = scanInstalled(root);
  assert.equal(scanned.addons.length, 2);
  assert.equal(scanned.issues[0].code, 'INVALID_PROJECT');
  assert.ok(scanned.addons.every(entry => entry.id === A && entry.dependencies.length === 1 && entry.dependencies[0] === B));
  assert.equal(resolveClosure(scanned, [A]).ambiguous.length, 1);
  assert.throws(() => parseProject(`GameProject {\n GUID "${A}"\n Dependencies {`), /Malformed/);
});

function fixturePak(resourcePath, body) {
  const name = Buffer.from(resourcePath), content = Buffer.from(body);
  const metadata = Buffer.alloc(24);
  const folderHeader = Buffer.alloc(6); folderHeader.writeUInt32LE(1, 2);
  const directory = Buffer.concat([folderHeader, Buffer.from([1, name.length]), name, metadata]);
  const offset = 20 + directory.length;
  metadata.writeUInt32LE(offset, 0); metadata.writeUInt32LE(content.length, 4); metadata.writeUInt32LE(content.length, 8);
  metadata.copy(directory, directory.length - 24);
  const header = Buffer.alloc(20);
  header.write('FORM', 0); header.writeUInt32BE(offset + content.length - 8, 4); header.write('PAC1', 8); header.write('FILE', 12); header.writeUInt32BE(directory.length, 16);
  return Buffer.concat([header, directory, content]);
}

test('published dev.gproj packages participate in closure and same-folder duplicate project IDs remain ambiguous', t => {
  const root = temporary(t);
  const dir = path.join(root, 'ACECoreDev');
  fs.mkdirSync(dir);
  fs.writeFileSync(path.join(dir, 'dev.gproj'), `GameProject {\n GUID "${A}"\n Dependencies { "${EXTERNAL_IDS[0]}" }\n}`);
  const inventory = scanInstalled(root);
  assert.equal(inventory.addons.length, 1);
  assert.equal(inventory.addons[0].projectFile, 'dev.gproj');
  assert.equal(resolveClosure(inventory, [A]).ok, true);
  fs.copyFileSync(path.join(dir, 'dev.gproj'), path.join(dir, 'addon.gproj'));
  assert.equal(resolveClosure(scanInstalled(root), [A]).ambiguous.length, 1);
});

test('representatives require both actual RDB identity and one matching PAK entry; missing and ambiguous resources are not approved', t => {
  const root = temporary(t);
  const resource = { name: 'Vehicle.et', guid: C, flags: 6 };
  fs.writeFileSync(path.join(root, 'resourceDatabase.rdb'), encodeDatabase([resource]));
  fs.writeFileSync(path.join(root, 'data.pak'), fixturePak('Vehicle.et', `Vehicle : "{${D}}Prefabs/Vehicle_Base.et" {\n SCR_FuelManagerComponent "fuel" {\n }\n}`));
  const record = { ...addon(A), path: root };
  const indexed = indexAddon(record);
  const result = inspectResource(indexed, indexed.resources[0]);
  assert.equal(result.available, true);
  assert.equal(result.prefab, `{${C}}Vehicle.et`);
  assert.equal(result.parentPrefab, `{${D}}Prefabs/Vehicle_Base.et`);
  assert.deepEqual(result.components, ['SCR_FuelManagerComponent']);
  assert.equal(inspectResource(indexed, { ...resource, name: 'Absent.et' }).issue, 'RESOURCE_NOT_IN_PAK');
  fs.writeFileSync(path.join(root, 'data001.pak'), fixturePak('Vehicle.et', 'Vehicle {}'));
  assert.equal(inspectResource(indexAddon(record), resource).issue, 'AMBIGUOUS_PAK_RESOURCE');
});

test('older installed RDBC v6 records retain identity across directory/source metadata and reject truncation', () => {
  const records = [
    { name: '', flags: 5, guid: '0000000000000000' },
    { name: 'Vehicles', flags: 5, guid: B },
    { name: 'Vehicles/Example.et', flags: 6, guid: C, metaSize: 90 }
  ];
  const source = encodeDatabase(records), chunks = [Buffer.from(source.subarray(0, 32))];
  let offset = 32;
  for (const record of records) {
    const fixedLength = 4 + source.readUInt32LE(offset) + 14;
    chunks.push(source.subarray(offset, offset + fixedLength)); offset += fixedLength;
    const sourceMetadata = Buffer.alloc(8); sourceMetadata.writeUInt32LE(1700000000, 0); sourceMetadata.writeUInt32LE(500, 4);
    chunks.push(sourceMetadata);
    if (record.flags & 2) { chunks.push(source.subarray(offset, offset + 8)); offset += 8; }
  }
  const older = Buffer.concat(chunks);
  older.writeUInt32LE(6, 12); older.writeUInt32BE(older.length - 8, 4); older.writeUInt32LE(older.length, 16);
  const decoded = decodeInstalledDatabase(older);
  assert.deepEqual(decoded.map(({ name, guid }) => ({ name, guid })), records.map(({ name, guid }) => ({ name, guid })));
  assert.equal(decoded[2].sourceSize, 500); assert.equal(decoded[2].metaSize, 90);
  const truncated = Buffer.from(older.subarray(0, older.length - 1));
  truncated.writeUInt32BE(truncated.length - 8, 4); truncated.writeUInt32LE(truncated.length, 16);
  assert.throws(() => decodeInstalledDatabase(truncated), /Truncated RDB metadata/);
});
