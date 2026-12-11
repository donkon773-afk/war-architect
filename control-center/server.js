"use strict";
const http=require("node:http"),fs=require("node:fs"),path=require("node:path"),crypto=require("node:crypto"),{execFile,spawn}=require("node:child_process"),{promisify}=require("node:util");
const run=promisify(execFile),core=require("./core"),runtimeIdentity=require('./runtime-identity');
const shell=[process.env.NEROAI_PWSH,"C:\\Program Files\\PowerShell\\7\\pwsh.exe",path.join(process.env.USERPROFILE||"", ".cache","codex-runtimes","codex-primary-runtime","dependencies","native","powershell","pwsh.exe")].find(p=>p&&fs.existsSync(p))||"powershell.exe";
const token=crypto.randomBytes(24).toString("hex");
let backgroundJob={status:"idle",world:null,message:""};
let job={status:"idle",message:"Готов к настройке.",startedAt:null};
const apiHeaders={"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff"};
function send(res,status,data){res.writeHead(status,apiHeaders);res.end(JSON.stringify(data));}
// Steam may keep inherited pipes open after the helper exits. Wait for the
// helper's exit with file-backed output, rather than waiting for pipe closure.
function launchHelper(requestFile){return new Promise((resolve,reject)=>{
  const log=path.join(__dirname,"logs","launch-helper.log");fs.mkdirSync(path.dirname(log),{recursive:true});
  const fd=fs.openSync(log,"w"),child=spawn(shell,["-NoProfile","-ExecutionPolicy","Bypass","-File",path.join(__dirname,"launch.ps1"),"-RequestFile",requestFile],{windowsHide:true,stdio:["ignore",fd,fd]});fs.closeSync(fd);
  const timer=setTimeout(()=>{child.kill();reject(new Error("Подготовка запуска превысила четыре минуты. См. launch-helper.log."));},240000);
  child.once("error",e=>{clearTimeout(timer);reject(e);});
  child.once("exit",code=>{clearTimeout(timer);if(code===0)resolve();else reject(new Error(fs.readFileSync(log,"utf8").slice(-6000).replace(/Bearer\s+[^\s]+/g,"Bearer [hidden]")));});
});}
async function body(req,max=131072){let raw="";for await(const chunk of req){raw+=chunk;if(Buffer.byteLength(raw)>max)throw new Error("Слишком большой запрос.");}return JSON.parse(raw||"{}");}
async function gameRunning(){const result=await run(shell,["-NoProfile","-Command","@(Get-Process -Name arma3_x64,arma3server_x64,arma3battleye,arma3launcher -ErrorAction SilentlyContinue).Count"],{windowsHide:true,timeout:10000});return Number(result.stdout.trim())>0;}
async function verifyA3UELocalHostSession(manifest){
  if(!manifest||manifest.mode!=="local-host"||!Number.isSafeInteger(manifest.clientPid)||manifest.clientPid<1||typeof manifest.clientExe!=="string"||typeof manifest.profileRoot!=="string"||typeof manifest.candidateDirectory!=="string"||!Array.isArray(manifest.clientArgs))return false;
  const nameArg=manifest.clientArgs.find(value=>typeof value==="string"&&value.startsWith("-name="));if(!nameArg||!/^[A-Za-z0-9_-]+$/.test(nameArg.slice(6)))return false;
  const script="$ErrorActionPreference='Stop'; $p=Get-CimInstance Win32_Process -Filter ('ProcessId = '+$env:WA_A3UE_EXPECTED_PID); if(!$p){exit 0}; $exe=[IO.Path]::GetFullPath([string]$p.ExecutablePath); $expected=[IO.Path]::GetFullPath($env:WA_A3UE_EXPECTED_EXE); $cmd=[string]$p.CommandLine; $ok=($p.Name -ieq 'arma3_x64.exe') -and [string]::Equals($exe,$expected,[StringComparison]::OrdinalIgnoreCase) -and $cmd.Contains($env:WA_A3UE_EXPECTED_PROFILE) -and $cmd.Contains($env:WA_A3UE_EXPECTED_NAME) -and $cmd.Contains($env:WA_A3UE_EXPECTED_CANDIDATE) -and $cmd -notmatch '(?i)(^|\\s)-server(\\s|$)|(^|\\s)-client(\\s|$)'; if($ok){'WA_A3UE_SESSION_OK'}else{'WA_A3UE_SESSION_MISMATCH'}";
  const env={...process.env,WA_A3UE_EXPECTED_PID:String(manifest.clientPid),WA_A3UE_EXPECTED_EXE:manifest.clientExe,WA_A3UE_EXPECTED_PROFILE:manifest.profileRoot,WA_A3UE_EXPECTED_NAME:nameArg.slice(6),WA_A3UE_EXPECTED_CANDIDATE:manifest.candidateDirectory};
  try{const result=await run(shell,["-NoProfile","-Command",script],{windowsHide:true,timeout:10000,env});return result.stdout.trim()==="WA_A3UE_SESSION_OK";}catch{return false;}
}
async function installed(scenario=core.load().selected.scenario){try{return await require('./addon-package').installed(scenario,core);}catch{return false;}}// без проекта Antistasi на диске /api/state не должен падать целиком
async function prepareAndLaunch(selection,gate=null){
  // 30.10 (A19): an Antistasi launch needs the ScenarioDocument gate passed by launchRoute; without it nothing is built or started.
  const antistasiGate=selection?.scenario==="antistasi";if(antistasiGate)await require('./antistasi-launch-gate').assertGateCurrent(gate,selection);
  if(await gameRunning())throw new Error("Arma уже открыта. Сохраните нужное и закройте её сами; затем нажмите запуск снова.");
  const state=core.load(),s=core.validate(selection,state);
  if(s.scenario==='warlords')require('./operation-required-mods').resolve({type:'warlords'});
  const vanilla=s.mode==="vanilla",tactical=s.mode==="tactical",native=s.mode==="native",jevluna=s.mode==="jevluna",noLLM=vanilla||tactical||native||jevluna;
  // 30.10 (A19): fail closed when the resolved Antistasi checkout is not the real one (old path pointed at a missing sibling folder).
  if(s.scenario==="antistasi"&&![["bridge","server.js"],["tools","antistasi-launch.json"]].every(p=>fs.existsSync(path.join(core.projects.antistasi,...p))))throw new Error(`Папка NeroAI 5.0 [Antistasi] не найдена или неполна: ${core.projects.antistasi}. Укажите правильный путь в переменной WA_NEROAI_ANTISTASI_ROOT и перезапустите панель.`);
  for(const prefix of noLLM?[]:s.mode==="dual"?["primary","secondary"]:["primary"]){const node=state.nodes.find(n=>n.id===s[prefix+"Node"]),list=await core.models(node);if(!list.some(m=>m.id===s[prefix+"Model"]))throw new Error(`На узле «${node.label}» не найдена выбранная модель.`);}
  if(!noLLM&&s.scenario==="warlords"&&s.allyRoute==="separate"){const node=state.nodes.find(n=>n.id===s.allyNode),list=await core.models(node);if(!list.some(m=>m.id===s.allyModel))throw new Error("Выбранная модель союзников не найдена на узле.");}
  if(!noLLM&&s.scenario==="warlords"&&s.useDesign){const g=require("./scenario-design").load(s.map).garrisonLLM;if(g.enabled&&g.route==="separate"){const node=state.nodes.find(n=>n.id===g.node),list=await core.models(node);if(!list.some(m=>m.id===g.model))throw new Error("Модель гарнизонов не найдена на выбранном узле.");}}
  const root=core.projects[s.scenario],base=core.read(path.join(root,"bridge","neroai3.config.json")),config=core.makeConfig(s,state,base);
  const runtime=path.join(__dirname,"data","runtime");fs.mkdirSync(runtime,{recursive:true});
  const configPath=path.join(runtime,`${s.scenario}.config.json`);core.atomic(configPath,config);
  let designed=null;
  let missionFiles=[];
  if(s.scenario==="warlords"){
    job.message="Сборка настроек миссии и установка проверенного обновления…";
    core.atomic(path.join(core.project,"dist","warlords-editor-settings.json"),{army:s.army,commanders:s.commanders});
    core.atomic(path.join(core.project,"dist","launcher-mission-settings.json"),{...s.parameters,NeroWL_Dev:s.dev?1:0,NeroWL_Experiments:s.devMode});
    let packs;
    if(s.useDesign){designed=require('../tools/build-designed-mission').build(require('./scenario-design').load(s.map),{...state,selected:s});packs=[designed];}
    else{
      await run("node",[path.join(core.project,"tools","build-australia-mission.js"),path.join(core.project,"dist","australia-rhs20.layout.json")],{windowsHide:true,timeout:20000,cwd:core.project});
      await run("node",[path.join(core.project,"tools","build-criteria-missions.js")],{windowsHide:true,timeout:20000,cwd:core.project});
      packs=[{output:path.join(core.project,"missions","NeroAI_Warlords_Australia_RHS20.australia"),name:"NeroAI_Warlords_Australia_RHS20",world:"australia"},...core.read(path.join(core.project,"dist","criteria-missions.json"))];
    }
    // 02.11.2026: with MACS in command it leads all three Warlords sides, the green one included
    // (without this block MACS takes only WEST and EAST). Harmless when the MACS mod is not loaded.
    if(jevluna)for(const m of packs){const f=path.join(m.output,'description.ext');if(fs.existsSync(f)&&!fs.readFileSync(f,'utf8').includes('class CfgJevLuna'))fs.appendFileSync(f,require('./jevluna').missionConfig('WARLORDS',['WEST','EAST','GUER']));}
    missionFiles=packs.map(m=>m.name+'.'+m.world+'.pbo');
    for(const m of packs){await run("node",[path.join(core.project,"tools","validate-mission.js"),m.output],{windowsHide:true,timeout:15000});await run(shell,["-NoProfile","-ExecutionPolicy","Bypass","-File",path.join(core.project,"tools","pack-pbo.ps1"),"-SourceDir",m.output,"-OutputDir",path.join(runtime,"missions"),"-OutputPbo",`${m.name}.${m.world}.pbo`,"-Mission"],{windowsHide:true,timeout:20000});await run("node",[path.join(core.project,"tools","verify-pbo.js"),path.join(runtime,"missions",`${m.name}.${m.world}.pbo`),m.output,"--mission"],{windowsHide:true,timeout:15000});}
  }
  // Mission builders regenerate native addon files. Pack only after all generators finish.
  // Native A3U AI loads no NeroAI addon, so there is nothing to pack or install.
  if(!native){job.message="Сборка и проверка аддона "+(s.scenario==='antistasi'?'Antistasi':'Warlords')+"…";
  await require('./addon-package').build(s.scenario,core,run,shell);}
  let jevlunaMods=[];
  if(jevluna){job.message="Подготовка MACS: центр, моды и мосты…";const prepared=await require('./jevluna').prepare(run,shell),{identity}=require('./mod-paths'),base=core.read(path.join(core.project,'tools','warlords-launch.json')).mods.map(identity);jevlunaMods=prepared.mods.filter(m=>!base.includes(identity(m)));}
  job.message=jevluna?"Запуск клиента через Steam: ботами командует MACS (мост и модели NeroAI не запускаются)…":native?"Запуск клиента через Steam со штатным ИИ Antistasi Ultimate (мост, модели и аддон NeroAI не запускаются)…":vanilla?"Запуск клиента через Steam со штатным ИИ Arma (мост и модели не запускаются)…":tactical?"Запуск клиента через Steam с тактическим ИИ NeroAI без LLM (мост и модели не запускаются)…":"Проверка генерации модели и запуск клиента через Steam…";
  if(antistasiGate)await require('./antistasi-launch-gate').assertGateCurrent(gate,s);
  const requestFile=path.join(runtime,"launch-request.json");core.atomic(requestFile,{...s,configPath,jevlunaMods,projectRoot:root,antistasiRoot:core.projects.antistasi,missionFiles,extraMods:s.scenario==="warlords"?(designed?.extraMods||require("./warlords-editor").mods(s.army)):[],...(antistasiGate?{scenarioDocument:{id:gate.documentId,revision:gate.revision,sha256:gate.sha256,worldId:gate.worldId,aiMode:gate.aiMode},expectedMods:gate.expectedMods}:{})});
  await launchHelper(requestFile);
  job.message=s.scenario==="warlords"?`Клиент запущен. Создайте сервер на карте ${s.map} и выберите «${designed?.title||core.publicState(state).missionNames[s.map]}».${jevluna?" Ботами командует MACS: центр и мосты MACS работают.":vanilla?" Ботами командует штатный ИИ Arma.":tactical?" Ботами командует тактический ИИ NeroAI без LLM.":""}`:"Клиент запущен по ScenarioDocument «"+gate.title+"» (ревизия "+gate.revision+", карта "+gate.worldId+"). Создайте сервер или загрузите свою кампанию Antistasi."+(native?" Ботами командует штатный ИИ Antistasi Ultimate.":"")+" Preflight пройден; игровая приёмка — отдельно, в самой Arma.";
}
// 30.10 (A19): body of /api/launch. Antistasi must pass the ScenarioDocument gate first; every gate failure
// returns before saveSelected/prepareAndLaunch. Warlords keeps its previous path unchanged.
async function launchRoute(data){
  if(job.status==="running")throw new Error("Запуск уже выполняется.");
  let input=data.selected,gate=null;
  if(data.selected?.scenario==="antistasi"){
    try{({selection:input,gate}=await require('./antistasi-launch-gate').checkAntistasiLaunch({selected:data.selected,scenarioDocument:data.scenarioDocument}));}
    catch(e){return {status:e.statusCode||409,body:{error:e.message,code:e.code||null,blockers:e.blockers||[]}};}
    if(job.status==="running")throw new Error("Запуск уже выполняется.");
  }
  const selected=core.validate(input,core.load());
  if(await gameRunning())throw new Error("Arma уже открыта. Сохраните нужное и полностью закройте её сами.");
  const savedState=core.saveSelected(selected,undefined,{revision:data.revision});job={status:"running",message:"Проверка выбранных узлов…",startedAt:new Date().toISOString()};
  const completion=prepareAndLaunch(selected,gate).then(()=>{job.status="done";}).catch(e=>{job.status="error";job.message=e.message?.includes("Command failed")?"Запуск остановлен. Подробности записаны в control-center/logs/launch-error.log.":e.message;fs.mkdirSync(path.join(__dirname,"logs"),{recursive:true});fs.writeFileSync(path.join(__dirname,"logs","launch-error.log"),String(e.stderr||e.message).replace(/Bearer\s+[^\s]+/g,"Bearer [hidden]"));});
  return {status:202,body:{job,revision:savedState.revision,...(gate?{scenarioDocument:{id:gate.documentId,revision:gate.revision,title:gate.title,worldId:gate.worldId,aiMode:gate.aiMode}}:{})},completion};
}
const vectorCache=new Map();
const server=http.createServer(async(req,res)=>{
  try{
    if(!["127.0.0.1","::1"].includes(req.socket.remoteAddress))return send(res,403,{error:"Только этот ПК."});
    if(req.headers.host!==`127.0.0.1:${server.address().port}`)return send(res,403,{error:"Некорректный адрес панели."});
    const url=new URL(req.url,"http://127.0.0.1");
    // The shell with the main tabs is the front page; the previous single page lives on at /classic and is shown inside the shell.
    if(req.method==="GET"&&url.pathname==="/"){res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Frame-Options":"DENY"});return res.end(fs.readFileSync(path.join(__dirname,"shell.html"),"utf8").replace("__SESSION_TOKEN__",token));}
    if(req.method==="GET"&&url.pathname==="/classic"){res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Frame-Options":"SAMEORIGIN","Content-Security-Policy":"frame-ancestors 'self'"});let html=fs.readFileSync(path.join(__dirname,"index.html"),"utf8").replace("__SESSION_TOKEN__",token);if(url.searchParams.get("shell")==="1")html=html.replace("</head>","<style>nav.app-tabs{display:none!important}</style></head>");return res.end(require('./mode-profiles').embedClassic(html));}
    if(req.method==="GET"&&url.pathname==="/napf"){res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Frame-Options":"SAMEORIGIN","Content-Security-Policy":"frame-ancestors 'self'"});return res.end(fs.readFileSync(path.join(__dirname,"napf.html"),"utf8").replace("__SESSION_TOKEN__",token));}
    if(req.method==="GET"&&url.pathname==="/armies"){const file=fs.existsSync(path.join(__dirname,"armies.html"))?"armies.html":"setups.html";res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Frame-Options":"SAMEORIGIN","Content-Security-Policy":"frame-ancestors 'self'"});return res.end(fs.readFileSync(path.join(__dirname,file),"utf8").replace("__SESSION_TOKEN__",token));}
    if(req.method==='GET'&&url.pathname==='/designer'){res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Frame-Options":"SAMEORIGIN","Content-Security-Policy":"frame-ancestors 'self'"});return res.end(fs.readFileSync(path.join(__dirname,'designer.html'),'utf8').replace('__SESSION_TOKEN__',token));}
    if(req.method==='GET'&&url.pathname==='/setups'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Frame-Options':'SAMEORIGIN'});return res.end(fs.readFileSync(path.join(__dirname,'setups.html'),'utf8').replace('__SESSION_TOKEN__',token));}
    if(req.method==='GET'&&url.pathname==='/antistasi-awx'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Frame-Options':'SAMEORIGIN','Content-Security-Policy':"frame-ancestors 'self'"});return res.end(fs.readFileSync(path.join(__dirname,'awx.html'),'utf8').replace('__SESSION_TOKEN__',token));}
    if(req.method==='GET'&&url.pathname==='/awx.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});return res.end(require('./mode-profiles').embedAwx(fs.readFileSync(path.join(__dirname,'awx.js'),'utf8')));}
    if(req.method==='GET'&&url.pathname==='/antistasi-plan'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Frame-Options':'SAMEORIGIN','Content-Security-Policy':"frame-ancestors 'self'"});return res.end(fs.readFileSync(path.join(__dirname,'antistasi.html'),'utf8').replace('__SESSION_TOKEN__',token));}
    if(req.method==='GET'&&['/antistasi-plan.js','/antistasi-plan.css','/antistasi-session-manifest.js','/antistasi-world-catalog.js','/antistasi-campaign-source.js','/antistasi-campaign-package-ui.js','/antistasi-mission-preset-ui.js','/antistasi-campaign-presentation.js','/antistasi-scenario-document-model.js','/antistasi-scenario-document-ui.js'].includes(url.pathname)){res.writeHead(200,{'Content-Type':url.pathname.endsWith('.css')?'text/css; charset=utf-8':'text/javascript; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});return res.end(fs.readFileSync(path.join(__dirname,url.pathname.slice(1))));}
    if(req.method==='GET'&&['/side-setup-client.js','/setups.js'].includes(url.pathname)){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});return res.end(fs.readFileSync(path.join(__dirname,url.pathname.slice(1)),'utf8'));}
    if(req.method==='GET'&&(url.pathname.startsWith('/map-background/')||url.pathname.startsWith('/map-tile/'))){
      const tile=url.pathname.match(/^\/map-tile\/([^/]+)\/(\d+)\/(\d+)\.jpg$/),overview=url.pathname.match(/^\/map-background\/([^/]+)\.jpg$/);if(!tile&&!overview)return send(res,404,{error:'Фрагмент не найден.'});
      const w=require('./scenario-design').world(decodeURIComponent((tile||overview)[1])),file=require('./map-background').file(w,tile?Number(tile[2]):null,tile?Number(tile[3]):null);if(!file||!fs.existsSync(file)){res.writeHead(404);return res.end();}res.writeHead(200,{'Content-Type':'image/jpeg','Cache-Control':'public,max-age=3600','X-Content-Type-Options':'nosniff'});return fs.createReadStream(file).pipe(res);
    }
    if(req.method==='GET'&&url.pathname.startsWith('/map-vector/')){const m=url.pathname.match(/^\/map-vector\/([^/]+)\.json$/);if(!m)return send(res,404,{error:'Слой не найден.'});const w=require('./scenario-design').world(decodeURIComponent(m[1])),f=require('./map-background').vectorFile(w);if(!f){res.writeHead(404);return res.end();}const stamp=fs.statSync(f).mtimeMs;if(!vectorCache.has(w.id)||vectorCache.get(w.id).stamp!==stamp)vectorCache.set(w.id,{stamp,gz:require('node:zlib').gzipSync(fs.readFileSync(f),{level:6})});const gz=String(req.headers['accept-encoding']||'').includes('gzip');res.writeHead(200,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-cache','X-Content-Type-Options':'nosniff',...(gz?{'Content-Encoding':'gzip'}:{})});return res.end(gz?vectorCache.get(w.id).gz:require('node:zlib').gunzipSync(vectorCache.get(w.id).gz));}
    if(req.method==='GET'&&url.pathname.startsWith('/map-image/')){const w=require('./scenario-design').world(decodeURIComponent(url.pathname.slice(11))),f=path.join(__dirname,'data/map-images',w.id+(fs.existsSync(path.join(__dirname,'data/map-images',w.id+'.img'))?'.img':'.svg'));if(!fs.existsSync(f)){res.writeHead(404);return res.end();}const bytes=fs.readFileSync(f);res.writeHead(200,{'Content-Type':f.endsWith('.svg')?'image/svg+xml':bytes[0]===137?'image/png':'image/jpeg','Cache-Control':'no-store','Content-Security-Policy':"default-src 'none'",'X-Content-Type-Options':'nosniff'});return res.end(bytes);}
    if(require('./dedicated-api').page(req,res,url,token))return;
    if(require('./armies-api').page(req,res,url,token))return;
    if(req.method==='GET'&&url.pathname==='/health')return send(res,200,{...runtimeIdentity,pid:process.pid,port:server.address().port,busy:job.status==='running'});
    if(req.headers["x-nero-session"]!==token)return send(res,403,{error:"Сессия панели устарела. Обновите страницу."});
    if(req.headers.origin&&req.headers.origin!==`http://127.0.0.1:${server.address().port}`)return send(res,403,{error:"Запрос не из панели."});
    if(req.method==="GET"&&url.pathname==="/api/state"){const state=core.publicState(),updateScenario=url.searchParams.get('scenario')||state.selected.scenario;return send(res,200,{...state,job,running:await gameRunning(),updateScenario,updateInstalled:await installed(updateScenario)});}
    if(req.method==="GET"&&url.pathname==="/api/catalog"){const inv=require("./warlords-editor").inventory();return send(res,200,{...inv,factionLabels:require("./faction-names").labels(inv.factions)});}
    if(req.method==='GET'&&url.pathname==='/api/side-setups')return send(res,200,{setups:require('./side-setups').list()});
    if(req.method==='GET'&&url.pathname==='/api/side-setup')return send(res,200,require('./side-setups').get(url.searchParams.get('id')));
    if(req.method==='GET'&&url.pathname==='/api/worlds')return send(res,200,require('./scenario-design').worlds().map(w=>({...w,background:require('./map-background').metadata(w),hasImage:['.img','.svg'].some(ext=>fs.existsSync(path.join(__dirname,'data/map-images',w.id+ext)))})));
    if(req.method==='GET'&&url.pathname==='/api/background-job')return send(res,200,backgroundJob);
    if(req.method==='GET'&&url.pathname==='/api/design')return send(res,200,require('./scenario-design').load(url.searchParams.get('world')));
    if(req.method==='GET'&&url.pathname==='/api/scenario-templates'){const t=require('./scenario-templates');return send(res,200,{templates:t.list(),modules:t.modules(),moduleInfo:t.moduleInfo()});}
    if(req.method==='POST'&&url.pathname==='/api/scenario-template/create')return send(res,200,require('./scenario-templates').create(await body(req)));
    if(req.method==='GET'&&url.pathname==='/api/scenario-library')return send(res,200,require('./scenario-library').list());
    if(req.method==='GET'&&url.pathname==='/api/map-presets')return send(res,200,{presets:require('./map-presets').list(),current:require('./map-presets').current()});
    if(req.method==='GET'&&url.pathname==='/api/map-preset')return send(res,200,require('./map-presets').get(url.searchParams.get('id')));
    if(req.method==='GET'&&url.pathname==='/api/antistasi-plans')return send(res,200,require('./antistasi-plan-store').list());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-plan')return send(res,200,require('./antistasi-plan-store').get(url.searchParams.get('id')));
    if(req.method==='GET'&&url.pathname==='/api/antistasi-session-manifests')return send(res,200,require('./antistasi-session-manifest-store').list());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-session-manifest'){
      const store=require('./antistasi-session-manifest-store');
      return send(res,200,url.searchParams.get('new')==='1'?store.blank():store.get(url.searchParams.get('id')));
    }
    if(req.method==='GET'&&url.pathname==='/api/antistasi-world-catalog')return send(res,200,await require('./antistasi-campaign-catalog').loadCatalog());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-world-compatibility')return send(res,200,require('../a3ue-extender/addons/maps/compatibility').assessWorldCompatibility({worldId:url.searchParams.get('worldId')}));
    if(req.method==='GET'&&url.pathname==='/api/antistasi-world-selection-drafts')return send(res,200,await require('./antistasi-world-selection-store').list());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-world-selection-draft'){
      const store=require('./antistasi-world-selection-store');
      if(url.searchParams.get('new')==='1'){
        const catalog=await require('./antistasi-campaign-catalog').loadCatalog();
        if(!catalog.ready)return send(res,409,{error:catalog.message,status:catalog.status});
        return send(res,200,store.blank(catalog));
      }
      return send(res,200,await store.get(url.searchParams.get('id')));
    }
    if(req.method==='GET'&&url.pathname==='/api/antistasi-campaign-source-catalog')return send(res,200,await require('./antistasi-campaign-source-catalog').loadCampaignCatalog());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-campaign-drafts')return send(res,200,await require('./antistasi-campaign-draft-store').list());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-mission-presets')return send(res,200,require('./antistasi-mission-preset-store').list());
    if(req.method==='GET'&&url.pathname==='/api/antistasi-mission-preset')return send(res,200,require('./antistasi-mission-preset-store').get(url.searchParams.get('id')));
    if(req.method==='GET'&&url.pathname==='/api/antistasi-campaign-runtime-sessions')return send(res,200,await require('./antistasi-campaign-publisher-api').activeCampaignSessions({projectRoot:core.project,tempRoot:require('node:os').tmpdir(),verifyRunningSession:verifyA3UELocalHostSession}));
    if(req.method==='GET'&&url.pathname==='/api/antistasi-campaign-draft'){
      const store=require('./antistasi-campaign-draft-store');
      if(url.searchParams.get('new')==='1'){
        const catalog=await require('./antistasi-campaign-source-catalog').loadCampaignCatalog();
        if(!catalog.ready)return send(res,409,{error:catalog.message,status:catalog.status});
        return send(res,200,store.blank(catalog));
      }
      return send(res,200,await store.get(url.searchParams.get('id')));
    }
    if(req.method==='GET'&&url.pathname==='/api/antistasi-air-defense')return send(res,200,require('./antistasi-air-defense-store').get(url.searchParams.get('planId')));
    // 30.10 (A19): ScenarioDocument v2 — read-only GETs (documents, blank, map registry, nodes, Antistasi folder); nothing here writes v1 drafts/presets.
    // 30.10 (A19): saved ScenarioDocuments with their current launch preflight status for the main panel (offline; no model probe).
    if(req.method==='GET'&&url.pathname==='/api/antistasi-launch-documents')return send(res,200,await require('./antistasi-launch-gate').listLaunchDocuments({ace:url.searchParams.get('ace')!=='0'}));
    if(req.method==='GET'){const sd=await require('./antistasi-scenario-document-api').handleRoute({method:'GET',pathname:url.pathname,query:url.searchParams});if(sd)return send(res,sd.status,sd.body);}
    if(req.method==='GET'&&url.pathname==='/api/design-defaults')return send(res,200,require('./scenario-design').blank(url.searchParams.get('world')));
    if(req.method==="GET"&&url.pathname==="/api/journal")return send(res,200,require("./journal").read(core.project,path.join(process.env.LOCALAPPDATA||"","Arma 3"),core.load().nodes.map(n=>n.apiKey)));
    if(req.method==='GET'&&url.pathname==='/api/jevluna')return send(res,200,await require('./jevluna').status());
    if(url.pathname.startsWith('/api/awx/'))return send(res,200,await require('./awx-api').handle(req,url,()=>body(req,1024*1024),{job}));
    if(req.method==='POST'&&url.pathname==='/api/jevluna-start')return send(res,200,await require('./jevluna').start(run,shell));
    if(url.pathname==='/api/macs'||url.pathname.startsWith('/api/macs/'))return send(res,200,await require('./macs-api').handle(req,url,()=>body(req,65536),{run,shell}));
    // 02.11.2026: installed mods, catalog freshness and the informational conflict report
    if(req.method==='GET'&&url.pathname==='/api/mods')return send(res,200,require('./mod-watch').overview());
    if(req.method==='POST'&&url.pathname==='/api/mods/sync')return send(res,200,require('./mod-watch').sync('вручную из центра'));
    if(req.method==='GET'&&url.pathname.startsWith('/api/dedicated/'))return send(res,200,await require('./dedicated-api').api('GET',url));
    if(req.method==='GET'&&url.pathname.startsWith('/api/napf/'))return send(res,200,await require('./napf-api').handle('GET',url));
    if(req.method==='GET'&&url.pathname==='/api/mode-profiles')return send(res,200,require('./mode-profiles').api('GET',url));
    if(req.method==='GET'&&url.pathname.startsWith('/api/armies/')){const armies=require('./armies-api');if(armies.raw(req,res,url))return;return send(res,200,await armies.api('GET',url));}
    if(req.method!=="POST")return send(res,404,{error:"Не найдено."});
    const data=await body(req,url.pathname==='/api/map-image'?29*1024*1024:url.pathname.startsWith('/api/antistasi-plan')?4*1024*1024:url.pathname.startsWith('/api/antistasi-session-manifest')?2*1024*1024:url.pathname.startsWith('/api/antistasi-scenario-document')?5*1024*1024:url.pathname.startsWith('/api/napf/')?1024*1024:131072);
    if(url.pathname.startsWith('/api/napf/'))return send(res,200,await require('./napf-api').handle('POST',url,data));
    if(url.pathname.startsWith('/api/dedicated/'))return send(res,200,await require('./dedicated-api').api('POST',url,data));
    if(url.pathname.startsWith('/api/armies/'))return send(res,200,await require('./armies-api').api('POST',url,data));
    if(url.pathname==='/api/side-setups')return send(res,200,require('./side-setups').save(data));
    if(url.pathname==='/api/side-setup-delete')return send(res,200,require('./side-setups').remove(data.id,data.revision));
    if(url.pathname==='/api/antistasi-plan')return send(res,200,require('./antistasi-plan-store').save(data));
    if(url.pathname==='/api/antistasi-plan-import-preview')return send(res,200,require('./antistasi-plan-store').prepareImport(data));
    if(url.pathname==='/api/antistasi-plan-marker-export')return send(res,200,require('./antistasi-plan-marker-export').exportSaved(data));
    if(url.pathname==='/api/antistasi-session-manifest')return send(res,200,require('./antistasi-session-manifest-store').save(data));
    if(url.pathname==='/api/antistasi-launch-preflight')return send(res,200,require('./antistasi-launch-preflight').buildAntistasiLaunchPreflight(data));
    if(url.pathname==='/api/antistasi-isolated-session-plan'){
      const result=await require('./antistasi-isolated-session-dry-run').prepareAntistasiIsolatedSessionDryRun(data,{
        repoRoot:core.project,
        runScript:plan=>run(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',plan.script,...plan.argv],{windowsHide:true,cwd:core.project,timeout:120000})
      });
      return send(res,200,result);
    }
    if(url.pathname==='/api/antistasi-world-selection-draft')return send(res,200,await require('./antistasi-world-selection-store').save(data));
    if(url.pathname==='/api/antistasi-campaign-draft')return send(res,200,await require('./antistasi-campaign-draft-store').save(data));
    // 30.10 (A19): ScenarioDocument v2 save/validate/import/export/compile; only data/antistasi/scenario-documents is written.
    {const sd=await require('./antistasi-scenario-document-api').handleRoute({method:'POST',pathname:url.pathname,body:data});if(sd)return send(res,sd.status,sd.body);}
    if(url.pathname==='/api/antistasi-campaign-package'){
      try{return send(res,200,await require('./antistasi-campaign-package-api').buildSavedCampaignPackage(data));}
      catch(error){if(error.statusCode===409)return send(res,409,{error:error.message});throw error;}
    }
    if(url.pathname==='/api/antistasi-mission-preset'){
      try{return send(res,200,await require('./antistasi-mission-preset-api').createSavedMissionPreset(data));}
      catch(error){if(error.statusCode===409||error.statusCode===422)return send(res,error.statusCode,{error:error.message,conflicts:error.conflicts||[]});throw error;}
    }
    if(url.pathname==='/api/antistasi-mission-preset-publish'){
      try{return send(res,200,await require('./antistasi-mission-preset-publisher-api').publishSavedMissionPreset(data,{publishOptions:{projectRoot:core.project,tempRoot:require('node:os').tmpdir(),verifyRunningSession:verifyA3UELocalHostSession}}));}
      catch(error){return send(res,error.statusCode||400,{error:error.code||error.message});}
    }
    if(url.pathname==='/api/antistasi-campaign-publish'){
      try{return send(res,200,await require('./antistasi-campaign-publisher-api').publishSavedCampaignPackage(data,{projectRoot:core.project,tempRoot:require('node:os').tmpdir(),verifyRunningSession:verifyA3UELocalHostSession}));}
      catch(error){return send(res,error.statusCode||400,{error:error.code||error.message});}
    }
    if(url.pathname==='/api/antistasi-campaign-package-status'){
      try{return send(res,200,await require('./antistasi-campaign-publisher-api').campaignPackageStatus(data,{projectRoot:core.project,tempRoot:require('node:os').tmpdir(),verifyRunningSession:verifyA3UELocalHostSession}));}
      catch(error){return send(res,error.statusCode||400,{error:error.code||error.message});}
    }
    if(url.pathname==='/api/antistasi-plan-validate')return send(res,200,require('./antistasi-plan-store').save(data,{validateOnly:true}));
    if(url.pathname==='/api/antistasi-plan-a3ue-preview'){
      return send(res,200,require('./antistasi-a3ue-preview').previewControlCenterRequest(data));
    }
    if(url.pathname==='/api/antistasi-air-defense')return send(res,200,require('./antistasi-air-defense-store').save(data));
    if(url.pathname==='/api/antistasi-plan-delete')return send(res,200,require('./antistasi-plan-store').remove(data.id,data.revision));
    if(url.pathname==='/api/build-background'){
      const w=require('./scenario-design').world(data.world);if(backgroundJob.status==='running')throw Error('Уже собирается карта; дождитесь окончания.');if(await gameRunning())throw Error('Для сборки карты закройте Arma: обработка файлов создаёт временную нагрузку.');
      backgroundJob={status:'running',world:w.id,message:'Сборка спутниковой карты из установленных файлов…'};
      (async()=>{await run('node',[path.join(core.project,'tools/extract-map-background.js'),w.id],{windowsHide:true,cwd:core.project,timeout:120000});const manifest=path.join(__dirname,'data/map-tiles',w.id,'source.json');await run('python',[path.join(core.project,'tools/map-assets/build-background.py'),manifest],{windowsHide:true,cwd:core.project,timeout:240000});backgroundJob.message='Улицы и здания из файла карты, обзор 8K…';try{await run('node',['--max-old-space-size=6144',path.join(core.project,'tools/map-assets/build-vector-map.js'),w.id],{windowsHide:true,cwd:core.project,timeout:300000});await run('python',[path.join(core.project,'tools/map-assets/render-vector.py'),'overview',path.dirname(manifest),'8192'],{windowsHide:true,cwd:core.project,timeout:600000});}catch(e){fs.appendFileSync(path.join(__dirname,'logs','map-vector-error.log'),new Date().toISOString()+' '+w.id+' '+(e.stderr||e.message)+'\n');}backgroundJob={status:'done',world:w.id,message:'Спутниковая карта готова.'};})().catch(e=>{backgroundJob={status:'error',world:w.id,message:'Не удалось собрать карту: '+String(e.stderr||e.message).slice(-1000)};});return send(res,200,backgroundJob);
    }
    if(url.pathname==='/api/import-survey'){const w=require('./scenario-design').world(data.world),c=core.read(path.join(core.project,'bridge/neroai3.config.json')),result=require('./map-survey').importSurvey(w,c.transport.iniFolder),dir=path.join(__dirname,'data/map-images');fs.mkdirSync(dir,{recursive:true});fs.writeFileSync(path.join(dir,w.id+'.svg'),result.svg);return send(res,200,{saved:true,truncated:result.truncated,houses:result.houses,roads:result.roads});}
    if(url.pathname==='/api/map-presets')return send(res,200,require('./map-presets').save(data.name,data.design||require('./scenario-design').load(data.world),core.load().nodes));
    if(url.pathname==='/api/map-preset-apply'){if(job.status==='running')throw Error('Дождитесь завершения запуска игры перед сменой карты.');return send(res,200,require('./map-presets').apply(data.id,core.load().nodes));}
    if(url.pathname==='/api/design')return send(res,200,require('./scenario-design').save(data.design,core.load().nodes,data.expectedSavedAt));
    if(url.pathname==='/api/map-preset-update')return send(res,200,require('./map-presets').update(data.id,{name:data.name,design:data.design,revision:data.revision},core.load().nodes));
    if(url.pathname==='/api/map-preset-delete')return send(res,200,require('./map-presets').remove(data.id,data.revision));
    if(url.pathname==='/api/map-image'){const w=require('./scenario-design').world(data.world);if(typeof data.data!=='string'||!/^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/.test(data.data))throw Error('Нужно изображение PNG/JPEG.');const bytes=Buffer.from(data.data.split(',')[1],'base64');if(bytes.length>20*1024*1024||!(bytes.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10]))||bytes.subarray(0,3).equals(Buffer.from([255,216,255]))))throw Error('Изображение не прошло проверку.');require('./map-image').dimensions(bytes);const dir=path.join(__dirname,'data/map-images');fs.mkdirSync(dir,{recursive:true});fs.writeFileSync(path.join(dir,w.id+'.img'),bytes);return send(res,200,{saved:true});}
    if(url.pathname==="/api/console"){await run(shell,["-NoProfile","-ExecutionPolicy","Bypass","-File",path.join(__dirname,"open-console.ps1")],{windowsHide:true,timeout:10000});return send(res,200,{opened:true});}
    if(url.pathname==='/api/operations-panel'){
      await run(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(__dirname,'operations-start.ps1'),'-NoBrowser'],{windowsHide:true,timeout:20000});
      for(const port of [18792,18793,18794,18795,18796,18797,18798,18799,18786])try{const origin='http://127.0.0.1:'+port,health=await(await fetch(origin+'/health',{signal:AbortSignal.timeout(1000)})).json();if(health.application==='NeroAI Operations'&&health.features==='campaign-shop-becti-v7'&&health.workspaceEmbed===true&&health.instanceId===runtimeIdentity.instanceId&&health.buildId===runtimeIdentity.buildId)return send(res,200,{origin});}catch{}
      throw Error('Конструктор операций не ответил. Повторите открытие вкладки.');
    }
    if(url.pathname==="/api/save")return send(res,200,core.saveSelected(data.selected,data.name,{revision:data.revision}));
    if(url.pathname==="/api/preset-delete")return send(res,200,core.deletePreset(data.name,{revision:data.revision}));
    if(url.pathname==="/api/nodes")return send(res,200,core.addNode(data));
    if(url.pathname==="/api/check"){
      const node=core.load().nodes.find(n=>n.id===data.id);if(!node)throw new Error("Узел не найден.");
      const started=Date.now(),list=await core.models(node);return send(res,200,{id:node.id,models:list,ms:Date.now()-started,modelAdvertisementOnly:true});
    }
    if(url.pathname==="/api/launch"){const r=await launchRoute(data);return send(res,r.status,r.body);}
    send(res,404,{error:"Не найдено."});
  }catch(e){send(res,400,{error:e.message});}
});
function listen(port){server.once("error",e=>{if(e.code==="EADDRINUSE"&&port<18785){server.removeAllListeners("error");listen(port+1);}else throw e;});server.listen(port,"127.0.0.1",()=>{core.load();core.atomic(path.join(__dirname,"data","session.json"),{pid:process.pid,port,startedAt:new Date().toISOString()});console.log(`NeroAI Control Center: http://127.0.0.1:${port}`);require("./mod-watch").startAuto();});}
if(require.main===module)listen(18775);
module.exports={gameRunning,prepareAndLaunch,launchRoute,installed,verifyA3UELocalHostSession};
