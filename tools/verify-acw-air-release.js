'use strict';
const fs=require('node:fs'),path=require('node:path');
const {SOURCE,filesUnder,sha256}=require('./build-acw-host');
const report=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
if(!report.success||report.phase!=='airdef')throw Error('Engine QA did not pass');
const rows=filesUnder(SOURCE).map(file=>({path:file,sha256:sha256(fs.readFileSync(path.join(SOURCE,file)))}));
const digest=sha256(Buffer.from(JSON.stringify(rows)));
if(digest!==report.sourceDigest)throw Error('Mission source differs from the tested snapshot');
console.log(JSON.stringify({sourceDigest:digest,engineChecks:report.checks.length,missionErrors:report.ownErrors.length,externalErrors:report.externalErrors.length}));
