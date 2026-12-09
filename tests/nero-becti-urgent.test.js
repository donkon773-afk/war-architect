'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const root=path.resolve(__dirname,'..');
const T=require('../bridge/becti-tiers');
const O=require('../bridge/becti-opencode');
const P=require('../bridge/becti-protocol');
const {createBectiBridge,profileAttempts,complete}=require('../bridge/becti-server');
const {parseIniEntries}=require('../bridge/protocol');

const luna={baseUrl:'https://api.openai.com/v1',model:'gpt-6-luna',apiKey:'k',maxTokens:2048,timeoutMs:85000};
const qwen={baseUrl:'http://100.113.124.125:47832/v1',model:'iq3_s',apiKey:'none',maxTokens:1024,timeoutMs:90000};
const deepseek={provider:'opencode',model:'deepseek-v4.1-flash-free',timeoutMs:40000};
const glm={provider:'opencode',model:'glm-5.3-flash-free',timeoutMs:40000};
const config=extra=>({becti:{lm:luna,tiers:{strategic:{lm:{}},tactical:{lm:qwen},urgent:{lm:[deepseek,glm]},everySeconds:300,...extra}}});

const snapshot=(time,over={})=>{
 const s=['v',2,'side','WEST','time',600,'trigger',['INTERVAL'],'strategic',true,
  'towns',[['Town0','Base town','OWN',100,300,true,0,0],['Town1','Nur','ENEMY',200,2500,true,3,1]],
  'roles',['Infantry','Armored','AntiAir','AirCAS'],'squads',[['Infantry',4,3],['Armored',1,1],['AntiAir',0,0],['AirCAS',1,1]],
  'contacts',[['2:11','Tank','rhs_t72bb_tv',[6100,2200],12,0,-1,3,1800],['2:13','Man','rhs_msv_rifleman',[5000,2000],8,0,-1,1,5200]],
  'detection',[2,1,0,90],'losses',[['Man',2,5],['Car',0,0],['Tank',0,0],['Air',0,0],['Static',0,0]],'lossWindow',300,
  'assets',['ARTILLERY',2,36,'MISSILE',1,4,0,'OWNER','WA'],'directives',[]];
 for(const [k,v] of [['time',time],...Object.entries(over)]){const i=s.indexOf(k);if(i>=0)s[i+1]=v;else s.push(k,v);}
 return s;
};
const reply=(directives,summary='plan')=>JSON.stringify({version:2,summary,directives});
const row=(type,target,extra={})=>({type,target,weight:0,role:'',share:0,ttl:300,...extra});
function withTemp(prefix,body){
 const dir=fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(),prefix)));
 return Promise.resolve().then(()=>body(dir)).finally(()=>{assert(path.basename(dir).startsWith(prefix)&&path.dirname(dir)===fs.realpathSync.native(os.tmpdir()));fs.rmSync(dir,{recursive:true,force:true});});
}

test('urgent profile config is optional and defaults to losses, new threats and enemy near a town',()=>{
 assert.equal(T.tiersConfig({becti:{tiers:{strategic:{},tactical:{}}}}).urgent,null);
 const u=T.tiersConfig(config()).urgent;
 assert.deepEqual([u.triggers,u.alerts],[['HEAVY_LOSSES','NEW_THREAT'],['ENEMY_NEAR_TOWN']]);
 const custom=T.tiersConfig(config({urgent:{lm:deepseek,triggers:['TOWN_LOST'],alerts:[]}})).urgent;
 assert.deepEqual([custom.triggers,custom.alerts],[['TOWN_LOST'],[]]);
 assert.equal(T.tiersConfig(config({urgent:{}})).urgent,null,'an urgent block needs an lm');
 assert.deepEqual(T.lmList({lm:[deepseek,glm,7]}),[deepseek,glm]);assert.deepEqual(T.lmList({lm:qwen}),[qwen]);assert.deepEqual(T.lmList({}),[{}]);
});

test('routing: urgent triggers and alerts send tactical work to the fast profile; routine and strategic work keep their own',()=>{
 const tiers=T.tiersConfig(config());
 const pick=(task,reasons,alerts=[])=>T.chooseProfile({task,tiers,reasons,alerts});
 assert.equal(pick('tactical',['HEAVY_LOSSES']),'urgent');assert.equal(pick('tactical',['NEW_THREAT:Tank']),'urgent');
 assert.equal(pick('tactical',['INTERVAL'],['ENEMY_NEAR_TOWN contact=2:13 Man value=1 900 m from our nearest town']),'urgent');
 assert.equal(pick('tactical',['INTERVAL'],['HEAVY_LOSSES kind=Man lost=9']),'tactical');
 assert.equal(pick('tactical',['INTERVAL']),'tactical','a routine request goes to the slow profile');
 assert.equal(pick('strategic',['NEW_THREAT:Tank']),'strategic');assert.equal(pick('strategic',['TOWN_LOST:Nur']),'strategic');
 assert.equal(T.chooseProfile({task:'tactical',tiers:T.tiersConfig(config({urgent:null})),reasons:['HEAVY_LOSSES']}),'tactical','no urgent profile configured');
 assert.equal(T.chooseProfile({task:'tactical',tiers:null,reasons:['HEAVY_LOSSES']}),'tactical');
});

test('model chains: own list first, then the neighbours, de-duplicated, one model when fallback is off',()=>{
 const tiers=T.tiersConfig(config());
 const names=profile=>T.profileChain(tiers,profile).map(c=>c.tier+':'+c.lm.model);
 assert.deepEqual(names('urgent'),['urgent:deepseek-v4.1-flash-free','urgent:glm-5.3-flash-free','tactical:iq3_s']);
 assert.deepEqual(names('tactical'),['tactical:iq3_s','urgent:deepseek-v4.1-flash-free','urgent:glm-5.3-flash-free','strategic:undefined']);
 assert.deepEqual(names('strategic'),['strategic:undefined','tactical:iq3_s','urgent:deepseek-v4.1-flash-free','urgent:glm-5.3-flash-free']);
 assert.deepEqual(T.profileChain(T.tiersConfig(config({fallback:false})),'urgent').map(c=>c.lm.model),['deepseek-v4.1-flash-free']);
 const same=T.tiersConfig({becti:{tiers:{strategic:{lm:{model:'a'}},tactical:{lm:{model:'a'}}}}});
 assert.equal(T.profileChain(same,'strategic').length,1,'the same model is not tried twice');
 const attempts=profileAttempts(config(),'WEST','urgent');
 assert.deepEqual(attempts.map(a=>a.label),['urgent:deepseek-v4.1-flash-free','urgent:glm-5.3-flash-free','tactical:iq3_s']);
 assert.equal(attempts[0].profile.provider,'opencode');assert.equal(attempts[0].profile.baseUrl,luna.baseUrl,'merged over the base profile');
 assert.equal(attempts[2].profile.baseUrl,qwen.baseUrl);
 assert.deepEqual(profileAttempts({becti:{lm:luna}},'WEST','urgent').map(a=>a.label),['single']);
});

test('OpenCode CLI is found by newest version and the isolation environment hands over no secrets',()=>{
 const dirs=['2.1.4-x64','2.2.0-x64','2.10.0-x64','broken'];
 const fake={readdirSync:()=>dirs,existsSync:p=>/2\.10\.0-x64[\\/]opencode-cli\.exe$/.test(p)||/2\.2\.0-x64[\\/]opencode-cli\.exe$/.test(p)};
 assert.match(O.findOpencodeCli({APPDATA:'C:\\Users\\X\\AppData\\Roaming'},fake),/2\.10\.0-x64/);
 assert.equal(O.findOpencodeCli({},fake),null);assert.equal(O.findOpencodeCli({APPDATA:'C:\\none'},{readdirSync(){throw Error('x');},existsSync:()=>false}),null);
 const env=O.privateEnv('C:\\priv',{PATH:'p',SystemRoot:'r',OPENAI_API_KEY:'sk-secret',NEROAI3_CONFIG:'c',APPDATA:'real',USERPROFILE:'C:\\Users\\Admin',TEMP:'t'});
 assert.equal(env.HOME,'C:\\priv');assert.equal(env.USERPROFILE,'C:\\priv');assert(/priv/.test(env.XDG_CONFIG_HOME)&&/priv/.test(env.XDG_DATA_HOME));
 assert(!('OPENAI_API_KEY' in env)&&!('NEROAI3_CONFIG' in env)&&!('APPDATA' in env));assert.equal(env.PATH,'p');
});

test('the private OpenCode home denies edit, bash and web tools',()=>withTemp('wa-oc-home-',async dir=>{
 const home=path.join(dir,'home');O.prepareHome(home);O.prepareHome(home);
 const config=JSON.parse(fs.readFileSync(path.join(home,'.config','opencode','opencode.json'),'utf8'));
 assert.deepEqual(config.permission,{edit:'deny',bash:'deny',webfetch:'deny'});assert(!('mcp' in config));
}));

const FAKE_CLI=`
const args=process.argv.slice(2);const prompt=args[args.length-1];
const emit=o=>process.stdout.write(JSON.stringify(o)+'\\n');
(async()=>{
 const closed=await new Promise(r=>{process.stdin.on('end',()=>r(true));process.stdin.on('error',()=>r(true));process.stdin.resume();setTimeout(()=>r(false),1500);});
 if(prompt.includes('MODE_ERROR')){emit({type:'error',error:{type:'provider.invalid-request',message:'Upstream request failed: Model is unavailable.'}});process.exit(1);}
 if(prompt.includes('MODE_SLOW')){setTimeout(()=>{},60000);return;}
 if(prompt.includes('MODE_LARGE')){process.stdout.write('x'.repeat(4*1024*1024+1024));return;}
 if(prompt.includes('MODE_EMPTY')){emit({type:'step_start'});process.exit(0);}
 emit({type:'step_start'});
 const answer=prompt.includes('MODE_DIRECTIVES')?{version:2,summary:'fast reply',directives:[{type:'FIRE_SUPPORT',target:'2:11',weight:0,role:'',share:0,ttl:300}]}
  :{args:args.slice(0,-1),home:process.env.HOME,userprofile:process.env.USERPROFILE,key:process.env.OPENAI_API_KEY||null,cwd:process.cwd(),stdinClosed:closed,promptHead:prompt.slice(0,40),promptTail:prompt.slice(-60)};
 emit({type:'text',part:{type:'text',text:JSON.stringify(answer)}});
})();`;

test('runOpencode: closed stdin, private home, no secrets, JSON events parsed, errors and timeouts reported',()=>withTemp('wa-oc-fake-',async dir=>{
 const script=path.join(dir,'fake-cli.js');fs.writeFileSync(script,FAKE_CLI);
 const base={cli:process.execPath,cliArgs:[script],home:path.join(dir,'home'),env:{...process.env,OPENAI_API_KEY:'sk-secret-should-not-leak'}};
 const text=await O.runOpencode({...base,model:'deepseek-v4.1-flash-free',prompt:'hello world',timeoutMs:20000});
 const seen=JSON.parse(text);
 assert.deepEqual(seen.args,['run','--standalone','-m','opencode/deepseek-v4.1-flash-free','--format','json']);
 assert.equal(seen.stdinClosed,true,'stdin must be closed or the real CLI waits for it forever');
 assert.equal(seen.home,base.home);assert.equal(seen.userprofile,base.home);assert.equal(seen.key,null,'no API key reaches the free model process');
 assert(/wa-nero-oc-work-/.test(seen.cwd)&&!seen.cwd.startsWith(root),'it runs in an empty temp directory');
 await assert.rejects(O.runOpencode({...base,model:'nemotron-3-ultra-free',prompt:'MODE_ERROR',timeoutMs:20000}),/nemotron-3-ultra-free: Upstream request failed: Model is unavailable\./);
 await assert.rejects(O.runOpencode({...base,model:'x',prompt:'MODE_LARGE',timeoutMs:20000}),/OpenCode x output exceeded 4 MiB/);
 await assert.rejects(O.runOpencode({...base,model:'x',prompt:'MODE_EMPTY',timeoutMs:20000}),/no answer \(exit 0\)/);
 const started=Date.now();
 await assert.rejects(O.runOpencode({...base,model:'x',prompt:'MODE_SLOW',timeoutMs:1500}),/timed out after 2 s/);
 assert(Date.now()-started<8000,'a hung process is killed at the timeout');
 await assert.rejects(O.runOpencode({model:'x',prompt:'p'}),/OpenCode CLI not found/);
 const messages=[{role:'system',content:'SYSTEM TEXT'},{role:'user',content:'BECTI_SNAPSHOT={}'}];
 const prompt=O.flattenMessages(messages,O.SCHEMA_HINT);
 assert(prompt.startsWith('SYSTEM TEXT')&&prompt.includes('BECTI_SNAPSHOT={}')&&/ONLY the JSON object/.test(prompt)&&prompt.includes('"directives"'));
}));

test('complete() answers through the OpenCode provider and the bridge validates it like any other model',()=>withTemp('wa-oc-bridge-',async dir=>{
 const script=path.join(dir,'fake-cli.js');fs.writeFileSync(script,FAKE_CLI);
 const profile={provider:'opencode',cli:process.execPath,cliArgs:[script],model:'glm-5.3-flash-free',timeoutMs:20000,home:path.join(dir,'home')};
 const snap=snapshot(700,{trigger:['NEW_THREAT:Tank']});
 // the fake CLI answers directives when it sees MODE_DIRECTIVES, so put that marker into the doctrine
 const marked=P.resolveSettings({doctrine:{common:'MODE_DIRECTIVES'}});
 const raw=await complete({becti:{lm:luna,settings:{doctrine:{common:'MODE_DIRECTIVES'}}}},'WEST',snap,()=>{},null,{tier:'tactical',profile});
 const checked=P.validateDirectives(raw,snap,marked,{tier:'tactical'});
 assert.equal(checked.ok,true);assert.deepEqual(checked.directives,[['FIRE_SUPPORT','2:11',0,'',0,300]]);
}));

test('bridge: urgent events try the fast models first, then the slow one; routine work starts on the slow model',()=>withTemp('wa-nero-urgent-',async dir=>{
 const cfg={...config(),transport:{iniFolder:dir,maxPending:2,pollMs:300},lmStudio:{baseUrl:'http://127.0.0.1:9/v1',model:'unused',maxTokens:512},limits:{}};
 let behaviour={};const calls=[];
 const logs=[];
 const bridge=createBectiBridge({config:cfg,log:(title,detail)=>logs.push(title+' '+(detail||'')),completion:async(c,side,snap,log,memory,options)=>{
  const model=options.profile.model;calls.push({tier:options.tier,model,fallback:options.fallback,timeout:options.timeoutMs});
  if(behaviour.fail&&behaviour.fail.includes(model))throw Error('down: '+model);
  return options.tier==='strategic'?reply([row('PRIORITY_TOWN','Town1',{weight:3,ttl:600})],'Take Nur.'):reply([row('FIRE_SUPPORT','2:11')],'Fire on the tank.');
 }});
 const run=async(id,time,over)=>{await bridge.processRequest({id,side:'WEST',snapshot:snapshot(time,over)});return parseIniEntries(fs.readFileSync(path.join(dir,'NeroBECTI_in.ini'),'utf8'),'NeroBECTI_in').get(id)[1];};
 await run('U1',600,{trigger:['INTERVAL']});assert.equal(calls[0].tier,'strategic');
 calls.length=0;
 let r=await run('U2',700,{trigger:['NEW_THREAT:Tank']});
 assert.deepEqual(calls.map(c=>c.model),['deepseek-v4.1-flash-free'],'a new threat goes to the fast model');assert.equal(r[0],true);
 assert(logs.some(l=>/\[tactical\/urgent deepseek-v4\.1-flash-free\]/.test(l)),'the log names the profile and model');
 calls.length=0;behaviour={fail:['deepseek-v4.1-flash-free']};
 r=await run('U3',760,{trigger:['HEAVY_LOSSES']});
 assert.deepEqual(calls.map(c=>[c.model,c.fallback]),[['deepseek-v4.1-flash-free',false],['glm-5.3-flash-free',true]],'the second fast model answers after the first fails');assert.equal(r[0],true);
 calls.length=0;behaviour={fail:['deepseek-v4.1-flash-free','glm-5.3-flash-free']};
 r=await run('U4',800,{trigger:['NEW_THREAT:Air']});
 assert.deepEqual(calls.map(c=>c.model),['deepseek-v4.1-flash-free','glm-5.3-flash-free','iq3_s'],'then the slow local model');assert.equal(r[0],true);
 calls.length=0;behaviour={};
 await run('U5',860,{trigger:['INTERVAL']});assert.deepEqual(calls.map(c=>c.model),['iq3_s'],'a routine request uses the slow model');
 calls.length=0;
 await run('U6',900,{trigger:['INTERVAL'],contacts:[['2:13','Man','rhs_msv_rifleman',[5000,2000],8,6,95,1,900]]});
 assert.deepEqual(calls.map(c=>c.model),['deepseek-v4.1-flash-free'],'a moving enemy near our town is urgent even on a routine request');
 calls.length=0;behaviour={fail:['iq3_s']};
 await run('U7',960,{trigger:['INTERVAL']});assert.deepEqual(calls.map(c=>c.model),['iq3_s','deepseek-v4.1-flash-free'],'routine work falls back to the fast free models before the expensive one');
 calls.length=0;
 await run('U8',1000,{trigger:['TOWN_LOST:Nur']});assert.equal(calls[0].tier,'strategic');assert.equal(calls[0].model,'gpt-6-luna');
}));

test('example config documents the urgent profile with OpenCode models',()=>{
 const example=JSON.parse(fs.readFileSync(path.join(root,'bridge/neroai3.config.example.json'),'utf8').replace(/^\uFEFF/,''));
 const tiers=T.tiersConfig(example);
 assert(tiers&&tiers.urgent);const models=T.lmList(tiers.urgent).map(m=>[m.provider,m.model]);
 assert.deepEqual(models,[['opencode','deepseek-v4.1-flash-free'],['opencode','glm-5.3-flash-free']]);
});
