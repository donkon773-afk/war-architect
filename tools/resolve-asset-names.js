"use strict";
const fs=require('node:fs'),path=require('node:path'),{readEntry,indexEntries}=require('./read-pbo-entry');
const root=path.resolve(__dirname,'..');
function text(s){return s.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g,'$1').replace(/<[^>]*>/g,'').replace(/&#x([\da-f]+);/gi,(_,n)=>String.fromCodePoint(parseInt(n,16))).replace(/&#(\d+);/g,(_,n)=>String.fromCodePoint(+n)).replace(/&quot;/g,'"').replace(/&apos;/g,"'").replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&amp;/g,'&').replace(/\s+/g,' ').trim();}
function csvRow(line){const out=[];let cur="",q=false;for(let i=0;i<line.length;i++){const c=line[i];if(q){if(c==='"'){if(line[i+1]==='"'){cur+=c;i++;}else q=false;}else cur+=c;}else if(c==='"')q=true;else if(c===","){out.push(cur);cur="";}else cur+=c;}out.push(cur);return out.map(x=>x.trim());}
function scan(){
 const catalog=JSON.parse(fs.readFileSync(path.join(root,'dist/mod-assets.json'),'utf8')),strings={};let tables=0;
 const game=JSON.parse(fs.readFileSync(path.join(root,'tools/warlords-launch.json'),'utf8').replace(/^\uFEFF/,'')).armaRoot;
 const dirs=['Dta','Addons',...['Curator','Heli','Kart','Mark','Jets','Argo','Orange','Tacops','Tank','Enoch','AoW','Expansion'].map(n=>n+'/addons')].map(n=>path.join(game,n)).concat(catalog.mods.map(m=>path.join(m.path,'addons')));
 for(const dir of dirs){if(!fs.existsSync(dir))continue;for(const f of fs.readdirSync(dir).filter(f=>/\.pbo$/i.test(f))){
  let xml;try{const file=path.join(dir,f);const entries=indexEntries(file);for(const e of entries.filter(e=>/(^|[\\/])stringtable\.bin$/i.test(e.name))){try{Object.assign(strings,require('./read-binary-stringtable').decode(readEntry(file,e.name)));tables++;}catch{}}xml=entries.filter(e=>/(^|[\\/])stringtable\.xml$/i.test(e.name)).map(e=>readEntry(file,e.name).toString('utf8')).join('\n');}catch{continue;}
  // 02.11.2026: stringtable.csv (Pook packs): "LANGUAGE","English","Russian",… header, one key per row
  try{const file=path.join(dir,f);for(const e of indexEntries(file).filter(e=>/(^|[\\/])stringtable\.csv$/i.test(e.name))){const rows=readEntry(file,e.name).toString("utf8").split(/\r?\n/).map(csvRow);const head=(rows.find(r=>/^language$/i.test(r[0]||""))||[]).map(h=>h.toLowerCase());const col=n=>head.indexOf(n);for(const r of rows){if(!r[0]||/^(language|comment)$/i.test(r[0]))continue;const v=[col("russian"),col("english"),col("original"),1].map(i=>i>0?r[i]:"").find(x=>x&&x.trim());if(v&&!v.startsWith("$"))strings[r[0].toLowerCase()]=text(v);}tables++;}}catch{}
  tables++;for(const key of xml.matchAll(/<Key\b[^>]*\bID\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)<\/Key>/gi)){
   const body=key[2],value=body.match(/<Russian\b[^>]*>([\s\S]*?)<\/Russian>/i)?.[1]||body.match(/<English\b[^>]*>([\s\S]*?)<\/English>/i)?.[1]||body.match(/<Original\b[^>]*>([\s\S]*?)<\/Original>/i)?.[1];
   if(value&&text(value)&&!text(value).startsWith('$'))strings[key[1].toLowerCase()]=text(value);
  }
 }}
 const result={scannedAt:new Date().toISOString(),tables,strings};fs.writeFileSync(path.join(root,'dist/asset-names.json'),JSON.stringify(result,null,2));console.log(JSON.stringify({tables,strings:Object.keys(strings).length}));return result;
}
if(require.main===module)scan();module.exports={scan,text};
