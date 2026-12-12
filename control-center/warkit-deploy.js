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

/* Папка → Buffer PBO миссии. */
function pbo(dir) {
  const files = listFiles(dir);
  const head = [], data = [];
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

/* Разобрать PBO миссии обратно (для проверки упаковки): [{name, size}] */
function entries(buf) {
  const out = [];
  let i = 0;
  for (;;) {
    const z = buf.indexOf(0, i);
    const name = buf.toString('utf8', i, z);
    const size = buf.readUInt32LE(z + 1 + 16);
    i = z + 21;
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

module.exports = {pbo, entries, deployFront, RUNTIME};
