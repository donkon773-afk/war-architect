'use strict';
// Execute the actual catalog against a large synthetic mod config, without starting Arma.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const dir=path.join(root,'dist/australia-civil-war-host/catalog-regression');
fs.mkdirSync(dir,{recursive:true});
const size=8000;
const lines=[
 'class CfgFactionClasses {class BENCH {displayName="Benchmark";};};',
 'class CfgVehicles {',
 'class All {scope=0;isUav=0;attendant=0;engineer=0;};',
 'class LandVehicle:All {}; class Car:LandVehicle {};',
 'class CAManBase:All {simulation="soldier";};',
 'class BenchRifle:CAManBase {scope=2;faction="BENCH";displayName="Rifle";};',
 'class B_Soldier_TL_F:BenchRifle {displayName="Team Leader";}; class B_recon_TL_F:BenchRifle {displayName="Recon Leader";};'
];
for(let i=0;i<size;i++)lines.push(`class BenchCar_${i}:Car {scope=2;faction="BENCH";displayName="Mod car ${i}";};`);
lines.push('};');
fs.writeFileSync(path.join(dir,'fixture.cpp'),lines.join('\n'));
fs.writeFileSync(path.join(dir,'check.sqf'),`
ACW_fnc_unitClassAllowed=compile preprocessFileLineNumbers "acw/fn_unitClassAllowed.sqf";
ACW_fnc_defenceProfile={["",0,0]};ACW_fnc_factionClass=compile preprocessFileLineNumbers "acw/fn_factionClass.sqf";
ACW_factionCache=createHashMap;FACTION_PLAYER="BENCH";ACW_friendlyInfantry=["BenchRifle"];
ACW_publicVehicles=("getNumber(_x >> 'scope')==2"configClasses(configFile>>"CfgVehicles"))apply{configName _x};
// Case-insensitive duplicates must not create a second shop item.
ACW_publicVehicles pushBack "benchcar_0";
private _started=diag_tickTime;
[]call compile preprocessFileLineNumbers "acw/shop/fn_catalog.sqf";
if(count ACW_catalog!=${size+8})then{throw format["CATALOG COUNT %1",count ACW_catalog];};
if((ACW_catalog findIf{(_x select 3)=="B_Soldier_TL_F" && {(_x select 5)=="unit"}})<0 || {(ACW_catalog findIf{(_x select 3)=="B_recon_TL_F" && {(_x select 5)=="unit"}})<0})then{throw "GROUP RECIPE HIDES INDIVIDUAL LEADER";};
if(ACW_catalogLoading || {ACW_catalogBuilding} || {ACW_catalogProcessed!=${size+4}})then{throw "CATALOG LOADING FLAGS";};
if((ACW_catalog findIf{count _x!=9 || {(_x select 8)!=toLower((_x select 2)+" "+(_x select 3)+" "+(_x select 7))}})>=0)then{throw "CATALOG PARTIAL METADATA";};
if(count ACW_shopFactions!=2 || {count ACW_shopCategories!=4})then{throw "CATALOG FILTER METADATA";};
if((ACW_factionPools get "BENCH")isEqualTo[])then{throw "FACTION CACHE EMPTY";};
diag_log format["ACW_CATALOG_SCALE_PASS rows=%1 elapsed=%2",count ACW_catalog,diag_tickTime-_started];
`);
const started=Date.now();
const run=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),
 ['-a','--suppress-welcome','--no-work-print','--no-execute-print','--max-runtime','30000',
 '--input-config',path.join(dir,'fixture.cpp'),'--input-sqf',path.join(dir,'check.sqf')],
 {cwd:path.join(root,'missions/Australia_CivilWar_2035_Host.australia'),encoding:'utf8',windowsHide:true,timeout:35000,maxBuffer:1024*1024});
const output=(run.stdout||'')+(run.stderr||'');
const marker=output.match(/ACW_CATALOG_SCALE_PASS rows=(\d+) elapsed=([\d.]+)/);
const passed=!run.error&&run.status===0&&!/\[(ERR|FAT)\]/.test(output)&&!!marker;
const report={passed,fixtureVehicles:size,rows:marker?Number(marker[1]):null,catalogSeconds:marker?Number(marker[2]):null,
 elapsedMs:Date.now()-started,tests:['all public mod vehicles retained','case-insensitive duplicate removed',
 'complete searchable metadata and faction filters','loading completion and cached faction pool'],
 scope:'SQF-VM production function execution with a synthetic config; not Arma gameplay',output};
fs.writeFileSync(path.join(dir,'report.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify({...report,output:undefined},null,2));
if(!passed){console.error(output.slice(-2400));process.exitCode=1;}
