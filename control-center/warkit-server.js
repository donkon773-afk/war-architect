'use strict';
/* WarKit на вкладке «Сервер»: какой сценарий режима запускается, какая у него миссия и какие моды ему нужны.
 * choice.scenario — id сценария «Фронта» (data/napf-scenarios). Пусто — как раньше: миссия из MPMissions и набор лаунчера. */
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
function scenarioOf(choice) {
  if (!choice || !choice.scenario) return null;
  const {createStore} = require('./napf-api');
  return createStore().get(String(choice.scenario));
}

/* Без побочных эффектов: имя миссии и моды сценария. */
function plan(choice, {gameDir} = {}) {
  const s = scenarioOf(choice);
  if (!s) return {template: '', required: [], missingClasses: [], missingPatches: [], scenario: null};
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
  return deployLib.deployFront(s, {gameDir, ...context()});
}

/* Список установленных модов для выбора вручную на вкладке «Сервер». */
function installed() {
  return (assets().mods || []).filter(m => m && m.path).map(m => ({name: m.name, path: m.path})).sort((a, b) => String(a.name).localeCompare(String(b.name), 'ru'));
}
function scenarios() {
  try { const {createStore} = require('./napf-api'); return createStore().list().map(s => ({id: s.id, title: s.title, world: s.world, mode: 'napf'})); } catch { return []; }
}

module.exports = {plan, deploy, installed, scenarios, assets};
