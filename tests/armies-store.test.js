'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const storage = require('../control-center/armies-store');
const setups = require('../control-center/side-setups');
const draft = () => ({ name: 'Моя армия', side: 'west', faction: 'BLU_F', infantry: ['B_Soldier_F'], vehicles: ['Test_Tank'], statics: ['Test_Mortar'], infantryCosts: { B_Soldier_F: 150 } });
const sections = new Map([['b_soldier_f', 'infantry'], ['test_tank', 'vehicles'], ['test_mortar', 'statics']]);
const sectionOf = id => sections.get(id.toLowerCase()) || null;
function fixture(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-store-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const options = { sectionOf, setups: setups.createStore(path.join(dir, 'setups')) };
  return { dir, options, store: storage.createStore(path.join(dir, 'armies'), options) };
}

test('one save persists all three blocks; reload, edit, revision checks and recoverable deletion work', t => {
  const { dir, store, options } = fixture(t);
  const saved = store.save({ army: draft() });
  assert.equal(store.list().length, 1);
  const reload = storage.createStore(store.dir, options);
  assert.deepEqual(reload.get(saved.id), saved);
  const changed = reload.save({ id: saved.id, revision: saved.revision, army: { ...draft(), infantry: [], vehicles: [], infantryCosts: {} } });
  assert.equal(changed.revision, 2);
  assert.deepEqual(changed.infantry, []);
  assert.throws(() => store.save({ id: saved.id, revision: 1, army: draft() }), /другом окне/);
  assert.throws(() => store.remove(saved.id, 1), /другом окне/);
  assert.equal(store.remove(saved.id, 2).deleted, true);
  assert.deepEqual(reload.list(), []);
  assert.throws(() => store.get(saved.id), /не найдена/);
  assert.equal(fs.readdirSync(path.join(dir, 'armies', 'deleted')).length, 1);
});

test('save rejects garbage, mixed sections and invalid prices without touching stored armies', t => {
  const { store } = fixture(t);
  for (const army of [null, [], {}, { ...draft(), name: '\nBad' }, { ...draft(), side: '__proto__' }, { ...draft(), faction: '../x' }, { ...draft(), vehicles: ['bad; execVM'] }, { ...draft(), vehicles: ['B_Soldier_F'] }, { ...draft(), infantry: ['Test_Mortar'] }, { ...draft(), statics: ['Test_Tank'] }, { ...draft(), statics: ['Test_Tank'], vehicles: ['test_tank'] }, { ...draft(), infantryCosts: { B_Soldier_F: '150' } }, { ...draft(), infantryCosts: { B_Soldier_F: 59 } }, { ...draft(), vehicles: Array.from({ length: storage.LIMITS.vehicles + 1 }, (_, i) => 'Class_' + i) }]) assert.throws(() => store.save({ army }));
  for (const id of ['../x', '__proto__', '', 1]) assert.throws(() => store.get(id));
  assert.deepEqual(store.list(), []);
});

test('duplicates need explicit overwrite; unavailable classes and automatic infantry survive', t => {
  const { store } = fixture(t);
  const army = { ...draft(), infantry: null, vehicles: ['Unknown_Mod', 'unknown_mod'], infantryCosts: {} };
  const first = store.save({ army });
  assert.throws(() => store.save({ army: { ...army, name: ' моя армия ' } }), { code: 'NAME_TAKEN' });
  const replaced = store.save({ army, overwrite: true });
  assert.equal(replaced.id, first.id);
  assert.equal(replaced.revision, 2);
  assert.equal(replaced.infantry, null);
  assert.deepEqual(replaced.vehicles, ['Unknown_Mod']);
  const costs = JSON.parse('{"__proto__":150}');
  const unusual = store.save({ army: { ...draft(), name: 'Классы мода', infantry: ['__proto__'], infantryCosts: costs } });
  assert.equal(Object.hasOwn(unusual.infantryCosts, '__proto__'), true);
  assert.equal(unusual.infantryCosts.__proto__, 150);
});

test('export and import preserve separate blocks and prices, and repeated exports update the same setup', t => {
  const { store, options } = fixture(t);
  const saved = store.save({ army: draft() });
  const first = store.exportSetup(saved.id);
  assert.deepEqual(storage.fromSetup(options.setups.get(first.setup.id).setup, sectionOf, saved.name), draft());
  const second = store.exportSetup(saved.id);
  assert.equal(second.setup.id, first.setup.id);
  assert.equal(options.setups.list().length, 1);
});

test('damaged records are rejected individually and cannot break the saved list', t => {
  const { store } = fixture(t);
  const saved = store.save({ army: draft() });
  const bad = '00000000-0000-0000-0000-000000000000';
  fs.writeFileSync(path.join(store.dir, bad + '.json'), JSON.stringify({ id: bad }));
  assert.throws(() => store.get(bad));
  assert.equal(store.list().length, 1);
  assert.equal(store.list()[0].id, saved.id);
});

test('default storage is the project data/armies directory', () => {
  assert.equal(storage.createStore().dir, path.resolve(__dirname, '../data/armies'));
});
