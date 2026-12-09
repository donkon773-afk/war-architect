'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const path=require('node:path'),os=require('node:os');
const {parseQaSummary,parseUiSummary,auditFailed,modParameterLine,MOD_LINE_LIMIT,assertNoArmaProcesses}=require('../tools/run-becti-engine-audit');

function withTempArma(prefix,count,body){
 const dir=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),prefix)));
 try{
  const arma=path.join(dir,'Arma 3');fs.mkdirSync(arma);
  const mods=Array.from({length:count},(_,i)=>{const p=path.join(dir,'steamapps','common','Arma 3','!Workshop','@Long Workshop Mod Name '+String(i).padStart(3,'0'));fs.mkdirSync(path.join(p,'addons'),{recursive:true});return p;});
  body(arma,mods);
 }finally{
  assert(path.basename(dir).startsWith(prefix)&&path.dirname(dir)===fs.realpathSync.native(os.tmpdir()));
  fs.rmSync(dir,{recursive:true,force:true});
 }
}

test('155-mod audit line stays under the engine limit so RHS and later mods are not truncated away',()=>{
 withTempArma('wa-audit-mods-',155,(arma,mods)=>{
  const direct='-mod='+mods.join(';');
  assert(direct.length>4096,'fixture must reproduce the 10 KB line that Arma truncated');
  const line=modParameterLine(mods,arma);
  assert(line.length<=MOD_LINE_LIMIT+2&&MOD_LINE_LIMIT<4096);
  const entries=line.trim().replace(/^-mod="/,'').replace(/"$/,'').split(';');
  assert.equal(entries.length,mods.length);
  entries.forEach((entry,i)=>assert.equal(fs.realpathSync.native(path.join(arma,entry)),fs.realpathSync.native(mods[i]),'alias '+entry+' must point at '+mods[i]));
  assert.equal(modParameterLine(mods,arma),line,'a repeated audit reuses the same aliases');
 });
});

test('a short mod list is passed through unchanged and creates no alias folder',()=>{
 withTempArma('wa-audit-short-',3,(arma,mods)=>{
  assert.equal(modParameterLine(mods,arma),'-mod='+mods.join(';')+'\r\n');
  assert.deepEqual(fs.readdirSync(arma),[]);
 });
});

test('engine audit checks Arma is closed before creating the run folder or mission PBO',()=>{
 const runner=fs.readFileSync('tools/run-becti-engine-audit.js','utf8');
 const guard=runner.indexOf('assertNoArmaProcesses(readArmaProcesses());');
 assert(guard>=0,'a live-process guard is required');
 assert(guard<runner.indexOf('fs.mkdirSync(runDir,{recursive:true})'),'the guard must run before creating audit artifacts');
 assert.equal(assertNoArmaProcesses([]),true);
 for(const ProcessName of ['arma3','arma3_x64','arma3server','arma3server_x64']){
  assert.throws(()=>assertNoArmaProcesses([{ProcessName,Id:1234}]),/Refusing isolated audit while Arma is already running/);
 }
});

test('audit runner writes the -mod parameter through the length-safe builder',()=>{
 assert(fs.readFileSync('tools/run-becti-engine-audit.js','utf8').includes('fs.writeFileSync(par,modParameterLine(b.extraMods,arma))'));
});

test('engine audit result preserves failed gameplay assertions despite a clean server exit',()=>{
 const rpt='13:50:43 "[WA QA COMPLETE] pass=31 fail=3 failures=[""missing carrier"",""no physical launch"",""bad move""]"';
 assert.deepEqual(parseQaSummary(rpt),{complete:true,pass:31,fail:3,failures:['missing carrier','no physical launch','bad move']});
});

test('engine audit result requires an explicit completed QA summary',()=>{
 assert.equal(parseQaSummary('Arma server exited normally'),null);
 assert.deepEqual(parseQaSummary('"[WA QA COMPLETE] pass=4 fail=0 failures=[]"'),{complete:true,pass:4,fail:0,failures:[]});
});

test('client UI audit preserves failed assertions and missing completion as failures',()=>{
 const rpt='15:12:04 "[WA UI COMPLETE] pass=5 fail=2 failures=[""shop did not open"",""election dialog missing""]"';
 const ui=parseUiSummary(rpt);
 assert.deepEqual(ui,{complete:true,pass:5,fail:2,failures:['shop did not open','election dialog missing']});
 assert.equal(auditFailed({code:0,client:true,ui}),true);
 assert.equal(auditFailed({code:0,client:true,ui:{complete:true,pass:7,fail:0,failures:[]}}),false);
 assert.equal(auditFailed({code:0,client:true,ui:null}),true);
 assert.equal(auditFailed({code:0,client:true,ui:{complete:false,pass:0,fail:0,failures:[]}}),true);
});

test('client UI summary rejects malformed completion lines',()=>{
 assert.deepEqual(parseUiSummary('[WA UI COMPLETE] pass=5 fail=oops'),{complete:false,line:'[WA UI COMPLETE] pass=5 fail=oops'});
 assert.equal(parseUiSummary('Arma exited with code 0'),null);
});

test('engine audit refuses to start when a player or server instance of Arma is already running',()=>{
 assert.equal(assertNoArmaProcesses([]),true);
 for(const name of ['arma3','arma3_x64','arma3server','arma3server_x64']){
  assert.throws(()=>assertNoArmaProcesses([{ProcessName:name,Id:1234}]),/Refusing isolated audit while Arma is already running/);
 }
});

test('private BECTI audit can use the selected operation and exercise RPT routes safely',()=>{
 const runner=fs.readFileSync('tools/run-becti-engine-audit.js','utf8'),integration=fs.readFileSync('tools/becti-assets/audit-integration.sqf','utf8'),aa=fs.readFileSync('tools/becti-assets/audit-air-defense.sqf','utf8');
 assert(runner.includes("startsWith('--design=')")&&runner.includes("includes('--route')")&&runner.includes('Refusing to reuse an existing test mission PBO')&&runner.includes('cleanupTestPbo'));
 assert(integration.includes('auditRoute.sqf')&&aa.includes('mobile AA remains native AI-creatable class'));
});

test('AW1 artillery fixture places a valid target on land and actively tasks the spotter',()=>{
 const fixture=fs.readFileSync('tools/becti-assets/audit-aw1.sqf','utf8');
 assert(fixture.includes('private _aim=[_aimCandidate,0,450,8,0,.2,0,[],_aimCandidate] call BIS_fnc_findSafePos;'));
 assert(fixture.includes('AW1 artillery fixture target is valid dry ground'));
 assert(fixture.includes('lineIntersectsSurfaces'));
 assert(fixture.includes('eyePos _observer'),'the line-of-sight check uses the spawned unit eye position');
 assert(fixture.includes('setUnitPos "UP"'),'the spotter remains standing while the fixture checks visibility');
 assert(fixture.includes('private _observerClear=false;'),'the fixture searches for a genuinely clear observation point');
 assert.match(fixture,/private _observerPos=_aim getPos \[1000,180\];[\s\S]*for "_radius" from 500 to 2500 step 100 do/,'friendly spotter searches a wide visible ring beyond the safety radius plus flight uncertainty');
 assert.match(fixture,/if \(!_observerClear && \{!surfaceIsWater _candidate\}\) then/,'later candidates cannot overwrite the first clear spot');
 assert.match(fixture,/"AW1 artillery fixture has clear visual geometry",_observerClear,/,'LOS acceptance uses the ray verified at the chosen firing observation point');
 assert.match(fixture,/\["AW1 artillery director fires physical round",\(_mortar getVariable \["WA_AW1_fired",0\]\)>0/,'the physical-fire check cannot be skipped when the sighting goes stale');
 assert.doesNotMatch(fixture,/if \(_fresh\) then \{\["AW1 artillery director fires physical round"/);
 assert(fixture.includes('_observer setSkill ["spotDistance",1]'));
 assert(fixture.includes('_observer setBehaviour "AWARE"'),'the spotter keeps the same stance/eye height used by the LOS search');
 assert.doesNotMatch(fixture,/setBehaviour "COMBAT"/,'the fixture must not change stance after validating visibility');
 assert(fixture.includes('private _actualFresh=false;'));
 assert.match(fixture,/_knowledge=_observer targetKnowledge _target;_actualFresh=time-\(_knowledge param \[2,-1000\]\)<=30;/,'freshness must come from engine targetKnowledge');
 assert.doesNotMatch(fixture,/_observer reveal \[_target/,'the fixture must acquire real visual knowledge rather than reveal the test target');
 assert(fixture.includes('_actualFresh && {_contact}'),'a sighting is accepted only when the side scan reports that target');
 assert.doesNotMatch(fixture,/_target setTargetAge/,'the fixture must not fake the freshness result');
 assert(fixture.includes('_observer doTarget _target;'));
});
