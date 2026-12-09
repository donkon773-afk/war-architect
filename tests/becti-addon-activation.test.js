'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');

test('BECTI preInit activates Zeus addons asynchronously so mission dependencies remain active in MP',()=>{
 const prepare=fs.readFileSync('tools/becti-assets/zeus-prepare.sqf','utf8');
 const builder=fs.readFileSync('tools/build-becti-operation.js','utf8');
 assert.match(builder,/\['zeusPrepare','bectiBuyerControl'\]\.includes\(f\)\?'preInit=1;'/,'the Zeus helper is a preInit config function');
 assert.match(prepare,/\[\+WA_BECTI_curatorAddons\]\s*spawn\s*\{\s*params \["_addons"\];\s*activateAddons _addons;\s*\};/,'activateAddons must run through a spawned script rather than the preInit call stack');
 assert.doesNotMatch(prepare,/\n\s*activateAddons WA_BECTI_curatorAddons\s*;/,'synchronous preInit activation can replace the mission.sqm dependency set');
});
