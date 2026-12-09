'use strict';
// Operations have a dedicated store; this service never writes game/LLM profiles.
const http=require('node:http'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
// 02.11.2026: the 33 MB campaign inventory was parsed on every editor open; cached by file time now
let gearByUnitCache=null,gearByUnitStamp=0;function gearByUnitCached(){const stamp=fs.statSync(path.join(__dirname,'../dist/campaign-inventory.json')).mtimeMs;if(!gearByUnitCache||stamp!==gearByUnitStamp){gearByUnitStamp=stamp;gearByUnitCache=Object.fromEntries(Object.entries(JSON.parse(fs.readFileSync(path.join(__dirname,'../dist/campaign-inventory.json'),'utf8')).units).map(([id,u])=>[id,u.items]));}return gearByUnitCache;}

const ops=require('./operations'),maps=require('./scenario-design'),background=require('./map-background'),workspace=require('./operations-workspace');
const runtimeIdentity=require('./runtime-identity');
async function readJsonBody(req,maxBytes=8*1024*1024){
 const chunks=[];let size=0;
 for await(const chunk of req){size+=chunk.length;if(size>maxBytes)throw Error('Операция слишком большая.');chunks.push(chunk);}
 return JSON.parse(Buffer.concat(chunks,size).toString('utf8')||'{}');
}
function createServer({store=ops,builder=require('./operation-build')}={}){
 const token=crypto.randomBytes(24).toString('hex');let busy=false;
 const send=(res,status,data)=>{res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));};
 const server=http.createServer(async(req,res)=>{try{
  if(!['127.0.0.1','::1'].includes(req.socket.remoteAddress)||req.headers.host!==`127.0.0.1:${server.address().port}`)return send(res,403,{error:'Только локальное окно NeroAI.'});
  const url=new URL(req.url,'http://127.0.0.1');
  if(req.method==='GET'&&['/','/operations'].includes(url.pathname)){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':"frame-ancestors 'self' http://127.0.0.1:*"});return res.end(fs.readFileSync(path.join(__dirname,'operations.html'),'utf8').replace('__SESSION_TOKEN__',token).replace('__OPERATIONS_FEATURES__','campaign-shop-becti-v7'));}
  if(req.method==='GET'&&url.pathname==='/ground'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':"frame-ancestors 'self' http://127.0.0.1:*"});return res.end(fs.readFileSync(path.join(__dirname,'ground-operations.html'),'utf8').replace('__SESSION_TOKEN__',token).replace('__OPERATIONS_FEATURES__','campaign-shop-becti-v7'));}
  if(req.method==='GET'&&url.pathname==='/becti'){require('../tools/fetch-becti').fetch();res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':"frame-ancestors 'self' http://127.0.0.1:*"});return res.end(fs.readFileSync(path.join(__dirname,'campaign-operations.html'),'utf8').replace('__SESSION_TOKEN__',token).replace('__OPERATIONS_FEATURES__','becti-adapter-v1'));}
  if(req.method==='GET'&&url.pathname==='/campaign'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':"frame-ancestors 'self' http://127.0.0.1:*"});return res.end(fs.readFileSync(path.join(__dirname,'campaign-operations.html'),'utf8').replace('__SESSION_TOKEN__',token).replace('__OPERATIONS_FEATURES__','campaign-shop-becti-v7'));}
  if(req.method==='GET'&&url.pathname==='/health')return send(res,200,{...runtimeIdentity,application:'NeroAI Operations',features:'campaign-shop-becti-v7',workspaceEmbed:true,pid:process.pid,port:server.address().port,busy});
  if(req.method==='GET'&&url.pathname==='/operations.css'){res.writeHead(200,{'Content-Type':'text/css; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'operations.html'),'utf8').match(/<style>([\s\S]*?)<\/style>/)[1]);}
  if(req.method==='GET'&&url.pathname==='/operation-mods-ui.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'operation-mods-ui.js')));}
  if(req.method==='GET'&&url.pathname==='/required-mods-workspace.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'required-mods-workspace.js')));}
  if(req.method==='GET'&&url.pathname==='/operations-ui.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'operations-ui.js')));}
  if(req.method==='GET'&&url.pathname==='/ground-operations-ui.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'ground-operations-ui.js')));}
  if(req.method==='GET'&&url.pathname==='/campaign-operations-ui.js'){res.writeHead(200,{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(fs.readFileSync(path.join(__dirname,'campaign-operations-ui.js')));}
  if(req.method==='GET'&&url.pathname.startsWith('/map-background/')){const match=url.pathname.match(/^\/map-background\/([^/]+)\.jpg$/);if(!match)return send(res,404,{error:'Карта не найдена.'});const w=maps.world(decodeURIComponent(match[1])),file=background.file(w);if(!file||!fs.existsSync(file))return send(res,404,{error:'Фон карты недоступен.'});res.writeHead(200,{'Content-Type':'image/jpeg','Cache-Control':'public,max-age=3600'});return fs.createReadStream(file).pipe(res);}
  if(req.headers['x-nero-session']!==token||req.headers.origin&&req.headers.origin!==`http://127.0.0.1:${server.address().port}`)return send(res,403,{error:'Сессия окна устарела. Обновите страницу.'});
  if(req.method==='GET'&&url.pathname==='/api/workspace-settings')return send(res,200,workspace.snapshot());
  if(req.method==='GET'&&url.pathname==='/api/operations-bootstrap')return send(res,200,{worlds:maps.worlds().filter(w=>w.size>=18000).map(w=>({id:w.id,label:w.label,size:w.size})),catalog:ops.catalog(),mods:require("./operation-mods").catalog(),defaults:ops.defaults(),operations:store.list(),setups:require('./side-setups').list(),workspaceSettings:workspace.snapshot()});
  if(req.method==='GET'&&url.pathname==='/api/ground-bootstrap'){const ground=require('./ground-operations');return send(res,200,{worlds:maps.worlds().filter(w=>w.size>=5000).map(w=>({id:w.id,label:w.label,size:w.size,locations:w.locations})),catalog:ground.catalog(),mods:require("./operation-mods").catalog(),defaults:ground.defaults(),operations:store.list(),setups:require('./side-setups').list(),workspaceSettings:workspace.snapshot()});}
  if(req.method==='GET'&&url.pathname==='/api/ground-defaults')return send(res,200,require('./ground-operations').defaults(url.searchParams.get('world')||'Australia'));
  if(req.method==='GET'&&url.pathname==='/api/campaign-bootstrap'){const campaign=require('./campaign-operations'),equipment=require('./campaign-equipment');return send(res,200,{worlds:maps.worlds().filter(w=>w.size>=2500).map(w=>({id:w.id,label:w.label,size:w.size})),catalog:campaign.catalog(),trucks:campaign.trucks(),equipmentCatalog:equipment.catalog(),gearCatalog:equipment.gearCatalog(),factions:{WEST:equipment.factions('WEST'),EAST:equipment.factions('EAST')},gearByUnit:gearByUnitCached(),gameplayParameters:require('./campaign-gameplay').parameters,presets:require('./campaign-presets').list(),mods:require('./operation-mods').catalog(),defaults:campaign.defaults(),operations:store.list(),setups:require('./side-setups').list(),workspaceSettings:workspace.snapshot()});}
  if(req.method==='GET'&&url.pathname==='/api/becti-defaults')return send(res,200,require('./becti').defaults(url.searchParams.get('world')||'Altis'));
  if(req.method==='GET'&&url.pathname==='/api/becti-parameters')return send(res,200,{parameters:require('./becti').parameters(),upstream:require('./becti').upstream});
  if(req.method==='GET'&&url.pathname==='/api/campaign-faction')return send(res,200,require('./campaign-equipment')[url.searchParams.get('full')==='1'?'fullArmy':'canonical'](url.searchParams.get('side'),url.searchParams.get('faction')));
  if(req.method==='GET'&&url.pathname==='/api/campaign-defaults')return send(res,200,require('./campaign-operations').defaults(url.searchParams.get('world')||'Australia'));
  if(req.method==='GET'&&url.pathname==='/api/operations')return send(res,200,{operations:store.list()});
  if(req.method==='GET'&&url.pathname==='/api/operation')return send(res,200,store.get(url.searchParams.get('id')));
  if(req.method==='GET'&&url.pathname==='/api/operation-defaults')return send(res,200,ops.defaults(url.searchParams.get('world')||'Australia'));
  if(req.method==='GET'&&url.pathname==='/api/side-setup')return send(res,200,require('./side-setups').get(url.searchParams.get('id')));
  if(req.method!=='POST')return send(res,404,{error:'Не найдено.'});
  const data=await readJsonBody(req);
  if(url.pathname==='/api/workspace-settings')return send(res,200,workspace.update(data));
  if(url.pathname==='/api/operation-preflight'){
   const design=ops.validate(workspace.apply(data.design)),paths=ops.modPaths(design),required=require('./operation-required-mods').resolve(design),seen=new Set(),duplicates=[];
   const keyOf=mod=>{let resolved;try{resolved=fs.realpathSync.native(mod);}catch{resolved=path.resolve(mod);}return path.resolve(resolved).replace(/[\\/]+$/,'').toLowerCase();};
   for(const mod of paths){const key=keyOf(mod);if(seen.has(key))duplicates.push(path.basename(mod));seen.add(key);if(!fs.statSync(mod).isDirectory())throw Error('Мод недоступен: '+path.basename(mod));}
   if(duplicates.length)throw Error('В плане запуска повторяются папки модов: '+[...new Set(duplicates)].join(', ')+'.');
   const selected=new Set(require('./operation-mods').validate(design.extraMods||[],{operationType:design.type}).map(keyOf)),requiredPaths=new Set(required.filter(row=>row.id).map(row=>keyOf(row.id)));
   return send(res,200,{ready:true,world:design.world,count:paths.length,requiredCount:required.filter(row=>!row.generated).length,selectedCount:selected.size,workshopCount:paths.filter(mod=>/\\workshop\\content\\107410\\\d{5,20}$/i.test(mod)).length,generatedCount:required.filter(row=>row.generated).length,mods:paths.map(mod=>({label:path.basename(mod),required:requiredPaths.has(keyOf(mod)),selected:selected.has(keyOf(mod))}))});
  }
  if(url.pathname==='/api/campaign-complete-loadout'){const e=require('./campaign-equipment'),a=data.army;if(!a||!['WEST','EAST'].includes(a.side)||!Array.isArray(a.classes)||a.classes.some(id=>!e.infantryCatalog().some(c=>c.class===id&&c.side===a.side)))throw Error('Выберите установленную пехоту своей стороны.');e.validateRows(a.shop,a.side,a.faction);e.validateGear(a.gear,a.side,a.classes,a.faction);return send(res,200,e.completeLoadout(a));}
  if(url.pathname==='/api/operation'){
   const current=workspace.snapshot();let design=data.design;
   if(current.extraMods===null&&Array.isArray(design?.extraMods)&&design.extraMods.length)workspace.seedExtraMods(design.extraMods);
   design=workspace.apply(design);return send(res,200,store.save({...data,design}));
  }
  if(['/api/operation-build','/api/operation-install','/api/operation-launch'].includes(url.pathname)){
   if(busy)throw Error('Дождитесь завершения текущей сборки.');const record=store.get(data.id);if(record.revision!==data.revision)throw Error('Сохранённая операция изменилась. Откройте её заново перед сборкой.');
   busy=true;try{let result=await builder.build(workspace.apply(record.design));if(url.pathname!=='/api/operation-build')result=builder.install(result);if(url.pathname==='/api/operation-launch')result={...result,...await builder.launch(result)};return send(res,200,result);}finally{busy=false;}
  }
  return send(res,404,{error:'Не найдено.'});
 }catch(e){send(res,400,{error:e.message});}});
 return server;
}
if(require.main===module){const port=Number(process.env.NEROAI_OPERATIONS_PORT||18786);if(!Number.isInteger(port)||port<18786||port>18799)throw Error('Operations port must be 18786–18799');const server=createServer();server.listen(port,'127.0.0.1',()=>{require('./durable').write(path.join(__dirname,port===18786?'data/operations-session.json':'data/operations-session-'+port+'.json'),{application:'NeroAI Operations',pid:process.pid,port,startedAt:new Date().toISOString()});console.log('NeroAI Operations: http://127.0.0.1:'+port+'/operations');});}
module.exports={createServer,readJsonBody};
