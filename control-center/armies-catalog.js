'use strict';
/* Каталог для конструктора армий: dist/mod-assets.json + справочник реальных образцов.
 *
 * Каждая единица каталога получает:
 *   section  — раздел редактора: infantry (пехота), vehicles (техника), statics (стационарное);
 *   real     — id образца из real-vehicles.js или null;
 *   realClass— реальный класс (класс образца; для неопознанных — запасной через vehicle-class.js);
 *   rec      — насколько уверенно опознано: exact (по подписи или имени класса), parent (по
 *              родительскому классу — возможна неточность), type (известен только тип, без
 *              конкретного образца), none (не опознано).
 * Файл каталога большой (21 МБ), поэтому читается лениво, один раз, и перечитывается только
 * если изменился. */
const fs = require('node:fs');
const path = require('node:path');
const assetNames = require('./asset-names');
const factionNames = require('./faction-names');
const real = require('./real-vehicles');
const infantry = require('./infantry-photos');
const photoLibrary = require('./photo-library');

const SECTIONS = ['infantry', 'vehicles', 'statics'];
const SECTION_LABEL = { infantry: 'Пехота', vehicles: 'Техника', statics: 'Стационарное вооружение' };
const SIDE_BY_NUMBER = { 0: 'east', 1: 'west', 2: 'green' };
const SIDES = ['west', 'east', 'green'];
const HIDDEN = /invisibletarget|^cba_ai_/i;   // служебные объекты, не техника
const MAX_LIMIT = 200;

function sectionOfKind(kind) {
  return kind === 'INFANTRY' ? 'infantry' : kind === 'STATIC' ? 'statics' : 'vehicles';
}

function describe(asset) {
  const label = assetNames.label(asset) || asset.class;
  const unit = {
    class: asset.class, label, side: SIDE_BY_NUMBER[asset.side] || null, faction: asset.faction || '', mod: asset.mod || '',
    cargo: Number.isFinite(asset.cargo) && asset.cargo >= 0 ? asset.cargo : null, kind: asset.kind, category: asset.category, section: sectionOfKind(asset.kind),
    real: null, realClass: null, rec: 'none'
  };
  if (unit.section === 'infantry') return Object.assign(unit, infantry.describeInfantry({ ...asset, label }));
  const found = real.match({ class: asset.class, label, kind: asset.kind, ancestors: asset.cls ? asset.cls.a : [] });
  if (found) {
    unit.real = found.sample.id;
    unit.realClass = found.sample.cls;
    unit.rec = found.sample.generic ? 'type' : found.via === 'ancestor' ? 'parent' : 'exact';
  } else {
    unit.realClass = real.fallbackClass(asset);
  }
  return unit;
}

function createCatalog(options = {}) {
  const file = options.file || path.join(__dirname, '..', 'dist', 'mod-assets.json');
  let cache = null, stamp = 0;

  function load() {
    let now;
    try { now = fs.statSync(file).mtimeMs; } catch { throw new Error('Каталог техники не найден (dist/mod-assets.json). Обновите каталог модов на главной вкладке.'); }
    if (options.inventoryFile) { try { now += ':' + fs.statSync(options.inventoryFile).mtimeMs; } catch {} }
    if (cache && now === stamp) return cache;
    const raw = JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
    const units = [], byClass = new Map();
    const assets = [...(raw.assets || [])];
    if (options.supplement) {
      const known = new Set(assets.map(a => String(a.class).toLowerCase()));
      for (const asset of options.supplement()) if (!known.has(asset.class.toLowerCase())) { assets.push(asset); known.add(asset.class.toLowerCase()); }
    }
    for (const asset of assets) {
      if (!asset || typeof asset.class !== 'string' || HIDDEN.test(asset.class)) continue;
      const unit = describe(asset);
      unit.search = real.normalize(unit.label + ' ' + unit.class + ' ' + (unit.real ? real.BY_ID.get(unit.real).name : ''));
      units.push(unit);
      byClass.set(asset.class.toLowerCase(), unit);
    }
    stamp = now;
    cache = { units, byClass, scannedAt: raw.scannedAt || '' };
    return cache;
  }

  const get = id => load().byClass.get(String(id).toLowerCase()) || null;
  // Раздел класса: null — класс каталогу неизвестен (мод удалён или не просканирован).
  const sectionOf = id => { const unit = get(id); return unit ? unit.section : null; };

  // Что уходит на страницу про одну единицу.
  function card(unit, previews, photos = photoLibrary.infantryPhotos()) {
    const info = unit.section === 'infantry' ? { role: unit.role, roleLabel: unit.roleLabel, photoKey: unit.photoKey, photoCountry: unit.photoCountry, photoArmy: unit.photoArmy, photoCaption: unit.photoCaption, photoAnalog: unit.photoAnalog, photo: unit.photoKey ? photos.get(unit.photoKey) : null } : {};
    return { class: unit.class, label: unit.label, side: unit.side, faction: unit.faction, mod: unit.mod, cargo: unit.cargo, section: unit.section, real: unit.real, realClass: unit.realClass, rec: unit.rec, preview: previews ? previews.has(unit.class) : false, ...info };
  }
  function missing(id, section) {
    return { class: id, label: assetNames.humanize(id), side: null, faction: '', mod: '', cargo: null, section, real: null, realClass: section === 'vehicles' ? 'LIGHT_CAR' : section === 'statics' ? 'STATIC_OTHER' : null, rec: 'none', preview: false, missing: true };
  }
  // Карточки для списка классов армии; неизвестные каталогу классы не теряются.
  function resolve(ids, section, previews) {
    const photos = photoLibrary.infantryPhotos();
    return (ids || []).map(id => { const unit = get(id); return unit ? card(unit, previews, photos) : missing(id, section); });
  }

  function filter(query) {
    const section = SECTIONS.includes(query.section) ? query.section : 'vehicles';
    const side = SIDES.includes(query.side) ? query.side : '';
    const faction = String(query.faction || ''), mod = String(query.mod || '');
    const words = real.normalize(query.q || '').split(' ').filter(Boolean).slice(0, 6);
    return load().units.filter(unit => unit.section === section && (!side || unit.side === side) && (!faction || unit.faction === faction) && (!mod || unit.mod === mod) && words.every(word => unit.search.includes(word)));
  }
  const groupKey = unit => (unit.section === 'infantry' ? unit.faction : unit.realClass) || '';
  const groupLabel = (section, key) => (section === 'infantry' ? (key ? factionNames.factionLabel(key) : 'Без фракции') : real.classLabel(key));
  const classRank = new Map(real.CLASS_ORDER.map((id, index) => [id, index]));

  /* Страница каталога: {total, items, groups}. groups — счётчики по реальным классам (для
   * пехоты — по фракциям) без учёта выбранной группы, чтобы можно было переключаться. */
  function query(input = {}, previews) {
    const section = SECTIONS.includes(input.section) ? input.section : 'vehicles';
    const rows = filter({ ...input, section });
    const counts = new Map();
    for (const unit of rows) counts.set(groupKey(unit), (counts.get(groupKey(unit)) || 0) + 1);
    let groups = [...counts].map(([id, count]) => ({ id, label: groupLabel(section, id), count }));
    if (section === 'infantry') groups.sort((a, b) => a.label.localeCompare(b.label, 'ru'));
    else groups.sort((a, b) => (classRank.get(a.id) ?? 999) - (classRank.get(b.id) ?? 999));
    const group = typeof input.group === 'string' ? input.group : '';
    const picked = group ? rows.filter(unit => groupKey(unit) === group) : rows;
    picked.sort((a, b) => (section === 'infantry' ? groupLabel(section, groupKey(a)).localeCompare(groupLabel(section, groupKey(b)), 'ru') : (classRank.get(a.realClass) ?? 999) - (classRank.get(b.realClass) ?? 999)) || nameOf(a).localeCompare(nameOf(b), 'ru') || a.class.localeCompare(b.class));
    const offset = Math.max(0, Number.parseInt(input.offset, 10) || 0);
    const limit = Math.min(MAX_LIMIT, Math.max(1, Number.parseInt(input.limit, 10) || 60));
    const photos = photoLibrary.infantryPhotos();
    return { section, total: picked.length, offset, items: picked.slice(offset, offset + limit).map(unit => card(unit, previews, photos)), groups };
  }
  const nameOf = unit => (unit.real ? real.BY_ID.get(unit.real).name : unit.label);

  // Значения для фильтров раздела: стороны, фракции, моды — со счётчиками.
  function facets(input = {}) {
    const section = SECTIONS.includes(input.section) ? input.section : 'vehicles';
    const side = SIDES.includes(input.side) ? input.side : '';
    const factions = new Map(), mods = new Map();
    for (const unit of load().units) {
      if (unit.section !== section || (side && unit.side !== side)) continue;
      if (unit.faction) factions.set(unit.faction, (factions.get(unit.faction) || 0) + 1);
      if (unit.mod) mods.set(unit.mod, (mods.get(unit.mod) || 0) + 1);
    }
    return {
      section,
      factions: [...factions].map(([id, count]) => ({ id, label: factionNames.factionLabel(id), count })).sort((a, b) => a.label.localeCompare(b.label, 'ru')),
      mods: [...mods].map(([id, count]) => ({ id, label: id.replace(/^@/, ''), count })).sort((a, b) => a.label.localeCompare(b.label, 'ru'))
    };
  }

  // Готовые армии «из фракции»: всё, что каталог знает про фракцию одной стороны.
  function factionPresets() {
    const map = new Map();
    for (const unit of load().units) {
      if (!SIDES.includes(unit.side) || !unit.faction || !/^[A-Za-z0-9_]{1,128}$/.test(unit.faction)) continue;
      const key = unit.side + ':' + unit.faction;
      let row = map.get(key);
      if (!row) map.set(key, row = { id: 'faction:' + key, kind: 'faction', name: factionNames.factionLabel(unit.faction), side: unit.side, faction: unit.faction, infantry: 0, vehicles: 0, statics: 0 });
      row[unit.section]++;
    }
    // Фракция без пехоты не годится как сторона: её нельзя выбрать в режимах.
    return [...map.values()].filter(row => row.infantry > 0).sort((a, b) => a.name.localeCompare(b.name, 'ru'));
  }
  function factionArmy(side, faction) {
    if (!SIDES.includes(side)) throw new Error('Неизвестная сторона.');
    const units = load().units.filter(unit => unit.side === side && unit.faction === faction);
    if (!units.some(unit => unit.section === 'infantry')) throw new Error('Фракция не найдена в каталоге: ' + faction);
    let lead = [];
    // В кампании fullArmy ставит обычный отряд перед экипажами, пилотами и специалистами.
    if (options.fullArmy && side !== 'green' && (!options.inventoryFile || fs.existsSync(options.inventoryFile))) {
      try { lead = options.fullArmy(side === 'west' ? 'WEST' : 'EAST', faction).classes; }
      catch (error) { if (!/Фракция не установлена/.test(error.message)) throw error; }
    }
    const pick = section => {
      const ids = units.filter(unit => unit.section === section).map(unit => unit.class);
      return section === 'infantry' ? [...lead.filter(id => ids.includes(id)), ...ids.filter(id => !lead.includes(id))] : ids;
    };
    return { name: factionNames.factionLabel(faction), side, faction, infantry: pick('infantry'), vehicles: pick('vehicles'), statics: pick('statics'), infantryCosts: {} };
  }

  // Честная статистика опознания — для отчёта и для подсказки на странице.
  function recognition() {
    const out = { total: 0, exact: 0, parent: 0, type: 0, none: 0, fictional: 0 };
    for (const unit of load().units) {
      if (unit.section === 'infantry') continue;
      out.total++; out[unit.rec]++;
      if (unit.real && real.BY_ID.get(unit.real).fict) out.fictional++;
    }
    return out;
  }

  return { load, get, sectionOf, resolve, query, facets, factionPresets, factionArmy, recognition, card };
}

// Скан модов дополняется каталогом кампании: ванильные и сгенерированные классы тоже доступны.
const campaign = require('./campaign-equipment');
function supplement() {
  if (!fs.existsSync(path.join(__dirname, '..', 'dist', 'campaign-inventory.json'))) return [];
  const original = new Map(campaign.assets().map(a => [a.class, a]));
  return campaign.catalog().map(row => original.get(row.class) || {
    class: row.class, label: row.label, side: { WEST: 1, EAST: 0, GUER: 2, CIV: 3 }[row.side], faction: row.faction,
    kind: row.category === 'SHIP' ? 'SHIP' : row.category === 'HELICOPTER' ? 'HELICOPTER' : row.category === 'PLANE' ? 'PLANE' : ['STATIC', 'ARTILLERY_STATIC'].includes(row.category) ? 'STATIC' : 'CAR',
    mod: row.mod, cargo: row.cargo
  });
}
module.exports = { SECTIONS, SECTION_LABEL, SIDES, sectionOfKind, describe, createCatalog, ...createCatalog({ supplement, fullArmy: campaign.fullArmy, inventoryFile: path.join(__dirname, '..', 'dist', 'campaign-inventory.json') }) };
