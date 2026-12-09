'use strict';
// Static consistency of the 30 extra operations against the kinds, launch conditions and options the mission implements.
const test = require('node:test'), assert = require('node:assert'), fs = require('node:fs'), path = require('node:path');
const acw = path.join(__dirname, '..', 'missions', 'Australia_CivilWar_2035_Host.australia', 'acw');
const read = f => fs.readFileSync(path.join(acw, f), 'utf8');
const rows = [...read('fn_contractsExtra.sqf').matchAll(/^ \["(op_\w+)","([^"]+)","(\w+)",(\d+),"([^"]+)","(\w+)",(\[.*\])\],?$/gm)].map(m => ({ id: m[1], title: m[2], kind: m[3], reward: +m[4], brief: m[5], required: m[6], opts: m[7] }));
test('thirty unique operations', () => { assert.equal(rows.length, 30); assert.equal(new Set(rows.map(r => r.id)).size, 30); assert.equal(new Set(rows.map(r => r.title)).size, 30); });
test('every kind is created and judged', () => {
  const accept = read('fn_accept.sqf'), tick = read('fn_tick.sqf');
  for (const r of rows) { assert.ok(accept.includes('case "' + r.kind + '"'), r.id + ' accept ' + r.kind); assert.ok(tick.includes('case "' + r.kind + '"'), r.id + ' tick ' + r.kind); }
});
test('launch conditions and options are known', () => {
  const known = new Set(['payload', 'unit', 'guards', 'extraGuards', 'timeLimit', 'stealth', 'night', 'classes', 'crewed', 'spacing', 'moveTo', 'duration', 'waves', 'garrison', 'object', 'friends', 'alt', 'class']);
  const roles = new Set(['heli', 'uav', 'fuel', 'truck', 'car', 'ammo', 'armor', 'aa', 'plane', 'officer', 'civ', 'friendly', 'fighter', 'artillery', 'mlrs', 'mortar', 'radar']);
  const code = read('fn_accept.sqf') + read('fn_tick.sqf');
  for (const r of rows) {
    assert.ok(['GROUND', 'FOOT', 'VEHICLE', 'NIGHT', 'AIR', 'FIXED', 'ROTARY'].includes(r.required), r.id);
    const opts = JSON.parse(r.opts);          // an SQF literal of strings, numbers, booleans and arrays is valid JSON
    for (const [key, value] of opts) {
      assert.ok(known.has(key), r.id + ' option ' + key); assert.ok(code.includes('"' + key + '"'), r.id + ' option unused: ' + key);
      if (['classes', 'unit', 'class'].includes(key)) for (const role of [].concat(value)) assert.ok(roles.has(role), r.id + ' role ' + role);
    }
    assert.ok(r.reward >= 500 && r.reward <= 1500, r.id + ' reward');
  }
});
test('variety', () => { assert.ok(new Set(rows.map(r => r.kind)).size >= 10); assert.ok(rows.filter(r => ['AIR', 'FIXED', 'ROTARY'].includes(r.required)).length >= 8); });
