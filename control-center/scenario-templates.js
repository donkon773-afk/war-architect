'use strict';
// Scenario templates (templates/<id>/template.json): finished scenarios kept as starting points for new missions,
// plus the portable SQF modules in templates/modules. create() copies a template mission into missions/ under a new
// name and can add the modules (aw\*.sqf plus one execVM line in init.sqf). It never overwrites an existing folder.
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const DEFAULT_DIR = path.join(ROOT, 'templates');
const MODULES = ['view', 'hcfix', 'hold', 'ew', 'naval'];

function readJson(file) { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, '')); }

function list({dir = DEFAULT_DIR} = {}) {
  if (!fs.existsSync(dir)) return [];
  const out = [];
  for (const entry of fs.readdirSync(dir, {withFileTypes: true})) {
    if (!entry.isDirectory()) continue;
    const file = path.join(dir, entry.name, 'template.json');
    if (!fs.existsSync(file)) continue;
    let t;
    try { t = readJson(file); } catch (e) { out.push({id: entry.name, title: entry.name, error: 'template.json: ' + e.message}); continue; }
    const missionDir = path.resolve(dir, entry.name, t.mission || '');
    out.push({...t, id: t.id || entry.name, missionDir, available: fs.existsSync(path.join(missionDir, 'description.ext'))});
  }
  return out.sort((a, b) => String(a.title).localeCompare(String(b.title), 'ru'));
}

function modules({dir = DEFAULT_DIR} = {}) {
  return MODULES.filter(m => fs.existsSync(path.join(dir, 'modules', 'aw_' + m + '.sqf')));
}

function copyDir(from, to) {
  fs.mkdirSync(to, {recursive: true});
  for (const e of fs.readdirSync(from, {withFileTypes: true})) {
    const a = path.join(from, e.name), b = path.join(to, e.name);
    if (e.isDirectory()) copyDir(a, b); else fs.copyFileSync(a, b, fs.constants.COPYFILE_EXCL);
  }
}

// SQF/description.ext string literal: quotes doubled, no line breaks
const sqfString = s => String(s).replace(/[\r\n]+/g, ' ').replace(/"/g, '""');

function create({id, title, folder, modules: wanted = []} = {}, {dir = DEFAULT_DIR, missionsDir = path.join(ROOT, 'missions')} = {}) {
  const t = list({dir}).find(x => x.id === id);
  if (!t) throw Error('Нет такого шаблона: ' + id);
  if (!t.available) throw Error('У шаблона «' + t.title + '» нет папки миссии: ' + t.missionDir);
  const name = String(folder || '').trim();
  if (!/^[A-Za-z0-9_]{3,60}$/.test(name)) throw Error('Имя папки миссии: латиница, цифры и _, от 3 до 60 знаков.');
  const target = path.join(missionsDir, name + '.' + t.world);
  if (path.dirname(target) !== path.resolve(missionsDir)) throw Error('Недопустимое имя папки.');
  if (fs.existsSync(target)) throw Error('Папка уже есть: ' + target + '. Выберите другое имя.');
  const mods = [...new Set(wanted)];
  const unknown = mods.filter(m => !MODULES.includes(m));
  if (unknown.length) throw Error('Неизвестные модули: ' + unknown.join(', '));
  // a module whose job the scenario already does itself would fight it (two view-distance loops, two pauses)
  const twice = mods.filter(m => (t.builtIn || []).includes(m));
  if (twice.length) throw Error('В шаблоне «' + t.title + '» это уже есть своё: ' + twice.join(', '));
  copyDir(t.missionDir, target);
  const desc = path.join(target, 'description.ext');
  if (title) {
    const text = fs.readFileSync(desc, 'utf8');
    const v = sqfString(title);
    let next = text.replace(/^(\s*onLoadName\s*=\s*)"(?:[^"]|"")*"/m, `$1"${v}"`).replace(/^(\s*briefingName\s*=\s*)"(?:[^"]|"")*"/m, `$1"${v}"`);
    if (!/^\s*onLoadName\s*=/m.test(next)) next += `\nonLoadName = "${v}";\n`;
    fs.writeFileSync(desc, next);
  }
  if (mods.length) {
    const awDir = path.join(target, 'aw');
    fs.mkdirSync(awDir, {recursive: true});
    fs.copyFileSync(path.join(dir, 'modules', 'aw_init.sqf'), path.join(awDir, 'aw_init.sqf'), fs.constants.COPYFILE_EXCL);
    for (const m of mods) fs.copyFileSync(path.join(dir, 'modules', 'aw_' + m + '.sqf'), path.join(awDir, 'aw_' + m + '.sqf'), fs.constants.COPYFILE_EXCL);
    const init = path.join(target, 'init.sqf');
    const head = `// War Architect: модули конструктора (${mods.join(', ')})\nif (isNil "AW_cfg") then { AW_cfg = createHashMap };\nAW_cfg set ["modules", ${JSON.stringify(mods)}];\n[] execVM "aw\\aw_init.sqf";\n`;
    fs.writeFileSync(init, head + (fs.existsSync(init) ? '\n' + fs.readFileSync(init, 'utf8') : ''));
  }
  return {id: t.id, title: title || t.title, world: t.world, path: target, modules: mods};
}

module.exports = {list, modules, create, MODULES};
