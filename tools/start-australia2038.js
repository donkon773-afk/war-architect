'use strict';

// Starts Arma 3 with the clean Australia 2038 mod set (the scenario preset without ALiVE)
// plus the local Multi-Agent Combat Simulator mods when they are present.
//   node tools/start-australia2038.js          main menu
//   node tools/start-australia2038.js --play   straight into the scenario (singleplayer)
//   node tools/start-australia2038.js --play --direct   use an already running Steam session

const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const {NAME, OUT, PRESET_MODS} = require('./build-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');

const LOCAL = ['@JevLuna_Commander', '@JevLuna_Overlord'];

function resolveArmaRoot() {
 const configured = JSON.parse(fs.readFileSync(path.join(__dirname, 'warlords-launch.json'), 'utf8')).armaRoot;
 const fallback = 'H:/SteamLibrary/steamapps/common/Arma 3';
 const root = [configured, fallback].find(dir => dir && fs.existsSync(path.join(dir, 'arma3_x64.exe')));
 if (!root) throw Error('Arma 3 executable not found in ' + configured + ' or ' + fallback);
 return root;
}

function resolveMods(armaRoot, {macs = true} = {}) {
 const inventory = require('./arma3-mod-sources').discover(armaRoot);
 const mods = [];
 if (macs) {
  for (const name of LOCAL) { const p = path.join(armaRoot, name); if (fs.existsSync(path.join(p, 'addons'))) mods.push(p); }
 }
 for (const [id, name] of PRESET_MODS) {
  const m = inventory.find(x => x.workshopId === id);
  if (!m) throw Error(`Workshop mod missing: ${name} (${id})`);
  mods.push(fs.realpathSync.native(m.path));
 }
 return mods;
}

function resolveSteam() {
 const reg = cp.spawnSync('reg', ['query', 'HKCU\\Software\\Valve\\Steam', '/v', 'SteamExe'], {encoding: 'utf8', windowsHide: true});
 const steam = ((reg.stdout || '').match(/SteamExe\s+REG_SZ\s+(.+)/) || [])[1]?.trim() || 'C:/Program Files (x86)/Steam/steam.exe';
 if (!fs.existsSync(steam)) throw Error('Steam not found: ' + steam);
 return steam;
}

function missionInitArg(name, skipBriefing = false) {
 // Avoid embedded quotes being rewritten by Steam and the Windows command-line parser.
 const chars = Array.from(name, char => char.codePointAt(0)).join(',');
 return `-init=playMission[toString[],toString[${chars}]${skipBriefing ? ',true' : ''}]`;
}

function launchClient(armaRoot, args, direct) {
 if (direct) {
  const steamProcesses = cp.spawnSync('tasklist.exe', ['/FI', 'IMAGENAME eq steam.exe', '/FO', 'CSV', '/NH'], {encoding: 'utf8', windowsHide: true});
  if (!/^"steam\.exe",/im.test(steamProcesses.stdout || '')) throw Error('--direct requires Steam to be running');
 }
 const executable = direct ? path.join(armaRoot, 'arma3_x64.exe') : resolveSteam();
 const prefix = direct ? ['-multirun'] : ['-applaunch', '107410', '-noLauncher', '-win64'];
 const env = direct ? {...process.env, SteamAppId: '107410', SteamGameId: '107410'} : process.env;
 const launcher = cp.spawn(executable, [...prefix, ...args], {cwd: armaRoot, windowsHide: !direct, stdio: 'ignore', detached: true, env});
 launcher.unref();
 return {launcher, executable};
}

function main() {
 assertNoArmaProcesses(readArmaProcesses());
 const armaRoot = resolveArmaRoot();
 const mods = resolveMods(armaRoot);
 const run = path.join(OUT, 'sessions', new Date().toISOString().replace(/[:.]/g, '-'));
 fs.mkdirSync(run, {recursive: true});
 const par = path.join(run, 'mods.txt');
 fs.writeFileSync(par, modParameterLine(mods, armaRoot));
 const args = ['-noSplash', '-skipIntro', '-world=empty', '-par=' + par];
 if (process.argv.includes('--play')) {
  const mission = path.join(armaRoot, 'Missions', NAME + '.pbo');
  if (!fs.existsSync(mission)) throw Error('Mission not installed: ' + mission);
  args.push(missionInitArg(NAME));
 }
 const {launcher, executable} = launchClient(armaRoot, args, process.argv.includes('--direct'));
 launcher.once('error', error => { console.error(error.message); process.exitCode = 1; });
 console.log(JSON.stringify({via: executable, mods: mods.length, local: mods.filter(m => LOCAL.some(l => m.endsWith(l))).map(m => path.basename(m)), modsFile: par}));
}

if (require.main === module) { try { main(); } catch (e) { console.error(e.message); process.exitCode = 1; } }
module.exports = {main, resolveArmaRoot, resolveMods, missionInitArg, launchClient};
