'use strict';

// Defaults to the main menu with only Australia and its two dependencies.
// --play starts the installed standalone scenario; --rhs loads installed RHS dependency chains.
const fs = require('node:fs');
const path = require('node:path');
const {NAME, OUT, stamp} = require('./build-acw');
const {discover} = require('./arma3-mod-sources');
const {resolveArmaRoot, missionInitArg, launchClient} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');

const CORE_MODS = [['450814997', 'CBA_A3'], ['583496184', 'CUP Terrains - Core'], ['3353444531', 'Australia FIXED']];
const RHS_MODS = [
  ['843425103', 'RHSAFRF', []], ['843577117', 'RHSUSAF', []],
  ['843593391', 'RHSGREF', ['843425103', '843577117']],
  ['843632231', 'RHSSAF', ['843425103', '843577117', '843593391']]
];

function selectMods(armaRoot, {rhs = false, zen = false} = {}) {
  const inventory = discover(armaRoot);
  const selected = [], skipped = [];
  const add = ([id, name], required = true) => {
    const entry = inventory.find(item => item.workshopId === id);
    if (!entry) {
      if (required) throw Error(`Required mod missing: ${name} (${id})`);
      skipped.push({id, name, reason: 'not installed'});
      return false;
    }
    selected.push({id, name, path: fs.realpathSync.native(entry.path)});
    return true;
  };
  CORE_MODS.forEach(row => add(row));
  if (rhs) for (const row of RHS_MODS) {
    const missing = row[2].filter(id => !selected.some(item => item.id === id));
    if (missing.length) skipped.push({id: row[0], name: row[1], reason: 'missing dependencies: ' + missing.join(', ')});
    else add(row, false);
  }
  if (zen) add(['1779063631', 'Zeus Enhanced']);
  return {selected, skipped, mods: selected.map(item => item.path)};
}

function resolveMods(armaRoot, options) {return selectMods(armaRoot, options).mods;}

function main() {
  const armaRoot = resolveArmaRoot();
  const options = {rhs: process.argv.includes('--rhs'), zen: process.argv.includes('--zen')};
  const selection = selectMods(armaRoot, options);
  const play = process.argv.includes('--play');
  if (play && !fs.existsSync(path.join(armaRoot, 'Missions', NAME + '.pbo'))) throw Error('Scenario is not installed; run node tools/build-acw.js --install first');
  if (process.argv.includes('--dry-run')) {
    console.log(JSON.stringify({armaRoot, mission: play ? NAME : 'main menu', ...selection}, null, 2));
    return;
  }
  assertNoArmaProcesses(readArmaProcesses());
  const run = path.join(OUT, 'sessions', stamp());
  fs.mkdirSync(run, {recursive: true});
  const par = path.join(run, 'mods.txt');
  fs.writeFileSync(par, modParameterLine(selection.mods, armaRoot));
  const args = ['-noSplash', '-skipIntro', '-world=empty', '-par=' + par];
  if (play) args.push(missionInitArg(NAME));
  const {launcher, executable} = launchClient(armaRoot, args, process.argv.includes('--direct'));
  launcher.once('error', error => {console.error(error.message); process.exitCode = 1;});
  const state = {startedAt: new Date().toISOString(), executable, mission: play ? NAME : null, ...selection, modsFile: par};
  fs.writeFileSync(path.join(run, 'launch.json'), JSON.stringify(state, null, 2) + '\n');
  console.log(JSON.stringify(state, null, 2));
}

if (require.main === module) {try {main();} catch (error) {console.error(error.stack); process.exitCode = 1;}}
module.exports = {CORE_MODS, RHS_MODS, resolveArmaRoot, selectMods, resolveMods, main};
