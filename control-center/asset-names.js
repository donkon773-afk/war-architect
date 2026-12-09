"use strict";
const fs=require('node:fs'),path=require('node:path');
let cache,stamp;
function names(){const file=path.join(__dirname,'../dist/asset-names.json');if(!fs.existsSync(file))return {};const now=fs.statSync(file).mtimeMs;if(now!==stamp){stamp=now;cache=JSON.parse(fs.readFileSync(file,'utf8')).strings;}return cache;}
// Windows-1252 characters at 0x80-0x9F (undefined positions as spaces): reverses UTF-8 that was read as cp1252
const CP1252='€ ‚ƒ„…†‡ˆ‰Š‹Œ Ž  ‘’“”•–—˜™š›œ žŸ';
function demojibake(value){
 if(!/[ÐÑ][\u0080-¿Œ-™]/.test(value))return value;
 const bytes=[...value].map(ch=>{const c=ch.charCodeAt(0);if(c<256)return c;const i=CP1252.indexOf(ch);return i>=0&&ch!==' '?0x80+i:-1;});
 if(bytes.includes(-1))return value;
 const fixed=Buffer.from(bytes).toString('utf8');
 return fixed.includes('�')?value:fixed;
}
function humanize(id){
 return String(id).replace(/^(?:UK3CB|CUP|RHSUSF|RHS|OFP|TT|JS_JC|HAFM|JCA|TBD|ACE|POOK|MBAF|TRF|CFP|VME|LZB)_/i,'').replace(/^(?:BAF|B|O|I)_/i,'').replace(/^(?:B|O|I|G)_/i,'').replace(/_/g,' ').replace(/\bLogistics\b/gi,'грузовой').replace(/\bPassenger\b/gi,'пассажирский').replace(/\s+/g,' ').trim();
}
function label(asset,override){
 if(override)return override.replace(/\s*\((?:HAFM|TT)\)/g,'').trim();
 let value=asset.label||'';
 if(value.startsWith('$'))value=names()[value.slice(1).toLowerCase()]||'';
 if(!value||value===asset.class||value.startsWith('$'))value=humanize(asset.class);
 // double-encoded UTF-8 from some configs (CUP AGS magazines: "ÐžÐ¤Ð¡" = "ОФС")
 value=demojibake(value);
 return value.replace(/<[^>]*>/g,'').replace(/_/g,' ').replace(/\s+/g,' ').trim();
}
module.exports={label,humanize,demojibake};
