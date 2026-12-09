'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const root=path.resolve(__dirname,'..');
const P=require('../bridge/becti-protocol');
const {tiersConfig,chooseTier,createTierState,otherTier}=require('../bridge/becti-tiers');
const {createBectiBridge,buildPayload,tierProfile,sideSettings}=require('../bridge/becti-server');
const {skillPack}=require('../bridge/becti-skills');
const {resolveSettings,validateDirectives,deriveAlerts,buildMessages,buildResponseSchema}=P;
const {parseIniEntries}=require('../bridge/protocol');

const base=['v',2,'side','WEST','time',600,'trigger',['INTERVAL'],'strategic',true,
 'towns',[['Town0','Base town','OWN',100,300,true,0,0],['Town1','Nur','ENEMY',200,2500,true,3,1],['Town2','Rasman','ENEMY',150,1800,true,2,0]],
 'roles',['Infantry','Armored','AntiAir','AirCAS'],'squads',[['Infantry',4,3],['Armored',1,1],['AntiAir',0,0],['AirCAS',1,1]],
 'contacts',[['2:11','Tank','rhs_t72bb_tv',[6100,2200],12,0,-1,3,1800],['2:12','Static','rhs_D30',[6400,2500],40,0,-1,4,2600]],
 'detection',[2,1,0,90],'losses',[['Man',2,5],['Car',0,0],['Tank',0,0],['Air',0,0],['Static',0,0]],'lossWindow',300,
 'assets',['ARTILLERY',2,36,'MISSILE',1,4,0,'OWNER','WA'],'directives',[]];
const snap=(time,over={})=>{const s=[...base];for(const [k,v] of [['time',time],...Object.entries(over)]){const i=s.indexOf(k);if(i>=0)s[i+1]=v;else s.push(k,v);}return s;};
const reply=(directives,summary='plan')=>JSON.stringify({version:2,summary,directives});
const row=(type,target,extra={})=>({type,target,weight:0,role:'',share:0,ttl:300,...extra});
function withTemp(prefix,body){
 const dir=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),prefix)));
 return Promise.resolve().then(()=>body(dir)).finally(()=>{assert(path.basename(dir).startsWith(prefix)&&path.dirname(dir)===fs.realpathSync.native(os.tmpdir()));fs.rmSync(dir,{recursive:true,force:true});});
}
const tiered={becti:{lm:{baseUrl:'https://api.openai.com/v1',model:'gpt-6-luna',apiKey:'k',maxTokens:2048},
 tiers:{strategic:{lm:{model:'gpt-6-luna'}},tactical:{lm:{baseUrl:'http://100.113.124.125:47832/v1',model:'iq3_s',apiKey:'none',reasoningEffort:'',maxTokens:1024,timeoutMs:90000,extraBody:{chat_template_kwargs:{enable_thinking:false}}}},everySeconds:300}}};

test('tier config is optional, normalised and clamped',()=>{
 assert.equal(tiersConfig({}),null);assert.equal(tiersConfig({becti:{tiers:{strategic:{}}}}),null,'both tiers are required');
 const t=tiersConfig(tiered);
 assert.deepEqual([t.everySeconds,t.triggers,t.fallback],[300,['TOWN_LOST','TOWN_CAPTURED'],true]);
 assert.equal(tiersConfig({becti:{tiers:{strategic:{},tactical:{},everySeconds:5}}}).everySeconds,60);
 assert.equal(tiersConfig({becti:{tiers:{strategic:{},tactical:{},everySeconds:99999,fallback:false,triggers:['TOWN_LOST',7]}}}).everySeconds,3600);
 assert.deepEqual(tiersConfig({becti:{tiers:{strategic:{},tactical:{},triggers:['TOWN_LOST',7]}}}).triggers,['TOWN_LOST']);
 assert.equal(tiersConfig({becti:{tiers:{strategic:{},tactical:{},fallback:false}}}).fallback,false);
 assert.equal(otherTier('strategic'),'tactical');assert.equal(otherTier('tactical'),'strategic');
});

test('routing: first request and town changes are strategic, the interval brings the strategic tier back, the rest is tactical',()=>{
 const tiers=tiersConfig(tiered),now=1e6;
 assert.equal(chooseTier({tiers:null,reasons:['INTERVAL'],now,lastStrategicAt:null}),null,'single-tier mode');
 assert.equal(chooseTier({tiers,reasons:['INTERVAL'],now,lastStrategicAt:null}),'strategic');
 assert.equal(chooseTier({tiers,reasons:['INTERVAL'],now,lastStrategicAt:now-60e3}),'tactical');
 for(const reason of ['TOWN_LOST:Nur','TOWN_CAPTURED:Rasman'])assert.equal(chooseTier({tiers,reasons:[reason],now,lastStrategicAt:now-10e3}),'strategic',reason);
 for(const reason of ['HEAVY_LOSSES','NEW_THREAT:Tank','INTERVAL'])assert.equal(chooseTier({tiers,reasons:[reason],now,lastStrategicAt:now-10e3}),'tactical',reason);
 assert.equal(chooseTier({tiers,reasons:['INTERVAL'],now,lastStrategicAt:now-300e3}),'strategic','the interval elapsed');
 assert.equal(chooseTier({tiers,reasons:['INTERVAL'],now,lastStrategicAt:now-299e3}),'tactical');
 const custom=tiersConfig({becti:{tiers:{strategic:{},tactical:{},triggers:['HEAVY_LOSSES']}}});
 assert.equal(chooseTier({tiers:custom,reasons:['HEAVY_LOSSES'],now,lastStrategicAt:now-1e3}),'strategic');
 assert.equal(chooseTier({tiers:custom,reasons:['TOWN_LOST:Nur'],now,lastStrategicAt:now-1e3}),'tactical');
});

test('tier state remembers the live strategic priorities and role mixes and resets for a new match',()=>{
 const state=createTierState();state.touch('WEST',100);
 assert.equal(state.lastStrategicAt('WEST'),null);
 state.noteStrategic('WEST',1000,[['PRIORITY_TOWN','Town1',3,'',0,600],['ROLE_MIX','',0,'AntiAir',30,300],['AVOID_TOWN','Town2',0,'',0,300]]);
 let live=state.live('WEST',1000+1000);
 assert.deepEqual([...live.priorities],['Town1']);assert.deepEqual([...live.mixRoles],['AntiAir']);
 live=state.live('WEST',1000+400e3);assert.deepEqual([...live.priorities],['Town1']);assert.equal(live.mixRoles.size,0,'the mix expired after 300 s');
 state.noteStrategic('WEST',2000,[['PRIORITY_TOWN','Town1',3,'',0,60]]);
 assert.equal(state.live('WEST',2000+61e3).priorities.size,0,'a withdrawal (ttl 60) shortens the live priority');
 assert.equal(state.lastStrategicAt('EAST'),null,'sides are independent');
 state.touch('WEST',50);assert.equal(state.lastStrategicAt('WEST'),null,'a clock that goes backwards forgets the old match');
});

test('each tier sees only its own directive types in the schema, and the validator enforces them',()=>{
 const types=tier=>buildResponseSchema(tier).schema.properties.directives.items.properties.type.enum;
 assert.deepEqual(types('strategic'),['PRIORITY_TOWN','AVOID_TOWN','ROLE_MIX','MISSILE_STRIKE']);
 assert.deepEqual(types('tactical'),['AVOID_TOWN','ROLE_MIX','FIRE_SUPPORT','AIR_SUPPORT','MISSILE_STRIKE']);
 assert.equal(types(null).length,6);
 const all=reply([row('PRIORITY_TOWN','Town1',{weight:2,ttl:900}),row('AVOID_TOWN','Town2',{ttl:900}),row('ROLE_MIX','',{role:'AntiAir',share:30,ttl:900}),row('FIRE_SUPPORT','2:12'),row('AIR_SUPPORT','2:11'),row('MISSILE_STRIKE','2:12')]);
 const strategic=validateDirectives(all,snap(700),{},{tier:'strategic'});
 assert.deepEqual(strategic.directives.map(d=>d[0]),['PRIORITY_TOWN','AVOID_TOWN','ROLE_MIX','MISSILE_STRIKE'],'FIRE and AIR support are tactical');
 assert.equal(strategic.directives[0][5],900,'strategic directives keep long lifetimes');
 const tactical=validateDirectives(all,snap(700),{},{tier:'tactical'});
 assert.deepEqual(tactical.directives.map(d=>d[0]),['AVOID_TOWN','ROLE_MIX','FIRE_SUPPORT','AIR_SUPPORT','MISSILE_STRIKE'],'PRIORITY_TOWN is strategic');
 assert(tactical.directives.every(d=>d[5]<=300),'tactical overlays are capped at 300 s');
 assert.equal(validateDirectives(all,snap(700)).directives.length,6,'single-tier mode allows everything');
});

test('tier mode spreads support thin: three nominations at most, one type per target (two for value >= 3)',()=>{
 const spray=reply([row('FIRE_SUPPORT','2:11'),row('AIR_SUPPORT','2:11'),row('MISSILE_STRIKE','2:11'),row('FIRE_SUPPORT','2:12'),row('AIR_SUPPORT','2:12')]);
 const tactical=validateDirectives(spray,snap(700),{},{tier:'tactical'}).directives.map(d=>d[0]+':'+d[1]);
 assert.deepEqual(tactical,['FIRE_SUPPORT:2:11','AIR_SUPPORT:2:11','FIRE_SUPPORT:2:12'],'two types on the tank, then the cap of three');
 const infantry=reply([row('FIRE_SUPPORT','2:13'),row('AIR_SUPPORT','2:13')]);
 const s=snap(700,{contacts:[['2:13','Man','rhs_msv_rifleman',[5000,2000],8,0,-1,2,900]]});
 assert.deepEqual(validateDirectives(infantry,s,{},{tier:'tactical'}).directives.map(d=>d[0]),['FIRE_SUPPORT'],'one type for a value-2 target');
 assert.equal(validateDirectives(spray,snap(700)).directives.length,5,'single-tier mode keeps the older limits');
 assert.match(P.TIER_PROMPTS.tactical,/Do not stack support: at most 3 support nominations per reply/);
});

test('the tactical tier cannot contradict the live strategic plan',()=>{
 const live={priorities:new Set(['Town1']),mixRoles:new Set(['AntiAir'])};
 const attempt=reply([row('AVOID_TOWN','Town1'),row('AVOID_TOWN','Town2'),row('ROLE_MIX','',{role:'AntiAir',share:20}),row('ROLE_MIX','',{role:'Armored',share:20})]);
 assert.deepEqual(validateDirectives(attempt,snap(700),{},{tier:'tactical',live}).directives.map(d=>d[0]+':'+(d[1]||d[3])),['AVOID_TOWN:Town2','ROLE_MIX:Armored']);
 assert.equal(validateDirectives(attempt,snap(700),{},{tier:'tactical'}).directives.length,4,'with no live plan everything is allowed');
});

test('artillery owned by VCOM or not yet confirmed cannot be asked for fire support',()=>{
 const owned=owner=>{const s=snap(700);s[s.indexOf('assets')+1]=['ARTILLERY',2,36,'MISSILE',1,4,0,'OWNER',owner];return s;};
 const ask=reply([row('FIRE_SUPPORT','2:12'),row('AIR_SUPPORT','2:11')]);
 assert.deepEqual(validateDirectives(ask,owned('WA'),{},{tier:'tactical'}).directives.map(d=>d[0]),['FIRE_SUPPORT','AIR_SUPPORT']);
 for(const owner of ['VCOM','NONE'])assert.deepEqual(validateDirectives(ask,owned(owner),{},{tier:'tactical'}).directives.map(d=>d[0]),['AIR_SUPPORT'],owner);
 const text=owner=>deriveAlerts(owned(owner),resolveSettings({})).join('\n');
 assert.match(text('VCOM'),/ARTILLERY_OWNER=VCOM: FIRE_SUPPORT would be ignored \(VCOM fires the artillery\)/);
 assert.match(text('NONE'),/ARTILLERY_OWNER=NONE/);assert.doesNotMatch(text('VCOM'),/SUPPORT_AVAILABLE FIRE_SUPPORT/);
 assert.match(text('WA'),/SUPPORT_AVAILABLE FIRE_SUPPORT/);assert.doesNotMatch(text('WA'),/ARTILLERY_OWNER/);
});

test('tier prompts carry the plan, the mechanics notes and the right guidance',()=>{
 const plan={ago:240,summary:'Take Nur, then Rasman; hold the airfield.',directives:['PRIORITY_TOWN Nur w3']};
 const tactical=buildMessages(snap(700),'WEST',resolveSettings({}),null,'tactical',{strategicPlan:plan});
 assert.match(tactical[0].content,/TIER: TACTICAL/);assert.match(tactical[0].content,/MECHANICS NOTES \(tactical/);assert.doesNotMatch(tactical[0].content,/TIER: STRATEGIC/);
 assert.match(tactical[1].content,/"strategicPlan":\{"ago":240,"summary":"Take Nur/);
 const tactic=[{ago:60,trigger:'NEW_THREAT:Tank',summary:'AA overlay',directives:['ROLE_MIX AntiAir 20%']}];
 const strategic=buildMessages(snap(700),'WEST',resolveSettings({}),null,'strategic',{tactical:tactic});
 assert.match(strategic[0].content,/TIER: STRATEGIC/);assert.match(strategic[0].content,/MECHANICS NOTES \(strategic/);assert.match(strategic[1].content,/"tactical":\[\{"ago":60/);
 assert.doesNotMatch(buildMessages(snap(700),'WEST')[0].content,/TIER:/,'single-tier prompt is unchanged');
 assert(strategic[0].content.length<11000&&tactical[0].content.length<11000);
});

test('the mechanics notes match the numbers in the director sources',()=>{
 const src=name=>fs.readFileSync(path.join(root,'tools/becti-assets',name),'utf8');
 const text=skillPack('tactical');
 const tuning=src('artillery.sqf').match(/WA_BECTI_artyTuning",\[([\d,]+)\]/)[1].split(',').map(Number);
 const [salvoTube,salvoRocket,safeTube,safeRocket,maxMissions,window,targetInterval,minTube,minRocket,supportRadius]=tuning;
 assert.match(text,new RegExp(`${safeTube}\\s*m\\s*(?:\\(\\s*tubes?\\s*\\)|tubes?)`),'tube safety radius');
 assert.match(text,new RegExp(`${safeRocket}\\s*m\\s*(?:\\(\\s*rockets?\\s*\\)|rockets?)`),'rocket safety radius');
 assert(text.includes(`${salvoTube} tube rounds or ${salvoRocket} rockets`)&&text.includes(`at most ${maxMissions} missions per ${window/60} minutes, ${targetInterval} s apart`)&&text.includes(`within ${supportRadius} m`),'artillery salvo and budget');
 assert.match(src('artillery.sqf'),/"CTI_ARTILLERY_TIMEOUT",180\]/);assert(text.includes('about 180 s'));
 const strike=src('strike-gate.sqf'),strategic=src('strategic.sqf');
 assert(strike.includes('_sinceLauncher>=180')&&strike.includes('_sinceSide>=60')&&strike.includes('_sideWindowShots<2')&&strike.includes('_sinceTarget>=600')&&strike.includes('_targetValue>=3')&&strike.includes('_age<=30'));
 assert(strategic.includes('if (_v isKindOf "Air") then {10000} else {5000}')&&strategic.includes(',600,serverTime-(_v getVariable ["WA_BECTI_strikeLast"'),'missile range and clearance');
 assert(text.includes('180 s between shots')&&text.includes('60 s between launches')&&text.includes('at most 2 in 10 minutes')&&text.includes('at least 5 km away (10 km from aircraft)')&&text.includes('>= 600 m'));
 const air=src('ai-air.sqf');
 assert(air.includes('"AirIntercept": {16000};case "AirBomber": {40000};case "AirHeli": {5500};default {8000}'));
 assert(text.includes('within about 8 km of the objective town (helicopters 5.5 km), bombers within 40 km, interceptors take Air contacts within 16 km'));
 assert.equal(skillPack('nothing'),'');
});

test('profiles: a tier lm block overrides the base, a failed tier falls back to the other model and the cache key names the tier',()=>{
 const strategic=tierProfile(tiered,'WEST','strategic'),tactical=tierProfile(tiered,'WEST','tactical');
 assert.equal(strategic.model,'gpt-6-luna');assert.equal(tactical.model,'iq3_s');assert.equal(tactical.baseUrl,'http://100.113.124.125:47832/v1');
 assert.equal(tierProfile(tiered,'WEST','strategic',true).model,'iq3_s','fallback swaps the model, not the task');
 assert.equal(tierProfile(tiered,'EAST','tactical',true).model,'gpt-6-luna');
 assert.equal(tierProfile({becti:{lm:{model:'x'}}},'WEST','tactical').model,'x','no tiers configured: the base profile');
 const openAi=buildPayload({baseUrl:'https://api.openai.com/v1',model:'gpt-6-luna',maxTokens:2048},'WEST',snap(700),resolveSettings({}),null,'strategic',null);
 assert.equal(openAi.prompt_cache_key,'neroai-becti-WEST-strategic');
 assert.deepEqual(openAi.response_format.json_schema.schema.properties.directives.items.properties.type.enum,P.TIER_TYPES.strategic);
 const local=buildPayload({...tactical},'WEST',snap(700),resolveSettings({}),null,'tactical',null);
 assert.deepEqual(local.chat_template_kwargs,{enable_thinking:false});assert(!('prompt_cache_key' in local));
 assert.match(local.messages[0].content,/TIER: TACTICAL/);
});

test('bridge routes between the tiers, passes the plan both ways and falls back to the other model',()=>withTemp('wa-nero-tiers-',async dir=>{
   const config={...tiered,becti:{...tiered.becti,tiers:{...tiered.becti.tiers,strategic:{...tiered.becti.tiers.strategic,lm:{...tiered.becti.tiers.strategic.lm,timeoutMs:85000}}}},transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'unused',maxTokens:512},limits:{}};
 const calls=[];
 let failStrategicPrimary=false,failAll=false;
 const bridge=createBectiBridge({config,completion:async(cfg,side,snapshot,log,memory,options)=>{
  calls.push({tier:options&&options.tier,fallback:options&&options.fallback,context:options&&options.context,timeout:options&&options.timeoutMs,memory});
  if(failAll)throw Error('HTTP 502');
  if(failStrategicPrimary&&options.tier==='strategic'&&!options.fallback)throw Error('timeout');
  return options.tier==='strategic'?reply([row('PRIORITY_TOWN','Town1',{weight:3,ttl:600}),row('ROLE_MIX','',{role:'AntiAir',share:30,ttl:600})],'Take Nur then Rasman.'):reply([row('FIRE_SUPPORT','2:12'),row('AVOID_TOWN','Town1')],'Fire on the gun.');
 }});
 const run=async(id,time,trigger)=>{await bridge.processRequest({id,side:'WEST',snapshot:snap(time,{trigger})});return parseIniEntries(fs.readFileSync(path.join(dir,'NeroBECTI_in.ini'),'utf8'),'NeroBECTI_in').get(id)[1];};
 let r=await run('W1',600,['INTERVAL']);
 assert.equal(calls[0].tier,'strategic');assert.equal(calls[0].fallback,false);assert.equal(r[3],'Take Nur then Rasman.');assert.equal(r[4].length,2);
 r=await run('W2',700,['NEW_THREAT:Tank']);
 assert.equal(calls[1].tier,'tactical');assert.equal(calls[1].context.strategicPlan.summary,'Take Nur then Rasman.');assert.deepEqual(calls[1].context.strategicPlan.directives,['PRIORITY_TOWN Nur w3','ROLE_MIX AntiAir 30%']);
 assert.deepEqual(r[4].map(d=>d[0]),['FIRE_SUPPORT'],'the tactical AVOID_TOWN on the strategic priority town is dropped by the bridge');
 r=await run('W3',760,['HEAVY_LOSSES']);assert.equal(calls[2].tier,'tactical');
 r=await run('W4',800,['TOWN_LOST:Nur']);
 assert.equal(calls[3].tier,'strategic','a town changing hands asks the strategic adviser');
 assert.deepEqual(calls[3].context.tactical.map(c=>c.summary),['Fire on the gun.','Fire on the gun.'],'the strategic adviser sees what the tactical adviser did since its last reply');
 assert(calls[3].memory&&calls[3].memory.cycles.some(c=>c.tier==='strategic')&&calls[3].memory.cycles.some(c=>c.tier==='tactical'));
 // fallback: the strategic model fails, the tactical model does the strategic task
 failStrategicPrimary=true;
 r=await run('W5',900,['TOWN_CAPTURED:Rasman']);
 assert.deepEqual(calls.slice(4).map(c=>[c.tier,c.fallback]),[['strategic',false],['strategic',true]]);assert.equal(r[0],true);assert.equal(r[3],'Take Nur then Rasman.');
 assert(calls[5].timeout<=110000&&calls[5].timeout>=5000,'the second model gets only the time left');
 // both fail: ok=false and nothing is applied
 failAll=true;
 r=await run('W6',950,['TOWN_CAPTURED:Nur']);
 assert.equal(r[0],false);assert.deepEqual(r[4],[]);assert.equal(calls.length,8,'two attempts, no more');
 // fallback disabled: one attempt only
 const noFallback=createBectiBridge({config:{...config,becti:{...config.becti,tiers:{...config.becti.tiers,fallback:false}}},completion:async(cfg,side,snapshot,log,memory,options)=>{calls.push({tier:options.tier,fallback:options.fallback});throw Error('down');}});
 const before=calls.length;await noFallback.processRequest({id:'W7',side:'WEST',snapshot:snap(1000,{trigger:['INTERVAL']})});assert.equal(calls.length-before,1);
}));

test('a slow primary timeout leaves a bounded time slice for its fallback before the Arma deadline',()=>withTemp('wa-nero-time-budget-',async dir=>{
 const realNow=Date.now;let now=1_000_000;
 try {
  Date.now=()=>now;
   const config={...tiered,becti:{...tiered.becti,lm:{...tiered.becti.lm,timeoutMs:85000}},transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'unused',maxTokens:512},limits:{}};
  const calls=[];
  const bridge=createBectiBridge({config,completion:async(cfg,side,snapshot,log,memory,options)=>{
   calls.push({tier:options.tier,fallback:options.fallback,timeoutMs:options.timeoutMs});
   if(!options.fallback){now+=options.timeoutMs;throw Error('simulated provider timeout');}
   return reply([row('PRIORITY_TOWN','Town1',{weight:3,ttl:600})],'Fallback kept the strategic task.');
  }});
  await bridge.processRequest({id:'BUDGET',side:'WEST',snapshot:snap(600,{trigger:['INTERVAL']})});
  assert.deepEqual(calls.map(c=>[c.tier,c.fallback]),[['strategic',false],['strategic',true]],'fallback still answers the same task after a slow primary failure');
  assert.equal(calls[0].timeoutMs,85000,'the configured strategic primary timeout is preserved');
  assert(calls[1].timeoutMs>=5000,'the fallback gets a usable bounded attempt');
  assert(calls[1].timeoutMs<=23000,'the fallback remains inside the original Arma request deadline');
 } finally { Date.now=realNow; }
}));

test('a new match (the in-game clock goes backwards) starts over at the strategic tier',()=>withTemp('wa-nero-newmatch-',async dir=>{
 const config={...tiered,transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'unused',maxTokens:512},limits:{}};
 const tiers=[];
 const bridge=createBectiBridge({config,completion:async(cfg,side,snapshot,log,memory,options)=>{tiers.push(options.tier);return reply([]);}});
 for(const [id,time] of [['A',600],['B',700],['C',100]])await bridge.processRequest({id,side:'WEST',snapshot:snap(time,{trigger:['INTERVAL']})});
 assert.deepEqual(tiers,['strategic','tactical','strategic']);
}));

test('example config documents the two tiers and stays valid JSON',()=>{
 const example=JSON.parse(fs.readFileSync(path.join(root,'bridge/neroai3.config.example.json'),'utf8').replace(/^﻿/,''));
 const tiersBlock=tiersConfig(example);
 assert(tiersBlock&&tiersBlock.strategic.lm.model&&tiersBlock.tactical.lm.model&&tiersBlock.tactical.lm.extraBody);
 assert.equal(sideSettings(example,'WEST').memoryCycles,4);
});
