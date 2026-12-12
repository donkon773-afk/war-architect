'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const storage = require('../control-center/armies-store');
const presets = require('../control-center/army-presets');
const napf = require('../control-center/napf-scenario');

const army = extra => ({name: 'Тест', side: 'west', faction: 'BLU_F', infantry: null, vehicles: ['B_MBT_01_cannon_F'], statics: [], ...extra});

test('aiBrief keeps through validate and survives a save from the armies page, which does not send it', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-'));
  const store = storage.createStore(dir, {setups: {get() { throw Error('нет'); }, save() { throw Error('нет'); }}});
  const first = store.save({army: army({aiBrief: 'Танковая армия.\r\nБей кулаком.'})});
  assert.equal(first.aiBrief, 'Танковая армия.\nБей кулаком.');
  const again = store.save({id: first.id, revision: first.revision, army: army({vehicles: []})});
  assert.equal(again.aiBrief, 'Танковая армия.\nБей кулаком.');
  assert.equal(store.list()[0].hasAiBrief, true);
  assert.throws(() => storage.validate(army({aiBrief: 'x'.repeat(3001)})), /3000/);
  assert.equal('aiBrief' in storage.validate(army()), false);
});

test('built-in presets have briefs; the light list carries no class lists', () => {
  const rows = presets.list();
  const ids = rows.filter(r => r.builtin).map(r => r.id).sort();
  for (const id of ['preset-aaf', 'preset-cn', 'preset-csat', 'preset-nato', 'preset-ru', 'preset-ua']) assert.ok(ids.includes(id), id);
  for (const r of rows.filter(r => r.builtin)) {
    assert.ok(r.aiBrief.length >= 600, r.id);
    assert.equal('vehicles' in r, false);
  }
  assert.ok(presets.get('preset-ua').supply.length > 0);
});

test('war_maps layout keys bases by the camp role and maps roles to Arma sides', () => {
  const v = {id: 'ed1200c2-a2d1-4c91-ad64-bafcb5ac2cd8', title: 'Т', sideCount: 2,
    sides: [{role: 'WEST', armaSide: 'east', name: 'А', base: [100, 200]}, {role: 'EAST', armaSide: 'west', name: 'Б', base: [9000, 9000]}],
    towns: [{name: 'Город', position: [500.4, 600.6], owner: 'WEST', sector: true}, {name: 'Село', position: [1, 2], owner: 'EAST', sector: false}]};
  const l = napf.warMapsLayout(v, {id: 'Altis'});
  assert.equal(l.key, 'aw_ed1200c2');
  assert.equal(l.world, 'altis');
  assert.deepEqual(l.sectors, [['Город', 500, 601]]);
  assert.deepEqual(l.bases, {WEST: [100, 200], EAST: [9000, 9000]});
  assert.deepEqual(l.sideMap, {WEST: 'EAST', EAST: 'WEST'});
});
