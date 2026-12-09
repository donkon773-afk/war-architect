'use strict';

// Hidden, non-dedicated MP host QA. Preparation is the default; --launch is explicit.
// node tools/run-acw-host-qa.js --phase startup --launch --minutes 5
// node tools/run-acw-host-qa.js --phase save --launch --minutes 8
// node tools/run-acw-host-qa.js --phase load --session <save-session> --launch --minutes 8
const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');
const crypto = require('node:crypto');
const dgram = require('node:dgram');
const {ROOT, OUT, SHELL, packMission, sha256, stamp, filesUnder} = require('./build-acw');
const {resolveArmaRoot, selectMods} = require('./start-acw');
const {modParameterLine, readArmaProcesses} = require('./run-becti-engine-audit');
const shared = require('./run-acw-qa');

const SOURCE = path.join(ROOT, 'missions', 'Australia_CivilWar_2035_Host.australia');
const QA_NAME = 'ACW_Host_QA.australia';
const SESSION_ROOT = path.join(OUT, 'host-qa-sessions');
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const BASE_CHECKS = ['HOST_MULTIPLAYER', 'HOST_SERVER', 'HOST_INTERFACE', 'HOST_PLAYER_LOCAL',
  'HOST_PLAYABLE_SLOTS_12', 'HOST_AI_SLOTS_11', 'HOST_PLAYER_COMMANDER'];
const STARTUP_CHECKS = [...BASE_CHECKS, 'HOST_STARTUP_DAMAGE_GUARD', 'HOST_STARTUP_DAMAGE_RESTORED', 'HOST_NATIVE_CONFIG_OPEN', 'HOST_NATIVE_FACTION_LISTS', 'HOST_NATIVE_FACTIONS_SELECTED',
  'HOST_NATIVE_LOADOUT_OPEN', 'HOST_NATIVE_FACTIONS_COMMITTED', 'HOST_NATIVE_PLAYER_ARSENAL', 'HOST_NATIVE_PLAYER_KIT_EDIT',
  'HOST_NATIVE_AI_PREVIEW', 'HOST_NATIVE_AI_ARSENAL', 'HOST_NATIVE_AI_KIT_EDIT', 'HOST_PLAYER_IDENTITY_PRESERVED',
  'HOST_STARTUP_TABS', 'HOST_STARTUP_OPERATIONS', 'HOST_READY'];
const INTEGRATION_CHECKS=['UI_ONE_HQ_ACTION','UI_REPEAT_NATIVE_ACTIONS','UI_FOREIGN_ACTION_PRESERVED','UI_RESET_HQ_PRESERVED','UI_CBA_KEYBIND','UI_BASE_TAB','UI_BUILD_ONE_WINDOW','UI_BUILD_RETURN','UI_GARRISON_ONE_WINDOW','UI_GARRISON_RETURN','UI_ARSENAL_BUTTON','UI_ARSENAL_RETURN','UI_SUPPORT_BUTTON','UI_SAVE_BUTTON','UI_ZEUS_ASSIGNED','UI_ZEN_ACTIVE_CURATOR','UI_ZEN_ONE_ATTRIBUTES','UI_ZEN_VEHICLE_SELECTED','UI_ZEN_PROP_SELECTED','UI_ZEN_UNIT_SELECTED','UI_ZEN_VEHICLE_EDITOR','UI_ZEN_PROP_EDITOR','UI_ZEN_UNIT_EDITOR','UI_ZEN_VEHICLE_DAMAGE','UI_ZEN_PROP_DAMAGE','UI_ZEN_UNIT_DAMAGE','UI_ZEN_VEHICLE_FUEL'];
const SMOKE_CHECKS = [...STARTUP_CHECKS, 'HOST_WORLD', 'HOST_UI_OPEN', 'HOST_PERSONAL_AI_PURCHASE',
  'HOST_CATALOG_ALL_PUBLIC_CLASSES', 'HOST_CATALOG_FILTER_CATEGORY', 'HOST_CATALOG_FILTER_FACTION',
  'HOST_CATALOG_FILTER_SEARCH', 'HOST_CATALOG_FILTER_RESET', 'HOST_DYNAMIC_VEHICLE_PURCHASE',
  'HOST_HC_GROUP_PURCHASE', 'HOST_HC_REGISTERED', 'HOST_HC_MOVE', 'HOST_ZEUS_SUITE_FINISHED',
  ...shared.REQUIRED_CHECKS.filter(name => name.startsWith('ZEUS_'))];
const PERSISTENCE_CHECKS = {
  save: ['READY_HOST', 'BUY_HUNTER', 'BUY_MEDIC', 'BUY_TEAM_RIFLE', 'HVT_PHYSICAL', 'NODE_PRODUCTION_REPAIR',
    'ACTIVE_CONTRACT_FIXTURE', 'SAVE_UI_OPEN', 'SAVE_COMMITTED', 'SNAPSHOT_VALID', 'SCHEMA_COMPLETE',
    'EXPLICIT_SAVE_ARMS_AUTOSAVE', 'SAVE_LEAVES_CURRENT_CONTRACT'],
  load: ['READY_HOST', 'SAVED_PROFILE_READ', 'MISSING_MOD_REJECTED_BEFORE_MUTATION', 'FACTION_MISMATCH_REJECTED',
    'FRESH_RUN_PRESERVES_SAVE', 'LOAD_UI_ENABLED', 'LOAD_COMMITTED', 'BALANCE_INTEL_RESTORED', 'HVT_GATES_RESTORED',
    'AA_PHYSICAL_RESTORED', 'NODE_PROGRESS_RESTORED', 'INCOMPLETE_OPERATIONS_RESET', 'HC_OWNERSHIP_RESTORED',
    'HC_WAYPOINT_RESTORED', 'ALL_RETAINED_ENTITIES', 'ENTITY_ATTRIBUTES', 'LOADOUTS_AND_CARGO', 'ZEUS_PROP_TRANSFORM',
    'MAIN_TRUCK_RESTORED', 'BUILDING_NATIVE_ACTIONS', 'ZEUS_STILL_ASSIGNED', 'LOAD_ONCE_GUARD']
};
const FACTIONS_CHECKS = ['ISOLATED_HOST', 'READY', 'SELECTION', 'PLAYER_SIDE', 'LOBBY_AI_SIDE', 'SIDE_RELATIONS',
  'CIVILIAN_POOLS', 'INFANTRY_POOLS', 'ROLE_CLASSES', 'CAMPAIGN_ENEMY_SIDE', 'CAMPAIGN_ENEMY_FACTION', 'CAMPAIGN_AA_CREW',
  'BUY_GROUP', 'BUY_DEBIT', 'BUY_SIDE', 'BUY_FACTION', 'BUY_OWNERSHIP', 'RESCUE_ACCEPT', 'RESCUE_CIVILIAN_SIDE',
  'RESCUE_CIVILIAN_FACTION', 'RESCUE_GUARDS', 'RESCUE_CANCEL'].map(name => 'HOST_FACTIONS_' + name);

function inside(parent, candidate) {
  const rel = path.relative(path.resolve(parent), path.resolve(candidate));
  return rel !== '' && !rel.startsWith('..' + path.sep) && rel !== '..' && !path.isAbsolute(rel);
}

function options(argv) {
  const value = (name, fallback) => {const i = argv.indexOf(name); return i < 0 ? fallback : argv[i + 1];};
  const result = {phase: value('--phase', 'smoke'), session: value('--session', null),
    minutes: Number(value('--minutes', 8)), port: Number(value('--port', 24892)),
    protectedPid: Number(value('--protected-pid', 37284)), launch: argv.includes('--launch'),
    rhs: argv.includes('--rhs'), zen: argv.includes('--zen'), allocator: value('--allocator',null), extraModPaths: [], startCommand: argv.includes('--start-command'), noPlayer: argv.includes('--no-player')};
  if(result.allocator && !['system','tbb4malloc_bi','jemalloc_bi'].includes(result.allocator))throw Error('Unsupported QA allocator');
  if(result.noPlayer)result.protectedPid=0;
  argv.forEach((arg, i) => {if (arg === '--extra-modpath') {if (!argv[i + 1] || argv[i + 1].startsWith('--')) throw Error('--extra-modpath requires a directory'); result.extraModPaths.push(path.resolve(argv[i + 1]));}});
  if (!['startup', 'smoke', 'save', 'load', 'factions', 'integration', 'frontline', 'frontload', 'cruise', 'samlogistics', 'repair', 'airdef'].includes(result.phase)) throw Error('Invalid --phase');
  if (!Number.isFinite(result.minutes) || result.minutes < 1 || result.minutes > 15) throw Error('--minutes must be 1..15');
  if (!Number.isInteger(result.port) || result.port < 1024 || result.port > 65529) throw Error('--port must be 1024..65529');
  if (!result.noPlayer && (!Number.isInteger(result.protectedPid) || result.protectedPid <= 0)) throw Error('--protected-pid must identify the existing player process');
  if (result.phase === 'load' && !result.session) throw Error('--phase load requires the earlier --session path');
  if (result.launch && argv.includes('--prepare-only')) throw Error('--launch and --prepare-only are mutually exclusive');
  return result;
}

function protectedProcess(pid) {
  const code = '$ErrorActionPreference="Stop"; Get-CimInstance Win32_Process -Filter ("ProcessId="+$env:ACW_HOST_PROTECTED_PID) | ' +
    'Select-Object ProcessId,CreationDate,ExecutablePath,Name | ConvertTo-Json -Compress';
  const result = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-Command', code], {
    env: {...process.env, ACW_HOST_PROTECTED_PID: String(pid)}, encoding: 'utf8', windowsHide: true, timeout: 10000});
  if (result.error || result.status !== 0) throw Error('Cannot verify the protected player process: ' + (result.error?.message || result.stderr));
  return result.stdout.trim() ? JSON.parse(result.stdout) : null;
}

function assertProtected(expected, par=null, armaRoot=null) {
  if(!expected){
    const owned=par&&armaRoot?shared.findQaProcess(par,armaRoot):null;
    const foreign=[readArmaProcesses()].flat().filter(p=>p&&(p.Id||p.ProcessId)!==owned?.ProcessId);
    if(foreign.length)throw Error('A user game appeared; stopping only the owned hidden QA');
    return null;
  }
  const actual = protectedProcess(expected.ProcessId);
  if (!shared.sameProcess(actual, expected)) throw Error('Protected player process disappeared or changed identity; stopping only this owned QA instance');
  return actual;
}

async function assertFreePorts(port) {
  const sockets = [];
  try {
    for (let i = 0; i < 6; i++) {
      const socket = dgram.createSocket('udp4'); sockets.push(socket);
      await new Promise((resolve, reject) => {socket.once('error', reject); socket.bind(port + i, '127.0.0.1', resolve);});
    }
  } finally {for (const socket of sockets) {try {socket.close();} catch {}}}
}

function serverConfig(port) {
  return ['hostname="ACW isolated hosted QA";', 'password="' + crypto.randomBytes(16).toString('hex') + '";',
    'loopback=1;', 'upnp=0;', 'reportingIP="";', 'maxPlayers=12;', 'persistent=1;', 'autoSelectMission=1;',
    'BattlEye=0;', 'verifySignatures=0;', 'allowedFilePatching=0;', 'disableVoN=1;',
    'steamQueryPort=' + (port + 3) + ';', 'voteMissionPlayers=99;', 'onAutoSelectRole="0";',
    'class Missions {class ACWHostQA {template="' + QA_NAME + '";difficulty="Regular";};};', ''].join('\n');
}

function sourcePreflight() {
  const sqm = fs.readFileSync(path.join(SOURCE, 'mission.sqm'), 'utf8');
  const slots = [...sqm.matchAll(/class\s+Attributes\s*\{([^{}]*)\}/g)]
    .filter(match => /\bis(?:Player|Playable)\s*=\s*1\s*;/.test(match[1]));
  const header = fs.readFileSync(path.join(SOURCE, 'DCW', 'includes.hpp'), 'utf8');
  if (slots.length !== 12) throw Error('Host source is not ready: expected 12 player/playable slots, found ' + slots.length);
  if (!/\bdisabledAI\s*=\s*0\s*;/.test(header)) throw Error('Host source must preserve enabled lobby AI');
  if (!/\bmaxPlayers\s*=\s*12\s*;/.test(header)) throw Error('Host source must advertise 12 slots');
  return {slots: slots.length, aiEnabled: true};
}

function buildQa(run, phase, {expectModVehicle = false} = {}) {
  const preflight = sourcePreflight();
  const manifest = filesUnder(SOURCE).map(file => ({path: file, sha256: sha256(fs.readFileSync(path.join(SOURCE, file)))}));
  const target = path.join(run, QA_NAME);
  fs.cpSync(SOURCE, target, {recursive: true, errorOnExist: true, force: false});
  const sqmPath = path.join(target, 'mission.sqm');
  fs.writeFileSync(sqmPath, fs.readFileSync(sqmPath, 'utf8').replace(/\bbriefingName\s*=\s*"[^"]*"/g, 'briefingName="ACW Host QA isolated"'));
  const suites = ['acw-host-qa.sqf', 'acw-qa-watchdog.sqf'];
  if (['smoke','frontline'].includes(phase)) suites.push('acw-zeus-qa.sqf');
  if (['frontline','frontload'].includes(phase)) suites.push('acw-frontline-qa.sqf');
  if (phase === 'airdef') suites.push('acw-airdefense-qa.sqf');
  if (phase === 'repair') suites.push('acw-repair-qa.sqf');
  if (phase === 'integration') suites.push('acw-host-integration-qa.sqf');
  if (phase === 'cruise') suites.push('acw-cruise-qa.sqf');
  if (phase === 'samlogistics') suites.push('acw-samlogistics-qa.sqf');
  if (phase === 'save' || phase === 'load') suites.push('acw-host-persistence-qa.sqf');
  if (phase === 'factions') suites.push('acw-host-factions-qa.sqf');
  fs.mkdirSync(path.join(target, 'tests'), {recursive: true});
  for (const name of suites) {
    const file = path.join(ROOT, 'tests', name);
    if (!fs.existsSync(file)) throw Error('Required QA suite is not ready: ' + name);
    fs.copyFileSync(file, path.join(target, name));
    fs.copyFileSync(file, path.join(target, 'tests', name));
  }
  // These lobby changes exist only in the copied QA mission. No artificial player/AI is created.
  for (const file of ['description.ext', path.join('DCW', 'includes.hpp')]) {
    const absolute = path.join(target, file);
    const text = fs.readFileSync(absolute, 'utf8').replace(/^\s*(?:skipLobby|hostDoesNotSkipLobby|joinUnassigned|briefing)\s*=[^;]*;/gm, '');
    fs.writeFileSync(absolute, text);
  }
  fs.appendFileSync(path.join(target, 'description.ext'), '\nskipLobby=1;\nhostDoesNotSkipLobby=0;\njoinUnassigned=0;\nbriefing=0;\n');
  fs.appendFileSync(path.join(target, 'acw', 'functions.hpp'), '\nclass ACW_HostQAProbe {class Probe {class watchdog {file="acw-qa-watchdog.sqf";preInit=1;};};};\n');
  fs.appendFileSync(path.join(target, 'init.sqf'), '\nACW_hostQAExpectModVehicle=' + expectModVehicle + ';\nif (hasInterface) then {["' + phase + '"] execVM "acw-host-qa.sqf";};\n');
  for (const file of manifest) if (sha256(fs.readFileSync(path.join(SOURCE, file.path))) !== file.sha256) throw Error('Production source changed during snapshot: ' + file.path);
  if (filesUnder(SOURCE).length !== manifest.length) throw Error('Production source file list changed during snapshot');
  const pbo = path.join(run, QA_NAME + '.pbo');
  return {source: target, pbo, phase, preflight, sourceDigest: sha256(Buffer.from(JSON.stringify(manifest))), ...packMission(target, pbo)};
}

function buildBootAddon(run) {
  const source = path.join(run, 'boot-addon-source');
  const mod = path.join(run, '@ACW_HostQABoot');
  const output = path.join(mod, 'addons');
  fs.mkdirSync(source); fs.mkdirSync(output, {recursive: true});
  // CBA's installed fnc_initDisplay.inc.sqf dispatches these immediately on UI load.
  // A parent's Draw event stops while a fullscreen child owns the screen, so attach again.
  const action = "if (!isNil {uiNamespace getVariable 'ACW_hostBootTick'}) then {private _d=_this select 0;" +
    "if (ctrlIDD _d!=101 && {isNull findDisplay 101} && {isNull (_d displayCtrl 89999)}) then {private _m=_d ctrlCreate ['RscMapControl',89999];_m ctrlSetPosition [safezoneX,safezoneY,0.002,0.002];_m ctrlCommit 0;" +
    "_m ctrlAddEventHandler ['Draw',{call (uiNamespace getVariable 'ACW_hostBootTick');}];};" +
    "uiNamespace setVariable ['ACW_hostBootNext',0];diag_log format ['[ACW][HOSTBOOT] DISPLAY_LOAD %1',ctrlIDD _d];call (uiNamespace getVariable 'ACW_hostBootTick');};";
  const displays = ['RscDisplayMain', 'RscDisplayRemoteMissions', 'RscDisplayServer', 'RscDisplayMultiplayerSetup',
    'RscDisplayServerGetReady', 'RscDisplayHostSettings', 'RscDisplayMultiplayer', 'RscDisplayMessage', 'RscDisplayLoading'];
  const config = 'class CfgPatches {class ACW_HostQABoot {units[]={};weapons[]={};requiredVersion=2.22;requiredAddons[]={"cba_xeh"};};};\n' +
    'class Extended_DisplayLoad_EventHandlers {\n' + displays.map(name => 'class ' + name + ' {ACW_HostQABoot="' + action + '";};').join('\n') + '\n};\n';
  fs.writeFileSync(path.join(source, 'config.cpp'), config);
  const packed = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-File', path.join(__dirname, 'pack-pbo.ps1'),
    '-SourceDir', source, '-OutputDir', output, '-OutputPbo', 'ACW_HostQABoot.pbo', '-Prefix', 'ACW_HostQABoot'],
    {encoding: 'utf8', windowsHide: true, timeout: 30000});
  if (packed.error || packed.status !== 0) throw Error('QA-only UI hook addon build failed: ' + (packed.error?.message || packed.stderr + packed.stdout));
  return {mod, source, pbo: path.join(output, 'ACW_HostQABoot.pbo')};
}

function parseReport(text, phase, {expectModVehicle = false} = {}) {
  const persistenceQa = text.split(/\r?\n/).filter(line => line.includes('[ACW][HOSTPERSISTQA]'));
  // Include child assertions, but its DONE does not finish the parent scenario.
  const mapped = text.replace(/\[ACW\]\[HOSTPERSISTQA\](\s+(?:PASS|FAIL)\s+)/g, '[ACW][QA]$1');
  const parsed = shared.parseReport(mapped);
  const frontlineChecks=['INITIAL_FRONT','KEYS','OPERATIONS','CLEANUP_ADOPTED_CREW','CLEANUP_OCCUPIED','NATIVE_TASK_ONCE','HVT_DEATH','HVT_ONCE','HVT_SUPPRESSION','SAM_PHYSICAL','DELETE_NOT_KILL','DELETED_KEY_RECREATED','FOB_BUILD','CAMP_BUILD','CAMP_TRAVEL','FINITE_SERVICE','FULL_SERVICE_NO_CHARGE','LOGISTICS_TRUCK','LOGISTICS_NEAREST','NO_TELEPORT_DELIVERY','LOGISTICS_DELIVERY','LOGISTICS_ONCE','ALLIED_RADAR','SUPPORT_NO_FUNDS','SUPPORT_FRIENDLY_GUARD','SQUAD_ARSENAL','BOMBER_TU22','BOMBER_TU95','SAM_DECLINED_RESUPPLY','SAVE_COMMIT','SAVE_VALID','NO_EARLY_VICTORY','AIRCRAFT_PURCHASE','GROUND_BATTLE_PHYSICAL','GROUND_BATTLE_LOSS','FLIGHT_SUPERIORITY','FLIGHT_TU22','FLIGHT_TU95','FLIGHT_RESULT_SUPERIORITY','CAPTURE_NOT_EARLY','CAPTURE_COMPLETE','SUPPORT_MORTAR_FIRED','SUPPORT_ARTILLERY_FIRED','SUPPORT_MLRS_FIRED','SUPPORT_BOMBS_FIRED','SUPPORT_ROCKETS_FIRED'].map(n=>'FR_'+n);
  const frontloadChecks=['OTHER_FACTIONS_ACCEPTED','FACTIONS_RESTORED','PROFILE_FOUND','BAD_SAVE_REJECTED','LOAD_UI','LOAD_COMMIT','FRONT_RESTORED','OWNERSHIP_RESTORED','KEYS_RESTORED','BASES_RESTORED','HC_RESTORED','ZEUS_PROP_RESTORED','PLAYER_KIT_RESTORED','LOAD_ONCE','ZEUS_AFTER_LOAD','INTELLIGENCE_RESTORED','REPUTATION_RESTORED','DEFENCE_STATE_RESTORED','DEFENCE_AMMO_RESTORED','STRUCTURE_DEPOT','STRUCTURE_HQ','MLRS_TWO_REQUIRED','MLRS_COMPLETED','SOAK_COMPLETE','SOAK_DIRECTOR_BOUNDED','SOAK_STATE_VALID'].map(n=>'FR_'+n);
  const cruiseChecks=['SITES','ACTIVITY','UNKNOWN_GUARD','TU95_PAYLOAD','TU95_FIRED','TU95_MOVED','TU22_PAYLOAD','TU22_FIRED','TU22_MOVED','INTERCEPT','SAVE_RISK','BUILD_SAM','BUILD_ALLY_RADAR','INTERCEPTOR_FIRED','MISSILE_INTERCEPTED'].map(n=>'CR_'+n);
  const supplyChecks=['SPAWN','REAL_ESCORTS','FINITE_STOCK','OPTIONAL','DECLINE','ACCEPT','DESTINATION_MARKED','AI_MOVEMENT','PARTICIPATION','NO_TELEPORT_DELIVERY','ARRIVAL_REARMS','REPUTATION','READINESS','SUPPORT_FREQUENCY','REWARD_ONCE','DELIVERY_CANCEL','AI_RESUMES','DECLINED_ARRIVAL_REARMS','DESTROYED_NO_AMMO'].map(n=>'SL_'+n);
  const required = phase === 'airdef' ? [...STARTUP_CHECKS,'HOST_AIRDEF_FINISHED',...['PATCH','PROFILE','AMMO_RANGE','PRICE','RADAR_NETWORK_TRACK','RADAR_ON','RADAR_OFF','NATIVE_LAUNCH','MISSILE_CLOSING','LOADOUT_INTERCEPT','LOADOUT_STRIKE','LOADOUT_MULTIROLE','LOADOUT_VARIETY','AI_AAM_FIRE'].map(n=>'AIRDEF_'+n)] : phase === 'repair' ? [...STARTUP_CHECKS,'HOST_REPAIR_FINISHED',...['CUSTOM_BASE_SPAWN','SAVE_WINDOW','NIGHT_DAY_REJECT','NIGHT_ACCEPT','NIGHT_URBAN','NIGHT_DAWN_FAIL','NIGHT_SEARCH','CONVOY_BOTH_SIDES','CONVOY_DELIVERY','CONVOY_DESTROYED','BRIDGE_CONNECTED','BRIDGE_EXECUTED','BRIDGE_ACK','RADIO_QUEUE','RADIO_MENU','AA_MOBILE_BOTH'].map(n=>'REPAIR_'+n)] : phase === 'cruise' ? [...STARTUP_CHECKS,...cruiseChecks,'HOST_CRUISE_FINISHED'] : phase === 'frontline' ? [...SMOKE_CHECKS,...frontlineChecks,'HOST_FRONTLINE_FINISHED'] : phase === 'frontload' ? [...STARTUP_CHECKS,...frontloadChecks,'HOST_FRONTLINE_FINISHED'] : phase === 'startup' ? STARTUP_CHECKS : phase === 'smoke' ? [...SMOKE_CHECKS, ...(expectModVehicle ? ['HOST_MOD_VEHICLE_PURCHASE'] : [])] :
    phase === 'samlogistics' ? [...STARTUP_CHECKS,...supplyChecks,'HOST_SAMLOGISTICS_FINISHED'] : phase === 'integration' ? [...STARTUP_CHECKS, 'HOST_INTEGRATION_SUITE_FINISHED', ...INTEGRATION_CHECKS] : phase === 'factions' ? [...STARTUP_CHECKS, 'HOST_NATIVE_EQUAL_SIDES_REJECTED', ...FACTIONS_CHECKS, 'HOST_FACTIONS_SUITE_FINISHED'] : [...STARTUP_CHECKS, ...PERSISTENCE_CHECKS[phase], 'HOST_PERSISTENCE_SUITE_FINISHED'];
  const missing = required.filter(name => !parsed.checks.some(check => check.name === name));
  if (['save', 'load'].includes(phase) && !persistenceQa.some(line => /\s(?:PASS|FAIL)\s/.test(line))) missing.push('HOST_PERSISTENCE_ASSERTIONS');
  return {...parsed, missing, required, persistenceQa};
}

async function main(argv = process.argv.slice(2)) {
  if (argv.includes('--help')) {console.log('Hidden host QA: --phase startup|smoke|save|load|factions [--session PATH] [--launch] [--minutes 8] [--protected-pid 37284] [--rhs] [--zen] [--extra-modpath PATH] [--start-command]. Without --launch only prepares files.'); return;}
  const opt = options(argv);
  const armaRoot = resolveArmaRoot();
  const selected = selectMods(armaRoot, {rhs: opt.rhs, zen: opt.zen});
  const physicalMods = new Set(selected.mods.map(p => fs.realpathSync(p).toLowerCase()));
  for (const mod of opt.extraModPaths) {
    if (!fs.existsSync(mod) || !fs.statSync(mod).isDirectory() || !fs.existsSync(path.join(mod, 'addons'))) throw Error('Extra mod must be an installed directory with addons: ' + mod);
    const physical = fs.realpathSync(mod).toLowerCase();
    if (!physicalMods.has(physical)) {physicalMods.add(physical);selected.mods.push(mod);selected.selected.push({id: 'extra', name: path.basename(mod), path: mod});}
  }
  const expectModVehicle = opt.rhs || opt.extraModPaths.length > 0;
  const modIdentity = [...physicalMods].sort();
  const session = opt.session ? path.resolve(opt.session) : path.join(SESSION_ROOT, stamp());
  if (!inside(SESSION_ROOT, session)) throw Error('Session must be a child of ' + SESSION_ROOT);
  const manifestPath = path.join(session, 'session.json');
  let sessionState;
  if (opt.session) {
    sessionState = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
    if (sessionState.kind !== 'ACW_HOST_QA_SESSION' || sessionState.mission !== QA_NAME || sessionState.profile !== path.join(session, 'profile')) throw Error('Session identity mismatch');
    if ((sessionState.protectedProcess?.ProcessId||0) !== opt.protectedPid) throw Error('Protected PID differs from the earlier session');
    if (sessionState.modIdentity && JSON.stringify(sessionState.modIdentity) !== JSON.stringify(modIdentity)) throw Error('A reused save/load session requires exactly the same loaded mod paths');
    if (opt.phase === 'load' && !sessionState.phases.some(p => p.phase === 'save' && p.success)) throw Error('A successful save phase is required before load');
  } else {
    const protectedIdentity = opt.noPlayer?null:protectedProcess(opt.protectedPid);
    if (!opt.noPlayer && (!protectedIdentity || !/^arma3(?:_x64)?\.exe$/i.test(protectedIdentity.Name))) throw Error('The specified protected Arma player process is not running');
    sessionState = {kind: 'ACW_HOST_QA_SESSION', createdAt: new Date().toISOString(), mission: QA_NAME,
      profile: path.join(session, 'profile'), protectedProcess: protectedIdentity, modIdentity, phases: []};
  }
  assertProtected(sessionState.protectedProcess);
  const run = path.join(session, opt.phase + '-' + stamp());
  fs.mkdirSync(run, {recursive: true}); fs.mkdirSync(sessionState.profile, {recursive: true});
  const graphics = shared.configureHiddenProfile(sessionState.profile, run);
  const build = buildQa(run, opt.phase, {expectModVehicle});
  const bootAddon = buildBootAddon(run);
  selected.mods.push(bootAddon.mod);
  const par = path.join(run, 'mods.txt'), config = path.join(run, 'server.cfg');
  fs.writeFileSync(par, modParameterLine(selected.mods, armaRoot));
  fs.writeFileSync(config, serverConfig(opt.port));
  // The 2.22 -mpmissions option affects dedicated servers; a hosted client's native
  // selector still enumerates MPMissions. Install only this uniquely named QA PBO.
  const missionDirectory = 'MPMissions';
  const installedDirectory = path.join(armaRoot, missionDirectory);
  if (!inside(armaRoot, installedDirectory)) throw Error('Isolated mission directory escaped ArmaRoot');
  // compile consumes expression text, not a preprocessed file: strip our standalone comments.
  const bootCode = fs.readFileSync(path.join(__dirname, 'acw-host-boot.sqf'), 'utf8')
    .replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/[^\r\n]*$/gm, '');
  const bootProbe = 'uiNamespace setVariable ["ACW_hostBootServerCommand",' + opt.startCommand + '];' + bootCode;
  fs.writeFileSync(path.join(run, 'boot-probe.sqf'), bootProbe);
  // Arma rewrites embedded Windows quotes. Numeric codepoints survive CreateProcess unchanged.
  const initArg = '-init=call compile toString [' + Array.from(bootProbe, c => c.codePointAt(0)).join(',') + ']';
  const args = ['-host', '-autoInit', '-ip=127.0.0.1', '-port=' + opt.port, '-config=' + config, '-mpmissions=' + missionDirectory,
    '-noSplash', '-skipIntro', '-noPause', '-window', '-world=empty', '-showScriptErrors',
    '-profiles=' + sessionState.profile, '-name=ACW_QA', '-par=' + par, '-cfg=' + graphics, initArg];
  if(opt.allocator)args.push('-malloc='+opt.allocator);
  const installed = path.join(installedDirectory, QA_NAME + '.pbo');
  const state = {phase: opt.phase, session, run, profile: sessionState.profile, mission: QA_NAME, hosted: true, hidden: true,
    installed, installedDirectory, bootAddon, source: build.source, sourceDigest: build.sourceDigest, pboSha256: build.sha256, args,
    mods: selected.selected, expectModVehicle, protectedProcess: sessionState.protectedProcess, minutes: opt.minutes, preflight: build.preflight};
  fs.writeFileSync(manifestPath, JSON.stringify(sessionState, null, 2) + '\n');
  fs.writeFileSync(path.join(run, 'state.json'), JSON.stringify(state, null, 2) + '\n');
  if (!opt.launch) {console.log(JSON.stringify({event: 'HOST_QA_PREPARED_ONLY', session, run, args, engineVerified: false}, null, 2)); return state;}
  if (process.platform !== 'win32') throw Error('Hidden host QA requires Windows');
  shared.assertSteamRunning(); assertProtected(sessionState.protectedProcess); await assertFreePorts(opt.port);
  if (fs.existsSync(installed)) throw Error('Temporary host QA PBO already exists; it is preserved: ' + installed);
  fs.mkdirSync(installedDirectory, {recursive: true});
  fs.copyFileSync(build.pbo, installed, fs.constants.COPYFILE_EXCL);
  if (sha256(fs.readFileSync(installed)) !== build.sha256) throw Error('Host QA PBO copy checksum mismatch');
  const started = Date.now(); let launch = null, identity = null, rpt = null, text = '', failure = null, completed = false, resourceBudget = null;
  const cleanup = {processStopped: false, pbo: null, error: null};
  console.log(JSON.stringify({event: 'HOST_QA_STARTED', phase: opt.phase, session, run, protectedPid: opt.protectedPid}));
  try {
    assertProtected(sessionState.protectedProcess,par,armaRoot);
    launch = shared.startHiddenClient(armaRoot, args, run);
    let launchError = null; launch.launcher.once('error', error => {launchError = error;});
    while (Date.now() - started < opt.minutes * 60000) {
      await sleep(5000); assertProtected(sessionState.protectedProcess,par,armaRoot); if (launchError) throw launchError;
      const current = shared.findQaProcess(par, armaRoot);
      if (current && !identity) {
        if (launch.readPid() !== current.ProcessId || current.ProcessId === opt.protectedPid) throw Error('Owned QA PID confirmation failed');
        identity = current; resourceBudget = shared.setQaResourceBudget(current, par, armaRoot);
        fs.writeFileSync(path.join(run, 'process.json'), JSON.stringify(identity, null, 2) + '\n');
        fs.writeFileSync(path.join(run, 'resource-budget.json'), JSON.stringify(resourceBudget, null, 2) + '\n');
        console.log(JSON.stringify({event: 'HOST_QA_CLIENT', pid: current.ProcessId, protectedPid: opt.protectedPid}));
      }
      if (!rpt) rpt = fs.readdirSync(sessionState.profile).filter(n => /\.rpt$/i.test(n)).map(n => path.join(sessionState.profile, n)).find(p => fs.readFileSync(p, 'utf8').includes(par)) || null;
      if (rpt) {text = fs.readFileSync(rpt, 'utf8'); if (parseReport(text, opt.phase, {expectModVehicle}).done) {completed = true; break;}}
      if (identity && !shared.sameProcess(current, identity)) throw Error('Owned host QA exited before DONE');
      if (!current && launch.launcher.exitCode !== null) throw Error('Hidden desktop launcher exited before host initialization');
      if (!current && Date.now() - started > 90000) throw Error('No owned host QA process appeared within 90 seconds');
    }
  } catch (error) {failure = error.stack || error.message;}
  finally {
    try {
      const current = shared.findQaProcess(par, armaRoot);
      if (current && !identity) {
        if (launch?.readPid() !== current.ProcessId || current.ProcessId === opt.protectedPid) throw Error('Owned PID was not confirmed; process and PBO preserved');
        identity = current;
      }
      if (current && shared.sameProcess(current, identity) && current.ProcessId !== opt.protectedPid) {
        process.kill(current.ProcessId); await sleep(5000);
        if (shared.sameProcess(shared.findQaProcess(par, armaRoot), current)) throw Error('Owned host QA still running; temporary PBO preserved');
        cleanup.processStopped = true;
      } else if (current) throw Error('Host QA identity changed; process and PBO preserved');
      else cleanup.processStopped = true;
      cleanup.pbo = await shared.removeMatchingPbo(installed, build.sha256);
      if (launch && launch.launcher.exitCode === null && launch.launcher.signalCode === null) launch.launcher.kill();
    } catch (error) {cleanup.error = error.message;}
  }
  if (rpt) text = fs.readFileSync(rpt, 'utf8');
  const parsed = parseReport(text, opt.phase, {expectModVehicle});
  const success = Boolean(completed && parsed.done && !parsed.failed.length && !parsed.missing.length && !parsed.ownErrors.length && !failure && !cleanup.error && cleanup.pbo?.removed);
  const result = {...state, finishedAt: new Date().toISOString(), elapsedSeconds: Math.round((Date.now() - started) / 1000),
    success, timedOut: !completed && !failure, rpt, failure, cleanup, resourceBudget, ...parsed};
  const reportPath = path.join(run, 'qa-report.json'); fs.writeFileSync(reportPath, JSON.stringify(result, null, 2) + '\n');
  fs.writeFileSync(path.join(run, 'qa-report.txt'), ['success: ' + success, 'phase: ' + opt.phase, 'rpt: ' + rpt,
    'failed: ' + parsed.failed.join(', '), 'missing: ' + parsed.missing.join(', '), 'failure: ' + (failure || 'none'),
    ...parsed.qa, 'Mission errors:', ...parsed.ownErrors, 'External errors:', ...parsed.externalErrors].join('\n') + '\n');
  sessionState.phases.push({phase: opt.phase, run, report: reportPath, success});
  fs.writeFileSync(manifestPath, JSON.stringify(sessionState, null, 2) + '\n');
  fs.writeFileSync(path.join(OUT, 'host-qa-latest.json'), JSON.stringify({session, run, report: reportPath, success}, null, 2) + '\n');
  console.log(JSON.stringify({event: 'HOST_QA_FINISHED', success, phase: opt.phase, session, run, checks: parsed.checks.length,
    failed: parsed.failed, missing: parsed.missing, ownErrors: parsed.ownErrors.length, externalErrors: parsed.externalErrors.length, failure, cleanup}, null, 2));
  if (!success) process.exitCode = 2;
  return result;
}

if (require.main === module) main().catch(error => {console.error(error.stack); process.exitCode = 1;});
module.exports = {QA_NAME, SOURCE, SESSION_ROOT, BASE_CHECKS, STARTUP_CHECKS, SMOKE_CHECKS, PERSISTENCE_CHECKS, FACTIONS_CHECKS, options, inside, protectedProcess,
  assertProtected, assertFreePorts, serverConfig, sourcePreflight, buildQa, parseReport, main};
