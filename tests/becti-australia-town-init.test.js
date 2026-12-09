'use strict';
const {test,after}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');

const root=path.resolve(__dirname,'..');
const temp=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-town-init-')));
const output=require('../tools/build-becti-operation').build(require('../control-center/becti').defaults('Australia'),path.join(temp,'operation')).output;
const mission=fs.readFileSync(path.join(output,'mission.sqm'),'utf8');
const locations=fs.readFileSync(path.join(output,'Common/Init/Init_Locations.sqf'),'utf8');
const location=fs.readFileSync(path.join(output,'Common/Init/Init_Location.sqf'),'utf8');
const persistenceLoad=fs.readFileSync(path.join(output,'Addons/Strat_mode/Functions/PERS_Load.sqf'),'utf8');
const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8');
after(()=>{assert(path.basename(temp).startsWith('wa-becti-town-init-')&&path.dirname(temp)===fs.realpathSync.native(os.tmpdir()));fs.rmSync(temp,{recursive:true,force:true});});

test('Australia authors towns inside the mission-wide CENTER_POS bounds',()=>{
 const marker=mission.match(/position\s*\[\]\s*=\s*\{([\d.-]+),0,([\d.-]+)\};name="CENTER_POS";[^}]*a=([\d.-]+);b=([\d.-]+);/);
 assert(marker,'CENTER_POS marker with explicit bounds exists');
 const [,cx,cz,rx,rz]=marker.map(Number),towns=[...mission.matchAll(/position\s*\[\]\s*=\s*\{([\d.-]+),0,([\d.-]+)\};\};name="Town\d+";/g)];
 assert(towns.length>0,'mission authors at least one Town logic object');
 const inside=towns.filter(([,x,z])=>{const dx=Number(x)-cx,dz=Number(z)-cz;return (dx*dx)/(rx*rx)+(dz*dz)/(rz*rz)<1;});
 assert.equal(inside.length,towns.length,'all authored towns remain inside the intended marker bounds');
});

test('BECTI town initialization uses map-plane filtering and cannot pass empty',()=>{
 assert.match(locations,/distance2D\s+_CENTER_POS/);
 assert.match(locations,/count CTI_Towns==0\}\) exitWith \{diag_log .*ASSERT.*FAIL/s);
 assert.match(locations,/before center filter count=%1 center=%2 radius=%3/);
 assert.match(locations,/after center filter count=%1/);
 assert.match(builder,/distance2D _CENTER_POS/);
 assert.match(builder,/count CTI_Towns==0/);
});

test('town enumerator and per-town initializer use the same 2D bounds rule',()=>{
 assert.match(locations,/distance2D\s+_CENTER_POS/);
 assert.match(location,/distance2D\s+_CENTER_POS/);
 assert.doesNotMatch(location,/\(_town distance _CENTER_POS\)/);
 assert.match(builder,/Init_Location\.sqf[\s\S]{0,180}distance2D _CENTER_POS/);
});

test('persistent town ownership restores state without replaying capture rewards',()=>{
 assert.match(persistenceLoad,/cti_town_lastSideID/);
 assert.match(persistenceLoad,/cti_town_sideID/);
 assert.match(persistenceLoad,/CTI_Net/);
 assert.match(persistenceLoad,/setFlagTexture/);
 assert.doesNotMatch(persistenceLoad,/call CTI_SE_FNC_OnTownCaptured/);
 assert.match(builder,/Restore saved ownership as state, not as a gameplay capture event/);
});

test('town capture audit fixture initializes native neighbor metadata before registering its synthetic town',()=>{
 const fixture=fs.readFileSync(path.join(root,'tools/becti-assets/audit-town-capture.sqf'),'utf8');
 assert.match(fixture,/setVariable \["CTI_Neigh",\[\],true\];[\s\S]*?CTI_Towns pushBack _town/,
  'the synthetic logic town has the metadata native Map_Setup normally assigns');
 assert.doesNotMatch(builder,/SM_Allow_Capture\.sqf[\s\S]{0,700}private _neigh=if/,
  'the generator does not patch production capture code for a fixture-only issue');
});
