'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {EventEmitter}=require('node:events');
const {launch}=require('../control-center/operation-build');

function fixture(){
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'nero-launch-timeout-'));
 const output=path.join(dir,'mission');fs.mkdirSync(output);
 fs.writeFileSync(path.join(output,'operation.json'),JSON.stringify({type:'warlords'}));
 return {dir,artifact:{output,extraMods:[],addonArtifacts:[],world:'Australia',title:'Timeout fixture',warnings:[]},dependencies:{verifyArtifact:()=>[],writeRequest:()=>{},requestPath:path.join(dir,'request.json'),logPath:path.join(dir,'launch.log')}};
}

test('operation launcher kills its PowerShell child when the launch deadline expires',async()=>{
 const f=fixture();let kills=0,spawns=0;
 try{
  const spawn=()=>{spawns++;const child=new EventEmitter();child.kill=()=>{kills++;setImmediate(()=>child.emit('exit',null,'SIGTERM'));return true;};return child;};
  await assert.rejects(launch(f.artifact,{...f.dependencies,spawn,timeoutMs:10}),/did not confirm|не подтвердился за 1 секунд/i);
  assert.equal(spawns,1);assert.equal(kills,1);
 }finally{fs.rmSync(f.dir,{recursive:true,force:true});}
});

test('operation launcher still resolves after a successful child exit',async()=>{
 const f=fixture();
 try{
  const spawn=()=>{const child=new EventEmitter();child.kill=()=>{throw Error('successful launch must not be killed');};setImmediate(()=>child.emit('exit',0));return child;};
  const result=await launch(f.artifact,{...f.dependencies,spawn,timeoutMs:1000});
  assert.equal(result.launched,true);
  assert.match(result.message,/Arma запущена/);
 }finally{fs.rmSync(f.dir,{recursive:true,force:true});}
});
