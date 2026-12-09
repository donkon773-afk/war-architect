'use strict';
// Combat simulator integration: Arma 3 Multi-Agent Combat Simulator (MACS, formerly
// Jev-Luna Commander, folder JevLuna_Commander). Detects its local control centre, starts it
// with its own launcher (control/ctl.ps1) and, for a mission commanded by the simulator,
// installs its mods, starts its bridges and lists the mod folders.
// The simulator project is not modified; its own API and settings are used.
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');

// NEROAI_JEVLUNA_DIR wins; otherwise a sibling of this project, then Desktop\ИИ (where Jev-Luna lives on this PC).
function dir(){
  if(process.env.NEROAI_JEVLUNA_DIR)return path.resolve(process.env.NEROAI_JEVLUNA_DIR);
  const candidates=[path.join(__dirname,'..','..','JevLuna_Commander'),path.join(process.env.USERPROFILE||'','Desktop','ИИ','JevLuna_Commander')].map(p=>path.resolve(p));
  return candidates.find(p=>fs.existsSync(path.join(p,'control','ctl.ps1')))||candidates[0];
}
function port(){const p=Number(process.env.JLC_CONTROL_PORT||5812);return Number.isInteger(p)&&p>0&&p<65536?p:5812;}

function request(p,route,{method='GET',token,body,timeout=1500}={}){return new Promise((resolve,reject)=>{
  const data=body===undefined?null:Buffer.from(JSON.stringify(body));
  const req=http.request({host:'127.0.0.1',port:p,path:route,method,timeout,headers:{Host:'127.0.0.1:'+p,...(token?{'X-JLC-Token':token}:{}),...(data?{'Content-Type':'application/json','Content-Length':data.length}:{})}},res=>{
    let text='';res.setEncoding('utf8');
    res.on('data',chunk=>{if(text.length<1048576)text+=chunk;});
    res.on('end',()=>resolve({status:res.statusCode,text}));
  });
  req.on('timeout',()=>req.destroy(Error('timeout')));req.on('error',reject);
  if(data)req.write(data);req.end();
});}

// 'jevluna' only when the page is the simulator's centre itself, not just any listener: the page that
// hands out the JLC session token (its API contract, read by api() below). The title changed with the
// rename ("Jev-Luna Command" -> "Multi-Agent Combat Simulator") and broke the tab, so it is only a fallback.
const OWN_PAGE=/<meta name="jlc-token" content="[0-9a-f]+">|<title>(?:Jev-Luna Command|Multi-Agent Combat Simulator)<\/title>/;
async function probe(p=port(),timeout=1500){
  try{const r=await request(p,'/',{timeout});return r.status===200&&OWN_PAGE.test(r.text)?'jevluna':'other';}
  catch{return 'offline';}
}

async function status(){
  const p=port(),state=await probe(p);
  return {state,online:state==='jevluna',port:p,url:'http://127.0.0.1:'+p+'/',installed:fs.existsSync(path.join(dir(),'control','ctl.ps1'))};
}

async function start(run,shell){
  const before=await status();
  if(before.online)return before;
  if(before.state==='other')throw Error('Порт '+before.port+' занят другим приложением. Боевой симулятор MACS не запущен.');
  if(!before.installed)throw Error('Не найден боевой симулятор MACS (папка JevLuna_Commander) в '+dir()+'. Укажите папку в переменной NEROAI_JEVLUNA_DIR.');
  await run(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(dir(),'control','ctl.ps1'),'start'],{windowsHide:true,timeout:40000,env:{...process.env,JLC_QUIET:'1'}});
  const after=await status();
  if(!after.online)throw Error('Центр симулятора MACS не ответил. Смотрите logs\\control.err.log в папке JevLuna_Commander.');
  return after;
}

// The page carries the per-run token for the centre's API (its ctl.ps1 reads it the same way).
// The token is cached per port and fetched again once when the centre restarted (403 "bad token").
const tokens=new Map();
async function token(p,fresh){
  if(!fresh&&tokens.has(p))return tokens.get(p);
  const page=await request(p,'/',{timeout:5000}),t=(page.text.match(/name="jlc-token" content="([0-9a-f]+)"/)||[])[1];
  if(!t)throw Error('Центр симулятора MACS не выдал ключ сессии.');
  tokens.set(p,t);return t;
}
async function api(p,route,body){
  const call=async fresh=>request(p,route,{method:body===undefined?'GET':'POST',token:await token(p,fresh),body,timeout:120000});
  let r=await call(false);
  if(r.status===403)r=await call(true);
  let json={};try{json=JSON.parse(r.text||'{}');}catch{}
  if(r.status!==200)throw Error('MACS: '+(json.error||('HTTP '+r.status)));
  return json;
}

// Mod folders a Jev-Luna mission needs, from Jev-Luna's own settings.
function mods(settings){
  const arma=settings?.paths?.armaDir,ini=settings?.paths?.inidbi2Dir;
  if(!arma)throw Error('В настройках симулятора MACS не указана папка Arma 3.');
  const list=[path.join(arma,'@JevLuna_Commander')];
  if(settings.overlord?.enabled)list.push(path.join(arma,'@JevLuna_Overlord'));
  if(ini)list.push(ini);
  return list;
}

// Jev-Luna's saved settings, read without the centre (mission builds run offline).
function settings(){
  const file=path.join(dir(),'control','settings.json');
  try{return JSON.parse(fs.readFileSync(file,'utf8').replace(/^﻿/,''));}
  catch{throw Error('Не прочитаны настройки симулятора MACS: '+file+'. Откройте боевой симулятор и сохраните папку Arma 3.');}
}

// The agent at the head of the campaign role: MACS 0.2 keeps agents and role rules
// (agents[], roles[]); settings of 0.1 had an overlord section with the Claude model.
// With a side (AWX commands GUER) the side's own plain rule wins over the general one.
function campaignAgent(settings,side){
  const rules=(Array.isArray(settings?.roles)?settings.roles:[]).filter(r=>r&&r.role==='campaign'&&Array.isArray(r.chain)&&r.chain.length);
  const plain=r=>(r.mode||'*')==='*'&&!r.mission&&!r.profile;
  const rule=(side&&rules.find(r=>plain(r)&&r.side===side))||rules.find(r=>plain(r)&&(r.side||'*')==='*')||rules[0];
  const agent=rule&&(Array.isArray(settings.agents)?settings.agents:[]).find(a=>a&&a.id===rule.chain[0]);
  if(agent)return {name:agent.name||agent.id,model:agent.model||'',budget:agent.kind==='claude-cli'?agent.maxBudgetUsd:undefined};
  if(settings?.overlord?.model)return {name:'Claude CLI',model:settings.overlord.model,budget:settings.overlord.maxBudgetUsd};
  return null;
}

// description.ext block that hands the mission's AI groups to Jev-Luna.
// STORY: the mission registers its objectives and groups itself; BECTI is detected natively.
function missionConfig(forceMode,sides=["WEST","EAST"]){
  if(!Array.isArray(sides)||!sides.length||sides.some(s=>!["WEST","EAST","GUER"].includes(s)))throw Error("Неизвестная сторона MACS.");
  if(!['STORY','BECTI','WARLORDS','OPENWORLD'].includes(forceMode))throw Error('Неизвестный режим MACS: '+forceMode);
  return '\nclass CfgJevLuna {enabled=1;forceMode="'+forceMode+'";sides[]={'+sides.map(s=>'"'+s+'"').join(',')+'};wlScope="AUTO";bectiControl="ADVISE";announce=0;debug=0;};\n';
}

// Before a launch: centre up, mods installed in Arma, bridges running.
async function prepare(run,shell){
  const s=await start(run,shell),steps=[];
  const state=await api(s.port,'/api/state'),settings=state.settings||{};
  const plan=Array.isArray(state.install)?state.install:[];
  if(!plan.length||plan.some(p=>p.state!=='same')){const r=await api(s.port,'/api/install',{});steps.push('моды MACS: '+((r.copied||[]).length?'обновлены':'актуальны'));}
  let procs=(await api(s.port,'/api/status')).processes||{};
  for(const name of ['bridge',...(settings.overlord?.enabled?['overlord']:[])]){
    if(procs[name]?.running)continue;
    procs=await api(s.port,'/api/proc/start',{name});
    if(!procs[name]?.running)throw Error('Не запустился '+(name==='bridge'?'мост MACS':'Overlord MACS')+'. Смотрите журнал в боевом симуляторе.');
    steps.push((name==='bridge'?'мост':'Overlord')+' MACS запущен');
  }
  const list=mods(settings);
  for(const mod of list)if(!fs.existsSync(mod))throw Error('Нет папки мода MACS: '+mod);
  return {mods:list,steps};
}

// Overlord (the third tier) is off in a fresh Jev-Luna; a scenario that asks for it turns it on in the
// centre's own settings (its API, same as the settings page). Returns true when it was switched on.
async function ensureOverlord(run,shell){
  const s=await start(run,shell),state=await api(s.port,'/api/state');
  if(state.settings?.overlord?.enabled)return false;
  await api(s.port,'/api/settings',{settings:{overlord:{enabled:true}}});
  return true;
}

// ---- Native MACS panel of the War Architect centre (02.11.2026) ----
// The panel reads the centre's own state and changes only what its UI changes: one plain rule per role and
// side (the "commanders of the sides" table of MACS, control/public/sides.js), Overlord on/off and the
// bridge processes. Agents and keys are never written from here: MACS replaces the whole agent list on
// save and wipes the keys of agents it does not receive.
const ROLE_ORDER=['campaign','side_hq','squad','rp'],SIDES=['WEST','EAST','GUER'];
const plainRule=r=>(r.mode||'*')==='*'&&!r.mission&&!r.profile;
function commanderOf(roles,role,side){const r=roles.find(x=>x.role===role&&x.side===side&&plainRule(x));return r&&r.chain.length?r.chain[0]:'';}
function generalOf(roles,role){const r=roles.find(x=>x.role===role&&(x.side||'*')==='*'&&plainRule(x));return r&&r.chain.length?r.chain[0]:'';}
function assignCommander(roles,role,side,agentId,maxChain=10){
  if(!agentId)return roles.filter(r=>!(r.role===role&&r.side===side&&plainRule(r)));
  const existing=roles.find(r=>r.role===role&&r.side===side&&plainRule(r));
  const general=roles.find(r=>r.role===role&&(r.side||'*')==='*'&&plainRule(r))||{chain:[]};
  const behind=(existing?existing.chain.slice(1):general.chain).filter(id=>id!==agentId);
  const rule={role,mode:'*',side,mission:'',profile:'',chain:[agentId,...behind].slice(0,maxChain)};
  return existing?roles.map(r=>r===existing?rule:r):[...roles,rule];
}
async function online(){const s=await status();if(!s.online)throw Error('Боевой симулятор MACS не запущен.');return s;}

async function overview(){
  const s=await status();
  if(!s.online)return s;
  const st=await api(s.port,'/api/state'),set=st.settings||{},secrets=st.secrets||{},kinds=st.kinds||{};
  const agents=(set.agents||[]).map(a=>{
    const kind=kinds[a.kind]||{},needKey=!!a.secret&&a.kind!=='claude-cli'&&!(a.kind==='openai'&&a.provider==='lmstudio'),keySaved=!needKey||!!secrets[a.secret]?.saved;
    return {id:a.id,name:a.name||a.id,kind:a.kind,kindLabel:kind.label||a.kind,model:a.model||'',enabled:a.enabled!==false,roles:kind.roles||[],keySaved,ready:a.enabled!==false&&keySaved};
  });
  const roles=Array.isArray(set.roles)?set.roles:[],roleInfo=st.roles||{};
  const table=ROLE_ORDER.map(role=>({role,label:roleInfo[role]?.label||role,echelon:roleInfo[role]?.echelon,general:generalOf(roles,role),sides:Object.fromEntries(SIDES.map(side=>[side,commanderOf(roles,role,side)]))}));
  return {...s,version:st.version,product:st.product,agents,table,specialRules:roles.filter(r=>!plainRule(r)).length,
    overlord:!!set.overlord?.enabled,reserves:set.launch?.reserves!==false,
    readiness:(st.readiness||[]).filter(r=>!/^Сценарий не выбран/.test(r)),processes:st.processes||{},
    install:(st.install||[]).map(i=>({name:i.name,state:i.state})),paths:{arma:set.paths?.armaDir||'',inidbi2:set.paths?.inidbi2Dir||''}};
}

// Bridges read their config and keys only at start: after a change the running ones are restarted.
async function restartRunning(p,names){
  const procs=(await api(p,'/api/status')).processes||{},done=[];
  for(const name of names)if(procs[name]?.running){await api(p,'/api/proc/stop',{name});await api(p,'/api/proc/start',{name});done.push(name);}
  return done;
}

async function setCommander({role,side,agent}){
  if(!ROLE_ORDER.includes(role))throw Error('Неизвестная роль MACS: '+role);
  if(!SIDES.includes(side))throw Error('Неизвестная сторона: '+side);
  const s=await online(),st=await api(s.port,'/api/state'),set=st.settings||{};
  if(agent){
    const a=(set.agents||[]).find(x=>x.id===agent);if(!a)throw Error('Нет агента '+agent+' в MACS.');
    const can=st.kinds?.[a.kind]?.roles;if(Array.isArray(can)&&!can.includes(role))throw Error((a.name||a.id)+' не может исполнять роль «'+(st.roles?.[role]?.label||role)+'».');
  }
  const roles=assignCommander(Array.isArray(set.roles)?set.roles:[],role,side,agent||'',st.maxChain||10);
  await api(s.port,'/api/settings',{settings:{roles}});
  const restarted=await restartRunning(s.port,role==='campaign'?['overlord']:['bridge']);
  return {...await overview(),restarted};
}

async function setOverlord(enabled){
  const s=await online();
  await api(s.port,'/api/settings',{settings:{overlord:{enabled:!!enabled}}});
  if(!enabled){const procs=(await api(s.port,'/api/status')).processes||{};if(procs.overlord?.running)await api(s.port,'/api/proc/stop',{name:'overlord'});}
  return overview();
}

async function proc({name,action}){
  if(!['bridge','overlord'].includes(name))throw Error('Неизвестный процесс MACS: '+name);
  if(!['start','stop','restart'].includes(action))throw Error('Неизвестное действие: '+action);
  const s=await online();
  if(action!=='start')await api(s.port,'/api/proc/stop',{name});
  if(action!=='stop')await api(s.port,'/api/proc/start',{name});
  return overview();
}

async function logs(name,after){
  if(!['bridge','overlord','rpt'].includes(name))throw Error('Неизвестный журнал: '+name);
  const s=await online();
  if(name==='rpt'){const r=await api(s.port,'/api/rpt');return {file:r.file||'',lines:(r.lines||[]).map((text,n)=>({n,text:String(text)}))};}
  return api(s.port,'/api/logs?name='+name+'&after='+(Number(after)||0));
}

async function install(run,shell){const s=await start(run,shell),r=await api(s.port,'/api/install',{});return {copied:r.copied||[],...await overview()};}

async function stop(){
  const s=await status();if(!s.online)return s;
  try{await api(s.port,'/api/shutdown',{});}catch{/* the centre closes the socket while exiting */}
  tokens.delete(s.port);await new Promise(r=>setTimeout(r,600));return status();
}

module.exports={dir,port,probe,status,start,api,mods,settings,campaignAgent,missionConfig,prepare,ensureOverlord,
  overview,setCommander,setOverlord,proc,logs,install,stop,assignCommander,commanderOf};
