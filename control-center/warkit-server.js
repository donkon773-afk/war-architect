'use strict';
/* WarKit на вкладке «Сервер»: какой сценарий режима запускается, какая у него миссия и какие моды ему нужны.
 * choice.scenario — id сценария «Фронта» (data/napf-scenarios) или «awx:<id>» — сценарий Antistasi (data/awx-scenarios).
 * Пусто — как раньше: миссия из MPMissions и набор лаунчера. */
const fs = require('node:fs');
const path = require('node:path');
const napf = require('./napf-scenario');
const mods = require('./warkit-mods');
const deployLib = require('./warkit-deploy');

const ROOT = path.resolve(__dirname, '..');
let assetsCache = null, assetsStamp = 0;
function assets() {
  const file = process.env.AWX_MOD_ASSETS || path.join(ROOT, 'dist', 'mod-assets.json');
  try {
    const st = fs.statSync(file).mtimeMs;
    if (!assetsCache || st !== assetsStamp) { assetsCache = JSON.parse(fs.readFileSync(file, 'utf8')); assetsStamp = st; }
    return assetsCache;
  } catch { return {mods: [], assets: []}; }
}
function context() {
  let armies = null;
  try { armies = require('./armies-store').createStore(); } catch {}
  return {worlds: require('./scenario-design').worlds(), armies};
}
const AWX = 'awx:';
const isAwx = choice => !!(choice && typeof choice.scenario === 'string' && choice.scenario.startsWith(AWX));
function scenarioOf(choice) {
  if (!choice || !choice.scenario) return null;
  if (isAwx(choice)) return require('./awx-store').get(choice.scenario.slice(AWX.length));
  const {createStore} = require('./napf-api');
  return createStore().get(String(choice.scenario));
}

/* Antistasi: моды как у кнопки AWX (карта, фракции A3U, стратегическое оружие, командование ИИ), плюс набор
 * лаунчера A3U, если он настроен, и аддон @WarArchitect_AWX в папке игры. Без побочных эффектов. */
function awxPlan(s, {gameDir} = {}) {
  const awx = require('./awx-launch');
  const v = s; // сохранён через awx-store, а значит уже прошёл validate (повторная проверка требует установленного A3U)
  const list = [], notes = [];
  const add = (p, why) => {
    if (!p) return;
    const key = mods.norm(p);
    const had = list.find(m => mods.norm(m.path) === key);
    if (had) { if (!had.reasons.includes(why)) had.reasons.push(why); return; }
    list.push({name: path.win32.basename(p.replace(/[\\/]+$/, '')), path: p, reasons: [why]});
  };
  const tryAdd = (fn, why) => { try { for (const p of fn()) add(p, why); } catch (e) { notes.push(why + ': ' + e.message); } };
  tryAdd(() => awx.launcherSettings().mods.filter(m => !/[\\/]@NeroAI_Antistasi$/i.test(m)), 'набор лаунчера Antistasi');
  tryAdd(() => awx.worldMods(v), 'карта сценария');
  tryAdd(() => awx.factionMods(v), 'фракции A3U сценария');
  tryAdd(() => awx.commandMods(v), 'трёхуровневое командование ИИ');
  tryAdd(() => awx.strategicMods(v, list.map(m => m.path)).add, 'стратегическое оружие');
  if (gameDir) add(path.join(gameDir, awx.MOD_NAME), 'аддон AWX (ставится при запуске)');
  let template = '';
  try { template = require('../tools/build-awx-mission').missionName(v, require('./awx-template').template(v.worldId)); }
  catch (e) { template = `WA_AWX_${v.id}.${v.worldId}`; notes.push('шаблон A3U для карты не найден: ' + e.message); }
  return {template, required: list, missingClasses: [], missingPatches: [], notes,
    scenario: {id: AWX + v.id, title: v.title, world: v.worldId, folder: template.split('.')[0], mode: 'awx'}};
}

/* Без побочных эффектов: имя миссии и моды сценария. */
function plan(choice, {gameDir} = {}) {
  const s = scenarioOf(choice);
  if (!s) return {template: '', required: [], missingClasses: [], missingPatches: [], scenario: null};
  if (isAwx(choice)) return awxPlan(s, {gameDir});
  const ctx = context();
  const v = napf.validate(s, ctx);
  const world = ctx.worlds.find(w => w.id === v.world);
  const need = mods.required(v, {world, armies: ctx.armies, assets: assets()});
  return {template: v.folder + '.' + (world.world || world.id), required: need.mods, missingClasses: need.missingClasses, missingPatches: need.missingPatches,
    scenario: {id: s.id, title: v.title, world: v.world, folder: v.folder}};
}

/* Собрать и установить миссию сценария в MPMissions. */
function deploy(choice, {gameDir}) {
  const s = scenarioOf(choice);
  if (!s) throw Error('Сценарий не выбран.');
  if (isAwx(choice)) {
    const awx = require('./awx-launch');
    return deployLib.deployAwx(s, {gameDir, addonSource: awx.ADDON_SOURCE, modName: awx.MOD_NAME, modCpp: path.join(__dirname, '..', 'awx', 'mod.cpp')});
  }
  return deployLib.deployFront(s, {gameDir, ...context()});
}

/* Список установленных модов для выбора вручную на вкладке «Сервер». */
function installed() {
  return (assets().mods || []).filter(m => m && m.path).map(m => ({name: m.name, path: m.path})).sort((a, b) => String(a.name).localeCompare(String(b.name), 'ru'));
}
function scenarios() {
  let out = [];
  try { const {createStore} = require('./napf-api'); out = createStore().list().map(s => ({id: s.id, title: (s.mode === 'antistasi' ? 'Антистасис: ' : '') + s.title, world: s.world, mode: 'napf'})); } catch {}
  try { out = out.concat(require('./awx-store').list().map(s => ({id: AWX + s.id, title: 'Antistasi: ' + s.title, world: s.worldId, mode: 'awx'}))); } catch {}
  return out;
}

module.exports = {plan, deploy, installed, scenarios, assets, AWX};
