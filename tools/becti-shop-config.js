'use strict';
const equipment=require('../control-center/campaign-equipment');
const q=s=>'"'+String(s||'').replaceAll('"','""')+'"';
function config(d){
 const vehicles=new Map(equipment.catalog().map(r=>[r.class,r])),gear=new Map(equipment.gearCatalog().map(r=>[r.class.toLowerCase(),r]));
 return 'class CfgWarArchitectShop {'+d.sides.map(a=>{
  const infantryPrice=Math.max(5,Math.ceil(d.reinforcementCost/a.groupSize));
  const crew=a.classes.find(c=>/crew/i.test(c))||a.classes[0],pilot=a.classes.find(c=>/pilot/i.test(c))||crew;
  const rows=[...a.classes.map(c=>({class:c,table:'CfgVehicles',kind:'INFANTRY',department:'FORCES',category:'INFANTRY',uiCategory:'INFANTRY',categoryLabel:'Пехота',label:equipment.infantryCatalog().find(r=>r.class===c)?.label,price:infantryPrice})),...a.shop.filter(r=>vehicles.get(r.class)?.buildMenu!=='DEFENSE').map(r=>{const c=vehicles.get(r.class);return {...r,...Object.fromEntries(['label','category','uiCategory','categoryLabel','mod'].map(k=>[k,c[k]])),table:'CfgVehicles',kind:'VEHICLE',department:'FORCES',aiRole:equipment.aiRole(c)};}),...a.gear.map(r=>{const c=gear.get(r.class.toLowerCase());return {...r,table:r.kind==='MAGAZINE'?'CfgMagazines':r.kind==='BACKPACK'?'CfgVehicles':r.kind==='GLASSES'?'CfgGlasses':'CfgWeapons',department:'GEAR',label:c?.label,category:c?.category||'GEAR',uiCategory:c?.uiCategory||r.kind,categoryLabel:c?.categoryLabel||r.kind,mod:c?.mod};})];
  return `class ${a.side} {crewClass=${q(crew)};pilotClass=${q(pilot)};crewPrice=${infantryPrice};class Rows {`+rows.map((r,i)=>`class Item${i} {`+['className','table','kind','department','label','category','uiCategory','categoryLabel','aiRole','mod'].map(k=>k+'='+q(k==='className'?r.class:r[k])+';').join('')+`price=${r.price};};`).join('')+'};};';
 }).join('')+'};\n';
}
module.exports={config};
