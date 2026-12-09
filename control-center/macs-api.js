'use strict';
// /api/macs/* routes of the native MACS panel (Multi-Agent Combat Simulator, folder JevLuna_Commander).
// GET  /api/macs                 overview: status, agents, side commanders, processes, readiness
// GET  /api/macs/logs?name=&after=  bridge | overlord | rpt
// POST /api/macs/start | stop | install
// POST /api/macs/commander {role, side, agent}   agent "" = back to the general rule
// POST /api/macs/overlord  {enabled}
// POST /api/macs/proc      {name: bridge|overlord, action: start|stop|restart}
const macs=require('./jevluna');

async function handle(req,url,readBody,{run,shell}){
  const route=url.pathname.replace(/^\/api\/macs\/?/,'');
  if(req.method==='GET'&&route==='')return macs.overview();
  if(req.method==='GET'&&route==='logs')return macs.logs(url.searchParams.get('name'),url.searchParams.get('after'));
  if(req.method!=='POST')throw Object.assign(Error('Не найдено.'),{status:404});
  const data=await readBody()||{};
  if(route==='start'){await macs.start(run,shell);return macs.overview();}
  if(route==='stop')return macs.stop();
  if(route==='install')return macs.install(run,shell);
  if(route==='commander')return macs.setCommander({role:String(data.role||''),side:String(data.side||''),agent:String(data.agent||'')});
  if(route==='overlord')return macs.setOverlord(data.enabled===true);
  if(route==='proc')return macs.proc({name:String(data.name||''),action:String(data.action||'')});
  throw Object.assign(Error('Не найдено.'),{status:404});
}

module.exports={handle};
