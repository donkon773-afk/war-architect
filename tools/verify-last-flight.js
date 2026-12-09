'use strict';
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
const ROOT=path.resolve(__dirname,'..'),SOURCE=path.join(ROOT,'missions/WA_Darwin_LastFlight.australia');
const vm=path.join(__dirname,'vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
function verify(){
 const files=fs.readdirSync(path.join(SOURCE,'lf')).filter(x=>x.endsWith('.sqf')).map(x=>path.join(SOURCE,'lf',x)).concat(['init.sqf','initServer.sqf','initPlayerLocal.sqf','onPlayerRespawn.sqf'].map(x=>path.join(SOURCE,x)));
 const invoke=args=>{const r=cp.spawnSync(vm,['-a','--suppress-welcome','--no-execute-print','--no-work-print',...args],{cwd:ROOT,encoding:'utf8',windowsHide:true,timeout:30000,maxBuffer:2**20});const out=(r.stdout||'')+(r.stderr||'');if(r.error||r.status!==0||/\[(?:ERR|FAT)\]/.test(out))throw Error(r.error?.message||out);return out;};
 invoke(['--parse-only',...files.flatMap(x=>['--input-sqf',x])]);
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'lf-sqf-'));
 let output;
 try{
  const combined=['progress','planGate'].map(n=>'LF_fnc_'+n+'={\n'+fs.readFileSync(path.join(SOURCE,'lf/fn_'+n+'.sqf'),'utf8')+'\n};').join('\n')+'\n'+fs.readFileSync(path.join(ROOT,'tests/last-flight-logic.sqf'),'utf8');
  const testFile=path.join(dir,'tests.sqf');fs.writeFileSync(testFile,combined);
  output=invoke(['--max-runtime','5000','--input-sqf',testFile]);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
 const match=output.match(/LAST_FLIGHT_TESTS_OK (\d+)/);if(!match)throw Error('SQF behavioral assertions did not complete: '+output);
 const parse=require('./validate-mission').parseConfig;
 const mission=parse(fs.readFileSync(path.join(SOURCE,'mission.sqm'),'utf8'));
 const description=parse(fs.readFileSync(path.join(SOURCE,'description.ext'),'utf8'));
 const units=Object.values(mission.classes.Mission.classes.Entities.classes.Item0.classes.Entities.classes);
 if(units.length!==8||units.filter(x=>x.classes.Attributes.values.isPlayer===1).length!==1)throw Error('Invalid playable squad');
 for(const entry of Object.values(description.classes.CfgSounds.classes)){
  const rel=entry.values.sound[0].replaceAll('\\',path.sep);
  if(!fs.existsSync(path.join(SOURCE,rel)))throw Error('Missing voiced dialogue: '+rel);
 }
 return {parsedSqfFiles:files.length,pureAssertions:Number(match[1]),slots:units.length,voicedLines:JSON.parse(fs.readFileSync(path.join(SOURCE,'audio/manifest.json'),'utf8')),engineExecuted:false};
}
if(require.main===module){try{const r=verify();console.log(JSON.stringify({...r,voicedLines:Object.keys(r.voicedLines).length}));}catch(e){console.error(e.stack);process.exitCode=1;}}
module.exports={verify};
