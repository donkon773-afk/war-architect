'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const root=require('node:path').resolve(__dirname,'..');

test('air missile diagnostics separate missing physical source from failed ordered launch',()=>{
 const strategic=fs.readFileSync(`${root}/tools/becti-assets/strategic.sqf`,'utf8');
 assert.match(strategic,/private _choice=\[\];private _profileRounds=0/);
 assert.match(strategic,/if \(_rounds>0 && \{isClass _cfg \|\| \{_ammo=="Flamingo_CruiseMissile"\}\}\) then \{_profileRounds=_profileRounds\+_rounds;\}/);
 assert.match(strategic,/\[WA BECTI STRIKE\] NO_SOURCE[\s\S]{0,220}loadedProfiles=%3/);
 assert.match(strategic,/\[WA BECTI STRIKE\] NO_LAUNCH/);
 assert.match(strategic,/\[WA BECTI STRIKE\] FIRED/);
 assert.match(strategic,/magazinesAllTurrets \[_v,true\]/);
 assert.match(strategic,/serverTime>\(_v getVariable \["WA_BECTI_noSourceLogAt",0\]\)/);
});

test('strike order does not count as fired and missile consumption remains engine-owned',()=>{
 const strategic=fs.readFileSync(`${root}/tools/becti-assets/strategic.sqf`,'utf8');
 assert.ok(strategic.includes('[WA BECTI STRIKE] ORDER') && strategic.includes('[WA BECTI STRIKE] FIRED'));
 assert.match(strategic,/WA_BECTI_strikeRequest",\[_sideIndex,_reported,_weapon,serverTime,_target\]/);
 assert.match(strategic,/setVariable \["WA_BECTI_strikeRequest",\[\]\]/);
 assert.match(strategic,/addEventHandler \["Fired"/);
 assert.match(strategic,/WA_BECTI_strikeFlights pushBack \[_p,_sideIndex\]/);
 assert.doesNotMatch(strategic,/removeMagazine|addMagazine|setAmmo/);
});

test('air target selection uses reported contacts and prioritizes nominated/AA threats',()=>{
 const air=fs.readFileSync(`${root}/tools/becti-assets/ai-air.sqf`,'utf8');
 assert.match(air,/_reports select/);
 assert.match(air,/NeroOP_fnc_bectiNeroNominated/);
 assert.match(air,/if \(_class in _aa\) then \{0\}/);
 assert.match(air,/WAIT_AA_SUPPRESSION/);
 assert.match(air,/NO_REPORTED_TARGET/);
 assert.doesNotMatch(air,/nearestEnemy|allUnits/);
});

test('aircraft service requires native source/range/funds and repairs stored pylons',()=>{
 const service=fs.readFileSync(`${root}/tools/becti-assets/ai-service.sqf`,'utf8');
 assert.match(service,/\[WA BECTI SERVICE\] NO_SOURCE/);
 assert.match(service,/\[WA BECTI SERVICE\] NO_FUNDS/);
 assert.match(service,/bectiServiceRange/);
 assert.match(service,/setPylonLoadout/);
 assert.match(service,/CTI_CO_FNC_RearmVehicle/);
 assert.match(service,/REARM_INEFFECTIVE/);
 assert.match(service,/if \(_refunded\) then \{\[_group,_side,_cost\] call CTI_CO_FNC_ChangeFunds;\};/,'an interrupted paid service refunds its charge when the BECTI account still exists');
 assert.match(service,/ABORT group=%1 class=%2 job=%3 alive=%4 range=%5 height=%6 refunded=%7 cost=%8/,'RPT records whether an aborted service charge was refunded');
});
