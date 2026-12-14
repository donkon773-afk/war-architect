'use strict';
// Pure builders for a dedicated server run: config file texts and the launch
// plan (server + 0..5 headless clients). Nothing here touches the disk or
// starts a process, so everything is testable; dedicated-launch.js applies it.
const path = require('node:path');
const {normalize} = require('./dedicated-settings');

const MAX_HC = 5;
const q = value => '"' + String(value).replace(/"/g, '""') + '"';
const flag = value => (value ? 1 : 0);
const lines = text => String(text || '').split('\n').map(line => line.trim()).filter(Boolean);
const isIp = text => /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/.test(text);

// A mission "template" is the PBO file name without .pbo: Name.world
function missionTemplate(name) {
  const template = String(name || '').replace(/\.pbo$/i, '');
  if (!/^[A-Za-z0-9_\-.]+\.[A-Za-z0-9_\-]+$/.test(template)) throw new Error('Имя миссии должно иметь вид Название.карта (латиница, цифры, _ и -)');
  return template;
}

function buildServerCfg(input, mission) {
  const s = normalize(input);
  const hcIps = ['127.0.0.1'].concat(s.hcLocalOnly ? [] : lines(s.hcExtraIps).filter(isIp));
  const out = [];
  out.push('// Создано панелью «Архитектор войны». Правки вручную будут перезаписаны при следующем запуске.');
  out.push(`hostname = ${q(s.hostname)};`);
  out.push(`password = ${q(s.password)};`);
  out.push(`passwordAdmin = ${q(s.passwordAdmin)};`);
  out.push(`serverCommandPassword = ${q(s.serverCommandPassword)};`);
  // admins[]: эти Steam ID получают права администратора по #login без пароля (вики BI, server.cfg)
  const admins = lines(s.adminUids).filter(uid => /^\d{17}$/.test(uid));
  if (admins.length) out.push(`admins[] = {${admins.map(q).join(', ')}};`);
  // Each headless client occupies a player slot.
  out.push(`maxPlayers = ${s.maxPlayers + s.hcCount};`);
  out.push(`motd[] = {${lines(s.motd).map(q).join(', ')}};`);
  out.push(`motdInterval = ${s.motdInterval};`);
  out.push(`loopback = ${s.loopback ? 'true' : 'false'};`);
  out.push(`BattlEye = ${flag(s.battlEye)};`);
  out.push(`verifySignatures = ${s.verifySignatures};`);
  out.push(`allowedFilePatching = ${s.allowedFilePatching};`);
  out.push(`kickDuplicate = ${flag(s.kickDuplicate)};`);
  out.push(`voteThreshold = ${s.voteThreshold};`);
  out.push(`voteMissionPlayers = ${s.voteMissionPlayers};`);
  out.push(`disableVoN = ${flag(s.disableVoN)};`);
  out.push(`vonCodecQuality = ${s.vonCodecQuality};`);
  out.push(`persistent = ${flag(s.persistent)};`);
  out.push(`drawingInMap = ${s.drawingInMap ? 'true' : 'false'};`);
  if (s.maxPing > 0) out.push(`maxPing = ${s.maxPing};`);
  if (s.maxDesync > 0) out.push(`maxDesync = ${s.maxDesync};`);
  if (s.maxPacketLoss > 0) out.push(`maxPacketLoss = ${s.maxPacketLoss};`);
  if (s.maxPing > 0 || s.maxDesync > 0 || s.maxPacketLoss > 0) out.push('kickClientsOnSlowNetwork[] = {1, 1, 1, 1};');
  out.push(`disconnectTimeout = ${s.disconnectTimeout};`);
  out.push(`steamProtocolMaxDataSize = ${s.steamProtocolMaxDataSize};`);
  out.push(`forcedDifficulty = ${q(s.forcedDifficulty)};`);
  out.push(`skipLobby = ${s.skipLobby ? 'true' : 'false'};`);
  out.push(`autoSelectMission = ${s.autoSelectMission ? 'true' : 'false'};`);
  out.push(`randomMissionOrder = ${s.randomMissionOrder ? 'true' : 'false'};`);
  out.push(`missionsToServerRestart = ${s.missionsToServerRestart};`);
  out.push(`roleTimeOut = ${s.roleTimeOut};`);
  out.push(`briefingTimeOut = ${s.briefingTimeOut};`);
  out.push(`debriefingTimeOut = ${s.debriefingTimeOut};`);
  out.push(`lobbyIdleTimeout = ${s.lobbyIdleTimeout};`);
  out.push(`logFile = ${q(s.logFile.replace(/[\\/:*?"<>|]/g, '_') || 'server_console.log')};`);
  out.push(`timeStampFormat = ${q(s.timeStampFormat)};`);
  out.push(`statisticsEnabled = ${flag(s.statisticsEnabled)};`);
  if (s.hcCount > 0 || !s.hcLocalOnly) {
    out.push(`headlessClients[] = {${hcIps.map(q).join(', ')}};`);
    out.push(`localClient[] = {${hcIps.map(q).join(', ')}};`);
  }
  if (mission) {
    out.push('class Missions {');
    out.push('  class ArchitectWar {');
    out.push(`    template = ${q(missionTemplate(mission))};`);
    out.push(`    difficulty = ${q(s.missionDifficulty)};`);
    out.push('  };');
    out.push('};');
  }
  return out.join('\r\n') + '\r\n';
}

function buildBasicCfg(input) {
  const s = normalize(input);
  return [
    '// Создано панелью «Архитектор войны».',
    `MaxMsgSend = ${s.MaxMsgSend};`,
    `MaxSizeGuaranteed = ${s.MaxSizeGuaranteed};`,
    `MaxSizeNonguaranteed = ${s.MaxSizeNonguaranteed};`,
    `MinBandwidth = ${s.MinBandwidth};`,
    `MaxBandwidth = ${s.MaxBandwidth};`,
    `MinErrorToSend = ${s.MinErrorToSend};`,
    `MinErrorToSendNear = ${s.MinErrorToSendNear};`,
    `MaxCustomFileSize = ${s.MaxCustomFileSize};`,
    'class sockets {',
    `  maxPacketSize = ${s.maxPacketSize};`,
    '};'
  ].join('\r\n') + '\r\n';
}

const DIFFICULTY_OPTIONS = ['reducedDamage', 'groupIndicators', 'friendlyTags', 'enemyTags', 'detectedMines', 'commands', 'waypoints', 'weaponInfo', 'stanceIndicator', 'staminaBar', 'weaponCrosshair', 'visionAid', 'thirdPersonView', 'cameraShake', 'scoreTable', 'deathMessages', 'vonID', 'mapContent', 'mapContentEnemy', 'mapContentMines', 'autoReport', 'multipleSaves', 'tacticalPing'];

// Server profile: <profiles>\Users\<name>\<name>.Arma3Profile
function buildServerProfile(input) {
  const s = normalize(input);
  const out = ['// Создано панелью «Архитектор войны».', 'class DifficultyPresets {', '  class CustomDifficulty {', '    class Options {'];
  for (const key of DIFFICULTY_OPTIONS) out.push(`      ${key} = ${typeof s[key] === 'boolean' ? flag(s[key]) : s[key]};`);
  out.push('    };', '    aiLevelPreset = 3;', '  };', '  class CustomAILevel {', `    skillAI = ${s.aiSkill};`, `    precisionAI = ${s.aiPrecision};`, '  };', '};');
  out.push(`viewDistance = ${s.viewDistanceServer};`, `preferredObjectViewDistance = ${Math.min(s.viewDistanceServer, 3000)};`);
  return out.join('\r\n') + '\r\n';
}

// Core layout, the same one A3 Optimizer 2 uses (a3optimizer2/src/hc.rs `masks`):
// one physical core = two logical processors; every local headless client gets
// its own core counted from the end; of the R cores that remain the server takes
// the last two and the player's game the rest (R=4: they share core 2, R=3:
// game 0-1 / server 2, R=2: one core each). Fewer than four cores: no pinning.
// When clients outnumber the cores left after reserving two, they share HC cores.
function planAffinity(logicalCpus, hcCount) {
  const threads = Math.max(1, Math.min(64, Math.floor(logicalCpus) || 1));
  const count = Math.max(0, Math.min(MAX_HC, Math.floor(hcCount) || 0));
  const cores = Math.max(1, Math.floor(threads / 2));
  if (cores < 4) return {game: null, server: null, clients: Array.from({length: count}, () => null), pinned: false};
  const core = c => 3n << BigInt(c * 2);
  const range = (from, to) => { let m = 0n; for (let c = from; c < to; c++) m |= core(c); return m; };
  const hcCores = Math.min(count, cores - 2);
  const r = cores - hcCores;
  let game, server;
  if (r === 2) { game = core(0); server = core(1); }
  else if (r === 3) { game = range(0, 2); server = core(2); }
  else if (r === 4) { game = range(0, 3); server = range(2, 4); }
  else { game = range(0, r - 2); server = range(r - 2, r); }
  const clients = [];
  for (let i = 0; i < count; i++) clients.push(core(r + (i % Math.max(1, hcCores))));
  return {game, server, clients, pinned: true};
}

function modArg(list) { return list.filter(Boolean).join(';'); }

// options: {gameDir, runDir, profileName, mission, mods[], serverMods[], logicalCpus}
function buildLaunchPlan(input, options) {
  const s = normalize(input);
  const o = options || {};
  if (!o.gameDir || !o.runDir) throw new Error('Не заданы папка игры и папка запуска');
  const profileName = String(o.profileName || 'server').replace(/[^A-Za-z0-9_\-]/g, '') || 'server';
  const mods = (o.mods || []).map(String);
  const serverMods = (o.serverMods || []).map(String);
  const affinity = planAffinity(s.hcAffinity ? (o.logicalCpus || 1) : 1, s.hcCount);
  const serverExe = path.join(o.gameDir, 'arma3server_x64.exe');
  const cfgPath = path.join(o.runDir, 'server.cfg');
  const basicPath = path.join(o.runDir, 'basic.cfg');
  const profiles = path.join(o.runDir, 'profiles');
  const cpuCount = s.cpuCount;

  const serverArgs = [`-config=${cfgPath}`, `-cfg=${basicPath}`, `-profiles=${profiles}`, `-port=${s.port}`, `-name=${profileName}`, '-world=empty'];
  if (mods.length) serverArgs.push(`-mod=${modArg(mods)}`);
  if (serverMods.length) serverArgs.push(`-serverMod=${modArg(serverMods)}`);
  if (s.autoInit) serverArgs.push('-autoInit');
  if (s.loadMissionToMemory) serverArgs.push('-loadMissionToMemory');
  serverArgs.push(`-limitFPS=${s.limitFPS}`);
  if (cpuCount > 0) serverArgs.push(`-cpuCount=${cpuCount}`);
  serverArgs.push(`-exThreads=${s.exThreads}`);
  if (s.enableHT) serverArgs.push('-enableHT');
  if (s.hugePages) serverArgs.push('-hugePages');
  if (s.malloc) serverArgs.push(`-malloc=${s.malloc}`);
  if (s.maxMem > 0) serverArgs.push(`-maxMem=${s.maxMem}`);
  if (s.netlog) serverArgs.push('-netlog');
  if (s.allowedFilePatching !== '0') serverArgs.push('-filePatching');

  const clients = [];
  for (let i = 0; i < s.hcCount; i++) {
    const name = `HC${i + 1}`;
    const args = ['-client', '-connect=127.0.0.1', `-port=${s.port}`, `-profiles=${path.join(o.runDir, 'profiles-' + name.toLowerCase())}`, `-name=${name}`, '-nosound', '-skipIntro', '-noSplash', '-world=empty', '-limitFPS=50', '-exThreads=7'];
    if (s.password) args.push(`-password=${s.password}`);
    if (mods.length) args.push(`-mod=${modArg(mods)}`);
    if (s.enableHT) args.push('-enableHT');
    if (s.malloc) args.push(`-malloc=${s.malloc}`);
    if (s.allowedFilePatching !== '0') args.push('-filePatching');
    clients.push({name, exe: serverExe, args, priority: s.hcPriority, affinity: affinity.clients[i], delaySeconds: s.hcWaitServer + i * s.hcDelay});
  }

  // ваша игра: те же моды, сразу подключается к серверу
  let game = null;
  if (s.clientLaunch) {
    const args = ['-connect=127.0.0.1', `-port=${s.port}`, '-skipIntro', '-noSplash'];
    if (s.password) args.push(`-password=${s.password}`);
    if (mods.length) args.push(`-mod=${modArg(mods)}`);
    if (s.clientName) args.push(`-name=${s.clientName}`);
    if (s.clientWindowed) args.push('-window');
    if (s.enableHT) args.push('-enableHT');
    if (s.allowedFilePatching === '2') args.push('-filePatching');
    const after = clients.length ? clients[0].delaySeconds : 0;
    // the game itself runs as Arma 3 (107410): with the server tool id (233780) Steam gives it no Arma 3 ticket and the server kicks the player
    game = {name: 'game', exe: path.join(o.gameDir, 'arma3_x64.exe'), args, env: {SteamAppId: '107410', SteamGameId: '107410'}, priority: 'Normal', affinity: affinity.game, delaySeconds: Math.max(s.clientDelay, after + (clients.length ? s.hcDelay : 0))};
  }

  return {
    runDir: o.runDir,
    game,
    files: [
      {path: cfgPath, text: buildServerCfg(s, o.mission)},
      {path: basicPath, text: buildBasicCfg(s)},
      {path: path.join(profiles, 'Users', profileName, profileName + '.Arma3Profile'), text: buildServerProfile(s)}
    ],
    env: {SteamAppId: '233780', SteamGameId: '233780'},
    server: {name: 'server', exe: serverExe, args: serverArgs, priority: s.serverPriority, affinity: affinity.server, port: s.port},
    clients,
    gameAffinity: affinity.game,
    pinned: affinity.pinned,
    slots: s.maxPlayers + s.hcCount
  };
}

// Human-readable command lines with secrets hidden: safe to show and log.
function describePlan(plan) {
  const hide = arg => (/^-password=/.test(arg) ? '-password=***' : arg);
  const line = p => [p.exe].concat(p.args.map(hide)).map(a => (/\s/.test(a) ? '"' + a + '"' : a)).join(' ');
  return [plan.server].concat(plan.clients, plan.game ? [plan.game] : []).map(p => ({name: p.name, priority: p.priority, affinity: p.affinity === null || p.affinity === undefined ? null : '0x' + p.affinity.toString(16), delaySeconds: p.delaySeconds || 0, command: line(p)}));
}

module.exports = {MAX_HC, missionTemplate, buildServerCfg, buildBasicCfg, buildServerProfile, planAffinity, buildLaunchPlan, describePlan};
