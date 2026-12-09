'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..');
const fixture=fs.readFileSync(path.join(root,'tools/becti-assets/audit-town-capture.sqf'),'utf8');
const runner=fs.readFileSync(path.join(root,'tools/run-becti-engine-audit.js'),'utf8');
const fsm=fs.readFileSync(path.join(root,'dist/operations/WarArchitect_BECTI_Australia_5b0fa698a351.australia/Addons/Strat_mode/FSM/town_capture.fsm'),'utf8');

test('engine acceptance fixture drives the native town capture FSM and checks income ownership',()=>{
 assert.match(fixture,/execFSM\s+\["Addons\\Strat_mode\\FSM\\town_capture\.fsm",true\]/);
 assert.match(fixture,/completedFSM _fsm/);
 assert.match(fixture,/cti_town_sideID.*_westID/s);
 assert.match(fixture,/CTI_CO_FNC_GetTownsResources/);
 assert.match(fixture,/westAfter>_westBefore/);
 assert.match(fixture,/eastAfter<_eastBefore/);
 assert.match(fsm,/\[_town, _force\] call CTI_SE_FNC_OnTownCaptured/);
 assert.match(runner,/--town-capture/);
 assert.match(runner,/auditTownCapture\.sqf/);
});
