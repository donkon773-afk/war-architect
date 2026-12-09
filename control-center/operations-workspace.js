'use strict';

// One revisioned profile shared by every Operations editor window. Scenario
// records remain separate; only settings with the same meaning are linked.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const modPolicy = require('./operation-mods');
const worlds = require('./scenario-design');

const file = path.join(__dirname, 'data', 'operations-workspace.json');
const lockFile = file + '.lock';
const commonFields = new Set(['world', 'playerSide', 'duration', 'reinforcementDelay', 'hour', 'overcast']);

function empty() {
  return { version: 1, revision: 0, values: {}, extraMods: null };
}

function read() {
  if (!fs.existsSync(file)) return empty();
  let state;
  try { state = JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')); }
  catch { throw Error('Общие настройки повреждены. Файл сохранён; автоматическая перезапись остановлена.'); }
  if (!state || state.version !== 1 || !Number.isSafeInteger(state.revision) || !state.values || typeof state.values !== 'object' || Array.isArray(state.values)) {
    throw Error('Формат общих настроек не поддерживается. Файл сохранён без изменений.');
  }
  const values = {};
  for (const [field, value] of Object.entries(state.values)) values[field] = validateField(field, value);
  if (state.extraMods != null && (!Array.isArray(state.extraMods) || state.extraMods.some(id => typeof id !== 'string' || !id.trim()))) throw Error('Формат общего списка модов не поддерживается. Файл сохранён без изменений.');
  const extraMods = Array.isArray(state.extraMods) ? [...new Map(state.extraMods.map(id => [path.resolve(id).replace(/[\\/]+$/,'').toLowerCase(), id])).values()] : null;
  return { version: 1, revision: state.revision, values, extraMods };
}

function snapshot() { return structuredClone(read()); }

function withLock(action) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  let fd, lockToken = crypto.randomUUID();
  try { fd = fs.openSync(lockFile, 'wx'); fs.writeSync(fd, lockToken); }
  catch (error) {
    if (error.code === 'EEXIST') {
      let modified;
      try { modified = fs.statSync(lockFile).mtimeMs; }
      catch { throw Error('Не удалось проверить блокировку общих настроек. Повторите действие.'); }
      if (Date.now() - modified <= 30000) throw Error('Общие настройки сейчас сохраняются в другом окне. Повторите действие через секунду.');
      try { fs.unlinkSync(lockFile); }
      catch { throw Error('Не удалось восстановить блокировку общих настроек. Повторите действие.'); }
      try { fd = fs.openSync(lockFile, 'wx'); fs.writeSync(fd, lockToken); }
      catch { throw Error('Общие настройки сейчас сохраняются в другом окне. Повторите действие через секунду.'); }
    } else throw error;
  }
  try { return action(); }
  finally {
    try { fs.closeSync(fd); } catch {}
    try { if (fs.readFileSync(lockFile, 'utf8') === lockToken) fs.unlinkSync(lockFile); } catch {}
  }
}

function write(state) {
  state.revision += 1;
  durable.write(file, state);
  return structuredClone(state);
}

function canonicalExtras(value) {
  const normalized = modPolicy.validate(value);
  const order = new Map(modPolicy.catalog().map((mod, index) => [mod.id, index]));
  return normalized.sort((a, b) => (order.get(a) ?? 999999) - (order.get(b) ?? 999999));
}

function validateField(field, value) {
  if (!commonFields.has(field)) throw Error('Эта настройка не входит в общий профиль.');
  if (field === 'world') {
    const world = worlds.world(value);
    if (world.size < 2500) throw Error('Общая карта должна быть не меньше 2,5 км.');
    return world.id;
  }
  if (field === 'playerSide') {
    if (!['WEST', 'EAST'].includes(value)) throw Error('Общая сторона игрока: выберите WEST или EAST.');
    return value;
  }
  const ranges = { duration: [15, 120], reinforcementDelay: [30, 180], hour: [0, 23], overcast: [0, 0.8] };
  const range = ranges[field];
  if (!range || typeof value !== 'number' || !Number.isFinite(value) || value < range[0] || value > range[1] || (field !== 'overcast' && !Number.isInteger(value))) {
    throw Error(`Значение общей настройки «${field}» должно быть в пределах ${range?.join('–') || 'допустимого диапазона'}.`);
  }
  return value;
}

function update(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw Error('Некорректное обновление общих настроек.');
  return withLock(() => {
    const state = read();
    if (typeof input.field === 'string') {
      state.values[input.field] = validateField(input.field, input.value);
    } else if (Array.isArray(input.add) || Array.isArray(input.remove)) {
      const add = input.add || [], remove = input.remove || [];
      if (![add, remove].every(list => Array.isArray(list) && list.every(id => typeof id === 'string'))) throw Error('Некорректный список модов.');
      if (add.some(id => remove.includes(id))) throw Error('Один мод нельзя одновременно включить и выключить.');
      const base = state.extraMods === null ? canonicalExtras(input.baseExtraMods || []) : state.extraMods;
      const selected = new Set(base);
      for (const id of remove) selected.delete(id);
      for (const id of add) selected.add(id);
      state.extraMods = canonicalExtras([...selected]);
    } else if ((input.seedValues && typeof input.seedValues === 'object' && !Array.isArray(input.seedValues)) || (Array.isArray(input.seedExtraMods) && state.extraMods === null)) {
      let changed = false;
      for (const [field, value] of Object.entries(input.seedValues || {})) {
        if (!Object.hasOwn(state.values, field)) { state.values[field] = validateField(field, value); changed = true; }
      }
      if (Array.isArray(input.seedExtraMods) && state.extraMods === null) { state.extraMods = canonicalExtras(input.seedExtraMods); changed = true; }
      if (!changed) return structuredClone(state);
    } else {
      throw Error('В запросе нет изменённой общей настройки.');
    }
    return write(state);
  });
}

function seedExtraMods(value) {
  return withLock(() => {
    const state = read();
    if (state.extraMods !== null) return structuredClone(state);
    state.extraMods = canonicalExtras(value);
    return write(state);
  });
}

function apply(design, state = read()) {
  const result = structuredClone(design);
  for (const [field, value] of Object.entries(state.values)) {
    if (!commonFields.has(field) || !Object.hasOwn(result, field)) continue;
    if (field === 'world') {
      if (result.type === 'becti') continue;
      if (worlds.world(result.world).size < 18000) continue;
      const available = { airBattle: 18000, assaultDefense: 5000, frontlineCampaign: 2500 }[result.type] || Infinity;
      if (worlds.world(value).size < available) continue;
    }
    // 02.11.2026: an air battle keeps its own side when it has a player aircraft of that side
    if (field === 'playerSide' && result.type === 'airBattle' && result.playerClass && value !== result.playerSide) continue;
    if (field === 'duration' && (result.duration < 15 || result.duration > 120)) continue;
    if (field === 'reinforcementDelay' && (result.reinforcementDelay < 30 || result.reinforcementDelay > 180)) continue;
    result[field] = value;
  }
  // BECTI keeps its mod selection on the scenario itself so removing an AI
  // controller there cannot be undone by the shared Operations profile.
  if (Array.isArray(state.extraMods) && result.type !== 'becti') result.extraMods = [...state.extraMods];
  return result;
}

module.exports = { snapshot, update, seedExtraMods, apply, validateField };
