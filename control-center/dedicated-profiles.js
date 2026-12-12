'use strict';
// Dedicated-server setting profiles, kept separately for every game mode so a
// BECTI profile never shows up (or gets overwritten) under "Линия фронта".
// One file, written atomically: data/dedicated-profiles.json
//   {version: 1, modes: {<mode>: {selected: <name>, profiles: {<name>: {savedAt, settings}}}}}
const fs = require('node:fs');
const path = require('node:path');
const {normalize, defaults} = require('./dedicated-settings');

const MODES = [
  ['napf', 'Фронт · WarKit'],
  ['becti', 'BECTI — противостояние'],
  ['frontline', 'Линия фронта'],
  ['warlords', 'Warlords'],
  ['antistasi', 'Antistasi · WarKit'],
  ['operations', 'Операции'],
  ['custom', 'Своя миссия']
];
const MODE_IDS = new Set(MODES.map(mode => mode[0]));
const MAX_PROFILES_PER_MODE = 40;

function cleanName(raw) {
  const name = String(raw === undefined || raw === null ? '' : raw).replace(/[\u0000-\u001f]/g, '').trim().slice(0, 60);
  if (!name) throw new Error('Введите название профиля');
  if (name === '__proto__' || name === 'constructor' || name === 'prototype') throw new Error('Такое название занято системой, выберите другое');
  return name;
}

function checkMode(mode) {
  if (!MODE_IDS.has(mode)) throw new Error('Неизвестный режим: ' + mode);
  return mode;
}

class ProfileStore {
  constructor(file) { this.file = file; }

  read() {
    let data = null;
    try { data = JSON.parse(fs.readFileSync(this.file, 'utf8')); } catch (error) {
      if (error.code !== 'ENOENT') {
        // A damaged file is kept aside instead of being silently replaced.
        try { fs.renameSync(this.file, this.file + '.broken-' + Date.now()); } catch {}
      }
    }
    const modes = Object.create(null);
    for (const [id] of MODES) {
      const src = data && data.modes && data.modes[id];
      const profiles = Object.create(null);
      if (src && src.profiles && typeof src.profiles === 'object') {
        for (const name of Object.keys(src.profiles)) {
          const entry = src.profiles[name];
          if (entry && typeof entry === 'object') profiles[name] = {savedAt: String(entry.savedAt || ''), settings: normalize(entry.settings)};
        }
      }
      const selected = src && typeof src.selected === 'string' && profiles[src.selected] ? src.selected : '';
      modes[id] = {selected, profiles};
    }
    return {version: 1, modes};
  }

  write(data) {
    fs.mkdirSync(path.dirname(this.file), {recursive: true});
    const temp = this.file + '.tmp-' + process.pid;
    fs.writeFileSync(temp, JSON.stringify(data, null, 2), 'utf8');
    fs.renameSync(temp, this.file);
  }

  // What the panel needs to draw one mode: names, the selected one, its settings.
  list(mode) {
    const state = this.read().modes[checkMode(mode)];
    const names = Object.keys(state.profiles).sort((a, b) => a.localeCompare(b, 'ru'));
    return {
      mode,
      selected: state.selected,
      profiles: names.map(name => ({name, savedAt: state.profiles[name].savedAt})),
      settings: state.selected ? state.profiles[state.selected].settings : defaults()
    };
  }

  // The single "Сохранить" button: validate, store under the name, select it.
  save(mode, rawName, rawSettings) {
    checkMode(mode);
    const name = cleanName(rawName);
    const data = this.read();
    const state = data.modes[mode];
    if (!state.profiles[name] && Object.keys(state.profiles).length >= MAX_PROFILES_PER_MODE) throw new Error(`В режиме уже ${MAX_PROFILES_PER_MODE} профилей — удалите ненужный`);
    state.profiles[name] = {savedAt: new Date().toISOString(), settings: normalize(rawSettings)};
    state.selected = name;
    this.write(data);
    return this.list(mode);
  }

  select(mode, rawName) {
    checkMode(mode);
    const name = cleanName(rawName);
    const data = this.read();
    if (!data.modes[mode].profiles[name]) throw new Error('Профиль не найден: ' + name);
    data.modes[mode].selected = name;
    this.write(data);
    return this.list(mode);
  }

  remove(mode, rawName) {
    checkMode(mode);
    const name = cleanName(rawName);
    const data = this.read();
    const state = data.modes[mode];
    if (!state.profiles[name]) throw new Error('Профиль не найден: ' + name);
    delete state.profiles[name];
    if (state.selected === name) state.selected = '';
    this.write(data);
    return this.list(mode);
  }
}

module.exports = {MODES, MODE_IDS, MAX_PROFILES_PER_MODE, ProfileStore, cleanName};
