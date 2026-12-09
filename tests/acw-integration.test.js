'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const mission=path.join(root,'missions/Australia_CivilWar_2035_Host.australia');
const result=cp.spawnSync(path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe'),
 ['-a','--suppress-welcome','--no-work-print','--no-execute-print','--input-config',path.join(__dirname,'acw-integration-fixture.cpp'),'--input-sqf',path.join(__dirname,'acw-integration-regression.sqf')],
 {cwd:mission,encoding:'utf8',windowsHide:true,timeout:15000});
const output=(result.stdout||'')+(result.stderr||'');
if(result.error||result.status!==0||/\[(ERR|FAT)\]/.test(output)||!output.includes('ACW_INTEGRATION_PASS loadout validation'))throw Error(result.error?.message||output);
const report={passed:true,tests:['production faction filtering rejects service spawner and retains ordinary mod infantry','config-derived equipment rejects private weapon and retains public weapon'],scope:'SQF-VM execution, not Arma gameplay'};
const out=path.join(root,'dist/australia-civil-war-host/integration-regression.json');
fs.writeFileSync(out,JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report,null,2));
