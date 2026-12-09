'use strict';
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..'),folder=process.argv[2];if(!folder)throw Error('Private output required');
fs.mkdirSync(folder,{recursive:true});
const files=['288e099c-1592-45d1-85c6-dc7b56ebb9f4','1dbfefe0-ec24-445d-8d01-3d75872faef0','07f35823-ac4e-45e4-9222-01be37dd35e0'];
const built=[];
for(const id of files){
 const d=JSON.parse(fs.readFileSync(path.join(root,'control-center/data/operations',id+'.json'),'utf8')).design;
 d.title='Private audit '+d.type;if(d.type==='airBattle')d.scoreTarget=4;d.playerRole='observer';d.playerSlots=1;d.pilotSlots=1;d.persistence=false;d.campaignKey='c141c091-5831-4dbb-ae99-101900000002';
 for(const s of d.sides){s.active=2;s.reserve=2;if(s.groupSize)s.groupSize=5;}
 if(d.type==='frontlineCampaign'){d.devMode={physicalDrop:true,independentCrew:true,radarNetwork:true,flamingoProfile:true,coordinatedAI:true,realisticMissiles:true,patriotBMD:true};const layout=require('../control-center/campaign-presets').layout(require('../control-center/scenario-design').world(d.world));d.sectors=layout.sectors;d.links=layout.links;d.sides=d.sides.map((s,i)=>({...s,base:layout.bases[i]}));}
 const name=(process.argv.includes('--verified')?'WA_Smoke_Verified_':'WA_Smoke_Final_')+d.type+'.australia',out=path.join(folder,name);
 const result=require('./build-operation').build(d,out);
 require('./validate-operation').validate(out);
 fs.copyFileSync(path.join(__dirname,'scenario-smoke.sqf'),path.join(out,'auditSmoke.sqf'));
 fs.appendFileSync(path.join(out,'initServer.sqf'),'\n[] execVM "auditSmoke.sqf";\n');
 built.push({name,result});
}
const original=fs.readFileSync(path.join(process.env.LOCALAPPDATA,'Temp/WA-BECTI-combined-20261017/mods.txt'),'utf8').trim();
const mods=original.slice(6,-1).split(';').filter(p=>!['strategic-candidates','air-defense-candidates','missile-profile-candidates'].some(k=>p.includes(k)));
const artifacts=built.find(b=>b.result.addonArtifacts)?.result.addonArtifacts||[];mods.push(...artifacts.map(a=>a.mod));
for(const a of artifacts)if(!fs.existsSync(a.pbo))throw Error('Smoke addon must be prepared first: '+a.pbo);
fs.writeFileSync(path.join(folder,'mods.txt'),'-mod="'+mods.join(';')+'"');
fs.writeFileSync(path.join(folder,'server.cfg'),'hostname="WA scenario smoke";password="private-audit";persistent=1;BattlEye=0;verifySignatures=0;steamQueryPort=24363;class Missions {'+built.map((r,i)=>'class Test'+i+' {template="'+r.name+'";difficulty="Regular";};').join('')+'};');
fs.writeFileSync(path.join(folder,'builds.json'),JSON.stringify(built,null,2));
console.log(JSON.stringify(built.map(b=>({name:b.name,type:b.result.title}))));
