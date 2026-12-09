'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { generate, exportSaved } = require('./antistasi-plan-marker-export');
function plan() {
  const layerId = crypto.randomUUID();
  return { version: 1, id: crypto.randomUUID(), revision: 2, title: 'Plan', map: 'Altis', mapWidth: 20000, mapHeight: 20000, layers: [{id:layerId, name:'Main', visible:true}], markers: [{id:crypto.randomUUID(), layerId, name:'One', category:'note', x:10, y:20, note:''}] };
}
test('saved plan generates bounded server-only world-scoped visual markers', () => {
  const p = plan(), result = generate(p);
  assert.equal(result.markerCount, 1);
  assert.match(result.content, /!isServer.*toLower worldName != "altis"/);
  assert.match(result.content, /in allMapMarkers/);
  assert.match(result.content, /createMarker \["WA_NOTE_[a-f0-9]+_[a-f0-9]+", \[10, 20, 0\]\]/);
  assert.match(result.content, /setMarkerText "One"/);
});
test('injection-like marker text is escaped as a single SQF string; notes never execute', () => {
  const p = plan(); p.markers[0].name = '"; hint "owned"; //'; p.markers[0].note = 'call evil';
  const result = generate(p);
  assert.ok(result.content.includes('setMarkerText """; hint ""owned""; //";'));
  assert.ok(!result.content.includes('call evil'));
});
test('rejects invalid geometry, control characters, world names and unsaved plans', () => {
  for (const mutate of [p => p.markers[0].x = -1, p => p.markers[0].name = 'x\ny', p => p.map = 'Altis;call evil', p => p.id = null, p => p.revision = 0]) {
    const p = plan(); mutate(p); assert.throws(() => generate(p));
  }
  assert.throws(() => exportSaved({id:'../../invalid',revision:1}));
});
