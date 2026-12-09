'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const {ROOT,SOURCE,OUT}=require('./build-acw-host');
fs.mkdirSync(OUT,{recursive:true});
const script=path.join(OUT,'frontline-rules.sqf');
fs.writeFileSync(script,'ACW_fnc_warRules={\n'+fs.readFileSync(path.join(SOURCE,'acw/war/fn_warRules.sqf'),'utf8')+'\n};\n'+fs.readFileSync(path.join(ROOT,'tests/acw-frontline-rules.sqf'),'utf8'));
const vm=path.join(ROOT,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const r=cp.spawnSync(vm,['-a','--suppress-welcome','--no-work-print','--input-sqf',script],{encoding:'utf8',windowsHide:true,timeout:30000});
const log=(r.stdout||'')+(r.stderr||'');
fs.writeFileSync(path.join(OUT,'frontline-rules.log'),log);
const match=log.match(/RULES DONE checks=(\d+) failed=(\d+)/);
const success=r.status===0&&!!match&&Number(match[1])>=30&&match[2]==='0'&&!/\[(ERR|FAT)\]/.test(log);
const result={success,checks:match?Number(match[1]):0,failed:match?Number(match[2]):null,exit:r.status,error:r.error?.message};
fs.writeFileSync(path.join(OUT,'frontline-rules.json'),JSON.stringify(result,null,2));
console.log(JSON.stringify(result));if(!success){console.log(log.slice(-5000));process.exitCode=1;}
