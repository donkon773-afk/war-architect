const test=require('node:test'),assert=require('node:assert/strict');
const {parseReport}=require('../tools/run-acw-qa');
test('a succeeding QA log after an external engine error does not change error ownership',()=>{
 const r=parseReport('10:13:19 Error in expression <positionZ>\n10:13:19 Error Undefined variable in expression: positionz\n10:13:19 Error during compilation of bin\\config.bin/CfgCloudlets/MissileFire.position\n10:13:20 "[ACW][QA] PASS AIRDEF_AI_AAM_FIRE"');
 assert.equal(r.ownErrors.length,0);assert.equal(r.externalErrors.length,1);
});
test('actual mission errors remain failures even beside a successful QA line',()=>{
 const r=parseReport('10:13:19 Error in expression <ACW_unknown>\n10:13:19 Error Undefined variable in expression: acw_unknown\n10:13:19 File mpmissions\\__cur_mp.australia\\acw\\war\\fn_airWeapons.sqf, line 1\n10:13:20 "[ACW][QA] PASS AIRDEF_AI_AAM_FIRE"');
 assert.equal(r.ownErrors.length,1);
});
