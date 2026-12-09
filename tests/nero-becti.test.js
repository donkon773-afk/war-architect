'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const P=require('../bridge/becti-protocol');
const {buildResponseSchema,validateDirectives,buildMessages,deriveAlerts,resolveSettings}=P;
const {createBectiBridge,validateRequest,buildPayload,sideSettings}=require('../bridge/becti-server');
const {toSqfValue,parseIniEntries}=require('../bridge/protocol');
const asset=name=>fs.readFileSync(path.join(root,'tools/becti-assets',name),'utf8');
const NERO=['nero-runtime.sqf','nero-snapshot.sqf','nero-apply.sqf','nero-cancel-pending.sqf','nero-objective.sqf','nero-role.sqf','nero-nominated.sqf','nero-trigger.sqf'];
const {createMemory}=require('../bridge/becti-memory');
const {tiersConfig,chooseTier,createTierState}=require('../bridge/becti-tiers');
const {EventEmitter}=require('node:events');
const {PassThrough}=require('node:stream');
const {runOpencode}=require('../bridge/becti-opencode');

// towns: [id, name, relation, value, distanceFromBase, reachable, enemyContactsNear, ownSquadsAssigned]
// contacts: [id, kind, class, [x,y], ageSeconds, speed, bearing, value, distanceToOurNearestTown]
const snapshot=['v',2,'side','WEST','time',600,'strategic',true,
 'towns',[['Town0','Base town','OWN',100,300,true,0,0],['Town1','Nur','ENEMY',200,2500,true,3,1],['Town2','Rasman','NEUTRAL',150,4000,true,0,0],['Town3','Far','ENEMY',300,9000,false,0,0]],
 'roles',['Infantry','Armored','AntiAir','AirCAS'],'squads',[['Infantry',4,3],['Armored',1,1],['AntiAir',0,0],['AirCAS',1,1]],
 'contacts',[['2:11','Tank','rhs_t72bb_tv',[6100,2200],12,0,-1,3,1800],['2:12','Static','rhs_D30',[6400,2500],40,0,-1,4,2600],['2:13','Man','rhs_msv_rifleman',[5000,2000],8,6,95,1,900],['2:14','Air','RHS_Su25SM_vvs',[4000,4000],20,150,270,2,4000],['2:15','Car','rhs_btr80_msv',[7000,3000],300,0,-1,2,3000]],
 'detection',[5,3,1,90],'losses',[['Man',9,20],['Car',0,2],['Tank',2,3],['Air',0,0],['Static',0,0]],'lossWindow',300,
 'assets',['ARTILLERY',2,36,'MISSILE',1,4,0],'directives',[]];

function withTemp(prefix,body){
 const dir=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),prefix)));
 return Promise.resolve().then(()=>body(dir)).finally(()=>{assert(path.basename(dir).startsWith(prefix)&&path.dirname(dir)===fs.realpathSync.native(os.tmpdir()));fs.rmSync(dir,{recursive:true,force:true});});
}

test('OpenCode waits for close and parses stdout drained after exit',async()=>withTemp('wa-opencode-close-',async dir=>{
 const child=new EventEmitter();child.stdout=new PassThrough();child.stderr=new PassThrough();child.exitCode=null;child.pid=123;child.kill=()=>true;
 const spawn=()=>{setImmediate(()=>{child.exitCode=0;child.emit('exit',0,null);setTimeout(()=>{child.stdout.write(JSON.stringify({type:'text',part:{text:'complete answer'}})+'\n');child.stdout.end();child.stderr.end();setImmediate(()=>child.emit('close',0,null));},10);});return child;};
 const answer=await runOpencode({cli:'mock-opencode',model:'test',prompt:'{}',timeoutMs:2000,home:path.join(dir,'private-home'),spawn,env:{PATH:process.env.PATH}});
 assert.equal(answer,'complete answer');
}));
const reply=directives=>JSON.stringify({version:2,summary:'plan',directives});
const row=(type,target,extra={})=>({type,target,weight:0,role:'',share:0,ttl:300,...extra});

test('directive schema satisfies OpenAI strict mode at every level',()=>{
 const s=buildResponseSchema();assert.equal(s.strict,true);assert.equal(s.name,'neroai_becti_directives');
 const walk=node=>{if(node.type==='object'){assert.equal(node.additionalProperties,false);assert.deepEqual([...node.required].sort(),Object.keys(node.properties).sort());Object.values(node.properties).forEach(walk);}if(node.type==='array')walk(node.items);};
 walk(s.schema);
 assert.deepEqual(s.schema.properties.version.enum,[2]);
 assert.deepEqual(s.schema.properties.directives.items.properties.type.enum,['PRIORITY_TOWN','AVOID_TOWN','ROLE_MIX','FIRE_SUPPORT','AIR_SUPPORT','MISSILE_STRIKE']);
});

test('gpt-6-luna request uses the reasoning parameters, the strict schema, the side posture and a per-side cache key',()=>{
 const settings=resolveSettings({aggression:'cautious',doctrine:{common:'Protect the airfield town.',EAST:'Prefer night pushes.'}});
 const p=buildPayload({baseUrl:'https://api.openai.com/v1',model:'gpt-6-luna',maxTokens:2048,temperature:.35,reasoningEffort:'low'},'EAST',snapshot,settings);
 assert.equal(p.max_completion_tokens,2048);assert(!('max_tokens' in p)&&!('temperature' in p));
 assert.equal(p.reasoning_effort,'low');assert.equal(p.prompt_cache_key,'neroai-becti-EAST');
 assert.equal(p.response_format.json_schema.name,'neroai_becti_directives');
 assert.match(p.messages[0].content,/CAUTIOUS/);assert.match(p.messages[0].content,/Protect the airfield town\./);assert.match(p.messages[0].content,/Prefer night pushes\./);
 assert.doesNotMatch(buildMessages(snapshot,'WEST',settings)[0].content,/Prefer night pushes/,'the other side\'s standing orders are not shown');
 const local=buildPayload({baseUrl:'http://127.0.0.1:1234/v1',model:'qwen/qwen3-vl-4b',maxTokens:900,temperature:.3,structuredOutput:false},'WEST',snapshot);
 assert.equal(local.max_tokens,900);assert(!('prompt_cache_key' in local)&&!('response_format' in local));
 const user=buildMessages(snapshot,'WEST')[1].content;
 assert.match(user,/"Town1","Nur","ENEMY"/);assert.match(user,/"alerts":\[/);
});

test('system prompt carries the BECTI mode context, the VCOM boundary and the reaction and support rules',()=>{
 const prompt=P.SYSTEM_PROMPT;
 for(const needle of ['BECTI','VCOM','director','HEAVY_LOSSES','ENEMY_NEAR_TOWN','NEW_CONTACTS','CONTACTS_LOST','ENEMY_AIR','SUPPORT_AVAILABLE','FIRE_SUPPORT','AIR_SUPPORT','MISSILE_STRIKE','friendly','value >= 3','Never invent ids','A human commander always overrides','TOWN_LOST','memory','since','INTERVAL','Do not reverse a decision'])assert(prompt.includes(needle),needle);
 for(const type of P.DIRECTIVES)assert(prompt.includes(type),type);
 assert(!/\bdoMove|addWaypoint|setBehaviour\b/.test(prompt));
 assert(prompt.length<9000,'stable prefix stays compact for caching');
});

test('artillery advisor text matches SQF speed units and final score/safety gates',()=>{
 const {skillPack}=require('../bridge/becti-skills');
 const text=skillPack('tactical');
 assert.match(text,/under 15 km\/h \(about 4\.2 m\/s\)/);
 assert.match(text,/final score must reach 3 for tubes or 4 for rockets/);
 assert.match(text,/safety radius plus projectile travel margin/);
});

test('failed strategic requests back off to tactical until retry window expires',()=>{
 const tiers=tiersConfig({becti:{tiers:{strategic:{lm:{model:'cloud'}},tactical:{lm:{model:'local'}}}}});
 const state=createTierState(),now=100000;
 assert.equal(tiers.strategicRetrySeconds,60);
 assert.equal(chooseTier({tiers,reasons:['TOWN_LOST:Town1'],now,lastStrategicAt:null,lastStrategicFailureAt:null}),'strategic');
 state.noteStrategicFailure('WEST',now);
 assert.equal(chooseTier({tiers,reasons:['TOWN_LOST:Town1'],now:now+10000,lastStrategicAt:null,lastStrategicFailureAt:state.lastStrategicFailureAt('WEST')}),'tactical','do not repeatedly send every queued request to a failed strategist');
 assert.equal(chooseTier({tiers,reasons:['TOWN_LOST:Town1'],now:now+60000,lastStrategicAt:null,lastStrategicFailureAt:state.lastStrategicFailureAt('WEST')}),'strategic','retry strategic work when the cooldown expires');
 state.noteStrategic('WEST',now+70000,[]);
 assert.equal(state.lastStrategicFailureAt('WEST'),null,'a successful strategic reply clears the failure latch');
 assert.equal(chooseTier({tiers,reasons:[],now:now+80000,lastStrategicAt:state.lastStrategicAt('WEST'),lastStrategicFailureAt:state.lastStrategicFailureAt('WEST')}),'tactical');
 state.touch('WEST',600);state.touch('WEST',10);
 assert.equal(state.lastStrategicFailureAt('WEST'),null,'a new match clears the failure backoff');
});

test('strategic model failure is recorded only after the task fallback chain is exhausted',()=>{
 const server=fs.readFileSync(path.join(root,'bridge','becti-server.js'),'utf8');
 assert.match(server,/for \(let index = 0; index < chain\.length; index\+\+\)[\s\S]*?if \(tier === "strategic" && !result\.ok\) tierState\.noteStrategicFailure/);
 assert.match(server,/lastStrategicFailureAt: tierState\.lastStrategicFailureAt\(request\.side\)/);
});

test('alerts turn losses, displacement, detection and assets into explicit warnings',()=>{
 const alerts=deriveAlerts(snapshot,resolveSettings({}));
 const text=alerts.join('\n');
 assert.match(text,/HEAVY_LOSSES kind=Man lost=9 in 300s/);assert.doesNotMatch(text,/HEAVY_LOSSES kind=Tank/,'two tanks is below the threshold');
 assert.match(text,/ENEMY_NEAR_TOWN contact=2:13 Man value=1 900 m from our nearest town, moving 6 m\/s bearing 95/);
 assert.doesNotMatch(text,/ENEMY_NEAR_TOWN contact=2:11/,'a stationary tank is not a moving threat');
 assert.doesNotMatch(text,/ENEMY_NEAR_TOWN contact=2:14/,'aircraft raise ENEMY_AIR instead');
 assert.match(text,/ENEMY_AIR contacts=2:14/);assert.match(text,/NEW_CONTACTS count=3 \(now 5\)/);assert.match(text,/CONTACTS_LOST count=1/);
 assert.match(text,/SUPPORT_AVAILABLE FIRE_SUPPORT \(2 pieces, 36 rounds\); AIR_SUPPORT \(1 ready air squads\); MISSILE_STRIKE \(1 launchers, 4 rounds, 0 strikes in 10 min\)/);
 const off=deriveAlerts(snapshot,resolveSettings({support:{artillery:false,air:false,missiles:false}})).join('\n');
 assert.match(off,/SUPPORT_AVAILABLE none/);
 assert.match(deriveAlerts(snapshot,resolveSettings({lossAlertMinimum:2,lossAlertShare:.05})).join('\n'),/HEAVY_LOSSES kind=Tank lost=2/);
});

test('settings are validated, clamped and merged per side',()=>{
 const s=resolveSettings({aggression:'reckless',support:{missiles:'yes',air:false},lossAlertShare:9,approachDistance:'x',doctrine:{common:'a\u0000  b',WEST:42}});
 assert.equal(s.aggression,'balanced');assert.equal(s.maxPriorities,2);assert.deepEqual(s.support,{artillery:true,air:false,missiles:true});
 assert.equal(s.lossAlertShare,1);assert.equal(s.approachDistance,2500);assert.equal(s.doctrine.common,'a b');assert.equal(s.doctrine.WEST,'');
 assert.equal(resolveSettings({doctrine:{common:'x'.repeat(5000)}}).doctrine.common.length,1500);
 const config={becti:{settings:{aggression:'aggressive',support:{missiles:false},doctrine:{common:'C'}},sides:{EAST:{model:'gpt-6-luna',settings:{aggression:'cautious',support:{air:false},doctrine:{EAST:'E'}}}}}};
 const west=sideSettings(config,'WEST'),east=sideSettings(config,'EAST');
 assert.equal(west.aggression,'aggressive');assert.equal(west.maxPriorities,3);assert.deepEqual(west.support,{artillery:true,air:true,missiles:false});
 assert.equal(east.aggression,'cautious');assert.deepEqual(east.support,{artillery:true,air:false,missiles:false});assert.equal(east.doctrine.common,'C');assert.equal(east.doctrine.EAST,'E');
 assert.equal(require('../bridge/becti-server').sideProfile(config,'EAST').settings,undefined,'settings never leak into the model profile');
});

test('validator keeps only town and role directives grounded in the snapshot',()=>{
 const r=validateDirectives(reply([
  row('PRIORITY_TOWN','Town1',{weight:3,ttl:5000}),row('PRIORITY_TOWN','Town0',{weight:2}),row('PRIORITY_TOWN','Town3',{weight:2}),row('PRIORITY_TOWN','Town9',{weight:2}),row('PRIORITY_TOWN','Town2'),
  row('AVOID_TOWN','Town3',{ttl:10}),row('ROLE_MIX','',{role:'AntiAir',share:30,ttl:600}),row('ROLE_MIX','',{role:'Artillery',share:20,ttl:600})]),snapshot);
 assert.equal(r.ok,true);
 assert.deepEqual(r.directives,[['PRIORITY_TOWN','Town1',3,'',0,900],['AVOID_TOWN','Town3',0,'',0,60],['ROLE_MIX','',0,'AntiAir',30,600]]);
 const over=validateDirectives(reply([row('ROLE_MIX','',{role:'Infantry',share:80}),row('ROLE_MIX','',{role:'Armored',share:40}),row('ROLE_MIX','',{role:'Infantry',share:10})]),snapshot);
 assert.deepEqual(over.directives,[['ROLE_MIX','',0,'Infantry',80,300]],'shares above 100% and duplicate roles are dropped');
 const two=reply([row('PRIORITY_TOWN','Town1',{weight:3}),row('PRIORITY_TOWN','Town2',{weight:2})]);
 assert.equal(validateDirectives(two,snapshot,{aggression:'cautious'}).directives.length,1,'cautious keeps one priority');
 assert.equal(validateDirectives(two,snapshot,{aggression:'aggressive'}).directives.length,2);
 assert.equal(validateDirectives('not json',snapshot).ok,false);
 assert.equal(validateDirectives({version:1,summary:'',directives:[]},snapshot).ok,false,'a v1 reply is refused');
 assert.equal(validateDirectives({version:3,actions:[]},snapshot).ok,false,'a Warlords plan is not a BECTI reply');
});

test('support nominations need a fresh, suitable contact, a matching asset and the operator\'s permission',()=>{
 const ok=reply([row('FIRE_SUPPORT','2:12',{ttl:900}),row('FIRE_SUPPORT','2:11'),row('FIRE_SUPPORT','2:13'),row('AIR_SUPPORT','2:11'),row('AIR_SUPPORT','2:14'),row('MISSILE_STRIKE','2:11'),row('MISSILE_STRIKE','2:12')]);
 const r=validateDirectives(ok,snapshot);
 assert.deepEqual(r.directives,[['FIRE_SUPPORT','2:12',0,'',0,300],['FIRE_SUPPORT','2:11',0,'',0,300],['AIR_SUPPORT','2:11',0,'',0,300],['AIR_SUPPORT','2:14',0,'',0,300],['MISSILE_STRIKE','2:11',0,'',0,300]],'two artillery, two air, one missile; the third artillery and second missile are over the limits');
 const bad=validateDirectives(reply([row('FIRE_SUPPORT','2:15'),row('FIRE_SUPPORT','9:9'),row('FIRE_SUPPORT','2:14'),row('MISSILE_STRIKE','2:13'),row('MISSILE_STRIKE','2:14'),row('AIR_SUPPORT','2:13')]),snapshot);
 assert.deepEqual(bad.directives,[],'stale (300 s), unknown, aircraft-for-artillery, infantry/aircraft-for-missile and a value-1 infantry contact for air are all refused');
 const none=resolveSettings({support:{artillery:false,air:false,missiles:false}});
 assert.deepEqual(validateDirectives(ok,snapshot,none).directives,[]);
 const noAssets=[...snapshot];noAssets[noAssets.indexOf('assets')+1]=['ARTILLERY',0,0,'MISSILE',0,0,0];
 const noAir=JSON.parse(JSON.stringify(noAssets));noAir[noAir.indexOf('squads')+1]=[['Infantry',4,3]];
 assert.deepEqual(validateDirectives(ok,noAir).directives,[],'no artillery, no launcher and no air squad means no support nomination');
 assert.deepEqual(validateDirectives(reply([row('MISSILE_STRIKE','2:11')]),snapshot,{support:{missiles:false}}).directives,[]);
});

test('bridge answers the in-flight request through NeroBECTI_in and never touches NeroWL',()=>withTemp('wa-nero-becti-',async dir=>{
 const config={transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'gpt-6-luna',maxTokens:512},limits:{},becti:{settings:{support:{missiles:false}}}};
 const outbox=path.join(dir,'NeroBECTI_out.ini');
 fs.writeFileSync(outbox,'[NeroBECTI_out]\r\nWEST_1_1 = '+toSqfValue(['request',[2,'WEST_1_1','WEST',snapshot]])+'\r\n');
 const stale=createBectiBridge({config,completion:async()=>{throw Error('stale requests must not reach the model');}});
 assert.equal(await stale.skipStaleOutbox(),1);assert.equal(await stale.pollOnce(),0);
 let seen=null;
 const bridge=createBectiBridge({config,completion:async(cfg,side,snap)=>{seen=[side,snap];return reply([row('PRIORITY_TOWN','Town1',{weight:2}),row('PRIORITY_TOWN','Town0',{weight:2}),row('FIRE_SUPPORT','2:12'),row('MISSILE_STRIKE','2:11')]);}});
 fs.appendFileSync(outbox,'EAST_2_2 = '+toSqfValue(['request',[2,'EAST_2_2','EAST',snapshot]])+'\r\nBAD_3 = '+toSqfValue(['request',[2,'OTHER','WEST',snapshot]])+'\r\nOLD_4 = '+toSqfValue(['request',[1,'OLD_4','WEST',snapshot]])+'\r\n');
 assert.equal(await bridge.pollOnce(),2,'WEST_1_1 (this bridge instance did not see it at start) and EAST_2_2 are processed; the mismatched id and the v1 request are dropped');
 const completionDeadline=Date.now()+2000;
 while(!bridge.handled.has('EAST_2_2') && Date.now()<completionDeadline) await new Promise(r=>setTimeout(r,10));
 assert(bridge.handled.has('EAST_2_2'),'the background request writes its response before the inbox is checked');
 assert.equal(seen[0],'EAST');assert.deepEqual(seen[1],snapshot,'SQF booleans and nested rows survive the INI transport');
 const inbox=parseIniEntries(fs.readFileSync(path.join(dir,'NeroBECTI_in.ini'),'utf8'),'NeroBECTI_in');
 assert.deepEqual(inbox.get('EAST_2_2'),['directives',[true,'EAST_2_2','EAST','plan',[['PRIORITY_TOWN','Town1',2,'',0,300],['FIRE_SUPPORT','2:12',0,'',0,300]]]],'missiles are disabled by the operator, so the strike is dropped');
 assert(!inbox.has('BAD_3')&&!inbox.has('OLD_4'),'a request whose key and id disagree, or an old wire version, is dropped');
 assert(!fs.readdirSync(dir).some(f=>/^NeroWL_/.test(f)));
 const failing=createBectiBridge({config,completion:async()=>{throw Error('HTTP 400 unsupported parameter');}});
 await failing.processRequest({id:'WEST_4_4',side:'WEST',snapshot});
 assert.deepEqual(parseIniEntries(fs.readFileSync(path.join(dir,'NeroBECTI_in.ini'),'utf8'),'NeroBECTI_in').get('WEST_4_4'),['directives',[false,'WEST_4_4','WEST','',[]]],'a model failure leaves the side on its current directives');
 assert.equal(validateRequest('X',['request',[2,'X','GUER',snapshot]]),null);
}));

test('failed inbox writes retry the cached response without repeating the model call',async()=>{
 const config={transport:{iniFolder:os.tmpdir(),maxPending:1},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'gpt-6-luna',maxTokens:512},limits:{},becti:{settings:{support:{missiles:false}}}};
 let completions=0,writes=0;const payloads=[];
 const bridge=createBectiBridge({config,completion:async()=>{completions++;return reply([row('PRIORITY_TOWN','Town1',{weight:2})]);},writeResponse:async(_file,_db,_id,value)=>{writes++;payloads.push(value);if(writes===1)throw Error('temporary inbox failure');}});
 const request={id:'WEST_88_1',side:'WEST',snapshot};
 await assert.rejects(bridge.processRequest(request),/temporary inbox failure/);
 assert.equal(bridge.pendingResponses.size,1,'the validated result stays pending for bounded retry');
 await bridge.processRequest(request);
 assert.equal(completions,1,'retry does not call the LLM again');
 assert.equal(writes,2);
 assert.deepEqual(payloads[1],payloads[0],'retry sends the identical directive payload');
 assert.equal(bridge.pendingResponses.size,0);
 assert(bridge.handled.has(request.id));
});

test('pending inbox response is abandoned at Arma request deadline',async()=>{
 const config={transport:{iniFolder:os.tmpdir(),maxPending:1},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'gpt-6-luna',maxTokens:512},limits:{},becti:{settings:{support:{missiles:false}}}};
 let now=100000,completions=0,writes=0;const originalNow=Date.now;
 Date.now=()=>now;
 try{
  const bridge=createBectiBridge({config,completion:async()=>{completions++;return reply([row('PRIORITY_TOWN','Town1',{weight:2})]);},writeResponse:async()=>{writes++;throw Error('inbox remains unavailable');}});
  const request={id:'WEST_89_1',side:'WEST',snapshot};
  await assert.rejects(bridge.processRequest(request),/inbox remains unavailable/);
  now+=110001;
  await bridge.processRequest(request);
  assert.equal(completions,1);
  assert.equal(writes,1,'expired response is not written again');
  assert.equal(bridge.pendingResponses.size,0);
  assert(bridge.handled.has(request.id));
 }finally{Date.now=originalNow;}
});

test('NeroAI BECTI SQF stays strategic: no unit control, purchases, fire or VCOM settings',()=>{
 for(const f of NERO){
  const text=asset(f).replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g,'');
  for(const banned of ['doMove','addWaypoint','setWaypoint','doArtilleryFire','forceWeaponFire','fireAtTarget','setCombatMode','setBehaviour','setUnitPos','OnClientPurchase','CBA_settings_fnc_set','remoteExec','setDamage','createVehicle','createUnit','setMissileTarget','doFire','doTarget'])
   assert(!text.includes(banned),f+' must not use '+banned);
  // VCOM settings may be read (the artillery owner) but never written.
  assert(!/setVariable\s*\[\s*"VCM_|\bVCM_\w+\s*=[^=]/.test(text),f+' must not write VCOM settings');
 }
 assert.match(asset('nero-objective.sqf'),/_this call NeroOP_fnc_bectiAIObjective/);
 assert.match(asset('nero-objective.sqf'),/_assigned<3/,'priority keeps the native three-squad saturation');
 assert.match(asset('nero-role.sqf'),/call NeroOP_fnc_bectiAISetRole$/m);
 for(const f of ['nero-runtime.sqf','nero-apply.sqf'])assert.match(asset(f),/isPlayer leader _commander/,f+' yields to a human commander');
 assert.match(asset('nero-runtime.sqf'),/serverTime-\(_pending#1\)>120/);assert.match(asset('nero-runtime.sqf'),/"coordinatedAI"\)!=1\) exitWith/);
 assert.match(asset('nero-runtime.sqf'),/if \(_human && \{count _pending>0\}\) then \{\[_key,_pending,_out\] call NeroOP_fnc_bectiNeroCancelPending;_pending=\[\];\};/,'a human handoff cancels an outstanding request before stale replies can match it');
 assert.match(asset('nero-cancel-pending.sqf'),/WA_NERO_pending deleteAt _key/);
 assert.match(asset('nero-apply.sqf'),/\(_ttl max 60\) min 900/);assert.match(asset('nero-apply.sqf'),/\(_ttl max 60\) min 300/,'support nominations live at most 300 s');
 assert.match(asset('nero-runtime.sqf'),/\[\[24,10\],\[16,8\],\[12,6\],\[8,4\]\]/,'the snapshot shrinks to fit the 8 KB value');
});

test('support nominations are additive hooks: owners keep every gate and a nomination alone fires nothing',()=>{
 const arty=asset('artillery.sqf'),strategic=asset('strategic.sqf'),air=asset('ai-air.sqf');
 assert(arty.includes('(if ([_side,netId _object,"ARTILLERY"] call NeroOP_fnc_bectiNeroNominated) then {1} else {0})'));
 assert(strategic.includes('[_side,netId (_x#0),"MISSILE"] call NeroOP_fnc_bectiNeroNominated')&&strategic.includes('_contacts=_nominated+(_contacts-_nominated)'));
 assert(air.includes('[side _group,netId (_x#0),"AIR"] call NeroOP_fnc_bectiNeroNominated'));
 // The gates are still the ones that decide.
 assert.match(arty,/NeroOP_fnc_bectiArtilleryGate/);assert.match(strategic,/call NeroOP_fnc_bectiStrikeGate/);
});

test('BECTI builder registers NeroAI BECTI and routes the native objective and role hooks through it',()=>{
 const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
 for(const [fn,file] of [['bectiNeroRuntime','nero-runtime'],['bectiNeroSnapshot','nero-snapshot'],['bectiNeroApply','nero-apply'],['bectiNeroObjective','nero-objective'],['bectiNeroRole','nero-role'],['bectiNeroNominated','nero-nominated'],['bectiNeroTrigger','nero-trigger']])assert(builder.includes(fn+":'"+file+"'"),fn);
 assert.equal((builder.match(/\[_group,_side\] call NeroOP_fnc_bectiNeroObjective/g)||[]).length,2);
 assert(!builder.includes('[_group,_side] call NeroOP_fnc_bectiAIObjective'));
 assert(builder.includes('exitWith {_this call NeroOP_fnc_bectiNeroRole;}'));
 assert(builder.includes('[] spawn NeroOP_fnc_bectiNeroRuntime;'));

});

test('DevMode switch is opt-in, BECTI-only in the UI and pulls INIDBI2 into the operation',()=>{
 const experiments=require('../control-center/campaign-experiments');
 assert(experiments.entries.some(e=>e.id==='neroAIBecti'));
 assert.equal(experiments.validate().neroAIBecti,false);assert.equal(require('../control-center/becti').defaults('Altis').devMode.neroAIBecti,false);
 assert.throws(()=>experiments.validate({neroAIBecti:'yes'}));
 const policy=require('../control-center/operation-mod-policy'),mods=[{name:'@INIDBI2 - Official extension',path:'X:/inidbi',patches:['inidbi2']}];
 const rows=on=>policy.requirements({type:'becti',devMode:{neroAIBecti:on}},mods).filter(r=>r.key==='inidbi2');
 assert.deepEqual(rows(true).map(r=>[r.id,r.files]),[['X:/inidbi',['inidbi2.pbo']]]);assert.equal(rows(false).length,0);
 assert.equal(policy.requirements({type:'frontlineCampaign',devMode:{neroAIBecti:true}},mods).filter(r=>r.key==='inidbi2').length,0);
 const dev=fs.readFileSync(path.join(root,'control-center/campaign-dev-workspace.js'),'utf8');
 assert(dev.includes("if(location.pathname!=='/becti'&&e.id==='neroAIBecti')continue;"));
 const policySource=fs.readFileSync(path.join(root,'control-center/operation-mod-policy.js'),'utf8').match(/ +if\(design\.devMode\?\.neroAIBecti\)[^\n]*/)[0];
 for(const f of ['operations.html','ground-operations.html','campaign-operations.html'])assert(fs.readFileSync(path.join(root,'control-center',f),'utf8').includes(policySource),f+' embeds the current policy rule');
 const page=fs.readFileSync(path.join(root,'control-center/campaign-operations.html'),'utf8');
 assert(page.includes(JSON.stringify(experiments.entries.find(e=>e.id==='neroAIBecti'))));assert(page.includes("if(location.pathname!=='/becti'&&e.id==='neroAIBecti')continue;"));
 assert.match(asset('nero-runtime.sqf'),/"neroAIBecti"\)!=1\) exitWith \{diag_log "\[WA NERO BECTI\] DISABLED reason=DEVMODE_OFF"/);
});

test('launch requests the bridge only for an enabled BECTI scenario',()=>withTemp('wa-nero-launch-',dir=>{
 const {neroBectiEnabled}=require('../control-center/operation-build');
 const with_=design=>{fs.writeFileSync(path.join(dir,'operation.json'),JSON.stringify(design));return neroBectiEnabled({output:dir});};
 assert.equal(with_({type:'becti',devMode:{neroAIBecti:true,coordinatedAI:true}}),true);
 assert.equal(with_({type:'becti',devMode:{neroAIBecti:true,coordinatedAI:false}}),false);
 assert.equal(with_({type:'becti',devMode:{neroAIBecti:false,coordinatedAI:true}}),false);
 assert.equal(with_({type:'frontlineCampaign',devMode:{neroAIBecti:true,coordinatedAI:true}}),false);
 const build=fs.readFileSync(path.join(root,'control-center/operation-build.js'),'utf8');
 assert.match(build,/title:artifact\.title,neroBecti\}\);/);
}));

test('launcher starts only its own becti-server.js, on the INIDBI2 db folder Arma loads',()=>{
 const ps=fs.readFileSync(path.join(root,'control-center/operations-launch.ps1'),'utf8');
 const block=ps.slice(ps.indexOf('$neroBectiPid=$null'),ps.indexOf('$parameterFile='));
 assert(block.includes("if ($request.neroBecti -eq $true)"));
 assert(block.includes("Join-Path $projectRoot 'bridge\\becti-server.js'"));
 assert.match(block,/IndexOf\(\$bridgeScript,\[StringComparison\]::OrdinalIgnoreCase\) -ge 0\) \{Stop-Process/,'only processes running this bridge script are stopped');
 assert(block.includes("$env:NEROAI_BECTI_INI_FOLDER=Join-Path $inidbi 'db'"));
 assert(block.includes("addons\\inidbi2.pbo")&&block.includes('bridge\\neroai3.config.json'));
 assert(block.indexOf('HasExited')>block.indexOf('Start-Sleep'),'a bridge that dies at start blocks the launch');
 assert(ps.indexOf('$neroBectiPid=$null')<ps.indexOf('Start-Process -FilePath $steam'),'the bridge is up before Arma starts');
 const parse=cp.spawnSync('powershell.exe',['-NoProfile','-Command',"$e=$null;[void][System.Management.Automation.Language.Parser]::ParseFile('"+path.join(root,'control-center/operations-launch.ps1').replace(/'/g,"''")+"',[ref]$null,[ref]$e);$e.Count"],{encoding:'utf8',windowsHide:true,timeout:60000});
 assert.equal(parse.stdout.trim(),'0',parse.stdout+parse.stderr);
});

test('bridge config takes the launcher INIDBI2 folder over transport.iniFolder',()=>withTemp('wa-nero-config-',dir=>{
 const {loadBectiConfig}=require('../bridge/becti-server');
 const file=path.join(dir,'c.json');fs.writeFileSync(file,'\uFEFF'+JSON.stringify({lmStudio:{baseUrl:'https://api.openai.com/v1',model:'gpt-6-luna'},transport:{iniFolder:'C:/old/db'}}));
 assert.equal(loadBectiConfig(file,{}).transport.iniFolder,'C:/old/db');
 assert.equal(loadBectiConfig(file,{NEROAI_BECTI_INI_FOLDER:'H:/inidbi/db'}).transport.iniFolder,'H:/inidbi/db');
 fs.writeFileSync(file,JSON.stringify({lmStudio:{baseUrl:'x',model:'gpt-6-luna'}}));
 assert.throws(()=>loadBectiConfig(file,{}),/iniFolder/);assert.equal(loadBectiConfig(file,{NEROAI_BECTI_INI_FOLDER:'H:/db'}).transport.iniFolder,'H:/db');
}));


const turn=(time,over={})=>{const s=[...snapshot];s[s.indexOf('time')+1]=time;for(const [k,v] of Object.entries(over)){const i=s.indexOf(k);if(i>=0)s[i+1]=v;else s.push(k,v);}return s;};

test('alerts name the trigger so the model reacts to why it was asked',()=>{
 const text=snap=>deriveAlerts(snap,resolveSettings({})).join('\n');
 assert.match(text(turn(700,{trigger:['INTERVAL']})),/TRIGGER INTERVAL \(routine\)/);
 assert.match(text(turn(700,{trigger:['TOWN_LOST:Nur','HEAVY_LOSSES']})),/TRIGGER TOWN_LOST:Nur, HEAVY_LOSSES/);
 assert.doesNotMatch(text(snapshot),/TRIGGER/,'a snapshot without a trigger adds no alert');
 assert.equal(resolveSettings({memoryCycles:99}).memoryCycles,8);assert.equal(resolveSettings({memoryCycles:-3}).memoryCycles,0);assert.equal(resolveSettings({}).memoryCycles,4);
});

test('memory keeps the last cycles and reports what changed since the latest reply',()=>{
 const memory=createMemory({cycles:2});
 const accepted=(summary,directives)=>({ok:true,summary,directives});
 assert.equal(memory.forRequest('WEST',turn(600)),null,'nothing to remember yet');
 memory.record('WEST',turn(600,{trigger:['INTERVAL']}),accepted('Take Nur.',[['PRIORITY_TOWN','Town1',2,'',0,300],['FIRE_SUPPORT','2:12',0,'',0,300],['ROLE_MIX','',0,'AntiAir',30,300]]));
 const gained=turn(690,{trigger:['TOWN_CAPTURED:Nur'],towns:[['Town0','Base town','OWN',100,300,true,0,0],['Town1','Nur','OWN',200,2500,true,0,1],['Town2','Rasman','NEUTRAL',150,4000,true,0,0]],losses:[['Man',3,23],['Car',0,2],['Tank',1,4],['Air',0,0],['Static',0,0]],detection:[2,0,3,90]});
 const block=memory.forRequest('WEST',gained);
 assert.deepEqual(block.cycles,[{ago:90,trigger:'INTERVAL',summary:'Take Nur.',directives:['PRIORITY_TOWN Nur w2','FIRE_SUPPORT Static 2:12','ROLE_MIX AntiAir 30%']}]);
 assert.deepEqual(block.since,{seconds:90,townsGained:['Nur'],townsLost:[],ownLosses:{Man:3,Tank:1},contacts:'5 -> 2'});
 memory.record('WEST',gained,accepted('Hold Nur.',[['AVOID_TOWN','Town3',0,'',0,300]]));
 memory.record('WEST',turn(800,{trigger:['INTERVAL']}),accepted('Wait.',[]));
 assert.equal(memory.size('WEST'),2,'only the last two cycles are kept');
 assert.deepEqual(memory.forRequest('WEST',turn(900)).cycles.map(c=>c.summary),['Hold Nur.','Wait.']);
 assert.equal(memory.forRequest('EAST',turn(900)),null,'sides do not share memory');
 memory.record('WEST',turn(950),{ok:false,summary:'',directives:[]});
 assert.equal(memory.size('WEST'),2,'a failed reply is not remembered');
 assert.equal(memory.forRequest('WEST',turn(100)),null,'a clock that goes backwards means a new match');
 assert.equal(memory.size('WEST'),0);
 const off=createMemory({cycles:0});off.record('WEST',turn(600),accepted('x',[]));assert.equal(off.size('WEST'),0);assert.equal(off.forRequest('WEST',turn(700)),null);
});

test('memory ignores out-of-order and prior-match completions',()=>{
 const memory=createMemory({cycles:4});
 const accepted=summary=>({ok:true,summary,directives:[]});
 const old=memory.begin('WEST',turn(900));
 const current=memory.begin('WEST',turn(100));
 memory.recordFor('WEST',turn(900),accepted('late old match'),'strategic',old.token);
 assert.equal(memory.size('WEST'),0,'old epoch reply cannot repopulate memory');
 memory.recordFor('WEST',turn(100),accepted('current'),'strategic',current.token);
 const early=memory.begin('WEST',turn(110));
 const later=memory.begin('WEST',turn(120));
 memory.recordFor('WEST',turn(120),accepted('newer'),'tactical',later.token);
 memory.recordFor('WEST',turn(110),accepted('older'),'tactical',early.token);
 assert.deepEqual(memory.forRequest('WEST',turn(130)).cycles.map(x=>x.summary),['current','newer']);
});

test('memory retains the latest strategic plan when tactical replies exceed its cycle limit',()=>{
 const memory=createMemory({cycles:4});
 const accepted=summary=>({ok:true,summary,directives:[]});
 for(const [time,tier] of [[100,'strategic'],[110,'tactical'],[120,'tactical'],[130,'tactical'],[140,'tactical'],[150,'tactical']]) {
  const req=memory.begin('WEST',turn(time));memory.recordFor('WEST',turn(time),accepted(`${tier}-${time}`),tier,req.token);
 }
 assert.equal(memory.lastOf('WEST','strategic',turn(160)).summary,'strategic-100');
 assert.deepEqual(memory.tacticalSince('WEST',turn(160)).map(x=>x.summary),['tactical-130','tactical-140','tactical-150']);
 assert.deepEqual(memory.forRequest('WEST',turn(160)).cycles.map(x=>x.summary),['strategic-100','tactical-130','tactical-140','tactical-150']);
 const next=memory.begin('WEST',turn(170));memory.recordFor('WEST',turn(170),accepted('strategic-170'),'strategic',next.token);
 assert.deepEqual(memory.tacticalSince('WEST',turn(180)),[],'tactical history starts after the newest strategic reply');
});

test('bridge feeds the previous cycles back to the model on the next request',()=>withTemp('wa-nero-memory-',async dir=>{
 const config={transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'gpt-6-luna',maxTokens:512},limits:{}};
 const seen=[];
 const bridge=createBectiBridge({config,completion:async(cfg,side,snap,log,memory)=>{seen.push(memory);return reply([row('PRIORITY_TOWN','Town1',{weight:2})]);}});
 await bridge.processRequest({id:'WEST_1_1',side:'WEST',snapshot:turn(600,{trigger:['INTERVAL']})});
 await bridge.processRequest({id:'WEST_2_2',side:'WEST',snapshot:turn(690,{trigger:['TOWN_LOST:Nur']})});
 assert.equal(seen[0],null);
 assert.equal(seen[1].cycles[0].directives[0],'PRIORITY_TOWN Nur w2');assert.equal(seen[1].cycles[0].trigger,'INTERVAL');
 const messages=buildMessages(turn(690,{trigger:['TOWN_LOST:Nur']}),'WEST',resolveSettings({}),seen[1]);
 assert.match(messages[1].content,/"memory":\{"cycles":\[/);assert.match(messages[1].content,/TRIGGER TOWN_LOST:Nur/);
 assert.doesNotMatch(buildMessages(turn(690),'WEST',resolveSettings({memoryCycles:0}),seen[1])[1].content,/"memory"/,'memoryCycles 0 hides the memory');
 const off=createBectiBridge({config:{...config,becti:{settings:{memoryCycles:0}}},completion:async(cfg,side,snap,log,memory)=>{seen.push(memory);return reply([]);}});
 await off.processRequest({id:'WEST_3_3',side:'WEST',snapshot:turn(600)});await off.processRequest({id:'WEST_4_4',side:'WEST',snapshot:turn(700)});
 assert.equal(seen[3],null);
}));

test('runtime requests on events with a minimum gap and counts the gap from every attempt',()=>{
 const runtime=asset('nero-runtime.sqf');
 for(const needle of ['"TOWN_CAPTURED:"','"TOWN_LOST:"','"HEAVY_LOSSES"','"NEW_THREAT:"','NeroOP_fnc_bectiNeroTrigger','WA_NERO_minGap",30','WA_NERO_interval",120','WA_NERO_lossMen",6','WA_NERO_lossVehicles",2','[_side,_towns,_contacts,_trigger] call NeroOP_fnc_bectiNeroSnapshot','trigger=%3'])assert(runtime.includes(needle),needle);
 assert(runtime.indexOf('setVariable ["WA_NERO_last_"+_key,serverTime]')<runtime.indexOf('call NeroOP_fnc_bectiNeroSnapshot'),'the gap starts before the snapshot, so a failing snapshot cannot loop');
 assert.match(runtime,/if \(_human\) then \{missionNamespace setVariable \["WA_NERO_events_"\+_key,\[\]\];\};/,'a human commander discards pending events');
 assert(!runtime.includes('WA_NERO_next_'));
 assert.match(asset('nero-snapshot.sqf'),/"trigger",_trigger,/);
});

test('live-match fix: priorities still alive count toward the aggression limit and a withdrawal frees its place',()=>{
 const snap=turn(700,{directives:[['PRIORITY_TOWN','Town1',3,'',0,500]]});
 const two=reply([row('PRIORITY_TOWN','Town2',{weight:2})]);
 assert.deepEqual(validateDirectives(two,snap,{aggression:'cautious'}).directives,[],'cautious allows one and Town1 is still alive');
 assert.equal(validateDirectives(two,snap,{aggression:'balanced'}).directives.length,1);
 assert.equal(validateDirectives(reply([row('PRIORITY_TOWN','Town1',{weight:2})]),snap,{aggression:'cautious'}).directives.length,1,'renewing the live priority is always allowed');
 const swap=reply([row('PRIORITY_TOWN','Town1',{weight:3,ttl:60}),row('PRIORITY_TOWN','Town2',{weight:2})]);
 assert.deepEqual(validateDirectives(swap,snap,{aggression:'cautious'}).directives,[['PRIORITY_TOWN','Town1',3,'',0,60],['PRIORITY_TOWN','Town2',2,'',0,300]],'withdrawing the old priority makes room for the new one');
 const implicit=turn(700,{directives:[['PRIORITY_TOWN','Town1',3,'',0,500]]});
 const noWeight=reply([row('PRIORITY_TOWN','Town1',{weight:0,ttl:60}),row('PRIORITY_TOWN','Town2',{weight:2})]);
 assert.deepEqual(validateDirectives(noWeight,implicit,{aggression:'cautious'}).directives,[['PRIORITY_TOWN','Town1',3,'',0,60],['PRIORITY_TOWN','Town2',2,'',0,300]],'weight zero withdraws only an existing priority and preserves its prior weight');
 assert.deepEqual(validateDirectives(reply([row('PRIORITY_TOWN','Town2',{weight:0,ttl:60})]),snapshot,{aggression:'cautious'}).directives,[],'weight zero cannot create a new priority');
 assert.equal(validateDirectives(reply([]),snap).ok,true);assert.deepEqual(validateDirectives(reply([]),snap).directives,[]);
 for(const needle of ['cumulative','means "no change"','ttl 60','weight 0 keeps its current weight','replaces the old one'])assert(P.SYSTEM_PROMPT.includes(needle),needle);
});

test('live-match fix: a foot column keeps its route instead of re-planning every 5 s (objNull != objNull is true)',()=>{
 const attack=asset('ai-attack.sqf');
 assert(attack.includes('!(_roadVehicle isEqualTo _moveVehicle)'),'compare vehicles with isEqualTo');
 assert(!/_roadVehicle\s*!=\s*_moveVehicle/.test(attack),'no != between possibly-null vehicles');
 // Every other object comparison against a possibly-null vehicle in the director also uses isEqualTo or a null check.
 assert(!/\b_(?:roadVehicle|moveVehicle)\s*[!=]=\s*_/.test(attack.replace(/!\(_roadVehicle isEqualTo _moveVehicle\)/g,'')));
});

test('extraBody switches a local thinking model to plain answers without being able to override the request',()=>{
 const profile={baseUrl:'http://100.113.124.125:47832/v1',model:'iq3_s',maxTokens:1024,temperature:.3,structuredOutput:true,
  extraBody:{chat_template_kwargs:{enable_thinking:false},model:'evil',messages:[],stream:true,response_format:{}}};
 const p=buildPayload(profile,'EAST',snapshot);
 assert.deepEqual(p.chat_template_kwargs,{enable_thinking:false});
 assert.equal(p.model,'iq3_s');assert.equal(p.stream,false);assert(p.messages.length===2&&p.response_format.json_schema.name==='neroai_becti_directives');
 assert(!('chat_template_kwargs' in buildPayload({...profile,extraBody:['x']},'EAST',snapshot)),'only a plain object is merged');
 assert(!('prompt_cache_key' in p),'local servers get no OpenAI cache key');
 assert.match(fs.readFileSync(path.join(root,'bridge/becti-server.js'),'utf8'),/Model spent its whole token budget thinking/);
});

const SQFVM=path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const vm={skip:!fs.existsSync(SQFVM)&&'SQF-VM not installed'};
// SQF-VM lacks serverTime, netId/objectFromNetId, group variables, leader and hash maps: time is the global WA_T,
// object ids come from the WA_OBJECTS pair list and the human-commander check is a flag.
function runSqf(prefix,script,marker){return withTemp(prefix,dir=>{
 fs.writeFileSync(path.join(dir,'test.sqf'),script);
 const r=cp.spawnSync(SQFVM,['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
 const log=(r.stdout||'')+(r.stderr||'');assert.equal(r.status,0,log);assert.doesNotMatch(log,/\[(ERR|FAT)\]/,log);assert.match(log,new RegExp(marker),log);
});}
const vmSource=name=>asset(name).replace(/serverTime/g,'WA_T');

test('actual SQF apply merges replies: empty keeps, same key replaces, withdrawal shortens, caps evict the earliest, expiry drops, human commander wins',vm,()=>runSqf('wa-nero-apply-',`
private _apply={${vmSource('nero-apply.sqf').replace('isPlayer leader _commander','WA_HUMAN').replace('objectFromNetId _name','((WA_OBJECTS select {(_x#0)==_name}) apply {_x#1}) param [0,objNull]')}};
WA_T=1000;WA_HUMAN=false;
CTI_CO_FNC_GetSideCommander={if (WA_HUMAN) then {createGroup west} else {grpNull}};
CTI_CO_FNC_GetSideID={if (_this==west) then {0} else {1}};
CTI_SQUADS_WEST=["Infantry","AntiAir"];
private _make={params ["_owner"];private _o="Land_HelipadEmpty_F" createVehicle [0,0,0];_o setVariable ["cti_town_sideID",_owner];_o};
private _own=[0] call _make;private _t1=[1] call _make;private _t2=[1] call _make;private _t3=[1] call _make;private _t4=[1] call _make;
CTI_Towns=[_own,_t1,_t2,_t3,_t4];
{missionNamespace setVariable [_x#0,_x#1];} forEach [["Town0",_own],["Town1",_t1],["Town2",_t2],["Town3",_t3],["Town4",_t4]];
private _tank=[1] call _make;private _gun=[1] call _make;private _truck=[1] call _make;
WA_OBJECTS=[["2:11",_tank],["2:12",_gun],["2:13",_truck]];
private _state={missionNamespace getVariable "WA_NERO_WEST"};
private _reset={missionNamespace setVariable ["WA_NERO_WEST",[]];};

// 1. a full reply: validation, clamping, normalisation, nominations
call _reset;
private _ok=[[true,"W1","WEST","plan",[
 ["FIRE_SUPPORT","2:11",0,"",0,900],["MISSILE_STRIKE","2:12",0,"",0,100],["AIR_SUPPORT","9:9",0,"",0,300],["FIRE_SUPPORT","2:12",0,"",0,300],
 ["PRIORITY_TOWN","Town1",2,"",0,5000],["AVOID_TOWN","Town0",0,"",0,10],["ROLE_MIX","",0,"AntiAir",70,600],["ROLE_MIX","",0,"Infantry",60,600],
 ["PRIORITY_TOWN","Town0",3,"",0,300],["ROLE_MIX","",0,"Armored",20,600]]]] call _apply;
if !(_ok) then {throw "valid reply rejected";};
private _s=call _state;
[[true,"E1","EAST","east plan",[["PRIORITY_TOWN","Town0",1,"",0,300]]]] call _apply;
if !((missionNamespace getVariable ["WA_NERO_EAST",[]])#1 isEqualTo [[_own,1,1300]] && {((call _state)#1) isEqualTo (_s#1)}) then {throw "East apply must stay isolated from West state";};
if !((_s#1) isEqualTo [[_t1,2,1900]]) then {throw format ["priorities %1",_s#1];};
if !((_s#2) isEqualTo [[_own,1060]]) then {throw format ["avoid %1",_s#2];};
if !(((_s#3) apply {[_x#0,round (_x#1),_x#2]}) isEqualTo [["AntiAir",54,1600],["Infantry",46,1600]]) then {throw format ["mix normalised to 100%% %1",_s#3];};
if !((_s#5) isEqualTo [["ARTILLERY","2:11",1300],["MISSILE","2:12",1100],["ARTILLERY","2:12",1300]]) then {throw format ["support is capped at 300 s, unknown contacts are dropped: %1",_s#5];};
if ((_s#1) findIf {(_x#0) isEqualTo _own}>=0 || {count (_s#3)!=2}) then {throw "rows beyond the eighth must be ignored";};
if !((_s#4)=="plan") then {throw "summary";};

// 2. an empty reply changes nothing
WA_T=1010;
[[true,"W2","WEST","",[]]] call _apply;
private _after=call _state;
if !((_after#1) isEqualTo (_s#1) && {(_after#2) isEqualTo (_s#2)} && {(_after#3) isEqualTo (_s#3)} && {(_after#5) isEqualTo (_s#5)} && {(_after#4)=="plan"}) then {throw format ["an empty reply must keep every live directive: %1",_after];};

// 3. the same town replaces (weight and expiry), withdrawal shortens it
[[true,"W3","WEST","x",[["PRIORITY_TOWN","Town1",3,"",0,600]]]] call _apply;
if !(((call _state)#1) isEqualTo [[_t1,3,1610]]) then {throw format ["renewal %1",(call _state)#1];};
[[true,"W4","WEST","x",[["PRIORITY_TOWN","Town1",3,"",0,60]]]] call _apply;
if !(((call _state)#1) isEqualTo [[_t1,3,1070]]) then {throw format ["withdrawal shortens to 60 s: %1",(call _state)#1];};

// 4. a new AVOID for a town cancels its priority, and the other way round
[[true,"W5","WEST","x",[["AVOID_TOWN","Town1",0,"",0,300]]]] call _apply;
if !(((call _state)#1) isEqualTo [] && {((call _state)#2) findIf {(_x#0) isEqualTo _t1}>=0}) then {throw "avoid must cancel the priority for that town";};
[[true,"W6","WEST","x",[["PRIORITY_TOWN","Town1",2,"",0,300]]]] call _apply;
if !(((call _state)#2) findIf {(_x#0) isEqualTo _t1}<0 && {count ((call _state)#1)==1}) then {throw "priority must cancel the avoid for that town";};

// 5. caps evict the entry that expires first
call _reset;
WA_T=2000;
[[true,"W7","WEST","x",[["PRIORITY_TOWN","Town1",1,"",0,100],["PRIORITY_TOWN","Town2",1,"",0,200],["PRIORITY_TOWN","Town3",1,"",0,300],["PRIORITY_TOWN","Town4",1,"",0,400]]]] call _apply;
private _towns=((call _state)#1) apply {_x#0};
if !(count _towns==3 && {!(_t1 in _towns)} && {_t2 in _towns} && {_t3 in _towns} && {_t4 in _towns}) then {throw format ["a fourth priority evicts the one that expires first: %1",(call _state)#1];};
call _reset;
[[true,"W8","WEST","x",[["FIRE_SUPPORT","2:11",0,"",0,100],["FIRE_SUPPORT","2:12",0,"",0,200],["FIRE_SUPPORT","2:13",0,"",0,300]]]] call _apply;
if !((((call _state)#5) apply {_x#1}) isEqualTo ["2:12","2:13"]) then {throw format ["two nominations per kind, earliest evicted: %1",(call _state)#5];};

// 6. expiry drops everything on the next reply
WA_T=5000;
[[true,"W9","WEST","",[]]] call _apply;
private _gone=call _state;
if !((_gone#1) isEqualTo [] && {(_gone#2) isEqualTo []} && {(_gone#3) isEqualTo []} && {(_gone#5) isEqualTo []}) then {throw format ["expired directives must be dropped: %1",_gone];};

// 7. a dead contact is not nominated; bad sides and failed replies are refused
WA_OBJECTS=[];
[[true,"W10","WEST","x",[["FIRE_SUPPORT","2:11",0,"",0,300]]]] call _apply;
if (count ((call _state)#5)>0) then {throw "a contact that no longer exists was nominated";};
if ([[true,"W11","GUER","x",[]]] call _apply) then {throw "unknown side accepted";};
if ([[false,"W12","WEST","x",[]]] call _apply) then {throw "failed reply accepted";};

// 8. a human commander wins
WA_HUMAN=true;call _reset;
if ([[true,"W13","WEST","x",[["PRIORITY_TOWN","Town1",2,"",0,300]]]] call _apply) then {throw "applied under a human commander";};
if (count (call _state)>0) then {throw "human commander got directives";};
diag_log "NERO_APPLY_PASS";`,'NERO_APPLY_PASS'));

test('actual SQF human handoff cancellation makes late replies unmatched',vm,()=>runSqf('wa-nero-cancel-',`
private _cancel={${asset('nero-cancel-pending.sqf')}};
WA_NERO_pending=createHashMap;WA_NERO_pending set ["WEST",["W99",900]];
private _deleted=[];private _out={params ["_cmd","_args"];_deleted pushBack [_cmd,_args];};
if !( ["WEST",["W99",900],_out] call _cancel) then {throw "pending request was not cancelled";};
if (count WA_NERO_pending!=0 || {!(_deleted isEqualTo [["deleteKey",["NeroBECTI_out","W99"]]])}) then {throw format ["handoff cleanup %1 %2",WA_NERO_pending,_deleted];};
if (["WEST",[],_out] call _cancel) then {throw "empty pending state should be a no-op";};
diag_log "NERO_CANCEL_PENDING_PASS";`,'NERO_CANCEL_PENDING_PASS'));

test('actual SQF nomination lookup is exact per side, kind and contact and expires',vm,()=>runSqf('wa-nero-nominated-',`
private _nominated={${asset('nero-nominated.sqf')}};
missionNamespace setVariable ["WA_NERO_WEST",[0,[],[],[],"",[["ARTILLERY","2:11",1300],["MISSILE","2:12",1100]]]];
if !([west,"2:11","ARTILLERY",1000] call _nominated) then {throw "valid nomination missed";};
if ([west,"2:11","MISSILE",1000] call _nominated) then {throw "wrong kind matched";};
if ([west,"2:12","ARTILLERY",1000] call _nominated) then {throw "wrong contact matched";};
if ([east,"2:11","ARTILLERY",1000] call _nominated) then {throw "the other side matched";};
if ([west,"2:11","ARTILLERY",1300] call _nominated) then {throw "an expired nomination matched";};
if !([west,"2:12","MISSILE",1099] call _nominated) then {throw "last second missed";};
missionNamespace setVariable ["WA_NERO_WEST",[0,[],[],[],""]];
if ([west,"2:11","ARTILLERY",1000] call _nominated) then {throw "an old five-field state must be harmless";};
missionNamespace setVariable ["WA_NERO_WEST",[]];
if ([west,"2:11","ARTILLERY",1000] call _nominated) then {throw "no state must mean no nomination";};
diag_log "NERO_NOMINATED_PASS";`,'NERO_NOMINATED_PASS'));

test('actual SQF role wrapper narrows to roles below their share and otherwise passes the native list',vm,()=>runSqf('wa-nero-role-',`
NeroOP_fnc_bectiAISetRole={WA_CALLED=_this;};
private _role={${vmSource('nero-role.sqf')}};
WA_T=1000;CTI_SQUAD_WEST_Infantry=[0,0,[],0];CTI_SQUAD_WEST_AntiAir=[0,0,[],0];CTI_SQUAD_WEST_Armored=[0,0,[],0];
private _team={params ["_r"];private _o="Land_HelipadEmpty_F" createVehicle [0,0,0];_o setVariable ["cti_role",_r];_o};
private _teams=[["Infantry"] call _team,["Infantry"] call _team,["Infantry"] call _team,["Armored"] call _team];
private _category=[["Infantry",1],["AntiAir",1],["Armored",1],["Artillery",1]];
private _group="Land_HelipadEmpty_F" createVehicle [0,0,0];
[_category,_group,west,_teams] call _role;
if !((WA_CALLED#0) isEqualTo _category) then {throw "no directive must pass the native list";};
missionNamespace setVariable ["WA_NERO_WEST",[0,[],[],[["AntiAir",50,2000],["Infantry",50,2000],["Artillery",50,2000]],"",[]]];
[_category,_group,west,_teams] call _role;
if !((WA_CALLED#0) isEqualTo [["AntiAir",1]]) then {throw format ["AntiAir is the only role below its share and with a template: %1",WA_CALLED#0];};
missionNamespace setVariable ["WA_NERO_WEST",[0,[],[],[["Infantry",50,2000]],"",[]]];
[_category,_group,west,_teams] call _role;
if !((WA_CALLED#0) isEqualTo _category) then {throw "a satisfied mix must not restrict the native picker";};
missionNamespace setVariable ["WA_NERO_WEST",[0,[],[],[["AntiAir",50,900]],"",[]]];
[_category,_group,west,_teams] call _role;
if !((WA_CALLED#0) isEqualTo _category) then {throw "an expired mix must be ignored";};
diag_log "NERO_ROLE_PASS";`,'NERO_ROLE_PASS'));

test('actual SQF trigger decision: events win, severity first, gap and in-flight block, interval is the fallback',vm,()=>runSqf('wa-nero-trigger-',`
private _trigger={${asset('nero-trigger.sqf')}};
private _r=[1000,900,120,30,[],false] call _trigger;
if !(_r isEqualTo [false,[]]) then {throw format ["quiet and not due %1",_r];};
_r=[1020,900,120,30,[],false] call _trigger;
if !(_r isEqualTo [true,["INTERVAL"]]) then {throw format ["interval due %1",_r];};
_r=[950,900,120,30,["TOWN_CAPTURED:Nur","NEW_THREAT:Tank","HEAVY_LOSSES","TOWN_LOST:Rasman"],false] call _trigger;
if !(_r isEqualTo [true,["TOWN_LOST:Rasman","HEAVY_LOSSES","NEW_THREAT:Tank","TOWN_CAPTURED:Nur"]]) then {throw format ["severity order %1",_r];};
_r=[920,900,120,30,["TOWN_LOST:Nur"],false] call _trigger;
if !(_r isEqualTo [false,[]]) then {throw format ["inside the minimum gap %1",_r];};
_r=[950,900,120,30,["TOWN_LOST:Nur"],true] call _trigger;
if !(_r isEqualTo [false,[]]) then {throw format ["a request is in flight %1",_r];};
_r=[2000,900,120,30,[],true] call _trigger;
if !(_r isEqualTo [false,[]]) then {throw format ["in flight blocks even the interval %1",_r];};
_r=[950,900,120,30,["A:1","B:2","C:3","D:4","E:5","TOWN_LOST:X"],false] call _trigger;
if !(count (_r#1)==4 && {(_r#1)#0=="TOWN_LOST:X"}) then {throw format ["at most four reasons, most severe first %1",_r];};
_r=[950,900,120,30,["ODD:thing"],false] call _trigger;
if !(_r isEqualTo [true,["ODD:thing"]]) then {throw format ["an unknown event still triggers %1",_r];};
diag_log "NERO_TRIGGER_PASS";`,'NERO_TRIGGER_PASS'));

test('NeroAI BECTI SQF parses in SQF-VM',vm,()=>withTemp('wa-nero-sqf-',dir=>{
 const files=[...NERO,'artillery.sqf','strategic.sqf','ai-air.sqf'];
 files.forEach((f,i)=>fs.copyFileSync(path.join(root,'tools/becti-assets',f),path.join(dir,'s'+i+'.sqf')));
 const r=cp.spawnSync(SQFVM,['-a','--suppress-welcome','--parse-only',...files.flatMap((_,i)=>['--input-sqf','s'+i+'.sqf'])],{cwd:dir,encoding:'utf8',windowsHide:true,timeout:20000});
 const log=(r.stdout||'')+(r.stderr||'');
 assert.equal(r.status,0,log);assert(!/\[(ERR|FAT)\]/.test(log),log);
}));
