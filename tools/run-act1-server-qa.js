'use strict';
// First run of Act I in the real engine, server side only.
//   node tools/run-act1-server-qa.js [--full] [--minutes N] [--sections BOOT,JOIN,...] [--no-load]
//
// Starts one arma3server_x64.exe on an invisible desktop (tools/hidden-desktop-run.ps1) with an isolated -profiles folder, a uniquely named QA PBO in
// MPMissions, its own server config and a time limit. The PBO is removed afterwards, and the only process
// ever stopped is the one started here. arma3_x64.exe is never started: a client has a window.
// Nothing runs while any Arma process is up, MACS and the old advisor stay off, no model is called.
//
// The dedicated server has no human, so the QA COPY (never the source) lets AI soldiers stand in for players:
// isPlayer, allPlayers and getPlayerUID are replaced by text in every .sqf of the copy (standInText below).
// Every check of tests/australia2038-act1-native.sqf ends as a PASS or FAIL line of the RPT.
const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process'), crypto = require('node:crypto');
const {packPbo} = require('C:/Users/Admin/Desktop/ИИ/JevLuna_Commander/tools/pbo');
const {PRESET_MODS, SOURCE, OUT} = require('./build-australia2038');
const {resolveArmaRoot} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');

const SERVER_EXE = 'arma3server_x64.exe';
const QA_PREFIX = 'A38Act1QA_';
const CORE_MODS = ['450814997', '583496184', '3353444531']; // CBA, CUP Terrains Core, Australia FIXED
const PORT = 24382;
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const sha256 = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');

// ---- the stand-in players of the QA copy -------------------------------------------------------------
const PLAYER_VAR = 'A38QA_P', UID_VAR = 'A38QA_UID', LIST_VAR = 'A38QA_PLAYERS';
const OPERAND = String.raw`(\([^()]*\)|leader\s+group\s+_\w+|_\w+|player)`;
function standInText(text) {
 return text
  .replace(new RegExp(String.raw`\bisPlayer\s+` + OPERAND, 'g'), (_, unit) => `(${unit} getVariable ["${PLAYER_VAR}", false])`)
  .replace(new RegExp(String.raw`\bgetPlayerUID\s+` + OPERAND, 'g'), (_, unit) => `(${unit} getVariable ["${UID_VAR}", ""])`)
  .replace(/\ballPlayers\b/g, `(missionNamespace getVariable ["${LIST_VAR}", []])`);
}
function standInMission(dir) {
 let changed = 0;
 const walk = folder => {
  for (const entry of fs.readdirSync(folder, {withFileTypes: true})) {
   const full = path.join(folder, entry.name);
   if (entry.isDirectory()) { walk(full); continue; }
   if (!entry.name.toLowerCase().endsWith('.sqf')) continue;
   const before = fs.readFileSync(full, 'utf8');
   const after = standInText(before);
   // Comments may keep the words; code that kept them would ask the engine and get a wrong answer.
   const left = after.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\r\n]*/g, '').match(/\b(isPlayer|getPlayerUID)\b/);
   if (left) throw Error(`Stand-in substitution left ${left[1]} in ${full}`);
   if (after !== before) { fs.writeFileSync(full, after); changed++; }
  }
 };
 walk(dir);
 return changed;
}

function replaceOnce(file, from, to) {
 const text = fs.readFileSync(file, 'utf8');
 if (!text.includes(from)) throw Error(`QA substitution did not find its text in ${file}: ${from}`);
 fs.writeFileSync(file, text.replace(from, to));
}
function setParam(text, key, value) {
 const next = text.replace(new RegExp(`(class ${key}\\s*\\{[\\s\\S]*?default\\s*=\\s*)-?\\d+;`), `$1${value};`);
 if (next === text && !new RegExp(`class ${key}\\s*\\{[\\s\\S]*?default\\s*=\\s*${value};`).test(text)) throw Error('Parameter not found: ' + key);
 return next;
}

function buildCopy({run, name, phase, sections}) {
 const dir = path.join(run, phase, name);
 fs.cpSync(SOURCE, dir, {recursive: true});
 const params = path.join(dir, 'config', 'parameters.hpp');
 let s = fs.readFileSync(params, 'utf8');
 // A38_QA > 0: the QA save key, x8, no world events. 40 minutes keeps its own report out of this run.
 for (const [key, value] of [['A38_MACS', 0], ['A38_RadioLLM', 0], ['A38_LLM', 0], ['A38_Debug', 1], ['A38_QA', 40], ['A38_NewCampaign', phase === 'LOAD' ? 0 : 1]]) s = setParam(s, key, value);
 fs.writeFileSync(params, s);
 const desc = path.join(dir, 'description.ext');
 fs.writeFileSync(desc, fs.readFileSync(desc, 'utf8').replaceAll('Australia 2038: Fractured Nation V2', 'A38 ACT1 ENGINE QA'));
 const standIns = standInMission(dir);
 // Observation only: what headquarters told a stand-in, and every shell of a strike or of a hot scene.
 replaceOnce(path.join(dir, 'functions/players/fn_playerMessage.sqf'), 'if (!hasInterface) exitWith {};',
  'if (isServer) then { if (!isNil "A38QA_MSGS") then { A38QA_MSGS pushBack _text; }; diag_log text format ["[A38][MSG] %1", _text]; };\nif (!hasInterface) exitWith {};');
 replaceOnce(path.join(dir, 'functions/sofSupport/fn_supportFire.sqf'), '_s setVelocity [0, 0, -150];',
  '_s setVelocity [0, 0, -150];\n    if (!isNil "A38QA_watchShell") then { [_s, _key, _pos] call A38QA_watchShell; };');
 replaceOnce(path.join(dir, 'functions/sofOps/fn_sofOpsEvac.sqf'), '_shell setVelocity [0, 0, -150];',
  '_shell setVelocity [0, 0, -150];\n                if (!isNil "A38QA_watchShell") then { [_shell, "SCENE", _hit] call A38QA_watchShell; };');
 // The load phase is the one place where a QA run reads its save: the same key, never the player's campaign.
 if (phase === 'LOAD') replaceOnce(path.join(dir, 'functions/core/fn_serverInit.sqf'), '== 0 && {!A38_QA}) then {', '== 0) then {');
 fs.copyFileSync(path.join(__dirname, '..', 'tests', 'australia2038-act1-native.sqf'), path.join(dir, 'a38_act1_native.sqf'));
 fs.appendFileSync(path.join(dir, 'initServer.sqf'), `\nA38QA_PHASE = "${phase}";\nA38QA_ONLY = ${JSON.stringify(sections)};\n[] execVM "a38_act1_native.sqf";\n`);
 return {dir, standIns};
}

// ---- reading the RPT ---------------------------------------------------------------------------------
function parseRpt(text) {
 const all = text.split(/\r?\n/);
 const checks = [], errors = [], harness = [], external = [], factions = [];
 for (const line of all) {
  const check = line.match(/\[A38\]\[ACT1\] (PASS|FAIL) (\S+) ?(.*)$/);
  if (check) checks.push({ok: check[1] === 'PASS', name: check[2], detail: check[3]});
  const faction = line.match(/\[A38\]\[FACTION\] (.*)$/);
  if (faction) factions.push(faction[1]);
 }
 all.forEach((line, i) => {
  if (!line.includes('Error in expression')) return;
  const block = [line];
  for (const next of all.slice(i + 1, i + 25)) {
   if (next.includes('Error in expression')) break;
   block.push(next);
   if (/\bFile .*?, line \d+/i.test(next)) break;
  }
  const detail = block.join('\n').replace(/^ *\d{1,2}:\d\d:\d\d /gm, '');
  if (/a38_act1_native\.sqf/i.test(detail)) harness.push(detail);
  else if (/\bA38_|\bFile .*?[\\/]__cur_(?:sp|mp)\./i.test(detail)) errors.push(detail);
  else external.push(detail);
 });
 const done = /\[A38\]\[ACT1\] DONE/.test(text);
 return {checks, done, errors, harness, external, factions, passed: checks.filter(c => c.ok).length, failed: checks.filter(c => !c.ok)};
}

function latestRpt(profile) {
 if (!fs.existsSync(profile)) return null;
 const logs = fs.readdirSync(profile).filter(n => /\.rpt$/i.test(n)).map(n => path.join(profile, n));
 return logs.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs)[0] ?? null;
}

// The MainWindowHandle of a process is non-zero only for a window that can be seen on the desktop of the caller.
function visibleWindow(pid) {
 const r = cp.spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command',
  `$p=Get-Process -Id ${pid} -ErrorAction SilentlyContinue; if($p){[string]$p.MainWindowHandle}`],
  {encoding: 'utf8', windowsHide: true, timeout: 10000});
 return Number((r.stdout || '').trim() || 0) !== 0;
}

// The launcher lives exactly as long as the server. It holds the desktop and has the server's process id.
function startHidden(exe, args, cwd) {
 const quoted = args.map(a => (/\s/.test(a) ? `"${a}"` : a)).join(' ');
 const launcher = cp.spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'hidden-desktop-run.ps1')],
  {cwd, stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true, env: {...process.env, A38QA_EXE: exe, A38QA_ARGS: quoted, A38QA_CWD: cwd}});
 let out = '', err = '';
 launcher.stderr.on('data', chunk => { err += chunk; });
 const pid = new Promise((resolve, reject) => {
  launcher.stdout.on('data', chunk => {
   out += chunk;
   const m = out.match(/PID=(\d+)/);
   if (m) resolve(Number(m[1]));
  });
  launcher.once('error', reject);
  launcher.once('exit', code => reject(Error(`Hidden launcher exited with ${code}: ${out} ${err}`)));
 });
 return {launcher, pid};
}

function findByProfile(profile) {
 const script = "Get-CimInstance Win32_Process -Filter \"Name='" + SERVER_EXE + "'\" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($env:A38QA_PROFILE) } | Select-Object -First 1 -ExpandProperty ProcessId";
 const r = cp.spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', script], {encoding: 'utf8', windowsHide: true, timeout: 15000, env: {...process.env, A38QA_PROFILE: profile}});
 return Number((r.stdout || '').trim()) || 0;
}
const running = launcher => launcher.exitCode === null && launcher.signalCode === null;
function killPid(pid) {
 try { process.kill(pid); } catch (error) { if (error.code !== 'ESRCH') throw error; }
}
async function stopOwn(launcher, pid) {
 if (!running(launcher)) return;
 killPid(pid);
 for (let i = 0; i < 40 && running(launcher); i++) await sleep(250);
 if (running(launcher)) {
  // Only this PID, never by image name and never its tree.
  cp.spawnSync('taskkill.exe', ['/PID', String(pid), '/F'], {windowsHide: true, timeout: 10000});
  for (let i = 0; i < 40 && running(launcher); i++) await sleep(250);
 }
 if (running(launcher)) throw Error('The QA server did not stop: PID ' + pid);
}

async function removeOwnPbo(file, expectedSha) {
 for (let attempt = 0; ; attempt++) {
  try {
   if (!fs.existsSync(file)) return true;
   if (sha256(file) !== expectedSha) throw Error('QA PBO changed on disk, left for review: ' + file);
   fs.unlinkSync(file);
   return true;
  } catch (error) {
   if (!['EBUSY', 'EPERM', 'EACCES'].includes(error.code) || attempt >= 60) throw error;
   await sleep(500);
  }
 }
}

function listing(dir) {
 return fs.readdirSync(dir).sort().map(name => {
  const stat = fs.statSync(path.join(dir, name));
  return `${name}|${stat.size}|${Math.round(stat.mtimeMs)}`;
 });
}

async function runPhase(ctx, phase, minutes) {
 const {run, arma, par, mods, sections} = ctx;
 const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
 const name = `${QA_PREFIX}${stamp}_${crypto.randomBytes(3).toString('hex')}.australia`;
 const {dir, standIns} = buildCopy({run, name, phase, sections});
 const packed = path.join(run, phase, name + '.pbo');
 packPbo(dir, packed, '', {mission: true});
 const shaPbo = sha256(packed);
 const target = path.join(arma, 'MPMissions', name + '.pbo');
 const profile = path.join(run, 'profile');
 fs.mkdirSync(profile, {recursive: true});
 const cfg = path.join(run, phase, 'server.cfg');
 fs.writeFileSync(cfg, [
  'hostname="A38 Act I isolated engine QA";',
  `password="${crypto.randomBytes(9).toString('hex')}";`,
  `passwordAdmin="${crypto.randomBytes(9).toString('hex')}";`,
  'loopback=1;', 'maxPlayers=1;', 'verifySignatures=0;', 'persistent=1;', 'battlEye=0;', 'reportingIP="";', 'upnp=0;', 'disableVoN=1;',
  `class Missions {class Act1 {template="${name}";difficulty="Regular";};};`, ''].join('\n'));
 const before = fs.existsSync(profile) ? new Set(fs.readdirSync(profile)) : new Set();
 fs.copyFileSync(packed, target, fs.constants.COPYFILE_EXCL);
 const exe = path.join(arma, SERVER_EXE);
 const args = ['-autoInit', `-port=${PORT}`, '-ip=127.0.0.1', '-noSound', `-profiles=${profile}`, '-name=A38Act1', `-config=${cfg}`, `-par=${par}`];
 const started = Date.now();
 let serverPid = 0, cleaned = false;
 const {launcher, pid: pidPromise} = startHidden(exe, args, arma);
 const cleanupSync = () => {
  if (cleaned) return;
  cleaned = true;
  try { if (serverPid && running(launcher)) killPid(serverPid); } catch {}
  try { if (fs.existsSync(target) && sha256(target) === shaPbo) fs.unlinkSync(target); } catch {}
 };
 process.once('exit', cleanupSync);
 for (const signal of ['SIGINT', 'SIGTERM', 'SIGBREAK']) process.once(signal, () => { cleanupSync(); process.exit(130); });
 let rpt = null, text = '', shown = 0, reason = 'limit', hiddenOk = true;
 const deadline = started + minutes * 60000;
 try {
  serverPid = await Promise.race([pidPromise, sleep(30000).then(() => { throw Error('Hidden launcher gave no process id'); })]);
  const state = {phase, pid: serverPid, name, target, dir, profile, mods, standIns, startedAt: new Date(started).toISOString()};
  fs.writeFileSync(path.join(run, phase, 'launch.json'), JSON.stringify(state, null, 2));
  console.log(JSON.stringify({phase, pid: serverPid, name, standIns, mods: mods.length, minutes}));
  while (Date.now() < deadline) {
   await sleep(2000);
   if (Date.now() - started < 30000 && visibleWindow(serverPid)) { hiddenOk = false; reason = 'the server showed a window'; break; }
   const log = latestRpt(profile);
   if (log && !before.has(path.basename(log))) rpt = log;
   if (rpt) {
    text = fs.readFileSync(rpt, 'utf8');
    const lines = text.split(/\r?\n/).filter(line => line.includes('[A38][ACT1]'));
    for (const line of lines.slice(shown)) console.log(line.replace(/^ *\d+:\d+:\d+ /, '').slice(0, 260));
    shown = lines.length;
    if (/\[A38\]\[ACT1\] DONE/.test(text)) { reason = 'done'; break; }
   }
   if (!running(launcher)) { reason = 'server exited'; break; }
  }
 } finally {
  // A launcher that never named its server still started one: the unique profile path finds that one process.
  if (!serverPid && running(launcher)) serverPid = findByProfile(profile);
  if (serverPid) await stopOwn(launcher, serverPid);
  await removeOwnPbo(target, shaPbo);
  cleaned = true;
  process.removeListener('exit', cleanupSync);
 }
 await sleep(500);
 const finalRpt = rpt ?? latestRpt(profile);
 if (finalRpt) text = fs.readFileSync(finalRpt, 'utf8');
 return {phase, rpt: finalRpt, reason, hiddenOk, seconds: Math.round((Date.now() - started) / 1000), pboRemoved: !fs.existsSync(target), ...parseRpt(text)};
}

async function main() {
 const value = flag => { const i = process.argv.indexOf(flag); return i >= 0 ? process.argv[i + 1] : undefined; };
 const full = process.argv.includes('--full');
 const sections = (value('--sections') || '').split(',').map(s => s.trim()).filter(Boolean);
 const minutes = Number(value('--minutes') || (full ? 40 : 30));
 assertNoArmaProcesses(readArmaProcesses());
 const arma = resolveArmaRoot();
 if (!fs.existsSync(path.join(arma, SERVER_EXE))) throw Error('Dedicated server missing: ' + path.join(arma, SERVER_EXE));
 const mpMissions = path.join(arma, 'MPMissions'), missions = path.join(arma, 'Missions');
 // A run that was killed outright could not clean up. No Arma is running, so a file of this name is a dead run's.
 for (const name of fs.readdirSync(mpMissions)) {
  if (name.startsWith(QA_PREFIX)) { fs.unlinkSync(path.join(mpMissions, name)); console.log('Removed the QA PBO of a dead run: ' + name); }
 }
 const v2 = ['V2', 'V3'].flatMap(tag => [path.join(mpMissions, `Australia2038_${tag}.australia.pbo`), path.join(missions, `Australia2038_${tag}.australia.pbo`)]).filter(f => fs.existsSync(f));
 const guarded = {mp: listing(mpMissions), sp: listing(missions), v2: v2.map(sha256)};

 const run = path.join(OUT, 'qa-sessions', 'act1-' + new Date().toISOString().replace(/[:.]/g, '-'));
 fs.mkdirSync(run, {recursive: true});
 const ids = full ? PRESET_MODS.map(row => row[0]) : CORE_MODS;
 const mods = ids.map(id => path.join('H:/SteamLibrary/steamapps/workshop/content/107410', id));
 for (const folder of mods) if (!fs.existsSync(folder)) throw Error('Required test mod missing: ' + folder);
 const par = path.join(run, 'mods.txt');
 fs.writeFileSync(par, modParameterLine(mods, arma));
 const ctx = {run, arma, par, mods, sections};

 const results = [await runPhase(ctx, 'PLAY', minutes)];
 const wantsSave = !sections.length || sections.includes('SAVE');
 if (!process.argv.includes('--no-load') && wantsSave && results[0].done) {
  assertNoArmaProcesses(readArmaProcesses());
  results.push(await runPhase(ctx, 'LOAD', full ? 15 : 6));
 }

 const after = {mp: listing(mpMissions), sp: listing(missions), v2: v2.map(sha256)};
 const untouched = JSON.stringify(after) === JSON.stringify(guarded);
 const left = fs.readdirSync(mpMissions).filter(name => name.startsWith(QA_PREFIX));
 const allErrors = [...new Set(results.flatMap(r => r.errors))];
 const report = {run, full, mods: mods.length, untouched, leftInMPMissions: left, results: results.map(r => ({
  phase: r.phase, rpt: r.rpt, reason: r.reason, seconds: r.seconds, done: r.done, hiddenOk: r.hiddenOk, pboRemoved: r.pboRemoved,
  passed: r.passed, failed: r.failed, checks: r.checks, missionErrors: r.errors.length, harnessErrors: r.harness.length, externalErrors: r.external.length,
 })), factions: results[0].factions, missionErrors: allErrors, harnessErrors: [...new Set(results.flatMap(r => r.harness))], externalErrors: [...new Set(results.flatMap(r => r.external))]};
 fs.writeFileSync(path.join(run, 'act1-report.json'), JSON.stringify(report, null, 2));
 fs.writeFileSync(path.join(OUT, 'act1-server-qa-latest.json'), JSON.stringify(report, null, 2));
 console.log('\n==== Act I engine QA ====');
 for (const r of results) {
  console.log(`${r.phase}: ${r.reason}, ${r.seconds} s, PASS ${r.passed}, FAIL ${r.failed.length}, mission script errors ${r.errors.length}, harness ${r.harness.length}, other ${r.external.length}, RPT ${r.rpt}`);
  for (const f of r.failed) console.log(`  FAIL ${f.name} ${f.detail.slice(0, 200)}`);
 }
 console.log(`MPMissions and Missions unchanged: ${untouched}; left behind: ${left.length}`);
 console.log(`report: ${path.join(run, 'act1-report.json')}`);
 const bad = results.some(r => !r.done || r.failed.length || r.errors.length || r.harness.length || !r.hiddenOk || !r.pboRemoved) || !untouched || left.length > 0;
 if (bad) process.exitCode = 2;
}

if (require.main === module) main().catch(error => { console.error(error.stack); process.exitCode = 1; });
module.exports = {standInText, parseRpt, QA_PREFIX, SERVER_EXE};
