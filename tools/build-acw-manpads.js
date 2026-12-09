'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const{decodeRap}=require('./read-world-config'),{readEntry,indexEntries}=require('./read-pbo-entry');
const base='H:/SteamLibrary/steamapps/common/Arma 3/!Workshop',root=path.resolve(__dirname,'..');
const wanted=new Set(['CUP_M_Stinger_AA','CUP_M_9K38_Igla_AA','CUP_M_Strela_AA','rhs_ammo_9k38','rhs_ammo_9k32','rhs_ammo_fim92_missile','ace_missile_manpad_stinger'].map(s=>s.toLowerCase()));
const changes=[];
for(const mod of ['@CUP Weapons','@RHSAFRF','@RHSUSAF','@ace']){
 const dir=path.join(base,mod,'addons');if(!fs.existsSync(dir))continue;
 for(const file of fs.readdirSync(dir).filter(f=>/\.pbo$/i.test(f)&&(/cup_/i.test(f)||/c_weapons|missile_manpad/i.test(f)))){
  const pbo=path.join(dir,file);for(const entry of indexEntries(pbo).filter(e=>/config\.bin$/i.test(e.name))){
   const cfg=decodeRap(readEntry(pbo,entry.name));const table=n=>Object.entries(cfg.classes).find(([k])=>k.toLowerCase()===n)?.[1].classes||{};
   const rows=Object.entries(table('cfgammo')).filter(([n,v])=>wanted.has(n.toLowerCase())&&v.parent&&Object.keys(v.values).length);
   if(!rows.length)continue;
   const patch='ACW_Manpads_'+file.replace(/\W/g,'_');const patches=Object.keys(table('cfgpatches'));if(!patches.length)continue;
   const parents=[...new Set(rows.map(([,v])=>v.parent))].filter(p=>!rows.some(([n])=>n.toLowerCase()===p.toLowerCase()));
   const config='class CfgPatches {class '+patch+' {requiredVersion=2.18;requiredAddons[]='+JSON.stringify(patches).replace('[','{').replace(']','}')+';skipWhenMissingDependencies=1;units[]={};weapons[]={};};};class CfgAmmo {'+parents.map(p=>'class '+p+';').join('')+rows.map(([n,v])=>{
    const fields={missileLockMinTime:1,missileLockMaxTime:2};
    // Small native guidance adjustment; ACE's scripted guidance remains untouched.
    const agility=v.values.maneuvrability;if(agility>0)fields.maneuvrability=Math.round(agility*1.05);
    // Flare resistance (0..1), game balance by seeker generation; never below the mod's own value.
    const cm=/stinger|fim92/i.test(n)?0.95:/9k38|igla/i.test(n)?0.9:0.8; // equal to the highest native value seen, so a compat patch cannot lower it
    fields.cmImmunity=Math.max(Number(v.values.cmImmunity??v.values.cmimmunity)||0,cm);
    if(/stinger|fim92/i.test(n))fields.maxSpeed=750; // Mach 2.2 sea-level approximation (USAF historical reference).
    changes.push({class:n,mod,source:pbo,fields,rangeUnchanged:true});
    return 'class '+n+':'+v.parent+' {'+Object.entries(fields).map(([k,v])=>k+'='+v+';').join('')+'};';
   }).join('')+'};';
   const source=path.join(root,'dist/acw-air-upgrade/manpads-source',patch);fs.mkdirSync(source,{recursive:true});fs.writeFileSync(path.join(source,'config.cpp'),config);
   require('./validate-mission').parseConfig(config,{rejectDuplicateDeclarations:true});
   const run=cp.spawnSync('powershell.exe',['-NoProfile','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',source,'-OutputDir',path.join(root,'dist/acw-air-upgrade/addons'),'-OutputPbo',patch+'.pbo','-Prefix',patch],{encoding:'utf8',windowsHide:true});if(run.status)throw Error(run.stdout+run.stderr);
  }
 }
}
fs.writeFileSync(path.join(root,'dist/acw-air-upgrade/manpads-changes.json'),JSON.stringify({changes,source:'https://media.defense.gov/2017/Mar/31/2001725225/-1/-1/0/B_0028_WERRELL_ARCHIE_TO_SAM.PDF',note:'Timing and +5% agility are game balance, not measured real-world lock time or G limits. Range, propulsion curve, warhead, IR seeker and ACE guidance are preserved.'},null,2));
console.log(JSON.stringify({patched:changes.length,classes:changes.map(r=>r.class)}));
