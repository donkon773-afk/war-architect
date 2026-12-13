'use strict';
/* HTTP-часть конструктора «Фронт (движок Напфа)». Сценарии — data/napf-scenarios/<id>.json, по файлу на сценарий.
 *   GET  /api/napf/scenarios            → {scenarios: [кратко]}
 *   GET  /api/napf/scenario?id=…        → сценарий
 *   GET  /api/napf/blank?world=…&sides=2|3&mode=front|antistasi → черновик для карты (города карты поделены по базам)
 *   GET  /api/napf/meta                 → пулы ресурсов, роли, стороны Arma, армии из вкладки «Армии»
 *   POST /api/napf/auto-towns           {scenario} → территории заново по базам сторон
 *   POST /api/napf/scenario             {scenario} → сохранить (новый — без id; правка — с id и revision)
 *   POST /api/napf/scenario-delete      {id, revision}
 *   POST /api/napf/build                {id} → собрать миссию в missions/<папка>.<карта> */
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const napf = require('./napf-scenario');

const ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

function createStore(dir = path.join(__dirname, '..', 'data', 'napf-scenarios')) {
  const file = id => { if (typeof id !== 'string' || !ID.test(id)) throw Error('Некорректный номер сценария.'); return path.join(dir, id + '.json'); };
  function get(id) {
    const f = file(id);
    if (!fs.existsSync(f)) throw Error('Сценарий не найден. Обновите список.');
    return JSON.parse(fs.readFileSync(f, 'utf8').replace(/^﻿/, ''));
  }
  function list() {
    if (!fs.existsSync(dir)) return [];
    const out = [];
    for (const name of fs.readdirSync(dir)) {
      if (!/^[0-9a-f-]{36}\.json$/.test(name)) continue;
      try { const s = get(name.slice(0, -5)); out.push({id: s.id, title: s.title, world: s.world, mode: s.mode || 'front', sideCount: s.sideCount, towns: s.towns.length, revision: s.revision, updatedAt: s.updatedAt}); } catch {}
    }
    return out.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
  }
  function save(value, context) {
    const v = napf.validate(value, context);
    const now = new Date().toISOString();
    if (v.id) {
      const old = get(v.id);
      if (v.revision !== old.revision) throw Error('Сценарий изменён в другом окне. Откройте его заново.');
      return durable.write(file(v.id), {...v, revision: old.revision + 1, createdAt: old.createdAt, updatedAt: now});
    }
    const id = crypto.randomUUID();
    return durable.write(file(id), {...v, id, revision: 1, createdAt: now, updatedAt: now});
  }
  function remove(id, revision) {
    const old = get(id);
    if (revision !== old.revision) throw Error('Сценарий изменён в другом окне. Обновите список.');
    fs.unlinkSync(file(id));
    return {deleted: true, id};
  }
  return {dir, get, list, save, remove};
}

/* Сетка детальных спутниковых тайлов карты (≈1 м/пиксель): конструктор подгружает их при приближении поверх обзора 10K. */
function background(w) {
  try { return require('./map-background').metadata(w); } catch { return null; }
}

let defaultStore = null, defaultArmies = null;
function context() {
  if (!defaultArmies) {
    try { defaultArmies = require('./armies-store').createStore(); } catch { defaultArmies = null; }
  }
  return {worlds: require('./scenario-design').worlds(), armies: defaultArmies};
}

async function handle(method, url, data, {store = defaultStore || (defaultStore = createStore()), ctx = context(), missionsDir} = {}) {
  const route = url.pathname.replace(/^\/api\/napf\//, '');
  if (method === 'GET' && route === 'scenarios') return {scenarios: store.list()};
  if (method === 'GET' && route === 'scenario') return store.get(url.searchParams.get('id'));
  if (method === 'GET' && route === 'blank') {
    const w = ctx.worlds.find(x => x.id === url.searchParams.get('world'));
    if (!w) throw Error('Карта не найдена среди установленных.');
    return napf.blank(w, url.searchParams.get('sides') === '3' ? 3 : 2, url.searchParams.get('mode') === 'antistasi' ? 'antistasi' : 'front');
  }
  if (method === 'GET' && route === 'meta') {
    let armies = [];
    try { armies = ctx.armies ? ctx.armies.list() : []; } catch {}
    return {params: napf.engineParams(), antistasiParams: napf.antistasiParams(), modeRoles: napf.MODE_ROLE_LABEL, pools: napf.POOLS.map(([key, name, start]) => ({key, name, start})), roles: napf.ROLES.map(r => ({role: r, label: napf.ROLE_LABEL[r]})),
      armaSides: Object.keys(napf.ARMA_SIDES), armies,
      worlds: ctx.worlds.map(w => ({id: w.id, label: w.label || w.id, size: w.size, mod: w.mod || '', towns: (w.locations || []).length, background: background(w)}))};
  }
  if (method === 'POST' && route === 'auto-towns') {
    const s = data?.scenario, w = ctx.worlds.find(x => x.id === s?.world);
    if (!w || !Array.isArray(s.sides)) throw Error('Сначала выберите карту и стороны.');
    // Антистасис: повстанцы (WEST) городов при делёжке не получают
    return {towns: napf.autoTowns(w, s.sides.filter(x => Array.isArray(x.base) && !(s.mode === 'antistasi' && x.role === 'WEST')))};
  }
  if (method === 'POST' && route === 'scenario') return store.save(data?.scenario, ctx);
  if (method === 'POST' && route === 'scenario-delete') return store.remove(data?.id, data?.revision);
  if (method === 'POST' && route === 'build') {
    const s = store.get(data?.id);
    return napf.build(s, {...ctx, ...(missionsDir ? {missionsDir} : {})});
  }
  throw Error('Неизвестный запрос конструктора фронта.');
}

module.exports = {createStore, handle};
