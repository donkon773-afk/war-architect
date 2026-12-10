'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const equipment=require('../control-center/campaign-equipment'),taxonomy=require('../control-center/equipment-taxonomy');
const doctrine=require('../tools/becti-doctrine-config');

test('Taru cargo pods remain reusable logistics goods but never enter Motorized squads',()=>{
 const catalog=new Map(equipment.catalog().map(a=>[a.class,a]));
 const pods=[...catalog.values()].filter(a=>/Land_Pod_Heli_Transport_04_|Taru_.*_Pod_/i.test(a.class));
 assert(pods.length>0);
 for(const pod of pods){assert.equal(pod.category,'CARGO',pod.class);assert.equal(pod.buildMenu,'',pod.class);}
 const classes=['O_OChinaD_Taru_Ammo_Pod_01','O_OChinaD_Taru_Fuel_Pod_01','O_OChinaD_Taru_Repair_Pod_01','O_MRAP_02_F'];
 const shop=equipment.validateRows(classes.map(c=>({class:c,price:70})),'EAST');
 const roles=doctrine.roles({classes:[],shop},catalog),motorized=roles.find(r=>r[0]==='Motorized');
 assert.deepEqual(motorized[1],[['O_MRAP_02_F',1]]);
 assert.equal(catalog.get('CUP_O_Igla_AA_pod_RU').category,'AAA','weapon pods remain air defense');
 const config=require('../tools/validate-mission').parseConfig(require('../tools/becti-shop-config').config({reinforcementCost:100, sides:[{side:'EAST',classes:[],groupSize:8,shop,gear:[]}]}));
 const rows=Object.values(config.classes.CfgWarArchitectShop.classes.EAST.classes.Rows.classes).map(r=>r.values);
 assert.equal(rows.length,classes.length);assert(rows.filter(r=>r.category==='CARGO').length===3);
});

test('HQ-6A variants use the anti-air pool and SAM shop category',()=>{
 const catalog=new Map(equipment.catalog().map(a=>[a.class,a])),rows=[...catalog.values()].filter(a=>/hq.?6a/i.test(a.class));
 assert(rows.length>0);
 for(const row of rows){assert.equal(row.category,'SAM',row.class);assert.equal(row.uiCategory,'SAM',row.class);}
 assert.equal(taxonomy.vehicle({class:'HQ6A',kind:'CAR'}).category,'SAM');
 const roles=doctrine.roles({classes:[],shop:rows.map(a=>({class:a.class,price:a.price}))},catalog);
 assert(!roles.some(r=>r[0]==='Motorized'));
 assert.deepEqual(roles.find(r=>r[0]==='AntiAir')[1].map(r=>r[0]),rows.map(r=>r.class));
});
