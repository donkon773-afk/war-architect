'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { FIXES, OFFICIAL, resolveMods, scanOfficial, stageSourceFixes } = require('../tools/compat-addons');
const { encodeDatabase } = require('../tools/asset-build-rdb');
const CORE = FIXES[0].id, WCS = FIXES[1].id, OR = FIXES[0].owners[0];
const [ARSENAL, ARMAMENTS] = FIXES[1].owners;
const EXTRA = '1111111111111111', VANILLA = '2222222222222222', DLC = OFFICIAL[0].id;
const addon = (id, dependencies = [], suffix = '') => ({ id, dependencies, path: `/installed/${id}${suffix}`, projectFile: 'addon.gproj' });
function temporary(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'reforger-compat-'));
  t.after(() => {
    assert.equal(path.dirname(path.resolve(root)), path.resolve(os.tmpdir()));
    assert.match(path.basename(root), /^reforger-compat-/);
    fs.rmSync(root, { recursive: true, force: true });
  });
  return root;
}
function project(root, folder, id, dependencies = []) {
  const directory = path.join(root, folder);
  fs.mkdirSync(directory, { recursive: true });
  fs.writeFileSync(path.join(directory, 'addon.gproj'), `GameProject {\n GUID "${id}"\n Dependencies { ${dependencies.map(dep => `"${dep}"`).join(' ')} }\n}`);
  return directory;
}
function pak(nameText, text = 'Resource {}') {
  const name = Buffer.from(nameText), data = Buffer.from(text), metadata = Buffer.alloc(24);
  const folder = Buffer.alloc(6); folder.writeUInt32LE(1, 2);
  const directory = Buffer.concat([folder, Buffer.from([1, name.length]), name, metadata]);
  const offset = 20 + directory.length;
  metadata.writeUInt32LE(offset, 0); metadata.writeUInt32LE(data.length, 4); metadata.writeUInt32LE(data.length, 8);
  metadata.copy(directory, directory.length - 24);
  const header = Buffer.alloc(20);
  header.write('FORM'); header.writeUInt32BE(offset + data.length - 8, 4); header.write('PAC1', 8); header.write('FILE', 12); header.writeUInt32BE(directory.length, 16);
  return Buffer.concat([header, directory, data]);
}
function officialProject(root) {
  const dir = project(root, 'rally', DLC, ['58D0FB3206B6F859']);
  fs.renameSync(path.join(dir, 'addon.gproj'), path.join(dir, 'RallyDLC.gproj'));
  fs.writeFileSync(path.join(dir, 'resourceDatabase.rdb'), encodeDatabase([{ name: 'Vehicle.et', guid: EXTRA, flags: 6 }]));
  fs.writeFileSync(path.join(dir, 'data.pak'), pak('Vehicle.et'));
  return dir;
}

test('Auto attaches only fixes whose owners are selected, never all installed mods', () => {
  const inventory = { addons: [addon(VANILLA), addon(OR), addon(ARSENAL, [ARMAMENTS]), addon(ARMAMENTS), addon(EXTRA), addon(CORE, [OR]), addon(WCS, [ARSENAL, ARMAMENTS, EXTRA])] };
  const vanilla = resolveMods(inventory, [VANILLA]);
  assert.deepEqual(vanilla.loadedIds, [VANILLA]); assert.deepEqual(vanilla.selectedFixIds, []);
  const core = resolveMods(inventory, [OR]);
  assert.equal(core.ok, true); assert.deepEqual(core.loadedIds, [OR, CORE]);
  const wcs = resolveMods(inventory, [ARSENAL]);
  assert.equal(wcs.ok, true); assert.deepEqual(wcs.selectedFixIds, [WCS]);
  assert.ok(wcs.loadedIds.indexOf(EXTRA) < wcs.loadedIds.indexOf(WCS));
  assert.ok(!wcs.loadedIds.includes(OR));
});

test('None keeps exact baseline closure even when installed patches exist', () => {
  const inventory = { addons: [addon(OR), addon(CORE, [OR]), addon(EXTRA)] };
  const result = resolveMods(inventory, [OR], { compatibility: 'None' });
  assert.deepEqual(result.loadedIds, [OR]); assert.deepEqual(result.selectedFixIds, []);
  assert.throws(() => resolveMods(inventory, [CORE], { compatibility: 'None' }), /baseline/);
});

test('RHS item persistence adapter follows RHS selection without adding RHS to WCS-only games', () => {
  const fix = FIXES.find(entry => entry.source === 'compat-rhs');
  const rhs = fix.owners[0];
  const inventory = { addons: [addon(rhs), addon(fix.id, [rhs]), addon(ARSENAL, [ARMAMENTS]), addon(ARMAMENTS), addon(WCS, [ARSENAL, ARMAMENTS])] };
  const wcsOnly = resolveMods(inventory, [ARSENAL]);
  assert.equal(wcsOnly.ok, true);
  assert.deepEqual(wcsOnly.selectedFixIds, [WCS]);
  assert.ok(!wcsOnly.loadedIds.includes(rhs));
  assert.ok(!wcsOnly.loadedIds.includes(fix.id));
  const withRhs = resolveMods(inventory, [rhs]);
  assert.equal(withRhs.ok, true);
  assert.deepEqual(withRhs.loadedIds, [rhs, fix.id]);
  assert.deepEqual(resolveMods(inventory, [rhs], { compatibility: 'None' }).loadedIds, [rhs]);
});

test('missing patch dependencies fail closed and retain the actual dependent project', t => {
  const root = temporary(t); project(root, 'compat-wcs', WCS, [ARSENAL, ARMAMENTS, EXTRA]);
  const result = resolveMods({ addons: [addon(ARSENAL, [ARMAMENTS]), addon(ARMAMENTS)] }, [ARSENAL], { sourceRoot: root });
  assert.equal(result.ok, false); assert.deepEqual(result.missing, [{ id: EXTRA, requiredBy: WCS }]);
});

test('source QA overlays only owned installed IDs and uses current source dependencies', t => {
  const root = temporary(t); const source = project(root, 'compat-core', CORE, [OR, EXTRA]);
  const inventory = { addons: [addon(OR), addon(EXTRA), addon(CORE, [], '-old'), addon(CORE, [], '-duplicate')] };
  const before = JSON.stringify(inventory);
  const result = resolveMods(inventory, [OR], { sourceRoot: root });
  assert.equal(result.ok, true); assert.equal(result.orderedAddons.at(-1).path, source);
  assert.equal(result.orderedAddons.at(-1).sourceManaged, true);
  assert.deepEqual(result.loadedIds, [OR, EXTRA, CORE]); assert.equal(JSON.stringify(inventory), before);
  const duplicate = resolveMods({ addons: [...inventory.addons, addon(EXTRA, [], '-copy')] }, [OR], { sourceRoot: root });
  assert.equal(duplicate.ok, false); assert.equal(duplicate.ambiguous[0].id, EXTRA);
  assert.equal(resolveMods(inventory, [OR]).ok, false);
});

test('official installed content is explicitly activated only when requested by the closure', t => {
  const root = temporary(t); officialProject(root);
  const official = scanOfficial(root);
  assert.equal(official.issues.length, 0);
  const inventory = { addons: [addon(EXTRA, [DLC]), addon(VANILLA)] };
  const result = resolveMods(inventory, [EXTRA], { official });
  assert.equal(result.ok, true); assert.deepEqual(result.loadedIds, [DLC, EXTRA]);
  assert.equal(result.orderedAddons[0].official, true);
  assert.ok(!resolveMods(inventory, [VANILLA], { official }).loadedIds.includes(DLC));
});

test('official identity alone never substitutes for missing, truncated or incomplete content', t => {
  const root = temporary(t), directory = officialProject(root);
  fs.unlinkSync(path.join(directory, 'data.pak'));
  let official = scanOfficial(root);
  assert.equal(official.addons.length, 0);
  assert.equal(resolveMods({ addons: [addon(EXTRA, [DLC])] }, [EXTRA], { official }).ok, false);
  fs.writeFileSync(path.join(directory, 'data.pak'), pak('Wrong.et'));
  official = scanOfficial(root);
  assert.match(official.issues[0].message, /payload is missing/);
  fs.writeFileSync(path.join(directory, 'data.pak'), Buffer.from('truncated'));
  assert.equal(scanOfficial(root).addons.length, 0);
});

test('staging replaces stale owned source files with a verified fresh tree and refuses unrelated locations', t => {
  const root = temporary(t), source = project(root, 'compat-core', CORE, [OR]);
  fs.writeFileSync(path.join(source, 'changed.c'), 'new source');
  const closure = resolveMods({ addons: [addon(OR)] }, [OR], { sourceRoot: root });
  const destination = path.join(root, 'runtime', 'run', 'addons');
  const stale = project(destination, CORE, CORE); fs.writeFileSync(path.join(stale, 'obsolete.c'), 'old');
  let builds = 0;
  stageSourceFixes(closure, destination, { workspaceRoot: root, build(directory) { assert.equal(directory, source); builds++; fs.writeFileSync(path.join(directory, 'resourceDatabase.rdb'), 'index'); } });
  assert.equal(builds, 1); assert.equal(fs.readFileSync(path.join(stale, 'changed.c'), 'utf8'), 'new source');
  assert.equal(fs.existsSync(path.join(stale, 'obsolete.c')), false);
  assert.equal(fs.readFileSync(path.join(stale, 'resourceDatabase.rdb'), 'utf8'), 'index');
  assert.throws(() => stageSourceFixes(closure, path.join(root, 'installed'), { workspaceRoot: root }), /under workspace runtime/);
});

test('staging refuses a different project or a junction at the owned target', t => {
  const root = temporary(t); project(root, 'compat-core', CORE, [OR]);
  const closure = resolveMods({ addons: [addon(OR)] }, [OR], { sourceRoot: root });
  const destination = path.join(root, 'runtime', 'run', 'addons');
  project(destination, CORE, EXTRA);
  assert.throws(() => stageSourceFixes(closure, destination, { workspaceRoot: root, build() {} }), /another staged project/);
});
