'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const {resolve,explicitAircraftClasses}=require('./flight-profiles');
const root=path.resolve(__dirname,'..');
function prepare(){
 const assets=require('../control-center/campaign-equipment').assets();
 const installed=require('../dist/mod-assets.json').assets;
 const freshFile=path.join(root,'docs/aircraft-missiles-2026-10-14/inventory.json');
 const fresh=fs.existsSync(freshFile)?JSON.parse(fs.readFileSync(freshFile,'utf8')).aircraft.filter(x=>x.kind==='PLANE'):[];
 const classes=[...new Set([...assets,...installed].filter(x=>['PLANE','VTOL'].includes(x.kind)).map(x=>x.class))];
 // Base-game classes are not consistently present in the scanned Workshop asset table.
 classes.push(...['B_Plane_CAS_01_dynamicLoadout_F','O_Plane_CAS_02_dynamicLoadout_F','I_Plane_Fighter_03_dynamicLoadout_F','B_Plane_Fighter_01_F','B_Plane_Fighter_01_Stealth_F','O_Plane_Fighter_02_F','O_Plane_Fighter_02_Stealth_F','I_Plane_Fighter_04_F','C_Plane_Civil_01_F','C_Plane_Civil_01_racing_F','I_C_Plane_Civil_01_F','B_T_VTOL_01_infantry_F','B_T_VTOL_01_vehicle_F','B_T_VTOL_01_armed_F','O_T_VTOL_02_infantry_dynamicLoadout_F','O_T_VTOL_02_vehicle_dynamicLoadout_F','pook_MIG31_OPFOR','WA_MiG31K_OPFOR']);
 const uniqueClasses=new Map(classes.map(name=>[name.toLowerCase(),name]));
 for(const row of fresh)uniqueClasses.set(row.class.toLowerCase(),row.class);
 for(const name of explicitAircraftClasses)uniqueClasses.set(name.toLowerCase(),name);
 const mapped=[],unmapped=[];
 for(const name of [...uniqueClasses.values()].sort()){if(!/^[a-z0-9_]+$/i.test(name))throw Error('Invalid classname');const p=resolve(name);if(p)mapped.push({class:name,...p});else unmapped.push(name);}
 const functions=Object.fromEntries(['init','step'].map(fn=>[fn,fs.readFileSync(path.join(__dirname,'flight-assets/fn_'+fn+'.sqf'),'utf8')]));
 const config='class CfgPatches {class NeroFlight {requiredVersion=2.18;requiredAddons[]={"A3_Air_F"};units[]={};weapons[]={};};};\nclass CfgNeroFlight {'+mapped.map(p=>'class '+p.class+' {model='+JSON.stringify(p.label)+';cruise='+p.cruise+';maximum='+p.maximum+';seaMaximum='+(p.seaMaximum||0)+';maximumAltitude='+(p.maximumAltitude||0)+';dryMaximum='+p.dryMaximum+';afterburner='+Number(p.afterburner)+';turnCompensation='+Number(p.id==='TU95')+';};').join('\n')+'};\nclass CfgFunctions {class NeroFlight {class Flight {file="NeroFlight\\functions";class init {postInit=1;};class step {};};};};';
 require('./validate-mission').parseConfig(config,{rejectDuplicateDeclarations:true});
 const hash=crypto.createHash('sha256').update(config).update(JSON.stringify(mapped)).update(functions.init).update(functions.step).digest('hex').slice(0,12);
 const out=path.join(root,'dist/flight-candidates','@NeroAI_Flight_'+hash),source=path.join(out,'source');
 fs.mkdirSync(path.join(source,'functions'),{recursive:true});fs.mkdirSync(path.join(out,'addons'),{recursive:true});
 fs.writeFileSync(path.join(source,'config.cpp'),config);for(const [fn,text] of Object.entries(functions))fs.writeFileSync(path.join(source,'functions/fn_'+fn+'.sqf'),text);
 const manifest={date:new Date().toISOString(),out,mod:out,source,pbo:path.join(out,'addons/NeroFlight.pbo'),prefix:'NeroFlight',hash,mapped,unmapped,engineTested:false,notes:'Profile values are km/h. A zero cruise/maximum/dryMaximum value means no reviewed official value was found and NeroAI Flight leaves that part to the native aircraft flight model. Optional seaMaximum/maximumAltitude fields define published envelope points; when absent, afterburner uses a generic 1400 km/h sea-level cap and 11000 m top-altitude point. Cruise uses native fuel burn; maximum speed targets 2x and afterburner 4x baseline fuel burn. Afterburner runs up to 30 seconds and then recharges for 45 seconds. Acceleration and unreported envelope points are gameplay approximations; native and Workshop configs are not patched.'};
 fs.writeFileSync(path.join(out,'manifest.json'),JSON.stringify(manifest,null,2));return manifest;
}
function build(){const m=prepare(),shell=['C:/Program Files/PowerShell/7/pwsh.exe',path.join(process.env.USERPROFILE,'.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')].find(fs.existsSync)||'powershell.exe';const r=cp.spawnSync(shell,['-NoProfile','-File',path.join(__dirname,'pack-pbo.ps1'),'-SourceDir',m.source,'-OutputDir',path.join(m.out,'addons'),'-OutputPbo','NeroFlight.pbo','-Prefix','NeroFlight'],{encoding:'utf8',windowsHide:true,timeout:60000});if(r.status!==0)throw Error(r.stdout+r.stderr);const v=cp.spawnSync(process.execPath,[path.join(__dirname,'verify-pbo.js'),m.pbo,m.source,'NeroFlight'],{encoding:'utf8',windowsHide:true});if(v.status!==0)throw Error(v.stdout+v.stderr);console.log(JSON.stringify({mapped:m.mapped.length,unmapped:m.unmapped,verified:JSON.parse(v.stdout).verified}));return m;}
module.exports={prepare,build};if(require.main===module)build();
