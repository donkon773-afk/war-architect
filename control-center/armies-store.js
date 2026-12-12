'use strict';
/* Сохранённые армии конструктора: data/armies/<id>.json, по файлу на армию.
 *
 * Армия — это сетап стороны, разложенный по трём разделам:
 *   {version, id, name, side, faction, infantry: [классы] | null, vehicles: [классы],
 *    statics: [классы], infantryCosts: {класс: цена}, origin, aiBrief?, exportedSetupId,
 *    revision, createdAt, updatedAt}
 * infantry === null значит «автоматический состав пехоты фракции» — как в сетапах сторон.
 *
 * В сетап стороны (side-setups.js) армия переводится без потерь:
 *   assets = vehicles + statics, infantry и infantryCosts — как есть.
 * Запись атомарная и с проверкой чтением (durable.js): после «Сохранить армию» файл на диске
 * либо целиком новый, либо прежний. */
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const sideSetups = require('./side-setups');

const SIDES = ['west', 'east', 'green'];
const SIDE_LABEL = { west: 'Синие', east: 'Красные', green: 'Зелёные' };
const SECTION_NAME = { infantry: 'Пехота', vehicles: 'Техника', statics: 'Стационарное вооружение' };
const LIMITS = { infantry: 600, vehicles: 800, statics: 400 };
const MAX_ARMIES = 300;
const ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const isClass = id => typeof id === 'string' && id.length <= 128 && /^[A-Za-z0-9_]+$/.test(id);

function cleanName(raw) {
  if (typeof raw !== 'string') throw new Error('Введите название армии.');
  if (/[\u0000-\u001f\u007f]/.test(raw)) throw new Error('Название армии содержит управляющие символы.');
  const name = raw.trim();
  if (!name) throw new Error('Введите название армии.');
  if (name.length > 80) throw new Error('Название армии — не длиннее 80 символов.');
  return name;
}

/* aiBrief — описание армии для нейросети-генерала (режим войны хаба): кто это, доктрина, сильные и слабые стороны.
 * Необязательное; страница армий его не присылает, поэтому при пересохранении берётся прежнее. */
const AI_BRIEF_MAX = 3000;
function cleanBrief(raw) {
  if (raw === undefined || raw === null) return '';
  if (typeof raw !== 'string') throw new Error('Описание для ИИ должно быть текстом.');
  const text = raw.replace(/\r\n?/g, '\n').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').trim();
  if (text.length > AI_BRIEF_MAX) throw new Error(`Описание для ИИ — не длиннее ${AI_BRIEF_MAX} символов.`);
  return text;
}

function classList(value, section) {
  if (!Array.isArray(value)) throw new Error(SECTION_NAME[section] + ': ожидается список классов.');
  if (value.some(id => !isClass(id))) throw new Error(SECTION_NAME[section] + ': в списке есть некорректное имя класса.');
  const unique = [], seen = new Set();
  for (const id of value) { const key = id.toLowerCase(); if (!seen.has(key)) { seen.add(key); unique.push(id); } }
  if (unique.length > LIMITS[section]) throw new Error(`${SECTION_NAME[section]}: не больше ${LIMITS[section]} единиц в одной армии.`);
  return unique;
}

/* Проверка и приведение состава. sectionOf(класс) → 'infantry' | 'vehicles' | 'statics' | null
 * (null — класс каталогу неизвестен, оставляем как есть). Разделы не смешиваются: пехотинец в
 * «Технике» или миномёт в «Пехоте» — ошибка с названием класса. */
function validate(value, options = {}) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Некорректные данные армии.');
  const name = cleanName(value.name);
  if (!SIDES.includes(value.side)) throw new Error('Выберите сторону: синие, красные или зелёные.');
  if (!isClass(value.faction)) throw new Error('Выберите фракцию армии.');
  const infantry = value.infantry === null || value.infantry === undefined ? null : classList(value.infantry, 'infantry');
  const vehicles = classList(value.vehicles === undefined ? [] : value.vehicles, 'vehicles');
  const statics = classList(value.statics === undefined ? [] : value.statics, 'statics');
  const rawCosts = value.infantryCosts === undefined ? {} : value.infantryCosts;
  if (!rawCosts || typeof rawCosts !== 'object' || Array.isArray(rawCosts)) throw new Error('Цены пехоты: ожидается таблица «класс → цена».');
  const infantryCosts = {};
  const keep = infantry === null ? null : new Set(infantry);
  for (const id of Object.keys(rawCosts)) {
    const cost = rawCosts[id];
    if (!isClass(id) || !Number.isInteger(cost) || cost < 60 || cost > 50000) throw new Error('Цена пехоты должна быть целым числом от 60 до 50000 CP.');
    if (!keep || keep.has(id)) Object.defineProperty(infantryCosts, id, { value: cost, enumerable: true, writable: true, configurable: true });   // цена удалённого бойца больше не нужна
  }
  const taken = new Map();
  for (const [section, list] of [['infantry', infantry || []], ['vehicles', vehicles], ['statics', statics]]) {
    for (const id of list) {
      const key = id.toLowerCase();
      if (taken.has(key)) throw new Error(`Класс ${id} указан сразу в двух разделах: «${SECTION_NAME[taken.get(key)]}» и «${SECTION_NAME[section]}».`);
      taken.set(key, section);
      const actual = options.sectionOf ? options.sectionOf(id) : null;
      if (actual && actual !== section) throw new Error(`${id} — это «${SECTION_NAME[actual]}», а не «${SECTION_NAME[section]}». Перенесите или удалите его.`);
    }
  }
  const origin = value.origin && typeof value.origin === 'object' && !Array.isArray(value.origin) ? { type: ['setup', 'faction', 'blank', 'army'].includes(value.origin.type) ? value.origin.type : 'blank', ref: typeof value.origin.ref === 'string' ? value.origin.ref.slice(0, 200) : '' } : { type: 'blank', ref: '' };
  const aiBrief = cleanBrief(value.aiBrief);
  return { name, side: value.side, faction: value.faction, infantry, vehicles, statics, infantryCosts, origin, ...(aiBrief ? { aiBrief } : {}) };
}

// Армия → сетап стороны (формат side-setups.js). Проверяется его же валидатором.
function toSetup(army) {
  return sideSetups.validate({ side: army.side, faction: army.faction, assets: [...army.vehicles, ...army.statics], infantry: army.infantry === null ? null : [...army.infantry], infantryCosts: { ...army.infantryCosts } });
}
// Сетап стороны → состав армии. Стационарное отделяется от техники по каталогу.
function fromSetup(setup, sectionOf, name) {
  const value = sideSetups.validate(setup);
  const statics = [], vehicles = [];
  for (const id of value.assets) (sectionOf && sectionOf(id) === 'statics' ? statics : vehicles).push(id);
  return { name: name || '', side: value.side, faction: value.faction, infantry: value.infantry === null ? null : [...value.infantry], vehicles, statics, infantryCosts: { ...value.infantryCosts } };
}

function createStore(dir = path.join(__dirname, '..', 'data', 'armies'), options = {}) {
  const setups = options.setups || sideSetups;
  const sectionOf = options.sectionOf || null;
  const file = id => { if (typeof id !== 'string' || !ID.test(id)) throw new Error('Некорректный номер армии.'); return path.join(dir, id + '.json'); };
  function get(id) {
    const target = file(id);
    if (!fs.existsSync(target)) throw new Error('Армия не найдена. Обновите список.');
    const record = JSON.parse(fs.readFileSync(target, 'utf8').replace(/^\uFEFF/, ''));
    if (!record || record.id !== id || record.version !== 1 || !Number.isSafeInteger(record.revision) || record.revision < 1 ||
        (record.infantry !== null && !Array.isArray(record.infantry)) || !Array.isArray(record.vehicles) || !Array.isArray(record.statics) ||
        typeof record.createdAt !== 'string' || !Number.isFinite(Date.parse(record.createdAt)) ||
        typeof record.updatedAt !== 'string' || !Number.isFinite(Date.parse(record.updatedAt)) ||
        (record.exportedSetupId != null && !ID.test(record.exportedSetupId))) throw new Error('Повреждённый файл армии.');
    // При чтении не проверяем установленный каталог: удалённый мод не должен скрывать армию.
    return { ...record, ...validate(record) };
  }
  function records() {
    if (!fs.existsSync(dir)) return [];
    const out = [];
    for (const name of fs.readdirSync(dir)) {
      if (!/^[0-9a-f-]{36}\.json$/.test(name)) continue;
      try { out.push(get(name.slice(0, -5))); } catch {}   // повреждённый файл не ломает весь список
    }
    return out;
  }
  const summary = record => ({ id: record.id, name: record.name, side: record.side, faction: record.faction, hasAiBrief: !!record.aiBrief, infantry: record.infantry === null ? 'auto' : record.infantry.length, vehicles: record.vehicles.length, statics: record.statics.length, revision: record.revision, updatedAt: record.updatedAt, exportedSetupId: record.exportedSetupId || null });
  const list = () => records().map(summary).sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));

  /* Единственная кнопка «Сохранить армию».
   * input: {id?, revision?, overwrite?, army}. С id — обновляет открытую армию; без id — создаёт
   * новую. Если армия с таким названием у этой стороны уже есть, нужен overwrite: true
   * (страница переспрашивает), тогда заменяется она. */
  function save(input) {
    if (!input || typeof input !== 'object') throw new Error('Некорректные данные армии.');
    const army = validate(input.army, { sectionOf });
    const all = records();
    let old = input.id ? get(input.id) : null;
    if (old && input.revision !== old.revision) throw new Error('Армия изменена в другом окне. Откройте её заново.');
    const same = all.find(record => record.id !== (old && old.id) && record.side === army.side && record.name.toLocaleLowerCase('ru') === army.name.toLocaleLowerCase('ru'));
    if (same) {
      if (old) throw new Error('Армия с таким названием у этой стороны уже есть. Выберите другое название.');
      if (input.overwrite !== true) { const error = new Error('Армия с таким названием у этой стороны уже есть.'); error.code = 'NAME_TAKEN'; throw error; }
      old = same;
    }
    if (!old && all.length >= MAX_ARMIES) throw new Error(`Сохранено уже ${MAX_ARMIES} армий — удалите ненужные.`);
    const now = new Date().toISOString();
    if (!army.aiBrief && old && old.aiBrief) army.aiBrief = old.aiBrief;   // страница армий описание не присылает — не теряем его
    const record = { version: 1, id: old ? old.id : crypto.randomUUID(), ...army, exportedSetupId: old ? old.exportedSetupId || null : null, revision: (old ? old.revision : 0) + 1, createdAt: old ? old.createdAt : now, updatedAt: now };
    return durable.write(file(record.id), record);
  }

  function remove(id, revision) {
    const record = get(id);
    if (revision !== record.revision) throw new Error('Армия изменена в другом окне — удаление отменено.');
    const bin = path.join(dir, 'deleted');
    fs.mkdirSync(bin, { recursive: true });
    fs.renameSync(file(id), path.join(bin, id + '-' + Date.now() + '.json'));   // в корзину, не безвозвратно
    return { deleted: true, id };
  }

  /* Экспорт в «Сетапы сторон»: создаёт сетап с названием армии или обновляет тот, что был
   * создан из этой же армии раньше. Возвращает запись сетапа и обновлённую армию. */
  function exportSetup(id) {
    const army = get(id);
    const setup = toSetup(army);
    let previous = null;
    if (army.exportedSetupId) { try { previous = setups.get(army.exportedSetupId); } catch { previous = null; } }
    let saved;
    try {
      saved = setups.save(previous ? { id: previous.id, revision: previous.revision, name: army.name, setup } : { name: army.name, setup });
    } catch (error) {
      if (/уже существует/.test(error.message)) throw new Error('В «Сетапах сторон» у этой стороны уже есть сетап с названием «' + army.name + '». Переименуйте армию или удалите тот сетап.');
      throw error;
    }
    const record = durable.write(file(army.id), { ...army, exportedSetupId: saved.id, revision: army.revision + 1, updatedAt: new Date().toISOString() });
    return { setup: { id: saved.id, name: saved.name, revision: saved.revision, side: saved.setup.side, assets: saved.setup.assets.length, infantry: saved.setup.infantry === null ? 'auto' : saved.setup.infantry.length, updated: !!previous }, army: record };
  }

  return { dir, get, list, save, remove, exportSetup, summary };
}

module.exports = { SIDES, SIDE_LABEL, LIMITS, MAX_ARMIES, validate, toSetup, fromSetup, createStore, cleanName };
