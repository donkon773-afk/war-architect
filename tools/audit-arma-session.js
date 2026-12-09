'use strict';
const fs=require('node:fs'),path=require('node:path');
function audit(file){
 const lines=fs.readFileSync(file,'utf8').split(/\r?\n/),groups=new Map(),missions=[],conflicts=[];
 const clean=s=>s.replace(/^\s*\d{1,2}:\d{2}:\d{2}\s*/,'').trim();
 const add=(kind,message,i,context)=>{const key=kind+'|'+message;let g=groups.get(key);if(!g){g={kind,message,count:0,firstLine:i+1,lastLine:i+1,context};groups.set(key,g);}g.count++;g.lastLine=i+1;};
 for(let i=0;i<lines.length;i++){
  const s=clean(lines[i]);
  if(/Conflicting addon /.test(s)){conflicts.push({line:i+1,message:s});continue;}
  if(/Starting mission|Mission (?:read|file)|Mission world|Mission directory|\[WarArchitect BECTI\]|\[WA AUDIT\]|\[WA SCENARIO\]/i.test(s))missions.push({line:i+1,message:s});
  if(/Error in expression/.test(s)){
   const context=lines.slice(Math.max(0,i-1),Math.min(lines.length,i+15)).map(clean),detail=context.find(l=>/^Error (?!in expression|position)/.test(l))||s,source=context.find(l=>/^File /.test(l))||'';
   add('sqf',detail+' '+source,i,context);continue;
  }
  if(/Warning Message:|Script .* not found|No entry |Cannot (?:load|create)|Undefined (?:base class|variable)|Missing ';'|ErrorMessage:|Bad vehicle type|is not a value|Unable to (?:load|create)/i.test(s))add('engine',s,i,lines.slice(Math.max(0,i-1),i+3).map(clean));
 }
 return {source:path.resolve(file),bytes:fs.statSync(file).size,lineCount:lines.length,missions,conflicts,issues:[...groups.values()].sort((a,b)=>((a.kind==='sqf'?0:1)-(b.kind==='sqf'?0:1))||b.count-a.count)};
}
if(require.main===module){const [file,out]=process.argv.slice(2);if(!file)throw Error('RPT path required');const result=audit(file);if(out){fs.mkdirSync(path.dirname(path.resolve(out)),{recursive:true});fs.writeFileSync(out,JSON.stringify(result,null,2));}console.log(JSON.stringify({source:result.source,lines:result.lineCount,conflictingAddons:result.conflicts.length,missionEvents:result.missions.slice(-12),issues:result.issues.slice(0,35).map(({kind,message,count,firstLine})=>({kind,message,count,firstLine}))},null,2));}
module.exports={audit};
