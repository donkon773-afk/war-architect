'use strict';
// Local control API only. Never prints the session token or invokes an LLM test.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..'),macs='C:/Users/Admin/Desktop/ИИ/JevLuna_Commander';
const base='http://127.0.0.1:5812';
const digest=file=>crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
async function main(){
 const page=await(await fetch(base)).text();
 const token=page.match(/name="jlc-token" content="([^"]+)"/)?.[1];
 if(!token)throw Error('Local control token not found');
 const api=async(route,body)=>{
  const response=await fetch(base+route,{method:body?'POST':'GET',headers:{'X-JLC-Token':token,'Content-Type':'application/json'},...(body?{body:JSON.stringify(body)}:{}),signal:AbortSignal.timeout(8000)});
  const value=await response.json();if(!response.ok)throw Error(value.error||'Local API '+response.status);return value;
 };
 const before=await api('/api/state');
 const status=await api('/api/status');
 if(!process.argv.includes('--reload')){
  console.log(JSON.stringify({processes:status.processes,scenario:before.settings?.launch?.scenario,settingsKeys:Object.keys(before.settings||{})}));return;
 }
 const settingsFile=path.join(macs,'control/settings.json'),settingsHash=digest(settingsFile);
 const names=['bridge','overlord'].filter(name=>status.processes[name]?.running);
 for(const name of names){
  await api('/api/proc/stop',{name});
  const until=Date.now()+12000;
  while((await api('/api/status')).processes[name].running){
   if(Date.now()>until)throw Error(name+' did not stop');
   await new Promise(resolve=>setTimeout(resolve,200));
  }
  await api('/api/proc/start',{name});
 }
 await new Promise(resolve=>setTimeout(resolve,1500));
 const after=await api('/api/status');
 for(const name of names)if(!after.processes[name]?.running||after.processes[name].pid===status.processes[name].pid)throw Error(name+' was not reloaded');
 if(digest(settingsFile)!==settingsHash)throw Error('User settings changed during reload');
 const result={reloadedAt:new Date().toISOString(),before:status.processes,after:after.processes,settingsUnchanged:true,names};
 fs.writeFileSync(path.join(root,'dist/australia2038/release-services.json'),JSON.stringify(result,null,2));
 console.log(JSON.stringify(result));
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});
