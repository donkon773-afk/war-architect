'use strict';

const fs = require('node:fs');
const path = require('node:path');
const {parseIniEntries} = require('./protocol');
const {appendEntry} = require('./server');
const {requestJson,isReasoningModel} = require('./lm-studio');

const ROOT = path.resolve(__dirname,'..');
const TYPES = new Set(['DEFEND','MOVE','ASSAULT','RETREAT']);
const STAGES = ['preparing','road ambush','port diversion','medical convoy withdrawal','airfield fire support','final airfield denial'];
const SYSTEM = `You command the Chinese PLA Navy Marine Corps raiding force in a FICTIONAL Arma 3 battle in Darwin in October 2028. Australia and the USA are opponents. Your military objective is to delay the enemy's airfield operations and withdraw the surviving raiders. Your units and ammunition are finite; you cannot spawn troops, see hidden enemies, modify the game or execute code.
You receive ONLY your own groups, known map objectives, current raid phase, and contacts actually perceived by your soldiers, with ages and uncertain positions. An empty contact list means the enemy's current location is UNKNOWN. Never infer the player position from phase. Groups marked orderable=false are already committed to prior tasks and MUST NOT be ordered. Never mention orderability, locked groups, scenario constraints, phases or interface in radio. Do not reveal future phases, passenger identities or unrevealed ambushes in radio.
Choose at most THREE orders among DEFEND, MOVE, ASSAULT, RETREAT, each using one exact supplied group ID and target ID. Keep a coherent plan; avoid repeatedly moving defenders without reason. Mortar group may only DEFEND. Do not use coordinates, new IDs or arbitrary actions.
In the final airfield denial phase, use at least one available infantry group to threaten a known airfield objective, unless all surviving groups must withdraw. Attacking a known military objective does not require knowing hidden enemy positions. You choose the approach and preserve a coherent retreat option.
Also write one short, natural Russian translation of a Chinese military radio transmission (max 220 characters). It must reflect your chosen orders or an uncertainty in the supplied facts. Vary phrasing: commander to squad, observer report, withdrawal or ammunition concern. No omniscience, no made-up kills, no insults, no technical LLM vocabulary. These are game dialogues, not real events.
Output ONLY JSON: {"orders":[{"group":"port1","type":"DEFEND","target":"PORT"}],"radio_ru":"..."}.`;

function validateRequest(id,wire) {
 if (!Array.isArray(wire)||wire.length!==8||wire[0]!==1||wire[2]!==id) throw Error('Invalid request envelope');
 const [version,session,request,stage,clock,groups,contacts,targets]=wire;
 if (!/^LF_\d+_\d+$/.test(session)||!/^LF_\d+_\d+_\d+$/.test(id)||!Number.isInteger(stage)||stage<1||stage>5||!Number.isFinite(clock)) throw Error('Invalid identity or stage');
 const pos=p=>Array.isArray(p)&&p.length>=2&&p.length<=3&&p.every(Number.isFinite)&&p[0]>=0&&p[1]>=0&&p[0]<=50000&&p[1]<=50000;
 if (!Array.isArray(groups)||groups.length>8||!groups.every(g=>Array.isArray(g)&&g.length===4&&/^[a-z0-9]+$/.test(g[0])&&Number.isInteger(g[1])&&g[1]>0&&g[1]<=20&&pos(g[2])&&typeof g[3]==='boolean')) throw Error('Invalid own groups');
 if (!Array.isArray(contacts)||contacts.length>12||!contacts.every(c=>Array.isArray(c)&&c.length===3&&typeof c[0]==='string'&&c[0].length<100&&pos(c[1])&&Number.isFinite(c[2])&&c[2]>=0&&c[2]<=60)) throw Error('Invalid perceived contacts');
 if (!Array.isArray(targets)||targets.length>10||!targets.every(t=>Array.isArray(t)&&t.length===2&&/^[A-Z_]+$/.test(t[0])&&pos(t[1]))) throw Error('Invalid objectives');
 return {version,session,id:request,stage,clock,groups,contacts,targets};
}

function validatePlan(raw,request) {
 const text=String(raw).trim().replace(/^```(?:json)?\s*/i,'').replace(/\s*```$/,'');
 if(text.length>6000) throw Error('Plan too large');
 const data=JSON.parse(text);
 if(!data||typeof data!=='object'||Array.isArray(data)||Object.keys(data).some(k=>!['orders','radio_ru'].includes(k))||!Array.isArray(data.orders)||data.orders.length>3||typeof data.radio_ru!=='string') throw Error('Invalid plan shape');
 const groups=new Map(request.groups.filter(g=>g[3]).map(g=>[g[0],g]));
 const targets=new Set(request.targets.map(t=>t[0]));
 const seen=new Set();
 const orders=data.orders.map(o=>{
  if(!o||typeof o!=='object'||Object.keys(o).length!==3||!groups.has(o.group)||!TYPES.has(o.type)||!targets.has(o.target)||seen.has(o.group)||(o.group==='mortar'&&o.type!=='DEFEND')) throw Error('Unpermitted group, action or objective');
  seen.add(o.group);return [o.group,o.type,o.target];
 });
 const radio=data.radio_ru.replace(/[<>\[\]{}\u0000-\u001f]/g,' ').replace(/\s+/g,' ').trim().slice(0,220);
 if(!radio)throw Error('Empty radio dialogue');
 return [1,request.session,request.id,request.stage,orders,radio,'LLM'];
}

function modelProfile(configFile) {
 const c=JSON.parse(fs.readFileSync(configFile,'utf8').replace(/^\uFEFF/,''));
 const p={...c.lmStudio,...c.becti?.lm,...c.lastFlight?.lm};
 if(!p.baseUrl||!p.model)throw Error('No model configured');
 return p;
}

async function completePlan(profile,request,previous) {
 const payload={model:profile.model,stream:false,messages:[{role:'system',content:SYSTEM},{role:'user',content:JSON.stringify({phase:STAGES[request.stage],ownGroups:request.groups,observedContacts:request.contacts,knownObjectives:request.targets,previousOrders:previous||[]})}],response_format:{type:'json_object'}};
 if(isReasoningModel(profile.model)){payload.max_completion_tokens=1200;payload.reasoning_effort='low';}
 else {payload.max_tokens=650;payload.temperature=0.65;}
 if(profile.extraBody)Object.assign(payload,profile.extraBody);
 const result=await requestJson(profile.baseUrl.replace(/\/$/,'')+'/chat/completions',{Authorization:'Bearer '+(profile.apiKey||'lm-studio')},payload,60000);
 const raw=result.choices?.[0]?.message?.content;
 if(typeof raw!=='string'||result.choices?.[0]?.finish_reason==='length')throw Error('Missing or incomplete final model content');
 return validatePlan(raw,request);
}

function createDirector({iniFolder,profile,log=()=>{},completion=completePlan}) {
 const handled=new Set();
 let active=false,previous=[],session='';
 const out=path.join(iniFolder,'WA_Darwin_out.ini'),inside=path.join(iniFolder,'WA_Darwin_in.ini');
 async function read(){try{return parseIniEntries(await fs.promises.readFile(out,'utf8'),'Requests');}catch(e){if(e.code==='ENOENT')return new Map();throw e;}}
 async function skipStale(){for(const id of (await read()).keys())handled.add(id);}
 async function tick(){
  if(active)return;
  const entries=await read();
  for(const [id,wire]of entries){
   if(handled.has(id))continue;
   handled.add(id);if(handled.size>512)handled.delete(handled.values().next().value);
   let req;try{req=validateRequest(id,wire);}catch(e){log('rejected',e.message);continue;}
   active=true;
   try{
    if(session!==req.session){session=req.session;previous=[];}
    const start=Date.now();
    const reply=await completion(profile,req,previous);
    // Re-check that the mission has not cancelled/timed out this request.
    if(!(await read()).has(id)){log('discarded','Request no longer pending');continue;}
    await appendEntry(inside,'Replies',id,reply);
    previous=reply[4];
    log('LLM response',{id,stage:req.stage,orders:reply[4],radio:reply[5],ms:Date.now()-start});
   }catch(e){
    const message=String(e.message||e).replace(/Bearer\s+\S+/gi,'Bearer [redacted]').slice(0,180);
    log('model unavailable',message);
    if((await read()).has(id))await appendEntry(inside,'Replies',id,[1,req.session,id,req.stage,[],'','OFFLINE']);
   }finally{active=false;}
   break;
  }
 }
 return {tick,skipStale};
}

async function main(){
 const args=process.argv.slice(2),value=k=>args[args.indexOf(k)+1];
 const config=args.includes('--config')?path.resolve(value('--config')):path.join(ROOT,'bridge/neroai3.config.json');
 const c=JSON.parse(fs.readFileSync(config,'utf8').replace(/^\uFEFF/,''));
 const iniFolder=args.includes('--ini')?path.resolve(value('--ini')):c.transport.iniFolder;
 const logFile=args.includes('--log')?path.resolve(value('--log')):path.join(ROOT,'dist/last-flight/director.log');
 fs.mkdirSync(path.dirname(logFile),{recursive:true});
 const log=(kind,data)=>fs.appendFileSync(logFile,JSON.stringify({at:new Date().toISOString(),kind,data})+'\n');
 const profile=modelProfile(config);
 if(args.includes('--probe')){
  const req=validateRequest('LF_1_1_1',[1,'LF_1_1','LF_1_1_1',2,90,[['port1',8,[15677,33144,0],true]],[],[['PORT',[15677,33144,0]]]]);
  const plan=await completePlan(profile,req,[]);
  console.log(JSON.stringify({model:profile.model,plan}));return;
 }
 const director=createDirector({iniFolder,profile,log});
 await director.skipStale();
 log('ready',{model:profile.model,databases:['WA_Darwin_out','WA_Darwin_in']});
 console.log('Last Flight LLM director ready; model='+profile.model);
 const timer=setInterval(()=>director.tick().catch(e=>log('transport error',e.message)),750);
 for(const signal of ['SIGINT','SIGTERM'])process.on(signal,()=>{clearInterval(timer);process.exit(0);});
}
if(require.main===module)main().catch(e=>{console.error('Last Flight director: '+e.message);process.exitCode=1;});
module.exports={validateRequest,validatePlan,modelProfile,completePlan,createDirector};
