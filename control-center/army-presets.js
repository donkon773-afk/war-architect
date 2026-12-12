'use strict';
/* Армии для режима войны хаба (нейросети-генералы): сохранённые армии конструктора + встроенные пресеты.
 *
 *   data/armies/<uuid>.json        — армии пользователя (armies-store.js), необязательное поле aiBrief;
 *   data/army-presets/<id>.json    — встроенные пресеты: доктрины ВСУ / ВС РФ / ВС КНР (из war_doctrines.py хаба,
 *                                    с поставками supply и балансом balance) и стандартные фракции NATO / CSAT / AAF.
 *
 * list() отдаёт лёгкие записи без длинных списков классов: {id, name, side, faction, builtin, doctrine, aiBrief,
 * counts: {infantry, vehicles, statics}, supply?, balance?}. Сохранённые армии идут первыми. */
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..', 'data');
const PRESET_ID = /^preset-[a-z0-9_-]{1,40}$/;
const SIDES = ['west', 'east', 'green'];

function readJson(file) { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, '')); }

function presets(dir = path.join(ROOT, 'army-presets')) {
  if (!fs.existsSync(dir)) return [];
  const out = [];
  for (const name of fs.readdirSync(dir).sort()) {
    if (!name.endsWith('.json')) continue;
    try {
      const p = readJson(path.join(dir, name));
      if (!PRESET_ID.test(p.id) || !SIDES.includes(p.side) || typeof p.name !== 'string') continue;
      out.push(p);
    } catch {}   // повреждённый пресет не ломает список
  }
  return out;
}

const count = list => list === null || list === undefined ? 'auto' : Array.isArray(list) ? list.length : 0;

function light(record, builtin) {
  const row = {id: record.id, name: record.name, side: record.side, faction: record.faction || '', builtin: !!builtin,
    doctrine: record.doctrine || null, aiBrief: typeof record.aiBrief === 'string' ? record.aiBrief : '',
    counts: {infantry: count(record.infantry), vehicles: count(record.vehicles), statics: count(record.statics)}};
  if (Array.isArray(record.supply)) row.supply = record.supply;
  if (record.balance && typeof record.balance === 'object') row.balance = record.balance;
  return row;
}

function list({armies = null, presetsDir} = {}) {
  const saved = [];
  if (armies) {
    for (const s of armies.list()) {
      try { saved.push(light(armies.get(s.id), false)); } catch {}
    }
  }
  return [...saved, ...presets(presetsDir).map(p => light(p, true))];
}

/* Полная запись армии или пресета — со списками классов (хаб строит из них поставки генералу). */
function get(id, {armies = null, presetsDir} = {}) {
  if (typeof id === 'string' && PRESET_ID.test(id)) {
    const p = presets(presetsDir).find(x => x.id === id);
    if (!p) throw Error('Пресет армии не найден.');
    return {...p, builtin: true};
  }
  if (!armies) throw Error('Хранилище армий недоступно.');
  return {...armies.get(id), builtin: false};
}

module.exports = {presets, list, get, light};
