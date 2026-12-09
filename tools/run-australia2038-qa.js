'use strict';

// Australia 2038 in-game acceptance run.
//   node tools/run-australia2038-qa.js [--minutes 10] [--smoke [--core]] [--direct] [--startup-profile <QA run id>]
// Builds a temporary QA mission, runs it under a separate Arma profile and writes a report.

const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const {SOURCE, OUT} = require('./build-australia2038');
const {resolveArmaRoot, resolveMods, missionInitArg, launchClient} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');

const QA_NAME = 'Australia2038_QA.australia';
const sleep = ms => new Promise(r => setTimeout(r, ms));

function buildQa(minutes, run) {
 const dir = path.join(run, QA_NAME);
 fs.cpSync(SOURCE, dir, {recursive: true});
 const params = path.join(dir, 'config', 'parameters.hpp');
 const text = fs.readFileSync(params, 'utf8');
 const patched = text.replace(/(class A38_QA\s*\{[\s\S]*?default\s*=\s*)0;/, (_, prefix) => `${prefix}${minutes};`);
 if (patched === text) throw Error('Could not set the A38_QA default in the QA copy');
 fs.writeFileSync(params, patched);
 const clientChecks = fs.readFileSync(path.join(__dirname, '..', 'tests', 'australia2038-client-qa.sqf'), 'utf8');
 fs.appendFileSync(path.join(dir, 'initPlayerLocal.sqf'), '\n' + clientChecks);
 return dir;
}

function findQaClient(par) {
 const command = '$p = Get-CimInstance Win32_Process -Filter "Name=\'arma3_x64.exe\'"; ' +
  '$p | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($env:A38_QA_PARAMS) } | Select-Object -First 1 -ExpandProperty ProcessId';
 const result = cp.spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', command],
  {env: {...process.env, A38_QA_PARAMS: par}, encoding: 'utf8', windowsHide: true, timeout: 10000});
 if (result.error || result.status !== 0) throw Error('Could not identify the QA client: ' + (result.error?.message || result.stderr));
 return Number(result.stdout.trim()) || null;
}

async function removeQaPbo(file, expected) {
 for (let attempt = 0; ; attempt++) {
  try {
   if (!fs.readFileSync(file).equals(expected)) return;
   fs.unlinkSync(file);
   return;
  } catch (error) {
   if (error.code === 'ENOENT') return;
   if (!['EBUSY', 'EPERM'].includes(error.code) || attempt >= 20) throw error;
   await sleep(500);
  }
 }
}

function seedStartupProfile(profile, runId) {
 if (!/^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}-\d{3}Z$/.test(runId ?? '')) throw Error('--startup-profile needs a QA run ID');
 const from = path.join(OUT, 'qa-sessions', runId, 'profile');
 const logs = fs.readdirSync(from).filter(name => name.toLowerCase().endsWith('.rpt'));
 if (!logs.length || logs.some(name => fs.readFileSync(path.join(from, name), 'utf8').includes('[A38][INIT]'))) {
  throw Error('Startup profile must come from a run that never entered the campaign');
 }
 const user = path.join('Users', 'A38QA');
 fs.mkdirSync(path.join(profile, user), {recursive: true});
 for (const name of ['A38QA.Arma3Profile', 'A38QA.vars.Arma3Profile']) {
  fs.copyFileSync(path.join(from, user, name), path.join(profile, user, name));
 }
}

async function main() {
 const smoke = process.argv.includes('--smoke');
 const coreOnly = process.argv.includes('--core');
 if (coreOnly && !smoke) throw Error('--core is only for client smoke');
 const minutes = Number(process.argv.includes('--minutes') ? process.argv[process.argv.indexOf('--minutes') + 1] : 10);
 if (![10, 20, 40].includes(minutes)) throw Error('--minutes must be 10, 20 or 40');
 const processes = readArmaProcesses();
 assertNoArmaProcesses([processes].flat().filter(process => /^(arma3|arma3_x64)$/i.test(process?.ProcessName ?? '')));
 const armaRoot = resolveArmaRoot();
 const preset = resolveMods(armaRoot, {macs: false});
 const mods = coreOnly ? preset.filter(mod => ['450814997','583496184','3353444531'].includes(path.basename(mod))) : preset;
 if (coreOnly && mods.length !== 3) throw Error('Cannot resolve the three required map mods');
 const direct = process.argv.includes('--direct');
 const run = path.join(OUT, 'qa-sessions', new Date().toISOString().replace(/[:.]/g, '-'));
 fs.mkdirSync(run, {recursive: true});
 const profile = path.join(run, 'profile');
 fs.mkdirSync(profile, {recursive: true});
 const startupProfileArg = process.argv.indexOf('--startup-profile');
 if (startupProfileArg >= 0) seedStartupProfile(profile, process.argv[startupProfileArg + 1]);
 const par = path.join(run, 'mods.txt');
 fs.writeFileSync(par, modParameterLine(mods, armaRoot));
 const before = new Set(fs.readdirSync(profile).filter(f => f.endsWith('.rpt')));
 const qaMission = buildQa(minutes, run);
 const ps = fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe') ? 'C:/Program Files/PowerShell/7/pwsh.exe' : 'powershell.exe';
 const packed = cp.spawnSync(ps, ['-NoProfile', '-File', path.join(__dirname, 'pack-pbo.ps1'), '-SourceDir', qaMission, '-OutputDir', run, '-OutputPbo', QA_NAME + '.pbo', '-Mission'], {encoding: 'utf8', windowsHide: true, timeout: 120000});
 if (packed.error || packed.status !== 0) throw Error(packed.error?.message || (packed.stdout + packed.stderr));
 const pbo = fs.readFileSync(path.join(run, QA_NAME + '.pbo'));
 const installed = path.join(armaRoot, 'Missions', QA_NAME + '.pbo');
 fs.copyFileSync(path.join(run, QA_NAME + '.pbo'), installed, fs.constants.COPYFILE_EXCL);
 const started = Date.now();
 const args = ['-noSplash', '-skipIntro', '-noPause', '-window', '-world=empty', '-profiles=' + profile, '-name=A38QA', '-par=' + par, missionInitArg(QA_NAME, smoke)];
 let rpt = null, text = '', done = false, pid = null, launchError = null, directExit = false, cleanupError = null;
 const deadline = started + (minutes + 25) * 60000;
 try {
  const {launcher} = launchClient(armaRoot, args, direct);
  launcher.once('error', error => { launchError = error; });
  if (direct) launcher.once('exit', code => { directExit = true; console.log('Direct QA client exited: ' + code); });
  console.log(JSON.stringify({started: new Date(started).toISOString(), run, qaMission, mods: mods.length, minutes}));
  while (Date.now() < deadline && !launchError) {
   await sleep(pid ? 5000 : 1000);
   const current = findQaClient(par);
   if (current && !pid) { pid = current; console.log('QA Arma client PID: ' + pid); }
   if (!rpt) {
    const candidates = fs.readdirSync(profile).filter(f => f.endsWith('.rpt') && !before.has(f)).map(f => path.join(profile, f));
    rpt = candidates.find(file => fs.readFileSync(file, 'utf8').includes(par)) ?? null;
   }
   if (rpt) {
    text = fs.readFileSync(rpt, 'utf8');
    if (text.includes(smoke ? '[A38][QA] CLIENT_DONE' : '[A38][QA] DONE')) { done = true; break; }
   }
   if (!current && (pid || directExit || Date.now() - started > 60000)) break;
  }
  if (launchError) throw launchError;
 } finally {
  try { if (pid && findQaClient(par) === pid) process.kill(pid); }
  catch (error) { if (error.code !== 'ESRCH') cleanupError = error; }
  if (!cleanupError) {
   try { await removeQaPbo(installed, pbo); }
   catch (error) { cleanupError = error; }
  }
  if (cleanupError) console.error('QA cleanup failed: ' + cleanupError.message);
 }
 if (rpt) text = fs.readFileSync(rpt, 'utf8');
 const all = text.split(/\r?\n/);
 const lines = all.filter(l => l.includes('[A38]'));
 const errors = [], external = [];
 all.forEach((line, i) => {
  if (!line.includes('Error in expression')) return;
  const block = [line];
  for (const next of all.slice(i + 1, i + 25)) {
   if (next.includes('Error in expression')) break;
   block.push(next);
   if (/\bFile .*?\.sqf.*?, line \d+/i.test(next)) break;
  }
  const detail = block.join('\n').replace(/^ *\d{1,2}:\d\d:\d\d /gm, '');
  const own = /\bA38_|Australia2038|\bFile .*?[\\/]__cur_(?:sp|mp)\./i.test(detail);
  (own ? errors : external).push(detail);
 });
 const unique = [...new Set(errors)];
 const expected = ['SOF_START', 'COALITION_CATALOG', 'UI_CONVOY', 'CONVOY_DELIVERY', 'UI_BUY', 'UI_SERVICES', 'UI_HQ_GRID', 'UI_OPS_STAGE', 'SUPPORT_PUBLIC', 'ZEUS_ASSIGNED', 'RADIO_UI', 'RADIO_ORDER', 'RADIO_INTERCEPT', 'SOF_OPERATIONS', 'EXACT_PURCHASE', 'CAMP_BUILD', 'CAMP_TRAVEL', 'SOF_SAVE'];
 if (!smoke) expected.push('A_AUTONOMY', 'B_REMOTE_COMBAT', 'D_E_OPERATIONS', 'F_SAVE_RELOAD', 'G_PERFORMANCE', 'J_FACTIONS', 'POLITICS', 'PHYSICAL_LAYER');
 const missing = expected.filter(check => !lines.some(line => line.includes(`[A38][QA] PASS ${check}`) || line.includes(`[A38][QA] FAIL ${check}`)));
 const report = [`rpt: ${rpt}`, `mode: ${smoke ? (coreOnly ? 'client smoke, required map mods' : 'client smoke') : 'full simulation'}`, `done: ${done}`, `elapsed: ${Math.round((Date.now() - started) / 60000)} min`, `mission script error blocks: ${errors.length} (unique ${unique.length})`, `other script error blocks: ${external.length}`, `missing checks: ${missing.join(', ') || 'none'}`, `cleanup: ${cleanupError ? cleanupError.message : 'ok'}`, '', ...lines, '', 'mission script errors:', ...unique, '', 'other script errors:', ...new Set(external)].join('\n');
 fs.writeFileSync(path.join(OUT, smoke ? (coreOnly ? 'qa-smoke-core-report.txt' : 'qa-smoke-report.txt') : 'qa-report.txt'), report);
 fs.writeFileSync(path.join(run, 'qa-report.txt'), report);
 console.log(report.split('\n').filter(l => /QA|INIT|FACTION|done:|rpt:|elapsed|script error|Error|File /.test(l)).slice(0, 120).join('\n'));
 if (!done || missing.length || errors.length || cleanupError || lines.some(l => l.includes('[A38][QA] FAIL'))) process.exitCode = 2;
}

if (require.main === module) main().catch(e => { console.error(e.stack); process.exitCode = 1; });
