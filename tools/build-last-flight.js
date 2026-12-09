'use strict';

const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const ROOT=path.resolve(__dirname,'..');
const NAME='WA_Darwin_LastFlight.australia';
const SOURCE=path.join(ROOT,'missions',NAME);
const OUT=path.join(ROOT,'dist','last-flight');
const IDS=['450814997','583496184','3353444531','843577117','1562282342','2397360831','2397376046','1768992669'];
const quote=s=>'"'+String(s).replaceAll('"','""')+'"';
const sqf=v=>Array.isArray(v)?'['+v.map(sqf).join(',')+']':typeof v==='string'?quote(v):String(v);

function build({install=false,qa=false}={}){
 fs.mkdirSync(OUT,{recursive:true});
 const configured=JSON.parse(fs.readFileSync(path.join(__dirname,'warlords-launch.json'),'utf8')).armaRoot;
 const armaRoot=fs.existsSync(path.join(configured,'arma3_x64.exe'))?configured:'H:/SteamLibrary/steamapps/common/Arma 3';
 if(!fs.existsSync(path.join(armaRoot,'arma3_x64.exe')))throw Error('Arma 3 executable not found');
 if(install){const safety=require('./run-becti-engine-audit');safety.assertNoArmaProcesses(safety.readArmaProcesses());}
 const inventory=require('./arma3-mod-sources').discover(armaRoot);
 const mods=IDS.map(id=>{const m=inventory.find(x=>x.workshopId===id);if(!m)throw Error('Required Workshop mod missing: '+id);return {id,name:m.name,path:fs.realpathSync.native(m.path)};});
 const lines=JSON.parse(fs.readFileSync(path.join(SOURCE,'dialogue.json'),'utf8'));
 const audioManifest=fs.existsSync(path.join(SOURCE,'audio/manifest.json'))?JSON.parse(fs.readFileSync(path.join(SOURCE,'audio/manifest.json'),'utf8')):{};
 const soundClasses=lines.map(x=>{
  const exists=fs.existsSync(path.join(SOURCE,'audio',x.id+'.ogg'));
  return `class LF_${x.id} {name="LF_${x.id}";sound[]={"audio\\${exists?x.id+'.ogg':'click.wav'}",1,1};titles[]={};LF_duration=${audioManifest[x.id]?.duration||0.3};};`;
 }).join('\n');
 fs.writeFileSync(path.join(SOURCE,'lf/dialogues.sqf'),'createHashMapFromArray [\n'+lines.map(x=>sqf([x.id,[x.speaker,x.ru,'LF_'+x.id,x.voice==='pla'?'ENEMY':'ALLY']])).join(',\n')+'\n]\n');
 const functions=fs.readdirSync(path.join(SOURCE,'lf')).filter(x=>/^fn_.*\.sqf$/.test(x)).map(x=>'class '+x.slice(3,-4)+' {};').join('\n');
 const description=`author="War Architect / Codex + Claude";
onLoadName="Дарвин. Последний вылет";
briefingName="Дарвин. Последний вылет";
onLoadMission="Australia · USMC и RAAF против ВМС НОАК · сюжетная операция ~60 минут";
overviewText="Вымышленный 2028. Спасите колонну, вскройте план китайского рейда и прикройте вылет C-17 из Дарвина. До 8 игроков. Английская и китайская озвучка, русские субтитры, LLM-радиоперехваты.";
class Header {gameType="COOP";minPlayers=1;maxPlayers=8;};
respawn=3;respawnDelay=15;respawnOnStart=-1;respawnTemplates[]={"MenuPosition"};
disabledAI=0;joinUnassigned=1;enableDebugConsole=1;showGPS=1;showMap=1;showCompass=1;
corpseManagerMode=1;corpseLimit=20;corpseRemovalMinTime=600;corpseRemovalMaxTime=900;
wreckManagerMode=0;
LF_QAMode=0;
class Params {
 class LF_LLM {title="LLM-командир и динамические радиоперехваты";values[]={0,1};texts[]={"Обычный ИИ","LLM (запуск через ярлык миссии)"};default=1;};
 class LF_FinalMinutes {title="Подготовка последнего вылета, минут";values[]={5,10,15};texts[]={"5 — коротко","10 — обычная миссия","15 — длительная оборона"};default=10;};
};
class CfgFunctions {class LF {tag="LF";class Story {file="lf";${functions}};};};
class CfgRemoteExec {class Functions {mode=2;jip=1;};class Commands {mode=0;jip=0;};};
class CfgSounds {sounds[]={};class LF_Click {name="LF_Click";sound[]={"audio\\click.wav",0.8,1};titles[]={};LF_duration=0.3;};${soundClasses}};
class CfgDebriefing {
 class LF_Success {title="Последний борт ушёл";subtitle="Колонна спасена";description="C-17 действительно поднялся в воздух. Сержант и основная часть медицинской колонны эвакуированы. Ваше отделение удержало путь к полосе.";};
 class LF_Partial {title="Вылет обеспечен";subtitle="За спасение заплачено потерями";description="C-17 поднялся в воздух, но часть раненых потеряна или осталась в городе. Уцелевшие подразделения продолжают оборону Дарвина.";};
 class LF_Failure {title="Эвакуация сорвана";subtitle="Отход к внутреннему периметру";description="Самолёт потерян или не смог взлететь. Выжившие отходят вместе с защитниками авиабазы.";};
};
class RscTitles {
 class LF_HUD {idd=-1;duration=1e10;fadeIn=0;fadeOut=0;onLoad="uiNamespace setVariable ['LF_hudDisplay',_this select 0]";
  class controls {
   class Info {idc=1100;type=13;style=0;x="safeZoneX+0.018";y="safeZoneY+0.025";w=0.86;h=0.16;size=0.027;shadow=1;colorBackground[]={0,0,0,0.42};colorText[]={1,1,1,1};text="";class Attributes {font="RobotoCondensed";color="#ffffff";align="left";shadow=1;};};
   class Radio: Info {idc=1101;x="safeZoneX+safeZoneW*0.18";y="safeZoneY+safeZoneH-0.22";w="safeZoneW*0.64";h=0.19;size=0.032;};
  };
 };
};
`;
 fs.writeFileSync(path.join(SOURCE,'description.ext'),description);
 const roles=['rhsusf_usmc_marpat_wd_squadleader','rhsusf_usmc_marpat_wd_autorifleman','rhsusf_usmc_marpat_wd_grenadier','rhsusf_navy_marpat_wd_medic','rhsusf_usmc_marpat_wd_rifleman','rhsusf_usmc_marpat_wd_rifleman','rhsusf_usmc_marpat_wd_autorifleman','rhsusf_usmc_marpat_wd_rifleman'];
 const labels=['Командир USMC','Пулемётчик','Гранатомётчик','Санитар','Стрелок','Стрелок','Пулемётчик','Стрелок'];
 const units=roles.map((type,i)=>`class Item${i} {dataType="Object";class PositionInfo {position[]={${17570+i*2},0,33070};angles[]={0,0,0};};side="West";flags=7;class Attributes {name="LF_player${i+1}";isPlayable=1;${i===0?'isPlayer=1;':''}description=${quote(labels[i])};init="LF_player${i+1}=this;";};id=${101+i};type="${type}";atlOffset=0;};`).join('\n');
 const sqm=`version=54;sourceName="WA_Darwin_LastFlight";binarizationWanted=0;randomSeed=20281029;
addons[]={"A3_Characters_F_BLUFOR","rhsusf_c_troops","australia"};
class EditorData {moveGridStep=1;angleGridStep=0.2617994;scaleGridStep=1;autoGroupingDist=10;class ItemIDProvider {nextID=200;};};
class Mission {class Intel {briefingName="Дарвин. Последний вылет";overviewText="Спасти раненых и обеспечить вылет C-17";year=2028;month=10;day=12;hour=6;minute=0;startWeather=0.2;forecastWeather=0.3;startFog=0.04;forecastFog=0.02;rainForced=1;startRain=0;forecastRain=0;};
class Entities {items=1;class Item0 {dataType="Group";side="West";id=100;class Attributes {};class Entities {items=8;${units}};};};};
`;
 fs.writeFileSync(path.join(SOURCE,'mission.sqm'),sqm);
 let dir=SOURCE,pboName=NAME+'.pbo';
 if(qa){
  dir=path.join(OUT,'QA',NAME);fs.mkdirSync(dir,{recursive:true});fs.cpSync(SOURCE,dir,{recursive:true});
  fs.writeFileSync(path.join(dir,'description.ext'),description.replace('LF_QAMode=0;','LF_QAMode=1;\nLF_QAFlightOnly='+(process.argv.includes('--flight-only')?'1':'0')+';'));
  pboName='WA_Darwin_LastFlight_QA.australia.pbo';
 }
 const ps=fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe')?'C:/Program Files/PowerShell/7/pwsh.exe':'powershell.exe';
 const packed=cp.spawnSync(ps,['-NoProfile','-File',path.join(__dirname,'pack-pbo.ps1'),'-SourceDir',dir,'-OutputDir',OUT,'-OutputPbo',pboName,'-Mission'],{encoding:'utf8',windowsHide:true,timeout:60000});
 if(packed.status!==0)throw Error(packed.stdout+packed.stderr);
 const pbo=path.join(OUT,pboName),hash=crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex');
 const iniFolder=path.join(mods.find(m=>m.id==='1768992669').path,'db');
 const launch={name:NAME,title:'Дарвин. Последний вылет',armaRoot,source:SOURCE,pbo,sha256:hash,iniFolder,mods,audioLines:Object.keys(audioManifest).length,builtAt:new Date().toISOString()};
 fs.writeFileSync(path.join(OUT,qa?'qa-manifest.json':'manifest.json'),JSON.stringify(launch,null,2));
 fs.writeFileSync(path.join(OUT,'mods.txt'),'-mod="'+mods.map(m=>m.path).join(';')+'"\r\n');
 if(install&&!qa){
  for(const folder of ['Missions','MPMissions']){
   const target=path.join(armaRoot,folder,NAME+'.pbo');fs.mkdirSync(path.dirname(target),{recursive:true});
   if(fs.existsSync(target)&&crypto.createHash('sha256').update(fs.readFileSync(target)).digest('hex')!==hash){const backup=path.join(OUT,'backups',new Date().toISOString().replace(/[:.]/g,'-'),folder);fs.mkdirSync(backup,{recursive:true});fs.copyFileSync(target,path.join(backup,NAME+'.pbo'));}
   fs.copyFileSync(pbo,target);
  }
 }
 console.log(JSON.stringify({pbo,sha256:hash,mods:mods.length,audioLines:launch.audioLines,installed:install&&!qa,qa}));
 return launch;
}
if(require.main===module){try{build({install:process.argv.includes('--install'),qa:process.argv.includes('--qa')});}catch(e){console.error(e.stack);process.exitCode=1;}}
module.exports={build,SOURCE,NAME,OUT};
