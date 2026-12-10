'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const templates = require('../control-center/scenario-templates');
const REAL = path.join(__dirname, '..', 'templates');

function sandbox() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-templates-'));
  const dir = path.join(root, 'templates');
  fs.mkdirSync(path.join(dir, 'demo', 'Demo.australia'), {recursive: true});
  fs.writeFileSync(path.join(dir, 'demo', 'Demo.australia', 'description.ext'), 'onLoadName = "Старое";\nbriefingName = "Старое";\n');
  fs.writeFileSync(path.join(dir, 'demo', 'Demo.australia', 'init.sqf'), 'diag_log "demo";\n');
  fs.writeFileSync(path.join(dir, 'demo', 'template.json'), JSON.stringify({id: 'demo', title: 'Демо', world: 'australia', mission: 'Demo.australia', builtIn: ['view']}));
  fs.cpSync(path.join(REAL, 'modules'), path.join(dir, 'modules'), {recursive: true});
  const missionsDir = path.join(root, 'missions');
  fs.mkdirSync(missionsDir);
  return {dir, missionsDir};
}

test('real templates are listed and point at existing missions', () => {
  const list = templates.list();
  const ids = list.map(t => t.id);
  assert.ok(ids.includes('southern-cross-front'));
  assert.ok(ids.includes('australia-civilwar-2035'));
  for (const t of list) assert.equal(t.available, true, t.id + ': ' + t.missionDir);
  assert.deepEqual(templates.modules(), templates.MODULES);
});

test('create copies the mission, renames it and adds modules with one init line', () => {
  const {dir, missionsDir} = sandbox();
  const r = templates.create({id: 'demo', folder: 'My_Op', title: 'Моя "операция"', modules: ['hcfix', 'ew']}, {dir, missionsDir});
  const target = path.join(missionsDir, 'My_Op.australia');
  assert.equal(r.path, target);
  const desc = fs.readFileSync(path.join(target, 'description.ext'), 'utf8');
  assert.match(desc, /onLoadName = "Моя ""операция""";/);
  assert.match(desc, /briefingName = "Моя ""операция""";/);
  const init = fs.readFileSync(path.join(target, 'init.sqf'), 'utf8');
  assert.match(init, /^\/\/ War Architect/);
  assert.match(init, /AW_cfg set \["modules", \["hcfix","ew"\]\];/);
  assert.match(init, /diag_log "demo";/);
  for (const f of ['aw_init.sqf', 'aw_hcfix.sqf', 'aw_ew.sqf']) assert.ok(fs.existsSync(path.join(target, 'aw', f)), f);
  assert.ok(!fs.existsSync(path.join(target, 'aw', 'aw_view.sqf')));
});

test('create refuses to overwrite, bad names, unknown and built-in modules', () => {
  const {dir, missionsDir} = sandbox();
  templates.create({id: 'demo', folder: 'Taken'}, {dir, missionsDir});
  assert.throws(() => templates.create({id: 'demo', folder: 'Taken'}, {dir, missionsDir}), /уже есть/);
  assert.throws(() => templates.create({id: 'demo', folder: '../x'}, {dir, missionsDir}), /латиница/);
  assert.throws(() => templates.create({id: 'demo', folder: 'Ok_1', modules: ['rm']}, {dir, missionsDir}), /Неизвестные/);
  assert.throws(() => templates.create({id: 'demo', folder: 'Ok_2', modules: ['view']}, {dir, missionsDir}), /уже есть своё/);
  assert.throws(() => templates.create({id: 'nope', folder: 'Ok_3'}, {dir, missionsDir}), /Нет такого/);
});

test('every SQF module is loaded by aw_init and has balanced brackets', () => {
  const init = fs.readFileSync(path.join(REAL, 'modules', 'aw_init.sqf'), 'utf8');
  for (const m of templates.MODULES) {
    // aw_init загружает также модули вне _order через общий цикл _asked.
    if (!init.includes('"' + m + '"')) assert.match(init, /_asked select \{ !\(_x in _order\) \}/);
    const code = fs.readFileSync(path.join(REAL, 'modules', 'aw_' + m + '.sqf'), 'utf8')
      .replace(/\/\/[^\n]*/g, '').replace(/"(?:[^"]|"")*"/g, '""');
    for (const [a, b] of [['{', '}'], ['[', ']'], ['(', ')']]) assert.equal(code.split(a).length, code.split(b).length, m + ' ' + a + b);
  }
});

test('every registered module exists on disk and has a title, a description and dependency lists', () => {
  const info = templates.moduleInfo();
  assert.deepEqual(info.map(m => m.id), templates.MODULES);
  for (const m of info) {
    assert.ok(fs.existsSync(path.join(REAL, 'modules', 'aw_' + m.id + '.sqf')), m.id + ': нет файла');
    assert.ok(typeof m.title === 'string' && m.title.trim().length >= 5, m.id + ': нет названия');
    assert.ok(typeof m.description === 'string' && m.description.trim().length >= 20 && !m.description.includes('\n'), m.id + ': нет описания одной строкой');
    assert.match(m.title + m.description, /[А-Яа-яЁё]/, m.id + ': название и описание — по-русски');
    assert.ok(Array.isArray(m.requires) && Array.isArray(m.uses), m.id + ': нет списков зависимостей');
  }
  // README lists every module, and built-in lists of templates name only real modules
  const readme = fs.readFileSync(path.join(REAL, 'README_RU.md'), 'utf8');
  for (const id of templates.MODULES) assert.match(readme, new RegExp('\\| `' + id + '` \\|'), id + ': нет строки в README_RU.md');
  for (const t of templates.list()) for (const b of t.builtIn || []) assert.ok(templates.MODULES.includes(b), t.id + ': builtIn ' + b);
});

test('a mission built with the new modules gets their files and settings stay in aw_init', () => {
  const {dir, missionsDir} = sandbox();
  const wanted = ['bridge', 'radio', 'fpv', 'weather', 'cleanup', 'repair'];
  const r = templates.create({id: 'demo', folder: 'New_Mods', modules: wanted}, {dir, missionsDir});
  for (const m of wanted) assert.ok(fs.existsSync(path.join(r.path, 'aw', 'aw_' + m + '.sqf')), m);
  const init = fs.readFileSync(path.join(REAL, 'modules', 'aw_init.sqf'), 'utf8');
  // every AW_cfg key a module reads has a default in aw_init
  for (const m of templates.MODULES) {
    const code = fs.readFileSync(path.join(REAL, 'modules', 'aw_' + m + '.sqf'), 'utf8');
    const defaults = m === 'airdefense' ? code : init; // переносимый модуль объявляет собственные настройки
    for (const [, key] of code.matchAll(/AW_cfg get "([A-Za-z]+)"/g)) assert.match(defaults, new RegExp('\\["' + key + '",'), m + ': нет умолчания для ' + key);
  }
});

test('airdefense автоматически получает таблицу airdata и загружает её до запуска', () => {
  const {dir, missionsDir} = sandbox();
  const r = templates.create({id: 'demo', folder: 'Air_Defense', modules: ['airdefense']}, {dir, missionsDir});
  assert.deepEqual(r.modules, ['airdata', 'airdefense']);
  for (const id of r.modules) assert.ok(fs.existsSync(path.join(r.path, 'aw', 'aw_' + id + '.sqf')));
  const init = fs.readFileSync(path.join(r.path, 'init.sqf'), 'utf8');
  assert.match(init, /\["airdata","airdefense"\]/);
});

test('Southern Cross Front template keeps the High Command and view fixes', () => {
  const m = path.join(REAL, 'southern-cross-front', 'SouthernCross_Front.australia');
  const net = fs.readFileSync(path.join(m, 'nf', 'net.sqf'), 'utf8');
  assert.match(net, /_playerSquad/);
  assert.match(net, /_l2 doFollow _l2;/);
  const perf = fs.readFileSync(path.join(m, 'nf', 'perf.sqf'), 'utf8');
  assert.match(perf, /findDisplay 312/);
  assert.match(fs.readFileSync(path.join(m, 'sx', 'naval.sqf'), 'utf8'), /SX_fnc_navScan = \{/);
});
