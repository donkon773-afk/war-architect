'use strict';
/* 09.12.2026 diagnostics: why a terrain's satellite layers cannot be georeferenced. Read-only. */
const fs=require('node:fs'),{bundle,rawEntry}=require('./extract-map-background'),{decodeRap}=require('./read-world-config');
const world=require('../control-center/scenario-design').world(process.argv[2]);
const {wrp,records}=bundle(world,true);
const tiles=records.filter(e=>/\/s_\d+_\d+_lco\.paa$/i.test(e.virtual)),rv=records.filter(e=>/\.rvmat$/i.test(e.virtual));
console.log('wrp',wrp.virtual,'packing',wrp.packing,'tiles',tiles.length,'rvmat',rv.length);
console.log('tile samples',tiles.slice(0,3).map(e=>e.virtual));
const pm=rv.filter(e=>/\/p_\d+-\d+(?:_[A-Za-z0-9_]+)?\.rvmat$/i.test(e.virtual));console.log('p_ rvmats',pm.length,pm.slice(0,3).map(e=>e.virtual));
const other=rv.filter(e=>!pm.includes(e)).slice(0,5).map(e=>e.virtual);console.log('other rvmat samples',other);
let refs=null;if(wrp.packing===0){const fd=fs.openSync(wrp.pbo,'r');const b=Buffer.alloc(Math.min(wrp.size,64*1024*1024));fs.readSync(fd,b,0,b.length,wrp.offset);fs.closeSync(fd);refs=[...new Set([...b.toString('latin1').matchAll(/[a-zA-Z0-9_.\\/-]+\.rvmat/gi)].map(m=>m[0]))];console.log('wrp refs',refs.length,refs.slice(0,5));}
for(const e of pm.slice(0,2)){try{const fd=fs.openSync(e.pbo,'r');const cfg=decodeRap(rawEntry(fd,e));fs.closeSync(fd);console.log(e.virtual,JSON.stringify(cfg.classes.Stage0?.values),JSON.stringify(cfg.classes['TexGen'+cfg.classes.Stage0?.values?.texGen]?.classes?.uvTransform?.values));}catch(err){console.log('rvmat err',e.virtual,err.message)}}
