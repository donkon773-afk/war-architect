'use strict';
/* WarKit: собрать сценарий в миссию, упаковать в PBO и положить в MPMissions сервера.
 * Используется кнопкой «Запустить» на вкладке «Сервер»: выбранный сценарий подгоняется к серверу сам,
 * отдельная сборка и упаковка руками больше не нужны.
 * Миссия собирается каждый раз заново во временную папку data/runtime/warkit (это выход панели, его можно стирать).
 * PBO — формат миссии без заголовка аддона, как tools/pack-pbo.ps1 -Mission, плюс SHA-1 в конце. */
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const napf = require('./napf-scenario');

const RUNTIME = path.join(__dirname, 'data', 'runtime', 'warkit');

function listFiles(dir) {
  const out = [];
  const walk = (d, rel) => {
    for (const e of fs.readdirSync(d, {withFileTypes: true})) {
      const r = rel ? rel + '\\' + e.name : e.name;
      if (e.isDirectory()) walk(path.join(d, e.name), r);
      else if (e.isFile()) out.push({rel: r, abs: path.join(d, e.name)});
    }
  };
  walk(dir, '');
  return out.sort((a, b) => (a.rel.toLowerCase() < b.rel.toLowerCase() ? -1 : a.rel.toLowerCase() > b.rel.toLowerCase() ? 1 : 0));
}

const VERS = 0x56657273;                                    // «Vers»: запись свойств PBO (prefix аддона)

/* Папка → Buffer PBO. Без prefix — миссия (как pack-pbo.ps1 -Mission); с prefix — аддон: в начале запись свойств
 * с prefix, файл $PBOPREFIX$ в архив не кладётся. */
function pbo(dir, {prefix = ''} = {}) {
  const files = listFiles(dir).filter(f => !prefix || f.rel.toLowerCase() !== '$pboprefix$');
  const head = [], data = [];
  if (prefix) {
    const h = Buffer.alloc(20);
    h.writeUInt32LE(VERS, 0);
    head.push(Buffer.from([0]), h, Buffer.from('prefix', 'utf8'), Buffer.from([0]), Buffer.from(prefix, 'utf8'), Buffer.from([0, 0]));
  }
  for (const f of files) {
    const body = fs.readFileSync(f.abs);
    const st = fs.statSync(f.abs);
    const h = Buffer.alloc(20);
    h.writeUInt32LE(0, 0);                                  // без сжатия
    h.writeUInt32LE(body.length, 4);                        // исходный размер
    h.writeUInt32LE(0, 8);                                  // резерв
    h.writeUInt32LE(Math.floor(st.mtimeMs / 1000) >>> 0, 12);
    h.writeUInt32LE(body.length, 16);                       // размер данных
    head.push(Buffer.from(f.rel, 'utf8'), Buffer.from([0]), h);
    data.push(body);
  }
  head.push(Buffer.alloc(21));                              // пустая запись — конец заголовков
  const content = Buffer.concat([...head, ...data]);
  const sha = crypto.createHash('sha1').update(content).digest();
  return Buffer.concat([content, Buffer.from([0]), sha]);
}

/* Разобрать PBO обратно (для проверки упаковки): [{name, size}]; свойства (prefix) — в out.props */
function entries(buf) {
  const out = [];
  out.props = {};
  let i = 0;
  const str = () => { const z = buf.indexOf(0, i); const v = buf.toString('utf8', i, z); i = z + 1; return v; };
  for (;;) {
    const name = str();
    const method = buf.readUInt32LE(i), size = buf.readUInt32LE(i + 16);
    i += 20;
    if (!name && method === VERS) { for (;;) { const k = str(); if (!k) break; out.props[k] = str(); } continue; }
    if (!name) break;
    out.push({name, size});
  }
  return out;
}

/* Сценарий «Фронта» → MPMissions/<папка>.<карта>.pbo. Возвращает {template, pbo, mission}. */
function deployFront(scenario, {gameDir, worlds, armies = null, runtimeDir = RUNTIME} = {}) {
  if (!gameDir) throw Error('Не найдена папка игры с arma3server_x64.exe.');
  const v = napf.validate(scenario, {worlds, armies});
  const world = worlds.find(w => w.id === v.world);
  const name = v.folder + '.' + (world.world || world.id);
  fs.mkdirSync(runtimeDir, {recursive: true});
  const target = path.join(runtimeDir, name);
  if (path.dirname(path.resolve(target)) !== path.resolve(runtimeDir)) throw Error('Недопустимое имя папки миссии.');
  fs.rmSync(target, {recursive: true, force: true});        // своя временная сборка прошлого запуска
  const built = napf.build(v, {worlds, armies, missionsDir: runtimeDir});
  const out = path.join(gameDir, 'MPMissions');
  fs.mkdirSync(out, {recursive: true});
  const file = path.join(out, name + '.pbo');
  fs.writeFileSync(file + '.tmp', pbo(built.path));
  fs.renameSync(file + '.tmp', file);
  return {template: name, pbo: file, mission: built};
}

/* Сценарий Antistasi (AWX) → MPMissions/<имя>.pbo и аддон @WarArchitect_AWX в папке игры.
 * build — tools/build-awx-mission.js build(scenario, outRoot) (нужен установленный шаблон A3U); addonSource — исходники
 * awx_core с файлом $PBOPREFIX$. Возвращает {template, pbo, mod, mission}. */
function deployAwx(scenario, {gameDir, runtimeDir = path.join(__dirname, 'data', 'runtime', 'warkit-awx'), build, addonSource, modName = '@WarArchitect_AWX', modCpp = ''} = {}) {
  if (!gameDir) throw Error('Не найдена папка игры с arma3server_x64.exe.');
  if (typeof build !== 'function') build = require('../tools/build-awx-mission').build;
  fs.mkdirSync(runtimeDir, {recursive: true});
  const built = build(scenario, runtimeDir);
  if (path.dirname(path.resolve(built.output)) !== path.resolve(runtimeDir)) throw Error('Недопустимое имя папки миссии.');
  const out = path.join(gameDir, 'MPMissions');
  fs.mkdirSync(out, {recursive: true});
  const file = path.join(out, built.name + '.pbo');
  fs.writeFileSync(file + '.tmp', pbo(built.output));
  fs.renameSync(file + '.tmp', file);
  let mod = null;
  if (addonSource && fs.existsSync(path.join(addonSource, 'config.cpp'))) {
    const prefix = fs.readFileSync(path.join(addonSource, '$PBOPREFIX$'), 'utf8').trim();
    if (!prefix) throw Error('В исходниках аддона AWX пустой $PBOPREFIX$.');
    const dir = path.join(gameDir, modName, 'addons');
    fs.mkdirSync(dir, {recursive: true});
    const addon = path.join(dir, path.basename(addonSource) + '.pbo');
    fs.writeFileSync(addon + '.tmp', pbo(addonSource, {prefix}));
    fs.renameSync(addon + '.tmp', addon);
    if (modCpp && fs.existsSync(modCpp)) fs.copyFileSync(modCpp, path.join(gameDir, modName, 'mod.cpp'));
    mod = {dir: path.join(gameDir, modName), pbo: addon, prefix};
  }
  return {template: built.name, pbo: file, mod, mission: built};
}

module.exports = {pbo, entries, deployFront, deployAwx, RUNTIME};
