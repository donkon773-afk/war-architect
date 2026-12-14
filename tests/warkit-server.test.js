'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const mods = require('../control-center/warkit-mods');
const deploy = require('../control-center/warkit-deploy');
const config = require('../control-center/dedicated-config');
const napf = require('../control-center/napf-scenario');

const assets = {
  mods: [
    {name: '@CBA_A3', path: 'D:\\Mods\\@CBA_A3', patches: ['cba_main'], requires: ['A3_Data_F']},
    {name: '@RHSUSAF', path: 'D:\\Mods\\@RHSUSAF', patches: ['rhsusf_main'], requires: ['cba_main', 'A3_Soft_F']},
    {name: '@RHSAFRF', path: 'D:\\Mods\\@RHSAFRF', patches: ['rhs_main'], requires: ['cba_main', 'some_missing_patch']},
    {name: '@Map', path: 'D:\\Mods\\@Map', patches: ['map_x'], requires: ['rhs_main']}
  ],
  assets: [
    {class: 'rhsusf_army_ocp_rifleman', kind: 'INFANTRY', faction: 'rhs_faction_usarmy_d', modPath: 'D:\\Mods\\@RHSUSAF'},
    {class: 'rhs_t72ba_tv', kind: 'TANK', faction: 'rhs_faction_tv', modPath: 'D:\\Mods\\@RHSAFRF'}
  ]
};

test('моды сценария: карта, армии, фракции и зависимости по цепочке', () => {
  const army = {id: 'a', name: 'США', infantry: ['rhsusf_army_ocp_rifleman'], vehicles: [], statics: [], faction: 'rhs_faction_usarmy_d'};
  const scen = {sides: [{role: 'WEST', name: 'Синие', armyId: 'a'}, {role: 'EAST', name: 'Красные', faction: ''}]};
  const r = mods.required(scen, {world: {id: 'X', label: 'Карта X', modPath: 'D:\\Mods\\@Map'}, armies: {get: id => army}, assets, extraClasses: ['rhs_t72ba_tv']});
  const names = r.mods.map(m => m.name);
  assert.deepStrictEqual(new Set(names), new Set(['@CBA_A3', '@RHSAFRF', '@Map', '@RHSUSAF']));
  assert.ok(names.indexOf('@CBA_A3') < names.indexOf('@RHSAFRF') && names.indexOf('@RHSAFRF') < names.indexOf('@Map'), 'зависимости раньше зависящих');
  assert.deepStrictEqual(r.missingPatches, ['some_missing_patch'], 'ванильные A3_ не считаются пропавшими');
  assert.ok(r.mods.find(m => m.name === '@Map').reasons[0].includes('Карта X'));
  assert.deepStrictEqual(mods.merge(['D:\\Mods\\@CBA_A3'], ['d:/mods/@cba_a3/', 'D:\\Mods\\@Map']), ['D:\\Mods\\@CBA_A3', 'D:\\Mods\\@Map']);
});

test('PBO миссии: все файлы на месте, в конце SHA-1', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'pbo-'));
  fs.mkdirSync(path.join(dir, 'nf'));
  fs.writeFileSync(path.join(dir, 'init.sqf'), 'hint "1";');
  fs.writeFileSync(path.join(dir, 'nf', 'a.sqf'), 'x = 1;');
  const buf = deploy.pbo(dir);
  assert.deepStrictEqual(deploy.entries(buf).map(e => e.name), ['init.sqf', 'nf\\a.sqf']);
  assert.strictEqual(buf[buf.length - 21], 0);
  const body = buf.subarray(0, buf.length - 21);
  assert.deepStrictEqual(buf.subarray(buf.length - 20), require('node:crypto').createHash('sha1').update(body).digest());
});

test('сценарий «Фронта» сам ставится в MPMissions сервера', () => {
  const world = {id: 'Altis', world: 'Altis', label: 'Алтис', size: 30720, locations: [
    {name: 'Пиргос', position: [16780, 12600], type: 'NameCity'}, {name: 'Кавала', position: [3560, 13030], type: 'NameCityCapital'},
    {name: 'Атира', position: [14000, 18800], type: 'NameCity'}, {name: 'София', position: [25700, 21300], type: 'NameCity'}]};
  const game = fs.mkdtempSync(path.join(os.tmpdir(), 'arma-'));
  const runtime = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-'));
  const s = {...napf.blank(world, 2), folder: 'AW_Deploy'};
  const r1 = deploy.deployFront(s, {gameDir: game, worlds: [world], runtimeDir: runtime});
  assert.strictEqual(r1.template, 'AW_Deploy.Altis');
  assert.ok(fs.existsSync(path.join(game, 'MPMissions', 'AW_Deploy.Altis.pbo')));
  const names = deploy.entries(fs.readFileSync(r1.pbo)).map(e => e.name);
  assert.ok(names.includes('aw_scenario.sqf') && names.includes('mission.sqm') && names.includes('nf\\front.sqf'));
  // повторный запуск пересобирает (своя временная папка), а не падает «папка уже есть»
  assert.doesNotThrow(() => deploy.deployFront(s, {gameDir: game, worlds: [world], runtimeDir: runtime}));
});

test('сервер с вашей игрой: те же моды, автоподключение, admins[] для #login без пароля', () => {
  const plan = config.buildLaunchPlan({clientLaunch: true, clientDelay: 10, password: 'pw', port: 2402, adminUids: '76561198000000001\nbad\n76561198000000002', hcCount: 1, hcWaitServer: 30, hcDelay: 20},
    {gameDir: 'C:\\Arma 3', runDir: 'C:\\run', mission: 'AW_X.Altis', mods: ['D:\\Mods\\@CBA_A3', 'D:\\Mods\\@RHS']});
  assert.ok(plan.game, 'игра в плане');
  assert.match(plan.game.exe, /arma3_x64\.exe$/);
  assert.ok(plan.game.args.includes('-connect=127.0.0.1') && plan.game.args.includes('-port=2402') && plan.game.args.includes('-password=pw'));
  assert.ok(plan.game.args.includes('-mod=D:\\Mods\\@CBA_A3;D:\\Mods\\@RHS'));
  assert.strictEqual(plan.game.delaySeconds, 50, 'после первого HC');
  assert.deepStrictEqual(plan.game.env, {SteamAppId: '107410', SteamGameId: '107410'}, 'игра идёт как Arma 3, иначе Steam не даёт билет и сервер выкидывает игрока');
  assert.deepStrictEqual(plan.env, {SteamAppId: '233780', SteamGameId: '233780'}, 'сервер и HC — как Arma 3 Server');
  const cfg = plan.files[0].text;
  assert.match(cfg, /admins\[\] = \{"76561198000000001", "76561198000000002"\};/);
  assert.ok(config.describePlan(plan).some(c => c.name === 'game' && c.command.includes('-password=***')));
  assert.strictEqual(config.buildLaunchPlan({clientLaunch: false}, {gameDir: 'C:\\A', runDir: 'C:\\r'}).game, null);
});

test('PBO аддона: запись свойств с prefix, $PBOPREFIX$ в архив не попадает', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wk-addon-'));
  fs.writeFileSync(path.join(dir, 'config.cpp'), 'class CfgPatches {};');
  fs.writeFileSync(path.join(dir, '$PBOPREFIX$'), 'x\\awx\\addons\\awx_core');
  const e = deploy.entries(deploy.pbo(dir, {prefix: 'x\\awx\\addons\\awx_core'}));
  assert.strictEqual(e.props.prefix, 'x\\awx\\addons\\awx_core');
  assert.deepStrictEqual(e.map(f => f.name), ['config.cpp']);
  const m = deploy.entries(deploy.pbo(dir));
  assert.deepStrictEqual(m.props, {});
  assert.strictEqual(m.length, 2);
});

test('сценарий Antistasi сам ставится: миссия в MPMissions, аддон @WarArchitect_AWX в папку игры', () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'wk-awx-'));
  const gameDir = path.join(tmp, 'game'), runtimeDir = path.join(tmp, 'rt');
  const build = (s, out) => {
    const name = `WA_AWX_${s.id}.${s.worldId}`;
    fs.mkdirSync(path.join(out, name), {recursive: true});
    fs.writeFileSync(path.join(out, name, 'mission.sqm'), 'version=54;');
    return {output: path.join(out, name), name, world: s.worldId, title: s.title};
  };
  const root = path.join(__dirname, '..');
  const r = deploy.deployAwx({id: 'test01', worldId: 'Altis', title: 'Т'}, {gameDir, runtimeDir, build,
    addonSource: path.join(root, 'awx', 'addons', 'awx_core'), modCpp: path.join(root, 'awx', 'mod.cpp')});
  assert.strictEqual(r.template, 'WA_AWX_test01.Altis');
  assert.ok(fs.existsSync(path.join(gameDir, 'MPMissions', 'WA_AWX_test01.Altis.pbo')));
  assert.ok(r.mod && fs.existsSync(r.mod.pbo));
  assert.ok(fs.existsSync(path.join(gameDir, '@WarArchitect_AWX', 'mod.cpp')));
  assert.strictEqual(deploy.entries(fs.readFileSync(r.mod.pbo)).props.prefix, r.mod.prefix);
  assert.throws(() => deploy.deployAwx({id: 'x'}, {build}), /папка игры/);
});

test('вкладка «Сервер» видит сценарии Antistasi с префиксом awx:', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wk-awxstore-'));
  fs.writeFileSync(path.join(dir, 'abcd1.json'), JSON.stringify({id: 'abcd1', title: 'Остров', worldId: 'Altis', zones: [], savedAt: '2026-12-01'}));
  const old = process.env.AWX_STORE_DIR;
  process.env.AWX_STORE_DIR = dir;
  try {
    const ws = require('../control-center/warkit-server');
    const s = ws.scenarios().find(x => x.mode === 'awx');
    assert.deepStrictEqual(s, {id: 'awx:abcd1', title: 'Antistasi: Остров', world: 'Altis', mode: 'awx'});
    const p = ws.plan({scenario: 'awx:abcd1'}, {gameDir: path.join(dir, 'game')});
    assert.strictEqual(p.scenario.id, 'awx:abcd1');
    assert.ok(/^WA_AWX_abcd1\./.test(p.template));
    assert.ok(p.required.some(m => m.name === '@WarArchitect_AWX'));
  } finally { if (old === undefined) delete process.env.AWX_STORE_DIR; else process.env.AWX_STORE_DIR = old; }
});
