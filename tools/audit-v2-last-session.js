'use strict';
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..');
const rpt='C:/Users/Admin/AppData/Local/Arma 3/arma3_x64_2026-11-04_00-52-00.rpt';
const macs='C:/Users/Admin/Desktop/ИИ/JevLuna_Commander';
const lines=fs.readFileSync(rpt,'utf8').split(/\r?\n/);
const patterns={
  claudeQuota:/\[JLC WARN\].*weekly limit/,
  configMissingValue:/Warning Message: '\/' is not a value/,
  configMissingArray:/Warning Message: Size: '\/' not an array/,
  particleCompilation:/Error during compilation of .*CfgCloudlets/,
  particleEvaluation:/Error during evaluation of expression/,
  brokenMagazineMarkup:/XML parsing error.*LANCER/,
  skeleton:/Error: Bone .*doesn't exist in skeleton/,
  scriptFileReference:/\bFile .*\.sqf[, ]+line /i
};
const groups=Object.fromEntries(Object.entries(patterns).map(([key,re])=>{
 const found=lines.flatMap((line,i)=>re.test(line)?[{line:i+1,text:line}]:[]);
 return [key,{count:found.length,examples:found.slice(0,5)}];
}));
const settings=JSON.parse(fs.readFileSync(path.join(macs,'control/settings.json'),'utf8'));
const bridgeLines=fs.readFileSync(path.join(macs,'logs/bridge.log'),'utf8').split(/\r?\n/);
const rp=bridgeLines.filter(l=>/2026-11-03T23:(?:0\d|1\d|2[0-7]):/.test(l)&&/\] RP:/.test(l));
const report={rpt,groups,roleplayMessages:rp,selectedMods:settings.launch.mods.length,
 missingSelectedMods:settings.launch.mods.filter(p=>!fs.existsSync(p)),
 scriptFileReferenceNote:'No File ... .sqf, line entries were found. Config expression errors are still present; this is not proof of error-free gameplay.'};
const output=path.join(root,'dist/australia2038/session-audit-20261104.json');
fs.writeFileSync(output,JSON.stringify(report,null,2));
console.log(JSON.stringify({output,counts:Object.fromEntries(Object.entries(groups).map(([k,v])=>[k,v.count])),roleplayMessages:rp.length,missingSelectedMods:report.missingSelectedMods}));
