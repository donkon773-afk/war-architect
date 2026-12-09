'use strict';

const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const os=require('node:os');
const {EventEmitter}=require('node:events');
const {PassThrough}=require('node:stream');
const {privateEnv,runAntigravity}=require('../bridge/becti-antigravity');

test('Antigravity gets only the BECTI text prompt in sandboxed plan mode',async()=>{
 const child=new EventEmitter();child.stdout=new PassThrough();child.stderr=new PassThrough();child.exitCode=null;child.pid=1;child.kill=()=>true;
 let args,options,work;
 const spawn=(cli,a,o)=>{args=a;options=o;work=o.cwd;setImmediate(()=>{child.stdout.end('{"version":2,"summary":"ok","directives":[]}');child.stderr.end();child.exitCode=0;child.emit('close',0,null);});return child;};
 const env={PATH:'C:\\bin',APPDATA:'C:\\Users\\Test\\AppData\\Roaming',OPENAI_API_KEY:'must-not-pass',HOME:'must-not-pass'};
 const result=await runAntigravity({cli:'agy.exe',model:'gemini-3.8-flash-low',effort:'low',prompt:'BECTI test prompt',timeoutMs:5000,spawn,env});
 assert.equal(result,'{"version":2,"summary":"ok","directives":[]}');
 assert.deepEqual(args.slice(0,9),['--output-format','text','--mode','plan','--sandbox','--disable-slash-commands','--model','gemini-3.8-flash-low','--effort']);
 assert.ok(args.some(a=>a==='--print=BECTI test prompt'));
 assert.ok(work.startsWith(path.join(os.tmpdir(),'wa-nero-agy-')));
 assert.notEqual(work,path.resolve('.'));
 assert.equal(options.env.OPENAI_API_KEY,undefined);
 assert.equal(options.env.HOME,undefined);
 assert.equal(options.env.APPDATA,env.APPDATA);
 assert.equal(fs.existsSync(work),false,'temporary workspace is removed after completion');
});

test('Antigravity omits effort for models that do not support that flag',async()=>{
 const child=new EventEmitter();child.stdout=new PassThrough();child.stderr=new PassThrough();child.exitCode=null;child.pid=1;child.kill=()=>true;
 let args;
 const spawn=(cli,a)=>{args=a;setImmediate(()=>{child.stdout.end('{"version":2,"summary":"ok","directives":[]}');child.stderr.end();child.exitCode=0;child.emit('close',0,null);});return child;};
 await runAntigravity({cli:'agy.exe',model:'claude-sonnet-4-6',prompt:'BECTI test prompt',timeoutMs:5000,spawn,env:{PATH:'C:\\bin',APPDATA:'C:\\Users\\Test\\AppData\\Roaming'}});
 assert.ok(!args.includes('--effort'));
});

test('Antigravity rejects an empty prompt or malformed model identifier',async()=>{
 await assert.rejects(runAntigravity({cli:'agy.exe',model:'gemini-3.8-flash-low',prompt:' '}),/prompt is empty/);
 await assert.rejects(runAntigravity({cli:'agy.exe',model:'gemini/flash',prompt:'x'}),/Invalid Antigravity model/);
});

test('Antigravity child environment excludes API secrets and unrelated credentials',()=>{
 const env=privateEnv({PATH:'p',APPDATA:'a',LOCALAPPDATA:'l',USERPROFILE:'u',ANTHROPIC_API_KEY:'secret',OPENAI_API_KEY:'secret',GOOGLE_API_KEY:'secret'});
 assert.deepEqual(env,{PATH:'p',APPDATA:'a',LOCALAPPDATA:'l',USERPROFILE:'u'});
});
