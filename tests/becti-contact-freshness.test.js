'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');

const root=path.resolve(__dirname,'..'),read=name=>fs.readFileSync(path.join(root,'tools/becti-assets',name),'utf8');

test('actual SQF contact freshness accepts current, rejects stale/future/unknown reports',()=>{
 const helper=read('ai-contact-fresh.sqf'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-contact-fresh-'));
 try{
  const script='private _fresh={'+helper+'};\n'+`
private _now=100;
if !([[objNull,[1,2,0],"Tank",75],_now,30] call _fresh) then {throw "age 25 should be current";};
{_x params ["_c","_expected"];if !(([_c,_now,30] call _fresh) isEqualTo _expected) then {throw format ["freshness mismatch %1 expected %2",_c,_expected];};} forEach [
 [[objNull,[1,2,0],"Tank",70],true],
 [[objNull,[1,2,0],"Tank",69.9],false],
 [[objNull,[1,2,0],"Tank",100.1],false],
 [[objNull,[1,2,0],"Tank",-2.14748e6],false],
 [[objNull,[1,2,0]],false],
 ["not a report",false]
];
diag_log "CONTACT_FRESHNESS_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/CONTACT_FRESHNESS_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('combat decisions filter stale reports while strategic snapshot retains age-labelled history',()=>{
 const attack=read('ai-attack.sqf'),air=read('ai-air.sqf'),objective=read('ai-objective.sqf'),snapshot=read('nero-snapshot.sqf');
 const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
 assert.match(builder,/bectiAIContactFresh:'ai-contact-fresh'/);
 assert.match(attack,/\(\[_group\] call NeroOP_fnc_bectiAIContacts\) select \{\[_x\] call NeroOP_fnc_bectiAIContactFresh\}/);
 assert.match(air,/_reports=_reports select \{\[_x\] call NeroOP_fnc_bectiAIContactFresh\}/);
 assert.match(objective,/\(\[_group\] call NeroOP_fnc_bectiAIContacts\) select \{\[_x\] call NeroOP_fnc_bectiAIContactFresh\}/);
 assert.match(snapshot,/private _freshReports=_reports select \{\[_x\] call NeroOP_fnc_bectiAIContactFresh\}/);
 assert.match(snapshot,/count _freshReports/);
 assert.match(snapshot,/round \(time-_seen\)/,'strategic payload must preserve contact age');
 assert.match(snapshot,/"contacts",_contactRows/,'historical reports remain available with age attached');
});

test('contact dedupe keeps the freshest observer timestamp and position',()=>{
 const contacts=read('ai-contacts.sqf');
 assert.match(contacts,/_reports findIf \{\(_x#0\) isEqualTo _object\}/);
 assert.match(contacts,/_seenAt>\(\(_reports#_existing\)#3\)/);
 assert.match(contacts,/_reports set \[_existing,\[_object,\+_p,_type,_seenAt\]\]/);
});
