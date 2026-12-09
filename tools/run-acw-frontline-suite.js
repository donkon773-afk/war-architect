'use strict';
// Sequential hidden acceptance. Stop at the first failed phase; never overlap Arma clients.
const path=require('node:path');
const {main}=require('./run-acw-host-qa');
const {resolveArmaRoot}=require('./start-australia2038');
async function run(){
 const root=resolveArmaRoot();
 const mods=['@Antistasi Ultimate - Mod','@Pook Soviet Air Force Pack','@RHSUSAF']
  .flatMap(name=>['--extra-modpath',path.join(root,'!Workshop',name)]);
 let savedSession=null;
 const results=[];
 for(const [phase,minutes]of[['integration',7],['frontline',9],['frontload',15],['cruise',10],['samlogistics',8]]){
  const args=['--phase',phase,'--no-player','--launch','--minutes',String(minutes),...mods];
  if(phase==='integration')args.push('--zen');
  if(phase==='frontload')args.push('--session',savedSession);
  const result=await main(args);
  results.push({phase,success:result.success,session:result.session,run:result.run});
  if(!result.success)throw Error('Acceptance stopped at '+phase+'; retained reports identify the failure.');
  if(phase==='frontline')savedSession=result.session;
 }
 console.log(JSON.stringify({event:'ACW_SUITE_COMPLETE',success:true,results},null,2));
}
run().catch(error=>{console.error(error.message);process.exitCode=2;});
