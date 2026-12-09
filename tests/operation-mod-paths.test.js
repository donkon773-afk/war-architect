'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {identity,launchPaths}=require('../control-center/mod-paths');
function clean(dir,prefix){
 const resolved=fs.realpathSync.native(dir),parent=fs.realpathSync.native(os.tmpdir());
 assert.equal(path.dirname(resolved),parent);assert(path.basename(resolved).startsWith(prefix));
 fs.rmSync(resolved,{recursive:true,force:true});
}

test('Workshop aliases use the same identity and retain an installed launch path',()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'nero-mod-paths-'));
 try{
  const target=path.join(dir,'3203941036'),alias=path.join(dir,'@120-PM-43');
  fs.mkdirSync(target);fs.symlinkSync(target,alias,'junction');
  assert.equal(identity(alias),identity(target));
  assert.deepEqual(launchPaths([target,alias,target+path.sep],[{path:alias}]),[alias]);
  assert.deepEqual(launchPaths([alias,target]),[alias]);
 }finally{clean(dir,'nero-mod-paths-');}
});

test('a different physical mod is never hidden by identity normalization',()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'nero-mod-distinct-'));
 try{
  const a=path.join(dir,'a'),b=path.join(dir,'b');fs.mkdirSync(a);fs.mkdirSync(b);
  assert.notEqual(identity(a),identity(b));assert.deepEqual(launchPaths([a,b,a]),[a,b]);
 }finally{clean(dir,'nero-mod-distinct-');}
});

test('required mods accept Workshop targets but still reject an actually missing ACE',()=>{
 const required=require('../control-center/operation-required-mods'),dir=fs.mkdtempSync(path.join(os.tmpdir(),'nero-required-paths-'));
 try{
  fs.writeFileSync(path.join(dir,'operation.json'),JSON.stringify({type:'airBattle'}));
  const rows=required.resolve({type:'airBattle'}),artifact={output:dir,extraMods:rows.map(r=>fs.realpathSync.native(r.id)),addonArtifacts:[]};
  assert.equal(required.verifyArtifact(artifact).length,2);
  artifact.extraMods=rows.filter(r=>r.key!=='ace').map(r=>fs.realpathSync.native(r.id));
  assert.throws(()=>required.verifyArtifact(artifact),/обязательный мод ACE/);
 }finally{clean(dir,'nero-required-paths-');}
});

test('a fresh build updates mod planning for an already loaded Operations server',()=>{
 const ops=require('../control-center/operations'),validate=ops.validate,stale=()=>['stale-plan'];ops.modPaths=stale;
 delete require.cache[require.resolve('../tools/build-operation')];require('../tools/build-operation');
 assert.notEqual(ops.modPaths,stale);assert.equal(ops.validate,validate);
 const design=ops.defaults(),rows=require('../control-center/operation-required-mods').resolve(design),paths=ops.modPaths(design);
 for(const row of rows)assert(paths.includes(row.id),row.label);
 assert.equal(new Set(paths.map(identity)).size,paths.length);
});
