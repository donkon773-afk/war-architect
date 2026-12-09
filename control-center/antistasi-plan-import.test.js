'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const store = require('./antistasi-plan-store');
const crypto = require('node:crypto');
function sample() {
  const layerId = crypto.randomUUID();
  return { version: 1, id: crypto.randomUUID(), revision: 9, status: 'validated', title: 'Plan', map: 'Altis', mapWidth: 20000, mapHeight: 20000, createdAt: 'old', unknown: 'not retained', layers: [{id:layerId, name:'Main', visible:true, extra:'x'}], markers: [{id:crypto.randomUUID(), layerId, name:'Target', category:'note', x:10, y:20, note:'', extra:'x'}] };
}
test('import preserves authored map and creates unsaved identity without imported metadata', () => {
  const original = sample();
  const imported = store.prepareImport(original);
  assert.equal(imported.id, null); assert.equal(imported.revision, 0); assert.equal(imported.status, 'draft');
  assert.equal(imported.map, 'Altis'); assert.equal(imported.markers[0].x, 10);
  assert.equal(imported.createdAt, undefined); assert.equal(imported.unknown, undefined);
  assert.equal(imported.layers[0].extra, undefined); assert.equal(imported.markers[0].extra, undefined);
  assert.equal(original.revision, 9);
});
test('import rejects bad geometry and missing layer references', () => {
  const a = sample(); a.markers[0].x = 20001; assert.throws(() => store.prepareImport(a));
  const b = sample(); b.markers[0].layerId = crypto.randomUUID(); assert.throws(() => store.prepareImport(b));
});
