'use strict';
// Developer test mission: LLM-commanded bots on Takistan (Jev-Luna Commander, STORY mode).
// USA (RHS USAF) / Russian Federation (RHS AFRF) / Takistan Army (CUP, as GUER), five squads
// each, ~5 km apart; Zeus for the observer. Sources: tools/llm-behaviour-test/*.sqf,
// Zeus from tools/operation-common. Usage:
//   node tools/build-llm-behaviour-test.js            build, pack and verify the PBO
//   node tools/build-llm-behaviour-test.js --install  also copy it into Arma's MPMissions
//   node tools/build-llm-behaviour-test.js --launch   install, start the Jev-Luna bridges and Arma
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cp = require('node:child_process');
const { promisify } = require('node:util');
const run = promisify(cp.execFile);

const root = path.resolve(__dirname, '..');
const NAME = 'WA_LLM_Behaviour_Takistan';
const WORLD = 'Takistan';
const TITLE = 'War Architect — тест ИИ под LLM: Такистан, три армии';
const SOURCE = path.join(__dirname, 'llm-behaviour-test');
const ZEUS = ['zeusPrepare', 'zeusServer', 'zeusClient'];
const WORKSHOP = 'H:\\SteamLibrary\\steamapps\\common\\Arma 3\\!Workshop';
const ASSET_MODS = ['@RHSUSAF', '@RHSAFRF', '@CUP Units', '@CUP Vehicles', '@CUP Weapons'].map(m => path.join(WORKSHOP, m));
const shell = [process.env.NEROAI_PWSH, 'C:/Program Files/PowerShell/7/pwsh.exe', path.join(process.env.USERPROFILE || '', '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')].find(p => p && fs.existsSync(p)) || 'powershell.exe';
const q = s => '"' + String(s).replaceAll('"', '""') + '"';

// A ground-operation design is used only to resolve the launch mod list the standard way
// (map, ACE, CBA, Curator addon, Jev-Luna + INIDBI2, dependencies, conflict policy).
function design() {
  return {
    version: 1, type: 'assaultDefense', world: WORLD, title: TITLE, playerRole: 'observer', playerSide: 'WEST', attackerSide: 'WEST',
    sides: [
      { side: 'WEST', classes: ['rhsusf_army_ocp_rifleman'], active: 5, reserve: 0, groupSize: 6, skill: 0.65, entry: [3900, 4557] },
      { side: 'EAST', classes: ['rhs_msv_rifleman'], active: 5, reserve: 0, groupSize: 6, skill: 0.65, entry: [8900, 4557] },
    ],
    zone: { position: [6400, 6000], radius: 300 }, playerSlots: 1, duration: 60, captureSeconds: 120, reinforcementDelay: 45, hour: 7, overcast: 0.1,
    jevLuna: true, extraMods: ASSET_MODS,
  };
}

function missionSqm() {
  return `version=54;binarizationWanted=0;sourceName=${q(NAME)};randomSeed=5150;addons[]={"A3_Characters_F"};class EditorData {class ItemIDProvider {nextID=100;};};class ScenarioData {author="War Architect";class Header {gameType="Sandbox";minPlayers=1;maxPlayers=1;};};class Mission {class Intel {briefingName=${q(TITLE)};startWeather=0.1;forecastWeather=0.1;year=2035;month=6;day=12;hour=7;minute=0;};class Entities {items=1;class Item0 {dataType="Group";side="Civilian";id=0;class Attributes {};class Entities {items=1;class Item0 {dataType="Object";side="Civilian";id=1;type="C_man_1";flags=7;class PositionInfo {position[]={6700,0,5700};};class Attributes {isPlayer=1;isPlayable=1;name="wallm_player";description="Наблюдатель / Zeus";};};};};};};\n`;
}

function descriptionExt(mods) {
  const param = (name, title, values, texts, def) => `class ${name} {title=${q(title)};values[]={${values.join(',')}};texts[]={${texts.map(q).join(',')}};default=${def};};`;
  const text = [
    `author="War Architect";onLoadName=${q(TITLE)};onLoadMission="Luna планирует за каждую сторону, Jev командует отделениями. Вы — наблюдатель с Zeus.";briefingName=${q(TITLE)};`,
    'overviewText="Разведка, формирование стратегии и бой: танки, БМП с десантом, пехота, разведка и оборона у США, РФ и армии Такистана.";',
    'class Header {gameType="Sandbox";minPlayers=1;maxPlayers=1;};disabledAI=1;joinUnassigned=1;enableDebugConsole=2;',
    'corpseManagerMode=1;corpseLimit=60;corpseRemovalMinTime=300;corpseRemovalMaxTime=600;wreckManagerMode=1;wreckLimit=20;wreckRemovalMinTime=600;wreckRemovalMaxTime=1200;',
    'class CfgJevLuna {forceMode="STORY";sides[]={"WEST","EAST","GUER"};strategySeconds=90;tacticSeconds=20;maxPending=12;announce=1;debug=1;overlordMode="SIDES";overlordSeconds=300;overlordFirstDelay=90;};',
    'class Params {',
    param('WALLM_Act1', 'Разведка (акт 1), минут', [4, 8, 12], ['4', '8', '12'], 8),
    param('WALLM_Limit', 'Лимит времени, минут', [30, 60, 90, 120], ['30', '60', '90', '120'], 60),
    param('WALLM_Dismount', 'Высадка десанта скриптом миссии', [1, 0], ['Да', 'Нет — только при подбитой машине'], 1),
    param('WALLM_DismountDist', 'Рубеж высадки до цели, м', [500, 700, 900, 1200], ['500', '700', '900', '1200'], 700),
    param('WALLM_Observer', 'Наблюдатель неуязвим и невидим для ИИ', [1, 0], ['Да', 'Нет'], 1),
    '};',
    'class CfgNotifications {class WALLM_act {title="%1";description="%2";iconPicture="\\A3\\ui_f\\data\\map\\markers\\military\\objective_CA.paa";duration=7;priority=5;};class WALLM_capture {title="Цель сменила владельца";description="%1";iconPicture="\\A3\\ui_f\\data\\map\\markers\\military\\flag_CA.paa";duration=4;priority=3;};};',
    'class CfgDebriefing {class WALLM_End {title="Тест завершён";subtitle="Лимит времени";description="Итоги: строки [WALLM] SUMMARY в RPT сервера, решения — в журнале моста MACS.";};class WALLM_NoMod {title="Мод не загружен";subtitle="Нужны @JevLuna_Commander и @INIDBI2";description="Функции JLC_fnc_* не найдены.";};};',
    `class CfgFunctions {class NeroOP {class Zeus {file="neroOps";${ZEUS.map(fn => `class ${fn} {${fn === 'zeusPrepare' ? 'preInit=1;' : ''}};`).join('')}};};};`,
    'class CfgRemoteExec {class Functions {mode=1;jip=0;};};',
  ].join('\n') + '\n';
  return require('./operation-common/remote-config').extend(text, mods);
}

function writeMission(out, mods) {
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(path.join(out, 'neroOps'), { recursive: true });
  fs.writeFileSync(path.join(out, 'mission.sqm'), missionSqm());
  fs.writeFileSync(path.join(out, 'description.ext'), descriptionExt(mods));
  fs.writeFileSync(path.join(out, 'initServer.sqf'), '[] spawn NeroOP_fnc_zeusServer;\n' + fs.readFileSync(path.join(SOURCE, 'initServer.sqf'), 'utf8'));
  fs.copyFileSync(path.join(SOURCE, 'initPlayerLocal.sqf'), path.join(out, 'initPlayerLocal.sqf'));
  for (const fn of ZEUS) fs.copyFileSync(path.join(__dirname, 'operation-common', `fn_${fn}.sqf`), path.join(out, 'neroOps', `fn_${fn}.sqf`));
  fs.writeFileSync(path.join(out, 'operation.json'), JSON.stringify(design(), null, 2));
}

async function build() {
  const mods = require('../control-center/operations').modPaths(design());
  for (const m of mods) if (!fs.existsSync(m)) throw Error('Недоступен мод: ' + m);
  const dist = path.join(root, 'dist', 'operations');
  const out = path.join(dist, `${NAME}.${WORLD}`);
  writeMission(out, mods);
  const pbo = path.join(dist, `${NAME}.${WORLD}.pbo`);
  await run(shell, ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(root, 'tools/pack-pbo.ps1'), '-SourceDir', out, '-OutputDir', dist, '-OutputPbo', path.basename(pbo), '-Mission'], { windowsHide: true, timeout: 60000, maxBuffer: 4 * 1024 * 1024 });
  const verified = await run(process.execPath, [path.join(root, 'tools/verify-pbo.js'), pbo, out, '--mission'], { windowsHide: true, timeout: 30000, maxBuffer: 4 * 1024 * 1024 });
  const sha256 = crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex').toUpperCase();
  return { output: out, name: NAME, world: WORLD, title: TITLE, extraMods: mods, pbo, sha256, bytes: fs.statSync(pbo).size, gameTested: false, verification: JSON.parse(verified.stdout) };
}

async function main() {
  const args = new Set(process.argv.slice(2));
  const artifact = await build();
  console.log(`Миссия собрана: ${artifact.pbo} (${artifact.bytes} байт, sha256 ${artifact.sha256.slice(0, 12)}), модов в запуске: ${artifact.extraMods.length}.`);
  for (const m of artifact.extraMods) console.log('  ' + m);
  if (!args.has('--install') && !args.has('--launch')) return;
  const op = require('../control-center/operation-build');
  // A rebuilt mission replaces the previous copy of this test in MPMissions.
  const installed = path.join(op.arma, 'MPMissions', path.basename(artifact.pbo));
  if (fs.existsSync(installed)) fs.rmSync(installed);
  const result = op.install(artifact);
  console.log('Установлено: ' + result.installed);
  if (args.has('--launch')) console.log((await op.launch(result)).message);
}

if (require.main === module) main().catch(e => { console.error(e.message); process.exit(1); });
module.exports = { build, design, descriptionExt, missionSqm, NAME, WORLD };
