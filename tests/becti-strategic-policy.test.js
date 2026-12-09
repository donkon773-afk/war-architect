'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
test('actual SQF strategic policy rejects stale intel, close friendlies, empty ammo, player control and excessive salvos',()=>{
 const root=path.resolve(__dirname,'..'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-strike-policy-'));
 try{
  const gate=fs.readFileSync(path.join(root,'tools/becti-assets/strike-gate.sqf'),'utf8');
  const script='private _gate={'+gate+'};\n'+`
private _good=[true,1,2,12000,10000,200000,4,1000,600,181,61,0,0,601];
if !(_good call _gate) then {throw "valid strike rejected";};
{private _input=+_good;_input set [_x#0,_x#1];if (_input call _gate) then {throw format ["invalid strike accepted %1",_x];};} forEach [[0,false],[1,0],[2,31],[3,9000],[3,210000],[6,1],[7,599],[9,179],[10,59],[11,2],[12,2],[13,599]];
diag_log "STRIKE_POLICY_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/STRIKE_POLICY_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('mobile BECTI air defense follows the nearest ready infantry or vehicle group',()=>{
 const root=path.resolve(__dirname,'..'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-aa-cover-'));
 try{
  const helper=fs.readFileSync(path.join(root,'tools/becti-assets/ai-cover-target.sqf'),'utf8');
  const attack=fs.readFileSync(path.join(root,'tools/becti-assets/ai-attack.sqf'),'utf8');
  const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
  assert.match(attack,/NeroOP_fnc_bectiAICoverTarget/);assert.match(attack,/"Armored","Motorized"/);assert.match(builder,/bectiAICoverTarget:'ai-cover-target'/);
  const script='private _cover={'+helper+'};\n'+`
private _rows=[
 ["Infantry",[700,0,0],true],
 ["Armored",[300,0,0],true],
 ["Mechanized",[100,0,0],false],
 ["Motorized",[2100,0,0],true],
 ["AirIntercept",[20,0,0],true],
 ["AntiAir",[10,0,0],true]
];
private _best=[_rows,[0,0,0],1800,[77,88,0]] call _cover;
if !((_best#0) isEqualTo [300,0,0] && {(_best#1)=="Armored"}) then {throw format ["nearest ready ground asset not selected: %1",_best];};
private _fallback=[_rows select {(_x#0)=="AirIntercept"},[0,0,0],1800,[77,88,0]] call _cover;
if !((_fallback#0) isEqualTo [77,88,0] && {(_fallback#1)==""}) then {throw format ["fallback not retained: %1",_fallback];};
diag_log "AA_COVER_POLICY_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/AA_COVER_POLICY_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('actual SQF artillery policy rejects stale intel, out-of-range, low-value, unsafe, too-frequent and over-budget fire',()=>{
 const root=path.resolve(__dirname,'..'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-arty-policy-'));
 try{
  const gate=fs.readFileSync(path.join(root,'tools/becti-assets/artillery-gate.sqf'),'utf8');
  const safety=fs.readFileSync(path.join(root,'tools/becti-assets/artillery-safety.sqf'),'utf8');
  const script='private _gate={'+gate+'};\nprivate _safety={'+safety+'};\n'+`
private _good=[true,8,2,5,true,3,3,0,180,180,1,2,90,90];
if !(_good call _gate) then {throw "valid fire mission rejected";};
{private _input=+_good;_input set [_x#0,_x#1];if (_input call _gate) then {throw format ["invalid fire mission accepted %1",_x];};} forEach [[0,false],[1,1],[2,0],[3,31],[4,false],[5,2],[7,-1],[8,179],[10,2],[12,89]];
private _clear=[[1000,1000,0],[[[1300,1000,0],0]],250,40] call _safety;
if (_clear<0) then {throw format ["static friendly at 300 m rejected for a 250 m radius: %1",_clear];};
private _closing=[[1000,1000,0],[[[1300,1000,0],0],[[1700,1000,0],12]],250,40] call _safety;
if (_closing>=0) then {throw format ["friendly closing at 12 m/s over 40 s accepted: %1",_closing];};
if (([[0,0,0],[],250,40] call _safety)<0) then {throw "no friendlies must not block fire";};
diag_log "ARTY_POLICY_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/ARTY_POLICY_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('actual SQF ownership and service rules: foreign shots yield the piece, service needs native range and <5 m height',()=>{
 const root=path.resolve(__dirname,'..'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-owner-service-'));
 try{
  const shot=fs.readFileSync(path.join(root,'tools/becti-assets/artillery-shot.sqf'),'utf8');
  const range=fs.readFileSync(path.join(root,'tools/becti-assets/service-range.sqf'),'utf8');
  const owner=fs.readFileSync(path.join(root,'tools/becti-assets/artillery-owner.sqf'),'utf8');
  const source=fs.readFileSync(path.join(root,'tools/becti-assets/service-source.sqf'),'utf8');
  const run=fs.readFileSync(path.join(root,'tools/becti-assets/service-run.sqf'),'utf8');
  const script='private _shot={'+shot+'};\nprivate _range={'+range+'};\nprivate _owner={'+owner+'};\nprivate _source={'+source+'};\nprivate _run={'+run+'};\n'+`
{_x params ["_input","_expected"];private _got=_input call _owner;if (_got!=_expected) then {throw format ["owner %1 -> %2, expected %3",_input,_got,_expected];};} forEach [
 [[true,true,true,false],"VCOM"],[[true,true,false,false],"WA"],[[true,true,false,"<unset>"],"NONE"],[[true,true,false,true],"NONE"],
 [[true,true,"<unset>",false],"NONE"],[[true,true,"<unset>","<unset>"],"NONE"],[[true,true,1,1],"NONE"],
 [[true,false,"<unset>","<unset>"],"WA"],[[false,false,false,false],"NONE"],[[false,true,false,false],"NONE"]
];
private _previous="<unset>";private _owners=[];
{_owners pushBack ([true,true,_x,_previous] call _owner);_previous=_x;} forEach ["<unset>",false,false,true,false,false,"<unset>"];
if !(_owners isEqualTo ["NONE","NONE","WA","VCOM","NONE","WA","NONE"]) then {throw format ["owner transitions %1",_owners];};
private _charged=[];
private _ineffective=[[["REARM",true],["REFUEL",true]],{params ["_job"];_charged pushBack _job;if (_job=="REARM") then {"INEFFECTIVE"} else {"DONE"}}] call _run;
if !(_ineffective isEqualTo [["REARM","INEFFECTIVE"]] && {_charged isEqualTo ["REARM"]}) then {throw format ["paid service continued after an ineffective rearm: %1 %2",_ineffective,_charged];};
_charged=[];
private _normal=[[["REARM",true],["REFUEL",true]],{params ["_job"];_charged pushBack _job;"DONE"}] call _run;
if !(_normal isEqualTo [["REARM","DONE"],["REFUEL","DONE"]]) then {throw format ["normal service %1",_normal];};
private _noSource=[[["REARM",true],["REFUEL",true]],{params ["_job"];if (_job=="REARM") then {"NO_SOURCE"} else {"DONE"}}] call _run;
if !(_noSource isEqualTo [["REARM","NO_SOURCE"]]) then {throw format ["service exhaustion must stop later jobs: %1",_noSource];};
private _invalid=[[["REARM",true],["REFUEL",true]],{"INVALID"}] call _run;
if !(_invalid isEqualTo [["REARM","INVALID"]]) then {throw format ["invalid ownership must stop service: %1",_invalid];};
{_x params ["_input","_expected"];private _got=_input call _source;if !(_got isEqualTo _expected) then {throw format ["source %1 -> %2, expected %3",_input,_got,_expected];};} forEach [
 [[["ownDepot"],["enemyTruck"],["ownTruck"]],["ownDepot",false]],
 [[[],["enemyTruck"],["ownTruck"]],[]],
 [[[],["enemyTruck","ownTruck"],["ownTruck"]],["ownTruck",true]],
 [[[],[],["ownTruck"]],[]]
];
if ((([["8Rnd_82mm_Mo_shells",0,100,[0,0,0],0],"8Rnd_82mm_Mo_shells",90,false]) call _shot)!="FOREIGN") then {throw "a shot beyond the requested salvo counted as War Architect";};`+`
private _request=["8Rnd_82mm_Mo_shells",2,100,[1000,1000,0],0];
{_x params ["_input","_expected"];private _got=_input call _shot;if (_got!=_expected) then {throw format ["shot %1 classified %2, expected %3",_input,_got,_expected];};} forEach [
 [[_request,"8Rnd_82mm_Mo_shells",90,false],"WA"],
 [[_request,"8Rnd_82mm_Mo_shells",90,false,"WA"],"WA"],
 [[_request,"8Rnd_82mm_Mo_shells",90,false,"VCOM"],"FOREIGN"],
 [[_request,"8Rnd_82mm_Mo_shells",90,false,"NONE"],"FOREIGN"],
 [[_request,"8Rnd_82mm_Mo_shells",101,false],"FOREIGN"],
 [[_request,"8Rnd_82mm_Mo_smoke_white",90,false],"FOREIGN"],
 [[[],"8Rnd_82mm_Mo_shells",90,false],"FOREIGN"],
 [[[],"ATACMS",90,true],"STRATEGIC"]
];
{_x params ["_input","_expected"];if (!((_input call _range) isEqualTo _expected)) then {throw format ["service range %1 expected %2",_input,_expected];};} forEach [
 [[150,150,0,0],true],[[150.5,150,0,0],false],[[30,35,4.9,0],true],[[30,35,5,0],false],[[30,35,0,5],false],[[30,35,0,120],false]
];
diag_log "OWNER_SERVICE_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/OWNER_SERVICE_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('spent AI aircraft get only native paid BECTI service after landing, never a free refill or an airborne repair',()=>{
 const root=path.resolve(__dirname,'..'),assets=path.join(root,'tools/becti-assets'),read=f=>fs.readFileSync(path.join(assets,f),'utf8');
 const service=read('ai-service.sqf'),attack=read('ai-attack.sqf'),state=read('ai-state.sqf'),repair=read('ai-repair.sqf'),builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
 for(const native of ['CTI_AMMO','CTI_REPAIR','CTI_SPECIAL_AMMOTRUCK','CTI_SPECIAL_FUELTRUCK','CTI_CO_FNC_GetNearestSpecialVehicles','CTI_SERVICE_AMMO_DEPOT_RANGE','CTI_SERVICE_AMMO_TRUCK_RANGE','CTI_SERVICE_REPAIR_DEPOT_RANGE','CTI_SERVICE_REPAIR_TRUCK_RANGE','CTI_SERVICE_PRICE_REAMMO_COEF','CTI_SERVICE_PRICE_REFUEL_COEF','CTI_AIR_REARM_RATIO','[_v,_side] call CTI_CO_FNC_RearmVehicle','[_group,_side,-_cost] call CTI_CO_FNC_ChangeFunds','call NeroOP_fnc_bectiServiceRange'])assert.ok(service.includes(native),native);
 assert.doesNotMatch(service,/getRepairCargo|getAmmoCargo/,'mobile sources are native cti_spec trucks, not any vehicle with cargo');
 assert.match(service,/getVariable \["cti_service",\[\]\];[\s\S]*\[_depots,_trucks,_owned\] call NeroOP_fnc_bectiServiceSource/,'only trucks registered to this side can serve');
 assert.match(service,/private _valid=\{[^\n]*!\(_v getVariable \["WA_BECTI_serviceUnrecoverable",false\]\)\}\};[\s\S]*if \(!call _valid\) exitWith \{"INVALID"\};[\s\S]*\],_execute\] call NeroOP_fnc_bectiServiceRun;/,'every job runs through the orchestrator, which stops paid service after INEFFECTIVE/INVALID');
 assert.match(attack,/WA_BECTI_serviceUnrecoverable",false\][\s\S]*?spawn NeroOP_fnc_bectiAIService/,'landed spent aircraft still request paid service');
 assert.match(attack,/!_air && \{_reason in \["AMMO","FUEL"\]\} && \{_phase=="WITHDRAW"\} && \{_v distance2D _base<350\} && \{speed _v<1\}[\s\S]*?spawn NeroOP_fnc_bectiAIService/,'stationary withdrawn ground units at base request paid service');
 assert.match(state,/\(_v isKindOf "Air" \|\| \{_v isKindOf "LandVehicle" && \{count weapons _v>0\}\}\) && \{!someAmmo _v\}/,'empty land vehicles enter ammo withdrawal instead of staying ready');
 assert.match(service,/"NO_SOURCE"[\s\S]*?setVariable \["WA_BECTI_serviceUnrecoverable",true\]/,'service exhaustion is latched after a failed source lookup');
 assert.ok(service.includes('WA_BECTI_serviceRequisitionAt",serverTime+600'));assert.ok(attack.includes('serverTime>(_group getVariable ["WA_BECTI_serviceRequisitionAt",0])'),'missing sources back off requisition to prevent repeated churn');
 assert.match(attack,/if \(!isNull _v && \{_v getVariable \["WA_BECTI_serviceUnrecoverable",false\]\}[\s\S]*?_group setVariable \["WA_BECTI_vehicle",objNull,true\]/,'an exhausted parked unit is released once into normal paid requisition');
 assert.match(service,/setPylonLoadout \[_index,_magazine,true,_turret\];\} forEach \(_v getVariable \["WA_BECTI_pylonLoadout",\[\]\]\);\n    \[_v,_side\] call CTI_CO_FNC_RearmVehicle;\n    if \(!someAmmo _v\) then \{_outcome="INEFFECTIVE";_v setVariable \["WA_BECTI_serviceUnrecoverable",true\]/,'pylons are remounted before native sanitizing, and an ineffective rearm is never charged again');
 assert.match(attack,/WA_BECTI_pylonLoadout",\(getAllPylonsInfo _v select/);assert.match(attack,/!\(_v getVariable \["WA_BECTI_serviceUnrecoverable",false\]\)/);
 assert.doesNotMatch(service,/setVehicleAmmo|addMagazine|createVehicle|setPos/,'no free ammunition or teleport');
 assert.match(service,/NO_SOURCE[\s\S]*NO_FUNDS[\s\S]*waitUntil \{sleep 1;serverTime>=_end \|\| \{!call _valid\} \|\| \{!call _inRange\}\}/,'refuses without source/funds and aborts when leaving range or height');
 assert.match(attack,/_phase=="RETURN" && \{_reason in \["AMMO","FUEL"\]\} && \{isTouchingGround _v\} && \{abs speed _v<5\}[^\n]*\n[^\n]*spawn NeroOP_fnc_bectiAIService/);
 assert.match(repair,/_v isKindOf "Air" && \{!isTouchingGround _v\}\}\) exitWith/);
 assert.ok(builder.includes("bectiAIService:'ai-service'"));
});

test('field repair refuses a truck that dies, loses its driver/locality, changes side, or leaves range',()=>{
 const root=path.resolve(__dirname,'..'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-repair-source-'));
 try{
  const helper=fs.readFileSync(path.join(root,'tools/becti-assets/repair-source-ready.sqf'),'utf8');
  const repair=fs.readFileSync(path.join(root,'tools/becti-assets/ai-repair.sqf'),'utf8');
  const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
  assert.match(repair,/NeroOP_fnc_bectiRepairSourceReady/);
  assert.match(builder,/bectiRepairSourceReady:'repair-source-ready'/);
  const script='private _ready={'+helper+'};\n'+`
if !([true,true,true,true,true,19] call _ready) then {throw "live same-side repair truck at 19 m is available";};
{_x params ["_input","_expected"];if !((_input call _ready) isEqualTo _expected) then {throw format ["repair source %1 => %2 expected %3",_input,_input call _ready,_expected];};} forEach [
 [[true,false,true,true,true,0],false],
 [[true,true,true,false,true,0],false],
 [[true,true,false,true,true,0],false],
 [[true,true,true,true,false,0],false],
 [[true,true,true,true,true,20],false],
 [[false,false,false,false,false,0],false]
];
diag_log "REPAIR_SOURCE_PASS";`;
  fs.writeFileSync(path.join(dir,'test.sqf'),script);
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);assert.match(r.stdout,/REPAIR_SOURCE_PASS/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('BECTI artillery director fires real loaded rounds under one owner and is wired into the build',()=>{
 const root=path.resolve(__dirname,'..'),assets=path.join(root,'tools/becti-assets'),read=f=>fs.readFileSync(path.join(assets,f),'utf8');
 const arty=read('artillery.sqf'),vcom=read('vcom-policy.sqf'),attack=read('ai-attack.sqf'),builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
 assert.match(arty,/doArtilleryFire \[_position,_mag,_salvo\]/);
 assert.doesNotMatch(arty,/createVehicle|setDamage|setVehicleAmmo|addMagazine|setPos/,'no virtual shots, free reloads or teleports');
 assert.match(arty,/CfgNeroMissileProfiles/,'missile profiles stay with the strategic strike owner');
 assert.match(arty,/\[_v\] call NeroOP_fnc_campaignPlayerControl\)\} && \{!\(\[_group\] call NeroOP_fnc_campaignPlayerControl\)\} && \{_group getVariable \["WA_BECTI_ownerUID",""\]==""\}/);
 assert.match(arty,/CTI_ARTILLERY_SETUP",-1\]\)==-2/);assert.match(arty,/CTI_ARTILLERY_TIMEOUT",180\]/);
 assert.doesNotMatch(vcom,/VCM_ARTYENABLE",false/,'VCOM artillery is not switched off globally');assert.doesNotMatch(arty,/setVariable \["VCM_/,'the director never rewrites VCOM settings');
 assert.match(arty,/WA_BECTI_vcomPolicyReady",false\]\) isEqualTo true\) exitWith \{diag_log "\[WA BECTI ARTY\] DISABLED reason=VCOM_POLICY_NOT_READY"/,'no fire unless the VCOM policy succeeded');
 assert.match(arty,/getVariable \["VCM_ARTYENABLE","<unset>"\];[\s\S]*call NeroOP_fnc_bectiArtilleryOwner;[\s\S]*STANDBY owner=VCOM[\s\S]*VCOM_ARTILLERY_UNCONFIRMED[\s\S]*private _allowed=_owner=="WA" && \{_sideIndex>=0\}/,'War Architect orders only when the owner function returns WA (fail closed)');
 assert.match(arty,/WA_BECTI_vcomArtilleryPrevious[\s\S]*private _fireOwner=\[missionNamespace getVariable \["WA_BECTI_vcomPolicyReady",false\],[\s\S]*_flag,_previous\] call NeroOP_fnc_bectiArtilleryOwner;[\s\S]*_fireOwner\] call NeroOP_fnc_bectiArtilleryShot/,'each Fired event rechecks current artillery ownership before classifying the round');
 assert.match(arty,/if \(_owner!="WA"\) then \{\{private _request=_x getVariable \["WA_BECTI_artyRequest",\[\]\];if \(count _request>=5\) then \{_x setVariable \["WA_BECTI_artyRequest",\[\]\]/,'ownership handoff cancels pending WA request leases');
 assert.match(read('artillery-shot.sqf'),/_activeOwner","WA"/);assert.match(read('artillery-shot.sqf'),/_activeOwner=="WA"/);
 assert.match(arty,/call NeroOP_fnc_bectiArtilleryShot[\s\S]*WA_BECTI_artyForeignAt",serverTime\]/);assert.match(arty,/serverTime-\(_v getVariable \["WA_BECTI_artyForeignAt",-1000\]\)>=_pieceInterval\};/,'a piece fired by another controller is yielded');
 assert.match(arty,/NeroOP_fnc_bectiAIContacts/,'targets come only from side-reported contacts');
 assert.match(arty,/WA_BECTI_debugArtyGates[\s\S]*?\[WA BECTI ARTY GATE\]/,'opt-in gate diagnostics expose each physical-fire rejection reason');
 assert.match(attack,/NeroOP_fnc_bectiAIArtyRange/);
 for(const entry of ["bectiArtillery:'artillery'","bectiArtilleryGate:'artillery-gate'","bectiArtillerySafety:'artillery-safety'","bectiAIArtyRange:'ai-arty-range'",'spawn NeroOP_fnc_bectiArtillery;'])assert.ok(builder.includes(entry),entry);
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-arty-parse-'));
 try{
  const strategic=read('strategic.sqf');
  assert.match(strategic,/private _artyRequest=_v getVariable \["WA_BECTI_artyRequest",\[\]\];[\s\S]*private _artyBusy=count _artyRequest>=3 && \{serverTime<\(_artyRequest#2\)\};[\s\S]*if \(count _choice>0 && \{!_artyBusy\}/,'strategic launch yields while an artillery request remains live');
  assert.match(strategic,/\[WA BECTI STRIKE\] ORDER[\s\S]*sleep 20;[\s\S]*\(_request#3\)==_at[\s\S]*\[WA BECTI STRIKE\] NO_LAUNCH/,'every strike order is followed by a launch or an explicit NO_LAUNCH');
  const files=['artillery.sqf','artillery-gate.sqf','artillery-safety.sqf','ai-arty-range.sqf','ai-attack.sqf','vcom-policy.sqf','ai-service.sqf','ai-repair.sqf','repair-source-ready.sqf','strategic.sqf','artillery-shot.sqf','service-range.sqf','artillery-owner.sqf','service-source.sqf','service-run.sqf'];
  for(const entry of ["bectiArtilleryShot:'artillery-shot'","bectiServiceRange:'service-range'","bectiArtilleryOwner:'artillery-owner'","bectiServiceSource:'service-source'","bectiServiceRun:'service-run'"])assert.ok(builder.includes(entry),entry);
  files.forEach((f,i)=>fs.copyFileSync(path.join(assets,f),path.join(dir,'source'+i+'.sqf')));
  const r=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),['-a','--suppress-welcome','--parse-only',...files.flatMap((_,i)=>['--input-sqf','source'+i+'.sqf'])],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});
