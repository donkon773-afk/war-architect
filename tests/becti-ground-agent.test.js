const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const read = (name) => fs.readFileSync(path.join(root, 'tools/becti-assets', name), 'utf8');

test('ground objective selection ignores stale and non-capturable town entries', () => {
  const objective = read('ai-objective.sqf');
  assert.match(objective, /_x in CTI_Towns/);
  assert.match(objective, /cti_town_sideID",2\] in \[2,CTI_WEST_ID,CTI_EAST_ID\]/);
  assert.match(objective, /cti_town_sideID",-1\]!=_id/);
});

test('manual and player-owned groups do not distort automatic town saturation', () => {
  const objective = read('ai-objective.sqf');
  const assigned = objective.match(/private _assigned=([\s\S]*?) count _teams/);
  assert.ok(assigned, 'objective scorer retains an assigned-group count');
  assert.match(assigned[1], /campaignPlayerControl/);
  assert.match(assigned[1], /CTI_ORDER_TAKETOWN_AUTO/);
  assert.match(assigned[1], /CTI_ORDER_TAKEHOLDTOWN_AUTO/);
  assert.match(assigned[1], /cti_order_pos/);
});

test('ground director relinquishes its own waypoint when a manual order replaces automation', () => {
  const attack = read('ai-attack.sqf');
  assert.match(attack, /_group getVariable \["cti_order",-1\] in \[CTI_ORDER_TAKETOWN_AUTO,CTI_ORDER_TAKEHOLDTOWN_AUTO\]/);
  assert.match(attack, /waypointDescription _x==_token/);
  assert.match(attack, /deleteWaypoint _x/);
  assert.doesNotMatch(attack, /deleteWaypoint _x;\}\s*forEach \(waypoints _group\);[\s\S]{0,120}deleteWaypoint/);
});

test('ground movement retains safe-route waits and bounded recovery instead of forcing a long direct leg', () => {
  const attack = read('ai-attack.sqf');
  assert.match(attack, /private _contact=_reports findIf \{[\s\S]*?targetKnowledge \(_x#0\)[\s\S]*?_seenAt<=30/,'a side-wide report only pauses routing if this group also has a fresh sighting');
  assert.match(attack, /distance2D _point<=800/);
  assert.match(attack, /WAIT_SAFE_ROUTE/);
  assert.match(attack, /_recoveries<3/);
  assert.match(attack, /ROUTE_REPLAN/);
});

test('route audit accepts bridge waypoints while still rejecting open-water waypoints', () => {
  const route = read('audit-route.sqf');
  assert.match(route, /surfaceIsWater _x\s*&&\s*\{\(_x nearRoads 18\) findIf \{private _info=getRoadInfo _x;count _info>8 && \{_info param \[8,false\]\}\}<0\}/,
    'water points are excluded only when no nearby road segment is marked isBridge');
  assert.match(read('ai-road.sqf'), /_i param \[8,false\]/,
    'road routing recognizes the same bridge metadata as the fixture');
  assert.match(read('ai-terrain-route.sqf'), /private _bridgeAt=.*_info param \[8,false\]/,
    'terrain fallback may cross water only at recognized bridge cells');
});
