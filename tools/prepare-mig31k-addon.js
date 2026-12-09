'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),cp=require('node:child_process');
function prepare(){const root=path.resolve(__dirname,'..'),source=path.join(root,'addons/WarArchitectMiG31K'),config=fs.readFileSync(path.join(source,'config.cpp'),'utf8'),hash=crypto.createHash('sha256').update(config).update(fs.readFileSync(path.join(source,'functions/fn_initLoadout.sqf'))).digest('hex').slice(0,12),mod=path.join(root,'dist/mig31k-candidates','@WarArchitect_MiG31K_'+hash);return {source,mod,pbo:path.join(mod,'addons/WarArchitectMiG31K.pbo'),prefix:'WarArchitectMiG31K',hash};}
module.exports={prepare};
