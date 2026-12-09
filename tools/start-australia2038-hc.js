'use strict';

// Australia 2038 on three processes instead of one, so the war does not sit on a single CPU core:
//   dedicated server   the scenario, strategic AI, saves
//   headless client    the AI of the physical formations the server hands over (A38_fnc_physHandoff)
//   game client        rendering and the player's own squad
//
// The server and the headless client are both arma3server_x64.exe, started under the Steam id of the
// "Arma 3 Server" tool (233780) and with their own -profiles folders. Steam then shows the tool as running, not
// the game, so the player starts Arma 3 as usual, and nothing writes to the player's game profile.
//
//   node tools/start-australia2038-hc.js              server + headless client + game (LAN only)
//   node tools/start-australia2038-hc.js --no-client  server + headless client; join 127.0.0.1:25570 yourself
//   node tools/start-australia2038-hc.js --coop       visible to other players, password protected
//   node tools/start-australia2038-hc.js --smoke      start server + headless client hidden, check that the
//                                                     headless client joins with its own identity, stop both
//   node tools/start-australia2038-hc.js --stop       stop the server and the headless client
//   --preset="<launcher preset name>"                 mod list to use (default: the optimized preset)
//   --same-mods                                       give server and headless client the client-only mods too
//   --clean                                           the scenario's own preset instead of a launcher preset
//   --port=<n>                                        server port (default 25570; never 2302, see PORT)

const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process'), os = require('node:os'), crypto = require('node:crypto');
const {NAME, OUT} = require('./build-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');
const {resolveArmaRoot, resolveMods, launchClient} = require('./start-australia2038');

// Not 2302. The headless client is the server executable too and takes the default port 2302 for itself:
// with the server on 2302 it reached the menu and never connected (four smoke runs, 2026-11-09). On 25570 it
// connected with the clean preset and with the full 101-mod set.
const PORT = Number((process.argv.find(a => a.startsWith('--port=')) || '').slice(7)) || 25570;
const SERVER_EXE = 'arma3server_x64.exe';
const DEFAULT_PRESET = 'Australia2038 оптимизированная';
const HOME = path.join(OUT, 'hc');
const STATE = path.join(HOME, 'state.json');
const CONSOLE_LOG = 'server_console.log';
// Particle, interface and editor mods: nothing in them is simulated, so the server and the headless client skip them.
// Sound mods stay on every process: a death scream or a hit sound is started by an event handler on the machine
// that simulates the unit, and for AI that machine is the server or the headless client.
const CLIENT_ONLY = /Blastcore|DUI - Squad Radar|3den Enhanced/i;
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const flag = name => process.argv.includes('--' + name);
const option = name => (process.argv.find(a => a.startsWith('--' + name + '=')) || '').slice(name.length + 3);

function presetMods(armaRoot, presetName) {
 const dir = path.join(process.env.LOCALAPPDATA, 'Arma 3 Launcher', 'Presets');
 const file = path.join(dir, presetName + '.preset2');
 if (!fs.existsSync(file)) throw Error(`Launcher preset not found: ${file}`);
 const ids = [...fs.readFileSync(file, 'utf8').matchAll(/<id>([^<]+)<\/id>/g)].map(m => m[1]);
 const inventory = require('./arma3-mod-sources').discover(armaRoot);
 const mods = [];
 for (const id of ids) {
  if (id.startsWith('local:')) {
   const local = id.slice(6).replace(/[\\/]+$/, '');
   if (!fs.existsSync(path.join(local, 'addons'))) throw Error('Local mod missing: ' + local);
   mods.push({name: path.basename(local), path: fs.realpathSync.native(local)});
   continue;
  }
  const workshopId = id.replace(/^steam:/, '');
  const mod = inventory.find(m => m.workshopId === workshopId);
  if (!mod) throw Error(`Workshop mod ${workshopId} from preset "${presetName}" is not installed`);
  mods.push({name: mod.name || path.basename(mod.path), path: fs.realpathSync.native(mod.path)});
 }
 return mods;
}

// The server takes the player's own difficulty: "Custom" in server.cfg reads this block from the server profile.
function serverProfile(profileDir, name) {
 const file = path.join(profileDir, 'Users', name, name + '.Arma3Profile');
 if (fs.existsSync(file)) return true;
 const source = path.join(os.homedir(), 'Documents', 'Arma 3', os.userInfo().username + '.Arma3Profile');
 if (!fs.existsSync(source)) return false;
 const text = fs.readFileSync(source, 'utf8');
 const start = text.indexOf('class DifficultyPresets');
 if (start < 0) return false;
 let depth = 0, end = -1;
 for (let i = text.indexOf('{', start); i < text.length; i++) {
  if (text[i] === '{') depth++;
  if (text[i] === '}' && --depth === 0) { end = text.indexOf(';', i) + 1; break; }
 }
 if (end <= 0 || !/class CustomDifficulty/.test(text.slice(start, end))) return false;
 fs.mkdirSync(path.dirname(file), {recursive: true});
 fs.writeFileSync(file, text.slice(start, end) + '\r\n');
 return true;
}

function writeServerConfig(file, {coop, custom, password, adminPassword}) {
 const lines = [
  `hostname="Australia 2038${coop ? '' : ' (local)'}";`,
  `password="${password}";`,
  `passwordAdmin="${adminPassword}";`,
  // Both lists are what makes 127.0.0.1 a headless client: no player slot, no password, no signature or BattlEye check.
  'headlessClients[]={"127.0.0.1"};',
  'localClient[]={"127.0.0.1"};',
  `loopback=${coop ? 0 : 1};`,
  `upnp=0;`,
  'maxPlayers=10;',
  'verifySignatures=0;',
  'battlEye=0;',
  'kickDuplicate=0;',
  'persistent=1;',
  `disableVoN=${coop ? 0 : 1};`,
  // "Player … connected (id=…)" is written to the console log only, not to the RPT. Arma adds the PID to the name.
  `logFile="${CONSOLE_LOG}";`,
  'class Missions {',
  ' class Australia2038 {',
  `  template="${NAME}";`,
  `  difficulty="${custom ? 'Custom' : 'Regular'}";`,
  // Alone on the LAN the player is not "the host" of a dedicated server, so Zeus goes to every player.
  // With other players it stays with the logged-in admin (#login <admin password>).
  `  class Params { A38_Zeus=${coop ? 1 : 2}; };`,
  ' };',
  '};',
  ''];
 fs.writeFileSync(file, lines.join('\r\n'));
}

function steamValue(key, name) {
 const out = cp.spawnSync('reg.exe', ['query', 'HKCU\\Software\\Valve\\Steam' + key, '/v', name], {encoding: 'utf8', windowsHide: true}).stdout || '';
 const m = out.match(/REG_DWORD\s+(0x[0-9a-f]+)/i);
 return m ? parseInt(m[1], 16) : -1;
}
const steamRunningApp = () => steamValue('', 'RunningAppID');
const steamGameRunning = () => steamValue('\\Apps\\107410', 'Running') === 1;

function latestRpt(profileDir) {
 if (!fs.existsSync(profileDir)) return null;
 const logs = fs.readdirSync(profileDir).filter(f => /\.rpt$/i.test(f)).map(f => path.join(profileDir, f));
 return logs.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs)[0] || null;
}

function readLogs(profileDir, since) {
 const consoleLogs = fs.existsSync(profileDir) ? fs.readdirSync(profileDir).filter(f => /^server_console.*\.log$/i.test(f)).map(f => path.join(profileDir, f)) : [];
 const files = [latestRpt(profileDir), ...consoleLogs].filter(f => f && fs.existsSync(f) && fs.statSync(f).mtimeMs >= since);
 return files.map(f => fs.readFileSync(f, 'utf8')).join('\n');
}

function exited(child, role) {
 if (child.exitCode !== null) throw Error(`The ${role} exited with code ${child.exitCode} while starting; see its log in ${HOME}`);
}

// The server answers on its UDP game port once every mod is loaded: that is the moment a client can join.
async function waitForPort(child, minutes) {
 const deadline = Date.now() + minutes * 60000;
 while (Date.now() < deadline) {
  await sleep(3000);
  exited(child, 'server');
  const r = cp.spawnSync('netstat.exe', ['-an', '-p', 'UDP'], {encoding: 'utf8', windowsHide: true});
  if (new RegExp(`:${PORT}\\s`).test(r.stdout || '')) return;
 }
 throw Error(`The server did not open port ${PORT} within ${minutes} min`);
}

async function waitForLog(profileDir, pattern, minutes, child, role, since) {
 const deadline = Date.now() + minutes * 60000;
 while (Date.now() < deadline) {
  await sleep(3000);
  exited(child, role);
  const match = readLogs(profileDir, since).match(pattern);
  if (match) return match;
 }
 return null;
}

// Measured on 2026-11-09 (Steam registry while the process ran):
//   started as is, the process takes steam_appid.txt of the game folder, and Steam marks the GAME (107410) as
//   running: the player can no longer start Arma 3 from Steam. Started with the "Arma 3 Server" tool id, it still has
//   a Steam session (without one a headless client stays in the menu and never connects), and the game stays free.
const STEAM_TOOL = {SteamAppId: '233780', SteamGameId: '233780'};

function start(armaRoot, args, hidden) {
 const child = cp.spawn(path.join(armaRoot, SERVER_EXE), args, {cwd: armaRoot, env: {...process.env, ...STEAM_TOOL}, detached: true, stdio: 'ignore', windowsHide: hidden});
 child.unref();
 return child;
}

function stopRecorded() {
 if (!fs.existsSync(STATE)) return [];
 const state = JSON.parse(fs.readFileSync(STATE, 'utf8'));
 const alive = new Map([].concat(readArmaProcesses()).map(p => [p.Id, p.ProcessName]));
 const stopped = [];
 for (const [role, pid] of [['headless client', state.hcPid], ['server', state.serverPid]]) {
  // Only a process that is still the dedicated-server executable: a recycled PID is left alone.
  if (pid && /^arma3server_x64$/i.test(alive.get(pid) || '')) { process.kill(pid); stopped.push(`${role} (PID ${pid})`); }
 }
 fs.rmSync(STATE, {force: true});
 return stopped;
}

async function main() {
 if (flag('stop')) { console.log(JSON.stringify({stopped: stopRecorded()})); return; }
 assertNoArmaProcesses(readArmaProcesses());
 const armaRoot = resolveArmaRoot();
 const smoke = flag('smoke'), coop = flag('coop'), withClient = !smoke && !flag('no-client');
 if (!fs.existsSync(path.join(armaRoot, 'MPMissions', NAME + '.pbo'))) throw Error(`Mission not installed: MPMissions\\${NAME}.pbo`);
 if (!fs.existsSync(path.join(armaRoot, SERVER_EXE))) throw Error(SERVER_EXE + ' not found in ' + armaRoot);

 const mods = flag('clean')
  ? resolveMods(armaRoot, {macs: false}).map(p => ({name: path.basename(p), path: p}))
  : presetMods(armaRoot, option('preset') || DEFAULT_PRESET);
 const simMods = flag('same-mods') ? mods : mods.filter(m => !CLIENT_ONLY.test(m.name));
 const freeGb = os.freemem() / 2 ** 30, needGb = withClient ? 20 : 10;
 const warnings = [];
 if (freeGb < needGb) warnings.push(`Free RAM is ${freeGb.toFixed(1)} GB; ${withClient ? 'server, headless client and game' : 'server and headless client'} take about ${needGb} GB. Close the browser and LM Studio first.`);

 const base = smoke ? path.join(HOME, 'smoke') : HOME;
 const serverDir = path.join(base, 'server-profile'), hcDir = path.join(base, 'hc-profile');
 fs.mkdirSync(serverDir, {recursive: true});
 fs.mkdirSync(hcDir, {recursive: true});
 const custom = serverProfile(serverDir, 'A38Server');
 const password = crypto.randomBytes(4).toString('hex');
 const adminPassword = crypto.randomBytes(6).toString('hex');
 const cfg = path.join(base, 'server.cfg');
 writeServerConfig(cfg, {coop, custom, password, adminPassword});
 const simPar = path.join(base, 'mods-server.txt'), clientPar = path.join(base, 'mods-client.txt');
 fs.writeFileSync(simPar, modParameterLine(simMods.map(m => m.path), armaRoot));
 fs.writeFileSync(clientPar, modParameterLine(mods.map(m => m.path), armaRoot));

 const since = Date.now();
 const serverArgs = [`-port=${PORT}`, `-config=${cfg}`, `-profiles=${serverDir}`, '-name=A38Server', `-par=${simPar}`, '-noSound', '-enableHT', '-loadMissionToMemory'];
 if (!coop) serverArgs.push('-ip=127.0.0.1');
 // Without -autoInit the dedicated server waits in the lobby with no mission: the headless client is then refused
 // ("Server error: Player without identity headlessclient") and the game sits at the Arma logo (real run, 2026-11-10).
 serverArgs.push('-autoInit');
 const server = start(armaRoot, serverArgs, smoke);
 let hc = null;
 const record = () => fs.writeFileSync(STATE, JSON.stringify({serverPid: server.pid, hcPid: hc?.pid || 0, startedAt: new Date(since).toISOString(), smoke}, null, 2));
 record();
 console.log(`Server started (PID ${server.pid}), loading ${simMods.length} mods. This takes a few minutes…`);

 try {
  await waitForPort(server, 12);
  const hcArgs = ['-noSound', `-par=${simPar}`, '-client', `-connect=127.0.0.1:${PORT}`, `-password=${password}`, '-name=A38HC', `-profiles=${hcDir}`];
  hc = start(armaRoot, hcArgs, smoke);
  record();
  console.log(`Server is up. Headless client started (PID ${hc.pid}).`);

  if (smoke) {
   // The headless client's own log: it received the scenario from the server and started it as a headless client.
   await waitForLog(hcDir, /sessionID:/, 8, hc, 'headless client', since);
   const inMission = await waitForLog(hcDir, /MISSIONINIT: missionName=[^,]+,.*CBA_isHeadlessClient=true/, 2, hc, 'headless client', since);
   // Console log, when the server has flushed it: "Player headlessclient connected (id=HC12345)".
   const joined = inMission ? await waitForLog(serverDir, /Player (\S+) connected \(id=([^)]+)\)/, 1, hc, 'headless client', since) : null;
   const hcText = readLogs(hcDir, since);
   const result = {
    ok: Boolean(inMission),
    headlessLoadedScenario: Boolean(inMission),
    headlessReachedMenu: /sessionID:/.test(hcText),
    headlessHasSteamSession: !/SteamAPI initialization failed/.test(hcText),
    // What Steam showed as running while server and headless client were up: 233780 is the server tool, 107410 the game.
    steamRunningApp: steamRunningApp(),
    gameMarkedRunning: steamGameRunning(),
    headlessIdentity: joined ? joined[2] : 'not in the console log yet',
    scenarioStarted: /\[A38\]\[INIT\]/.test(readLogs(serverDir, since)),
    serverMods: simMods.length,
    logs: {server: serverDir, headlessClient: hcDir},
    warnings
   };
   console.log(JSON.stringify(result, null, 2));
   if (!result.ok) process.exitCode = 1;
   return;
  }

  let via = '';
  if (withClient) {
   // The game client takes the address and the port separately, as the Arma launcher passes them.
   const args = ['-noSplash', '-skipIntro', '-world=empty', '-enableHT', `-par=${clientPar}`, '-connect=127.0.0.1', `-port=${PORT}`, `-password=${password}`];
   via = launchClient(armaRoot, args, flag('direct')).executable;
  }
  console.log(JSON.stringify({
   server: {pid: server.pid, mods: simMods.length, profile: serverDir},
   headlessClient: {pid: hc.pid, profile: hcDir},
   game: withClient ? {via, mods: mods.length, connect: `127.0.0.1:${PORT}`} : `not started; join 127.0.0.1:${PORT}`,
   password,
   adminPassword,
   zeus: coop ? 'logged-in admin: #login ' + adminPassword : 'every player',
   difficulty: custom ? 'Custom (copied from your profile)' : 'Regular',
   stop: 'node tools/start-australia2038-hc.js --stop',
   warnings
  }, null, 2));
 } catch (error) {
  // A half-started set is worse than none: stop what this run started.
  for (const child of [hc, server]) { try { if (child && child.exitCode === null) process.kill(child.pid); } catch {} }
  fs.rmSync(STATE, {force: true});
  throw error;
 } finally {
  if (smoke) {
   for (const child of [hc, server]) { try { if (child && child.exitCode === null) process.kill(child.pid); } catch {} }
   fs.rmSync(STATE, {force: true});
  }
 }
}

if (require.main === module) main().catch(error => { console.error(error.message); process.exitCode = 1; });
module.exports = {presetMods, writeServerConfig, serverProfile, CLIENT_ONLY};
