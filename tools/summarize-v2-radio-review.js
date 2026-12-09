'use strict';
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..'),out=path.join(root,'dist/australia2038');
const launch=JSON.parse(fs.readFileSync(path.join(out,'review-latest.json'),'utf8'));
const rpt=fs.readdirSync(launch.profile).find(x=>x.endsWith('.rpt'));
if(!rpt)throw Error('No review RPT');
const file=path.join(launch.profile,rpt),lines=fs.readFileSync(file,'utf8').split(/\r?\n/);
const checks=lines.filter(x=>x.includes('[A38][RADIOQA]'));
const errors=lines.filter(x=>/Error in expression|File .*\.sqf.*line|Attempt to override final function/.test(x));
const complete=checks.some(x=>x.includes(' DONE'));
const passed=checks.filter(x=>x.includes(' PASS ')).length;
const failed=checks.filter(x=>x.includes(' FAIL ')||x.includes(' any '));
const result={rpt:file,mods:launch.mods.length,complete,passed,failed,scriptErrors:errors,checks,
 isolation:'QA core replaces only fn_send and fn_rpExec before PBO compilation; no INIDBI2 or model requests.'};
fs.writeFileSync(path.join(out,'radio-review-result.json'),JSON.stringify(result,null,2));
console.log(JSON.stringify({rpt:file,complete,passed,failed,scriptErrors:errors}));
if(!complete||passed!==10||failed.length||errors.length)process.exitCode=1;
