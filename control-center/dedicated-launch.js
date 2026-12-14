'use strict';
// Runs what dedicated-config.js planned: writes the config files, starts
// arma3server_x64.exe and up to five headless clients, sets priority and core
// affinity, remembers the PIDs so the panel can show status and stop them.
// The mechanism follows A3 Optimizer 2 (a3optimizer2/src/launcher.rs).
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {spawn, execFile} = require('node:child_process');
const {promisify} = require('node:util');
const run = promisify(execFile);
const config = require('./dedicated-config');
const {MODE_IDS} = require('./dedicated-profiles');
const warkit = require('./warkit-server');
const modsLib = require('./warkit-mods');

const DATA = path.join(__dirname, 'data', 'dedicated');
const STATE = path.join(DATA, 'state.json');
const LAUNCHER_DIR = path.join(process.env.LOCALAPPDATA || '', 'Arma 3 Launcher');
const BALANCER = path.join(os.homedir(), 'Documents', 'Craft Anything', 'arma-3-2', 'app', 'out', '@A3Opt_HC');
const PS = 'powershell.exe';
const timers = new Set();
let journal = [];

function note(text) {
  journal.push({at: new Date().toISOString(), text});
  if (journal.length > 200) journal = journal.slice(-200);
}

function gameDir() {
  const candidates = [process.env.ARMA3_DIR, 'H:\\SteamLibrary\\steamapps\\common\\Arma 3', 'G:\\SteamLibrary\\steamapps\\common\\Arma 3', 'E:\\SteamLibrary\\steamapps\\common\\Arma 3', 'C:\\Program Files (x86)\\Steam\\steamapps\\common\\Arma 3'];
  return candidates.find(dir => dir && fs.existsSync(path.join(dir, 'arma3server_x64.exe'))) || null;
}

// ---- mods: presets of the official launcher (.preset2), like the Optimizer
function listPresets() {
  try {
    return fs.readdirSync(path.join(LAUNCHER_DIR, 'Presets')).filter(name => /\.preset2$/i.test(name) && !/^arma3\.default/i.test(name)).map(name => name.replace(/\.preset2$/i, '')).sort((a, b) => a.localeCompare(b, 'ru'));
  } catch { return []; }
}

function steamPaths() {
  const map = new Map();
  try {
    const data = JSON.parse(fs.readFileSync(path.join(LAUNCHER_DIR, 'Steam.json'), 'utf8').replace(/^\uFEFF/, ''));
    for (const item of data.Extensions || []) if (item && item.Id && item.ExtensionPath) map.set(String(item.Id), String(item.ExtensionPath));
  } catch {}
  return map;
}

// Returns {mods: [absolute paths], missing: [ids that are not on disk]}
function resolvePreset(name) {
  if (!name) return {mods: [], missing: []};
  if (!listPresets().includes(name)) throw new Error('Набор модов не найден: ' + name);
  const xml = fs.readFileSync(path.join(LAUNCHER_DIR, 'Presets', name + '.preset2'), 'utf8');
  const known = steamPaths();
  const mods = [], missing = [];
  for (const match of xml.matchAll(/<id>([^<]+)<\/id>/g)) {
    const id = match[1].trim();
    const dir = id.startsWith('local:') ? id.slice(6).replace(/[\\/]+$/, '') : known.get(id);
    if (dir && fs.existsSync(dir)) mods.push(dir); else missing.push(id);
  }
  return {mods, missing};
}

function listMissions() {
  const dir = gameDir();
  if (!dir) return [];
  try { return fs.readdirSync(path.join(dir, 'MPMissions')).filter(name => /\.pbo$/i.test(name)).map(name => name.replace(/\.pbo$/i, '')).sort((a, b) => a.localeCompare(b)); } catch { return []; }
}

// arma3server ignores -config when the path has a space, so paths go through
// their 8.3 short form (the Optimizer does the same).
async function shortPath(target) {
  if (!/\s/.test(target)) return target;
  try {
    const result = await run(PS, ['-NoProfile', '-Command', "(New-Object -ComObject Scripting.FileSystemObject).GetFolder($env:AW_PATH).ShortPath"], {windowsHide: true, timeout: 15000, env: {...process.env, AW_PATH: target}});
    const short = result.stdout.trim();
    if (short && !/\s/.test(short) && fs.existsSync(short)) return short;
  } catch {}
  throw new Error('Папка запуска содержит пробел, а короткий путь Windows получить не удалось: ' + target);
}

async function ps(script, env) {
  const result = await run(PS, ['-NoProfile', '-Command', script], {windowsHide: true, timeout: 20000, env: {...process.env, ...env}});
  return result.stdout.trim();
}

// exe: arma3server_x64 (сервер и headless-клиенты) или arma3_x64 (игра, запущенная панелью)
async function alive(pid, exe = 'arma3server_x64') {
  if (!Number.isSafeInteger(pid) || pid < 1) return false;
  try { return (await ps("$p=Get-Process -Id ([int]$env:AW_PID) -ErrorAction SilentlyContinue; if($p -and $p.ProcessName -eq $env:AW_EXE){'1'}else{'0'}", {AW_PID: String(pid), AW_EXE: exe})) === '1'; } catch { return false; }
}
const exeOf = proc => (proc.name === 'game' ? 'arma3_x64' : 'arma3server_x64');

async function tune(pid, priority, affinity) {
  const mask = affinity === null || affinity === undefined ? '' : affinity.toString();
  await ps("$p=Get-Process -Id ([int]$env:AW_PID); $p.PriorityClass=$env:AW_PRIO; if($env:AW_MASK){$p.ProcessorAffinity=[IntPtr][long]$env:AW_MASK}", {AW_PID: String(pid), AW_PRIO: priority, AW_MASK: mask});
}

async function portOpen(port) {
  try { return (await ps("@(Get-NetUDPEndpoint -LocalPort ([int]$env:AW_PORT) -ErrorAction SilentlyContinue).Count", {AW_PORT: String(port)})) !== '0'; } catch { return false; }
}

function readState() { try { return JSON.parse(fs.readFileSync(STATE, 'utf8')); } catch { return null; } }
function writeState(state) { fs.mkdirSync(DATA, {recursive: true}); fs.writeFileSync(STATE + '.tmp', JSON.stringify(state, null, 2)); fs.renameSync(STATE + '.tmp', STATE); }

function startProcess(proc, env, cwd) {
  const child = spawn(proc.exe, proc.args, {cwd, env: {...process.env, ...env}, detached: true, stdio: 'ignore', windowsHide: false});
  child.unref();
  return new Promise((resolve, reject) => { child.once('error', reject); child.once('spawn', () => resolve(child.pid)); });
}

// Builds the plan without touching anything: used by the "что будет запущено" preview.
async function preview(mode, settings, choice) {
  if (!MODE_IDS.has(mode)) throw new Error('Неизвестный режим: ' + mode);
  const dir = gameDir();
  if (!dir) throw new Error('Не найден arma3server_x64.exe. Укажите папку игры в переменной ARMA3_DIR.');
  const selected = choice || {};
  const preset = resolvePreset(selected.preset || '');
  // WarKit: сценарий режима → его миссия (собирается при запуске) и обязательные моды карты и армий
  const kit = warkit.plan(selected, {gameDir: dir});
  const mission = kit.template || selected.mission || '';
  if (!kit.template && selected.mission && !listMissions().includes(config.missionTemplate(selected.mission))) throw new Error('Миссии нет в папке MPMissions игры: ' + selected.mission);
  const extra = (Array.isArray(selected.extraMods) ? selected.extraMods : []).filter(p => typeof p === 'string' && fs.existsSync(p));
  const off = new Set((Array.isArray(selected.disabledMods) ? selected.disabledMods : []).map(modsLib.norm));
  const allMods = modsLib.merge(preset.mods, kit.required.map(m => m.path).filter(p => fs.existsSync(p)), extra).filter(p => !off.has(modsLib.norm(p)));
  const missingRequired = kit.required.filter(m => !fs.existsSync(m.path)).map(m => m.name + ' (' + m.path + ')');
  const modeDir = path.join(DATA, mode);
  fs.mkdirSync(modeDir, {recursive: true});
  const runDir = await shortPath(modeDir);
  const serverMods = selected.balancer !== false && fs.existsSync(path.join(BALANCER, 'addons', 'a3opt_hc.pbo')) && Number(settings && settings.hcCount) > 0 ? [BALANCER] : [];
  const plan = config.buildLaunchPlan(settings, {gameDir: dir, runDir, profileName: 'server', mission, mods: allMods, serverMods, logicalCpus: os.cpus().length});
  return {plan, missingMods: preset.missing.concat(missingRequired), modCount: allMods.length, mods: allMods, required: kit.required, scenario: kit.scenario, missingClasses: kit.missingClasses, missingPatches: kit.missingPatches, balancer: serverMods.length > 0};
}

async function status() {
  const state = readState();
  if (!state) return {running: false, processes: [], journal};
  const processes = [];
  for (const proc of state.processes) processes.push({name: proc.name, pid: proc.pid, alive: await alive(proc.pid, exeOf(proc))});
  const running = processes.some(proc => proc.alive && proc.name !== 'game') || timers.size > 0;
  if (!running) { try { fs.unlinkSync(STATE); } catch {} }
  return {running, mode: state.mode, port: state.port, startedAt: state.startedAt, pending: timers.size, processes, journal};
}

async function start(mode, settings, choice) {
  if ((await status()).running) throw new Error('Сервер уже запущен из панели. Сначала остановите его.');
  const {plan, missingMods, scenario} = await preview(mode, settings, choice);
  if (scenario) {
    const out = warkit.deploy(choice, {gameDir: gameDir()});
    note(`Миссия сценария «${scenario.title}» собрана и установлена: ${out.pbo}.`);
  }
  if (missingMods.length) throw new Error('В наборе есть моды, которых нет на диске: ' + missingMods.slice(0, 5).join(', ') + (missingMods.length > 5 ? ` и ещё ${missingMods.length - 5}` : ''));
  if (await portOpen(plan.server.port)) throw new Error(`Порт ${plan.server.port} уже занят. Выберите другой порт в разделе «Основное».`);
  journal = [];
  for (const file of plan.files) { fs.mkdirSync(path.dirname(file.path), {recursive: true}); fs.writeFileSync(file.path, '\uFEFF' + file.text, 'utf8'); }
  const cwd = path.dirname(plan.server.exe);
  const state = {mode, port: plan.server.port, startedAt: new Date().toISOString(), processes: []};
  const pid = await startProcess(plan.server, plan.env, cwd);
  state.processes.push({name: 'server', pid});
  writeState(state);
  note(`Сервер запущен (PID ${pid}), порт ${plan.server.port}.`);
  try { await tune(pid, plan.server.priority, plan.server.affinity); } catch (error) { note('Не удалось задать приоритет и ядра серверу: ' + error.message); }

  const later = plan.clients.concat(plan.game ? [plan.game] : []);
  if (later.length) {
    // Clients wait until the server owns its UDP port, then start one by one.
    const began = Date.now();
    const waitPort = setInterval(async () => {
      const up = await portOpen(plan.server.port);
      if (!up && Date.now() - began < 300000 && await alive(pid)) return;
      clearInterval(waitPort); timers.delete(waitPort);
      if (!up) return note('Сервер не открыл порт за 5 минут — headless-клиенты и игра не запущены. Смотрите журнал сервера.');
      note(plan.game ? 'Сервер открыл порт, запускаю headless-клиенты и игру по очереди.' : 'Сервер открыл порт, запускаю headless-клиенты по очереди.');
      for (const client of later) {
        const timer = setTimeout(async () => {
          timers.delete(timer);
          try {
            if (!await alive(pid)) return note(`${client.name} не запущен: сервер уже не работает.`);
            const hcPid = await startProcess(client, client.env || plan.env, client.name === 'game' ? path.dirname(client.exe) : cwd);
            const current = readState() || state;
            current.processes.push({name: client.name, pid: hcPid});
            writeState(current);
            note(client.name === 'game' ? `Игра запущена (PID ${hcPid}) и подключается к серверу.` : `${client.name} запущен (PID ${hcPid}).`);
            if (client.name !== 'game') await tune(hcPid, client.priority, client.affinity);
          } catch (error) { note(`${client.name}: ${error.message}`); }
        }, client.delaySeconds * 1000);
        timers.add(timer);
      }
    }, 3000);
    timers.add(waitPort);
  }
  return {started: true, commands: config.describePlan(plan)};
}

async function stop() {
  for (const timer of timers) { clearTimeout(timer); clearInterval(timer); }
  timers.clear();
  const state = readState();
  if (!state) return {stopped: 0};
  let stopped = 0;
  // Clients first, the server last; only our own arma3server_x64 PIDs are touched.
  // The game client started by the panel is left running: the player closes it.
  for (const proc of state.processes.slice().reverse()) {
    if (proc.name === 'game' || !await alive(proc.pid)) continue;
    try { await ps('Stop-Process -Id ([int]$env:AW_PID) -Force', {AW_PID: String(proc.pid)}); stopped++; } catch (error) { note(`Не удалось остановить ${proc.name}: ${error.message}`); }
  }
  try { fs.unlinkSync(STATE); } catch {}
  note(`Остановлено процессов: ${stopped}.`);
  return {stopped};
}

module.exports = {gameDir, listPresets, resolvePreset, listMissions, preview, start, stop, status};
