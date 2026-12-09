'use strict';
// Parse mission and changed MACS radio code from ASCII paths (SQF-VM path limitation).
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const vm=path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'a38-review-parse-'));
const walk=(dir)=>fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(dir,e.name)):[path.join(dir,e.name)]);
const results=[];
for(const [label,source] of [
 ['mission',path.join(root,'missions/Australia2038.australia')],
 ['macs-rp','C:/Users/Admin/Desktop/ИИ/JevLuna_Commander/addons/JLC_Core/functions/rp'],
 ['macs-radio','C:/Users/Admin/Desktop/ИИ/JevLuna_Commander/addons/JLC_Core/functions/radio']
]){
 const dir=path.join(temp,label);fs.cpSync(source,dir,{recursive:true});
 const files=walk(dir).filter(f=>f.endsWith('.sqf')).map(f=>path.relative(dir,f));
 const r=cp.spawnSync(vm,['-a','--suppress-welcome','--parse-only','-v',dir+'|/',...files.flatMap(f=>['--input-sqf',path.join(dir,f)])],{cwd:dir,encoding:'utf8',windowsHide:true,timeout:30000,maxBuffer:8*1024*1024});
 const output=(r.stdout||'')+(r.stderr||'');
 if(r.error||r.status!==0||/\[(ERR|FAT)\]/.test(output))throw Error(label+': '+(r.error?.message||output));
 results.push({label,files:files.length,parsed:true});
}
console.log(JSON.stringify({results,evidence:temp,engineExecuted:false}));
