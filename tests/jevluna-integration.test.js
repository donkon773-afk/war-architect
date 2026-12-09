'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),http=require('node:http');
const jevluna=require('../control-center/jevluna');

function serve(html){return new Promise(resolve=>{const server=http.createServer((req,res)=>{res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});res.end(html);});server.listen(0,'127.0.0.1',()=>resolve(server));});}
function withEnv(values,fn){const old={};for(const k of Object.keys(values)){old[k]=process.env[k];if(values[k]===undefined)delete process.env[k];else process.env[k]=values[k];}return Promise.resolve().then(fn).finally(()=>{for(const [k,v] of Object.entries(old)){if(v===undefined)delete process.env[k];else process.env[k]=v;}});}
function fakeProject(){const dir=fs.mkdtempSync(path.join(os.tmpdir(),'jevluna-'));fs.mkdirSync(path.join(dir,'control'));fs.writeFileSync(path.join(dir,'control','ctl.ps1'),'# test launcher');return dir;}

test('probe tells the Jev-Luna centre apart from any other listener and from a closed port',async()=>{
 const own=await serve('<!doctype html><title>Jev-Luna Command</title>'),other=await serve('<title>Something else</title>');
 /* the centre after the rename (MACS 0.2.0, 01.11.2026): new title, the same session-token meta */
 const macs=await serve('<!doctype html><meta name="jlc-token" content="3f9a"><title>Multi-Agent Combat Simulator</title>'),tokenOnly=await serve('<meta name="jlc-token" content="00ff"><title>Any later name</title>');
 try{
  assert.equal(await jevluna.probe(macs.address().port),'jevluna','the renamed simulator is recognised');
  assert.equal(await jevluna.probe(tokenOnly.address().port),'jevluna','its session-token page is what identifies it, whatever the title');
  macs.close();tokenOnly.close();
  assert.equal(await jevluna.probe(own.address().port),'jevluna');
  assert.equal(await jevluna.probe(other.address().port),'other');
  const closed=other.address().port;other.close();await new Promise(r=>setTimeout(r,50));
  assert.equal(await jevluna.probe(closed),'offline');
 }finally{own.close();other.close();}
});

test('status reports the configured port, URL and whether the launcher exists',async()=>{
 const own=await serve('<title>Jev-Luna Command</title>'),dir=fakeProject();
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(own.address().port)},async()=>{
   const s=await jevluna.status();
   assert.deepEqual(s,{state:'jevluna',online:true,port:own.address().port,url:'http://127.0.0.1:'+own.address().port+'/',installed:true});
  });
  await withEnv({NEROAI_JEVLUNA_DIR:path.join(dir,'missing'),JLC_CONTROL_PORT:String(own.address().port)},async()=>assert.equal((await jevluna.status()).installed,false));
 }finally{own.close();fs.rmSync(dir,{recursive:true,force:true});}
});

test('start never launches over a running centre, a foreign port or a missing project',async()=>{
 const own=await serve('<title>Jev-Luna Command</title>'),other=await serve('<title>Other</title>'),dir=fakeProject();let calls=0;const run=async()=>{calls++;};
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(own.address().port)},async()=>assert.equal((await jevluna.start(run,'pwsh')).online,true));
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(other.address().port)},()=>assert.rejects(jevluna.start(run,'pwsh'),/занят другим приложением/));
  const closed=other.address().port;other.close();await new Promise(r=>setTimeout(r,50));
  await withEnv({NEROAI_JEVLUNA_DIR:path.join(dir,'missing'),JLC_CONTROL_PORT:String(closed)},()=>assert.rejects(jevluna.start(run,'pwsh'),/Не найден боевой симулятор MACS/));
  assert.equal(calls,0);
 }finally{own.close();other.close();fs.rmSync(dir,{recursive:true,force:true});}
});

test('start uses the Jev-Luna launcher quietly and reports a centre that did not come up',async()=>{
 const dir=fakeProject(),probe=await serve('');const free=probe.address().port;probe.close();await new Promise(r=>setTimeout(r,50));const calls=[];
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(free)},async()=>{
   await assert.rejects(jevluna.start(async(cmd,args,opts)=>calls.push({cmd,args,opts}),'pwsh'),/не ответил/);
  });
  assert.equal(calls.length,1);assert.equal(calls[0].cmd,'pwsh');
  assert.deepEqual(calls[0].args.slice(-2),[path.join(dir,'control','ctl.ps1'),'start']);
  assert.equal(calls[0].opts.env.JLC_QUIET,'1');assert.equal(calls[0].opts.windowsHide,true);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('mission mods come from Jev-Luna settings: commander, overlord when enabled, INIDBI2',()=>{
 const settings={paths:{armaDir:'A:/Arma 3',inidbi2Dir:'W:/1768992669'},overlord:{enabled:true}};
 assert.deepEqual(jevluna.mods(settings),[path.join('A:/Arma 3','@JevLuna_Commander'),path.join('A:/Arma 3','@JevLuna_Overlord'),'W:/1768992669']);
 assert.deepEqual(jevluna.mods({...settings,overlord:{enabled:false}}),[path.join('A:/Arma 3','@JevLuna_Commander'),'W:/1768992669']);
 /* the campaign agent: MACS 0.2 rules and agents, or the 0.1 overlord section */
 const v2={agents:[{id:'gem',name:'Gemini 3.8 Flash',kind:'vertex',model:'gemini-3.8-flash'},{id:'claude',name:'Claude CLI',kind:'claude-cli',model:'claude-sonnet-5-5',maxBudgetUsd:4.96}],roles:[{role:'campaign',mode:'*',side:'EAST',mission:'',profile:'',chain:['gem']},{role:'campaign',mode:'*',side:'*',mission:'',profile:'',chain:['claude','gem']}]};
 assert.deepEqual(jevluna.campaignAgent(v2),{name:'Claude CLI',model:'claude-sonnet-5-5',budget:4.96},'the general rule wins over a side rule');
 assert.deepEqual(jevluna.campaignAgent({overlord:{enabled:true,model:'opus',maxBudgetUsd:0.5}}),{name:'Claude CLI',model:'opus',budget:0.5});
 assert.equal(jevluna.campaignAgent({agents:[],roles:[]}),null);
 assert.throws(()=>jevluna.mods({paths:{}}),/папка Arma 3/);
});

test('prepare installs outdated mods and starts missing bridges through the centre API with its token',async()=>{
 const arma=fs.mkdtempSync(path.join(os.tmpdir(),'jl-arma-')),dir=fakeProject();
 for(const m of ['@JevLuna_Commander','@JevLuna_Overlord','ini'])fs.mkdirSync(path.join(arma,m));
 const calls=[],running={bridge:false,overlord:true};
 const server=http.createServer(async(req,res)=>{
  let raw='';for await(const c of req)raw+=c;
  if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});return res.end('<title>Jev-Luna Command</title><meta name="jlc-token" content="abc123">');}
  if(req.headers['x-jlc-token']!=='abc123'){res.writeHead(403);return res.end('{"error":"bad token"}');}
  calls.push(req.method+' '+req.url+(raw?' '+raw:''));
  const procs=()=>Object.fromEntries(Object.entries(running).map(([k,v])=>[k,{running:v}]));
  let out={};
  if(req.url==='/api/state')out={settings:{paths:{armaDir:arma,inidbi2Dir:path.join(arma,'ini')},overlord:{enabled:true}},install:[{name:'x',state:'changed'}]};
  else if(req.url==='/api/install')out={copied:['x']};
  else if(req.url==='/api/status')out={processes:procs()};
  else if(req.url==='/api/proc/start'){running[JSON.parse(raw).name]=true;out=procs();}
  res.writeHead(200,{'Content-Type':'application/json'});res.end(JSON.stringify(out));
 });
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(server.address().port)},async()=>{
   const r=await jevluna.prepare(async()=>assert.fail('centre already running'),'pwsh');
   assert.deepEqual(r.mods,[path.join(arma,'@JevLuna_Commander'),path.join(arma,'@JevLuna_Overlord'),path.join(arma,'ini')]);
   assert.deepEqual(calls,['GET /api/state','POST /api/install {}','GET /api/status','POST /api/proc/start {"name":"bridge"}']);
   assert.deepEqual(r.steps,['моды MACS: обновлены','мост MACS запущен']);
  });
 }finally{server.close();fs.rmSync(arma,{recursive:true,force:true});fs.rmSync(dir,{recursive:true,force:true});}
});

test('Warlords "jevluna" mode: no NeroAI models or bridge, NeroAI stands aside, Jev-Luna prepared and its mods launched',()=>{
 const core=require('../control-center/core');
 if(fs.existsSync(core.profileFile)){
  const state=core.load(),base={...state.selected,scenario:'warlords'};
  const v=core.validate({...base,mode:'jevluna',primaryNode:'missing-node',primaryModel:'',allyRoute:'separate',allyNode:'missing'},state);
  assert.equal(v.mode,'jevluna');assert.equal(v.parameters.NeroWL_VanillaAI,1,'NeroAI leaves the bots alone');
  assert.throws(()=>core.validate({...base,scenario:'antistasi',mode:'jevluna'},state),/Warlords/);
  assert.equal(core.makeConfig({...base,mode:'jevluna'},state,{lmStudio:{},transport:{}}).standardAI,true);
 }
 const server=fs.readFileSync('control-center/server.js','utf8'),ps=fs.readFileSync('control-center/launch.ps1','utf8');
 assert.ok(server.includes("if(jevluna){")&&server.includes("require('./jevluna').prepare(run,shell)"));
 assert.match(server,/core\.atomic\(requestFile,\{\.\.\.s,[^}]*jevlunaMods,/,'Jev-Luna mods travel in the launch request');
 assert.match(ps,/\$jevluna=\(\$request\.scenario -eq 'warlords' -and \$request\.mode -eq 'jevluna'\)/);
 assert.match(ps,/\$noBridge=\(\$vanilla -or \$tactical(?: -or \$native)? -or \$jevluna\)/);
 assert.ok(ps.includes("foreach ($jevlunaPath in @($request.jevlunaMods))")&&ps.includes("throw 'Invalid Jev-Luna mod path'")&&ps.includes('jevlunaAI=$jevluna;'));
 assert.ok(ps.indexOf('if ($jevluna) {')<ps.indexOf("foreach ($modPath in $mods) {if (-not (Test-Path"),'Jev-Luna mods are checked like every other mod');
 const html=fs.readFileSync('control-center/index.html','utf8');
 assert.ok(html.includes('id="aiJevLuna" value="jevluna"')&&html.includes('aiJevLuna()?"jevluna":by("mode").value'));
});

test('operations: optional jevLuna flag, absent by default so existing operations keep their identity',()=>{
 for(const name of ['operations','ground-operations','campaign-operations','becti']){
  const x=require('../control-center/'+name),d=x.defaults();
  assert.equal('jevLuna' in d,false,name+' default unchanged');
  assert.equal(x.validate({...d,jevLuna:true}).jevLuna,true,name);
  assert.equal('jevLuna' in x.validate({...d,jevLuna:false}),false,name);
  assert.throws(()=>x.validate({...d,jevLuna:'yes'}),/MACS/,name);
 }
 const campaign=require('../control-center/campaign-operations').defaults();
 assert.equal(require('../control-center/campaign-operations').validate({...campaign,devMode:{...campaign.devMode,coordinatedAI:true},jevLuna:true}).devMode.coordinatedAI,false,'two directors never command the same groups');
});

test('mission side: CfgJevLuna block, guarded registration of groups and objectives, campaign director steps aside',()=>{
 assert.match(jevluna.missionConfig('STORY'),/class CfgJevLuna \{enabled=1;forceMode="STORY";sides\[\]=\{"WEST","EAST"\};/);
 assert.match(jevluna.missionConfig('BECTI'),/forceMode="BECTI";.*bectiControl="ADVISE"/);
 assert.throws(()=>jevluna.missionConfig('ANY'),/Неизвестный режим/);
 for(const [file,mode] of [['tools/build-operation.js','STORY'],['tools/build-ground-operation.js','STORY'],['tools/build-campaign-operation.js','STORY'],['tools/build-becti-operation.js','BECTI']])
  assert.ok(fs.readFileSync(file,'utf8').includes("if(d.jevLuna)fs.appendFileSync(path.join(out,'description.ext'),require('../control-center/jevluna').missionConfig('"+mode+"'));"),file);
 const guard='isClass(missionConfigFile >> "CfgJevLuna")';
 for(const [file,call] of [['tools/operation-assets/fn_airSpawn.sqf','[_group,"AIR"] call JLC_fnc_registerGroup'],['tools/operation-assets/fn_airInit.sqf','call JLC_fnc_addObjective'],['tools/ground-assets/fn_groundSpawn.sqf','[_group,"INFANTRY"] call JLC_fnc_registerGroup'],['tools/ground-assets/fn_groundInit.sqf','call JLC_fnc_addObjective'],['tools/campaign-assets/fn_campaignSpawn.sqf','[_group,"INFANTRY"] call JLC_fnc_registerGroup'],['tools/campaign-assets/fn_campaignInit.sqf','call JLC_fnc_addObjective'],['tools/campaign-assets/fn_campaignLoop.sqf','call JLC_fnc_setObjectiveOwner']]){
  const s=fs.readFileSync(file,'utf8'),line=s.split('\n').find(l=>l.includes(call));
  assert.ok(line&&line.includes(guard)&&/!isNil "JLC_fnc_/.test(line),file+' calls Jev-Luna only when the mission and the mod enable it');
 }
 assert.ok(fs.readFileSync('tools/campaign-assets/fn_campaignOrder.sqf','utf8').split('\n')[1].includes('{_group getVariable ["NeroOP_jevLuna",false]}'));
 assert.match(fs.readFileSync('control-center/operation-build.js','utf8'),/if\(jevLuna\)await \(?(?:dependencies\.prepareJevLuna\|\|)?require\('\.\/jevluna'\)\.prepare\)?\(run,shell\);/);
});

test('a ground operation built with Jev-Luna carries its block and mods; without the flag nothing changes',async()=>{
 const dir=fakeProject(),arma=fs.mkdtempSync(path.join(os.tmpdir(),'jl-arma-')),out=fs.mkdtempSync(path.join(os.tmpdir(),'jl-ground-'));
 fs.mkdirSync(path.join(arma,'@JevLuna_Commander'));fs.writeFileSync(path.join(dir,'control','settings.json'),JSON.stringify({paths:{armaDir:arma,inidbi2Dir:''},overlord:{enabled:false}}));
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir},()=>{
   const ground=require('../control-center/ground-operations'),build=require('../tools/build-ground-operation'),d=ground.defaults();
   const on=build.build({...d,jevLuna:true},out),ext=fs.readFileSync(path.join(out,'description.ext'),'utf8');
   assert.match(ext,/class CfgJevLuna \{enabled=1;forceMode="STORY";/);
   assert.ok(on.extraMods.includes(path.join(arma,'@JevLuna_Commander')));
   const off=build.build(d,out);
   assert.equal(fs.readFileSync(path.join(out,'description.ext'),'utf8').includes('CfgJevLuna'),false);
   assert.equal(off.extraMods.some(p=>/JevLuna/i.test(p)),false);assert.notEqual(on.name,off.name);
  });
 }finally{for(const p of [dir,arma,out])fs.rmSync(p,{recursive:true,force:true});}
});

test('the launcher shows a Jev·Luna tab wired into the shared tab switch and session-checked routes',()=>{
 const html=fs.readFileSync('control-center/index.html','utf8'),server=fs.readFileSync('control-center/server.js','utf8');
 assert.ok(html.includes(fs.readFileSync('control-center/jevluna-workspace.js','utf8')),'tab module embedded');
 assert.ok(html.indexOf("tab.id='jevlunaTab'")<html.indexOf("jevluna:'jevlunaPanel'"),'module runs before workspace.js');
 assert.ok(html.includes("by('jevlunaTab').onclick=()=>displayTab('jevluna')"));
 const session=server.indexOf('x-nero-session');
 assert.ok(session>0&&server.indexOf("'/api/jevluna'")>session&&server.indexOf("'/api/jevluna-start'")>session&&server.indexOf("require('./macs-api')")>session,'routes require the panel session');
});

test('MACS panel: side commanders edit one plain rule per role and side, reserves come from the general rule',()=>{
 const general={role:'side_hq',mode:'*',side:'*',mission:'',profile:'',chain:['gemini','luna']},special={role:'side_hq',mode:'*',side:'EAST',mission:'Op',profile:'',chain:['x']};
 const added=jevluna.assignCommander([general,special],'side_hq','EAST','luna');
 assert.deepEqual(added[2],{role:'side_hq',mode:'*',side:'EAST',mission:'',profile:'',chain:['luna','gemini']},'new side rule: chosen agent first, general reserves behind');
 assert.equal(added[1],special,'mission rules are never touched');
 assert.equal(jevluna.commanderOf(added,'side_hq','EAST'),'luna');
 const changed=jevluna.assignCommander(added,'side_hq','EAST','gemini');
 assert.deepEqual(changed[2].chain,['gemini'],'an existing rule keeps its own reserves only');
 assert.deepEqual(jevluna.assignCommander(changed,'side_hq','EAST',''),[general,special],'"general rule" removes the side rule');
});

test('MACS panel: commander change goes through the centre API, keeps agents untouched and restarts the running bridge',async()=>{
 const dir=fakeProject(),calls=[];let roles=[{role:'squad',mode:'*',side:'*',mission:'',profile:'',chain:['jev']}];const running={bridge:true,overlord:false};
 const server=http.createServer(async(req,res)=>{
  let raw='';for await(const c of req)raw+=c;
  if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});return res.end('<meta name="jlc-token" content="beef">');}
  if(req.headers['x-jlc-token']!=='beef'){res.writeHead(403);return res.end('{"error":"bad token"}');}
  calls.push(req.method+' '+req.url+(raw?' '+raw:''));
  const procs=()=>Object.fromEntries(Object.entries(running).map(([k,v])=>[k,{running:v}]));
  let out={};
  if(req.url==='/api/state')out={version:'0.2.0',settings:{agents:[{id:'jev',name:'Jev',kind:'typesafe',secret:'typesafe'},{id:'gem',name:'Gemini',kind:'vertex',secret:'vertex'}],roles,overlord:{enabled:false}},secrets:{vertex:{saved:true}},kinds:{typesafe:{label:'TypeSafe',roles:['campaign','side_hq','squad']},vertex:{label:'Vertex',roles:['campaign','side_hq','squad','rp']}},roles:{squad:{label:'Отделение'},rp:{label:'РП'}},processes:procs()};
  else if(req.url==='/api/settings'){roles=JSON.parse(raw).settings.roles;out={};}
  else if(req.url==='/api/status')out={processes:procs()};
  else if(req.url==='/api/proc/stop'){running[JSON.parse(raw).name]=false;out=procs();}
  else if(req.url==='/api/proc/start'){running[JSON.parse(raw).name]=true;out=procs();}
  res.writeHead(200,{'Content-Type':'application/json'});res.end(JSON.stringify(out));
 });
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
  await withEnv({NEROAI_JEVLUNA_DIR:dir,JLC_CONTROL_PORT:String(server.address().port)},async()=>{
   const o=await jevluna.setCommander({role:'squad',side:'WEST',agent:'gem'});
   assert.equal(o.table.find(t=>t.role==='squad').sides.WEST,'gem');
   assert.deepEqual(o.restarted,['bridge']);
   const write=calls.find(c=>c.startsWith('POST /api/settings'));
   assert.ok(write&&!write.includes('"agents"'),'agents (and their keys) are never sent');
   assert.ok(calls.indexOf('POST /api/proc/stop {"name":"bridge"}')<calls.indexOf('POST /api/proc/start {"name":"bridge"}'));
   assert.equal(o.agents.find(a=>a.id==='jev').keySaved,false,'TypeSafe key is missing');
   await assert.rejects(jevluna.setCommander({role:'rp',side:'WEST',agent:'jev'}),/не может исполнять/);
   await assert.rejects(jevluna.setCommander({role:'squad',side:'NONE',agent:'gem'}),/сторона/);
  });
 }finally{server.close();fs.rmSync(dir,{recursive:true,force:true});}
});
