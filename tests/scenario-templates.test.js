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
    assert.match(init, new RegExp('"' + m + '"'));
    const code = fs.readFileSync(path.join(REAL, 'modules', 'aw_' + m + '.sqf'), 'utf8')
      .replace(/\/\/[^\n]*/g, '').replace(/"(?:[^"]|"")*"/g, '""');
    for (const [a, b] of [['{', '}'], ['[', ']'], ['(', ')']]) assert.equal(code.split(a).length, code.split(b).length, m + ' ' + a + b);
  }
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
