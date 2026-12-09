'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const asset=name=>fs.readFileSync(path.join(root,'tools/becti-assets',name),'utf8');
const SQFVM=path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const vm={skip:!fs.existsSync(SQFVM)&&'SQF-VM not installed'};
function withTemp(prefix,body){
 const dir=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),prefix)));
 try{return body(dir);}finally{assert(path.basename(dir).startsWith(prefix)&&path.dirname(dir)===fs.realpathSync.native(os.tmpdir()));fs.rmSync(dir,{recursive:true,force:true});}
}
function runSqf(prefix,script,marker){return withTemp(prefix,dir=>{
 fs.writeFileSync(path.join(dir,'test.sqf'),script);
 const r=cp.spawnSync(SQFVM,['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
 const log=(r.stdout||'')+(r.stderr||'');assert.equal(r.status,0,log);assert.doesNotMatch(log,/\[(ERR|FAT)\]/,log);assert.match(log,new RegExp(marker),log);
});}

test('actual SQF policy helps only a builder that stands still away from its site, and not too often',vm,()=>runSqf('wa-build-policy-',`
private _policy={${asset('build-assist-policy.sqf')}};
// params: now, stillSince, moved, speed, siteDistance, buildRange, lastAssist
private _call={params ["_now","_still","_moved","_speed","_distance","_last"];[_now,_still,_moved,_speed,_distance,20,_last] call _policy};
if !((call {[1000,900,0,0,85,-1000] call _call})=="ASSIST") then {throw "a builder standing 85 m from its site for 100 s must be helped";};
if !((call {[1000,956,0,0,85,-1000] call _call})=="") then {throw "44 s of stillness are not enough";};
if !((call {[1000,955,0,0,85,-1000] call _call})=="ASSIST") then {throw "45 s of stillness are enough";};
if !((call {[1000,900,0,0,-1,-1000] call _call})=="") then {throw "no site: nothing to help with";};
if !((call {[1000,900,0,0,15,-1000] call _call})=="") then {throw "inside the 20 m build range the worker is working";};
if !((call {[1000,900,0,0,20,-1000] call _call})=="") then {throw "exactly at the build range is still working";};
if !((call {[1000,900,12,0,85,-1000] call _call})=="") then {throw "a builder that moved is not stuck";};
if !((call {[1000,900,0,3,85,-1000] call _call})=="") then {throw "a builder that is walking is not stuck";};
if !((call {[1000,900,0,0,85,960] call _call})=="") then {throw "assists are at least 60 s apart";};
if !((call {[1000,900,0,0,85,940] call _call})=="ASSIST") then {throw "after 60 s a builder can be helped again";};
diag_log "BUILD_POLICY_PASS";`,'BUILD_POLICY_PASS'));

test('assist picks the first unfinished site the native worker FSM can assign',vm,()=>runSqf('wa-build-target-',`
private _pick={${asset('build-assist-target.sqf')}};
private _center=[0,0,0];private _sites=[[0,250,0],[50,0,0],[70,0,0]];
if (([_center,_sites,200] call _pick)!=1) then {throw "skip earlier unfinished site outside the worker's FSM assignment range";};
if (([_center,[[0,250,0]],200] call _pick)!=-1) then {throw "do not assist toward any site this worker cannot be assigned";};
diag_log "BUILD_TARGET_PASS";`,'BUILD_TARGET_PASS'));

test('the builder safety net only moves stuck workers, logs it and builds nothing itself',()=>{
 const text=asset('build-assist.sqf'),code=text.replace(/\/\*[\s\S]*?\*\//g,'');
 for(const needle of ['NeroOP_fnc_bectiBuildAssistPolicy','NeroOP_fnc_bectiBuildAssistTarget','WA_BECTI_workerCenter','cti_structures_wip','cti_workers','local _x','setPosATL','BIS_fnc_findSafePos','[WA BECTI BUILD] ASSIST','[WA BECTI BUILD] side=','[WA BECTI BUILD] READY','sleep 60','sleep 15'])assert(text.includes(needle),needle);
 for(const banned of ['CTI_SE_FNC_BuildStructure','ChangeFunds','CTI_CO_FNC_ChangeFunds','createVehicle','createUnit','deleteVehicle','addWaypoint','setDamage','remoteExec'])assert(!code.includes(banned),'build-assist must not use '+banned);
 assert(!/serverTime-\(?_last#1\)?\s*<\s*45/.test(code),'the stillness rule lives in the pure policy');
 assert.match(asset('build-assist-policy.sqf'),/_now-_stillSince<45/);assert.match(asset('build-assist-policy.sqf'),/_now-_lastAssist<60/);
});

test('the builder safety net is registered, spawned at mission start and parses in SQF-VM',vm,()=>{
 const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
 assert(builder.includes("bectiBuildAssist:'build-assist'")&&builder.includes("bectiBuildAssistPolicy:'build-assist-policy'"));
 assert(builder.includes("bectiBuildAssistTarget:'build-assist-target'")&&builder.includes('WA_BECTI_workerCenter'));
 assert(builder.includes('[] spawn NeroOP_fnc_bectiBuildAssist;'));
 withTemp('wa-build-parse-',dir=>{
  const files=['build-assist.sqf','build-assist-policy.sqf','build-assist-target.sqf'];
  files.forEach((f,i)=>fs.copyFileSync(path.join(root,'tools/becti-assets',f),path.join(dir,'s'+i+'.sqf')));
  const r=cp.spawnSync(SQFVM,['-a','--suppress-welcome','--parse-only',...files.flatMap((_,i)=>['--input-sqf','s'+i+'.sqf'])],{cwd:dir,encoding:'utf8',windowsHide:true,timeout:20000});
  const log=(r.stdout||'')+(r.stderr||'');assert.equal(r.status,0,log);assert(!/\[(ERR|FAT)\]/.test(log),log);
 });
});

test('the NeroAI prompt tells the model to renew a directive before it lapses',()=>{
 const P=require('../bridge/becti-protocol');
 assert.match(P.SYSTEM_PROMPT,/Renew a directive that is still right when its time left/);
 assert.match(P.SYSTEM_PROMPT,/only a re-sent directive does/);
});
