'use strict';
// Native SP scenario-browser acceptance, isolated desktop/profile; never uses playMission.
const fs=require('node:fs'),path=require('node:path');
const {ROOT,OUT,stamp,sha256}=require('./build-acw');
const {resolveArmaRoot,selectMods}=require('./start-acw');
const {modParameterLine}=require('./run-becti-engine-audit');
const {startHiddenClient,configureHiddenProfile,findQaProcess,sameProcess,setQaResourceBudget}=require('./run-acw-qa');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function main(){
 const armaRoot=resolveArmaRoot(),run=path.join(OUT,'menu-qa-sessions',stamp()),profile=path.join(run,'profile');
 fs.mkdirSync(profile,{recursive:true});
 const graphics=configureHiddenProfile(profile,run),par=path.join(run,'menu-qa-params.txt');
 fs.writeFileSync(par,modParameterLine(selectMods(armaRoot).mods,armaRoot));
 const installed=path.join(armaRoot,'Missions','Australia_CivilWar_2035.australia.pbo');
 const installedSha256=sha256(fs.readFileSync(installed));
 const script=fs.readFileSync(path.join(ROOT,'tests','acw-sp-menu-qa.sqf'),'utf8').replace(/\r?\n/g,' ');
 const args=['-noSplash','-skipIntro','-world=empty','-noPause','-window','-showScriptErrors','-profiles='+profile,'-name=ACW_QA','-par='+par,'-cfg='+graphics,'-init=call compile toString ['+Array.from(script).map(c=>c.codePointAt(0)).join(',')+']'];
 const launch=startHiddenClient(armaRoot,args,run); let identity=null,rpt=null,text='',failure=null,finished=false,cleanup=false;
 const start=Date.now(); console.log(JSON.stringify({event:'MENU_QA_STARTED',run,installedSha256}));
 try {
  while(Date.now()-start<210000){
   await sleep(2000); const current=findQaProcess(par,armaRoot);
   if(current&&!identity){if(current.ProcessId!==launch.readPid())throw Error('Private launcher PID mismatch');identity=current;setQaResourceBudget(identity,par,armaRoot);fs.writeFileSync(path.join(run,'process.json'),JSON.stringify(identity));console.log(JSON.stringify({event:'MENU_QA_PID',pid:identity.ProcessId}));}
   rpt=fs.readdirSync(profile).filter(x=>/\.rpt$/i.test(x)).map(x=>path.join(profile,x)).find(x=>fs.readFileSync(x,'utf8').includes(par))||rpt;
   if(rpt){text=fs.readFileSync(rpt,'utf8');const actual=text.split(/\r?\n/).filter(x=>/^\s*\d+:\d+:\d+\s/.test(x)).join('\n');if(/\[ACW\]\[MENUQA\] FAIL/.test(actual)||/\[ACW\] READY world=/.test(actual)){finished=true;break;}}
   if(identity&&!sameProcess(current,identity))throw Error('QA client exited unexpectedly');
  }
 } catch(e){failure=e.stack;} finally {
  const current=findQaProcess(par,armaRoot);
  if(current&&sameProcess(current,identity)){process.kill(current.ProcessId);await sleep(2500);cleanup=!sameProcess(findQaProcess(par,armaRoot),identity);}
  else cleanup=!current;
  if(cleanup&&launch.launcher.exitCode===null)launch.launcher.kill();
 }
 if(rpt)text=fs.readFileSync(rpt,'utf8');
 const lines=text.split(/\r?\n/).filter(x=>/^\s*\d+:\d+:\d+\s/.test(x)&&(x.includes('[ACW][MENUQA]')||x.includes('[ACW] READY')));
 const success=finished&&!failure&&cleanup&&!lines.some(x=>x.includes(' FAIL '))&&lines.some(x=>x.includes('PASS PLAY_VISIBLE_ENABLED'))&&lines.some(x=>x.includes('[ACW] READY'));
 const report={run,rpt,installedSha256,elapsedSeconds:Math.round((Date.now()-start)/1000),success,finished,cleanup,failure,lines};
 fs.writeFileSync(path.join(run,'report.json'),JSON.stringify(report,null,2)); console.log(JSON.stringify(report,null,2));process.exitCode=success?0:2;
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
