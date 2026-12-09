'use strict';
// Read-only RAP scan using the existing inventory resolver. No Workshop edits.
const fs=require('node:fs'),path=require('node:path'),Module=require('node:module');
let source=fs.readFileSync(path.join(__dirname,'audit-air-defense.js'),'utf8').split("const catalog=require('../control-center/campaign-equipment').catalog();")[0];
source+=`
const wanted=new Set(JSON.parse(fs.readFileSync(path.join(root,'docs/air-defense-audit-2026-10-13/config-evidence.json'))).rows.flatMap(r=>r.weaponDetails.map(w=>w.id.toLowerCase())));
const weapons={};for(const id of wanted){const n=tables.CfgWeapons.get(id);if(n)weapons[n.id]={parent:n.parent,origin:n.origin};}
const file=path.join(root,'dist/candidate/system-audit-20261019/native-weapon-bases.json');fs.writeFileSync(file,JSON.stringify({configs,errors,weapons},null,2));console.log(JSON.stringify({configs,errors:errors.length,weapons:Object.keys(weapons).length,file}));
`;
const task=new Module(__filename,module);task.filename=__filename;task.paths=module.paths;task._compile(source,__filename);
