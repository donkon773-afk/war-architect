'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..');
const quote=value=>'"'+String(value).replaceAll('"','""').replace(/[\r\n]/g,' ')+'"';
function sourceKey(design,kind='operation'){
 let libraryId=null;
 if(kind==='operation'){
  const folder=path.join(__dirname,'data/operations'),matches=[];
  if(fs.existsSync(folder))for(const name of fs.readdirSync(folder).filter(n=>/^[a-f0-9-]{36}\.json$/.test(n))){
   let record;try{record=JSON.parse(fs.readFileSync(path.join(folder,name),'utf8'));}catch{continue;}
   const d=record.design;
   if(d&&d.type===design.type&&d.world===design.world&&d.title===design.title&&(!design.campaignKey||d.campaignKey===design.campaignKey))matches.push(record.id);
  }
  if(matches.length===1)libraryId=matches[0];
 }
 const value=libraryId?{kind,libraryId}:design.type==='warlords'&&!design.mode?{kind:'warlords',world:design.world.toLowerCase()}:{kind,design};
 return crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex');
}
function create(value,{kind='operation'}={}){
 const source={kind,key:sourceKey(value,kind),title:value.title||'',world:value.world,type:value.type||'warlords',campaignKey:value.campaignKey||null};
 const design=structuredClone(value),id=crypto.randomUUID(),createdAt=new Date().toISOString();
 if(typeof design.campaignKey==='string')design.campaignKey=crypto.randomUUID();
 return {design,metadata:{version:1,id,createdAt,startMode:'new',source}};
}
function stringSetting(text,key,value,{append=true}={}){
 const expression=new RegExp('\\b'+key+'\\s*=\\s*"(?:[^"\\r\\n]|"")*"\\s*;','g'),matches=[...text.matchAll(expression)];
 if(matches.length>1)throw Error('Неоднозначный параметр новой игры: '+key);
 const setting=key+'='+quote(value)+';';
 return matches.length?text.replace(expression,()=>setting):append?text+'\n'+setting+'\n':text;
}
function finish(result,session){
 const source=fs.realpathSync.native(result.output),allowed=['dist/operations','missions','control-center/data/runtime/new-games'].map(p=>path.resolve(root,p).toLowerCase()+path.sep);
 if(!allowed.some(base=>source.toLowerCase().startsWith(base))||fs.lstatSync(result.output).isSymbolicLink())throw Error('Папка новой игры вышла за пределы создаваемых миссий.');
 if(!/^[A-Za-z0-9_]+$/.test(result.name)||!/^[A-Za-z0-9_]+$/.test(result.world))throw Error('Некорректное имя создаваемой миссии.');
 const name=result.name+'_Run_'+session.metadata.id.replaceAll('-',''),output=path.resolve(path.dirname(source),name+'.'+result.world);
 if(path.dirname(output).toLowerCase()!==path.dirname(source).toLowerCase()||fs.existsSync(output))throw Error('Папка новой игры уже существует или имеет неверный путь.');
 // Both absolute paths have been checked; only this generated directory moves.
 fs.renameSync(source,output);
 const time=new Intl.DateTimeFormat('ru-RU',{timeZone:'Europe/Kiev',day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hour12:false}).format(new Date(session.metadata.createdAt));
 const title=(result.title||session.metadata.source.title||result.name)+' · новая игра '+time;
 const missionGroup=result.missionGroup||'WA_Run_'+session.metadata.id.replaceAll('-','');
 const description=path.join(output,'description.ext');let text=fs.readFileSync(description,'utf8');
 text=stringSetting(text,'missionGroup',missionGroup);const game=path.join(output,'Rsc/Game.hpp');if(fs.existsSync(game)){let included=fs.readFileSync(game,'utf8');included=stringSetting(included,'onLoadName',title);included=stringSetting(included,'briefingName',title);fs.writeFileSync(game,included);}else{text=stringSetting(text,'onLoadName',title);text=stringSetting(text,'briefingName',title);}fs.writeFileSync(description,text);
 const sqm=path.join(output,'mission.sqm');if(fs.existsSync(sqm)){let text=fs.readFileSync(sqm,'utf8');text=stringSetting(text,'sourceName',name);text=stringSetting(text,'briefingName',title,{append:false});fs.writeFileSync(sqm,text);}
 const metadata={...session.metadata,missionName:name,missionGroup};fs.writeFileSync(path.join(output,'war-architect-session.json'),JSON.stringify(metadata,null,2));
 return {...result,name,output,title,missionGroup,newGame:true,gameSession:metadata};
}
module.exports={create,finish,sourceKey};
