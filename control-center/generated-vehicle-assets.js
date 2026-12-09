'use strict';
// Generated variants inherit installed physical vehicles; their source mods
// still participate in normal dependency resolution.
function assets(installed){
 const rows=[],find=id=>installed.find(r=>r.class.toLowerCase()===id.toLowerCase());
 const mig=find('pook_MIG31_OPFOR');if(mig)rows.push({...mig,class:'WA_MiG31K_OPFOR',label:'МиГ-31К · Х-47М2 (адаптация War Architect)',generatedAddon:'WarArchitectMiG31K'});
 const himars=find('rhsusf_M142_usmc_WD');if(himars)for(const [suffix,label]of [['M39','M142 HIMARS · ATACMS M39'],['M39A1','M142 HIMARS · ATACMS M39A1']])rows.push({...himars,class:'WA_M142_ATACMS_'+suffix,label,generatedAddon:'NeroMissileProfiles'});
 return rows;
}
module.exports={assets};
