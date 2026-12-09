'use strict';
// Antistasi Architect (AWX), control-center side: templates from the installed
// A3U, scenario model, store, mission generator and API.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const tpl = require('../control-center/awx-template');
const model = require('../control-center/awx-scenario');
const builder = require('../tools/build-awx-mission');
const rap = require('../control-center/awx-rap');

let installed = true;
try { tpl.a3uDir(); } catch { installed = false; }
const needA3U = installed ? {} : { skip: 'Antistasi Ultimate не установлен на этом ПК' };
const tmp = prefix => fs.mkdtempSync(path.join(os.tmpdir(), prefix));

test('every A3U world template loads, binarized mission.sqm included, with zones and invader ownership', needA3U, () => {
  const worlds = tpl.worlds();
  assert.ok(worlds.length >= 60);
  let binarized = 0;
  for (const w of worlds) {
    const t = tpl.template(w.worldId);
    assert.ok(t.zones.length > 0, w.worldId + ' has zones');
    const maps = tpl.mapsPbo(w).pbo;  // A3U maps.pbo or the A3UE port the template comes from
    const e = maps.entries.find(x => x.name.toLowerCase() === (w.missionClass + '\\mission.sqm').toLowerCase());
    if (rap.isRap(require('../control-center/awx-pbo').content(maps, e))) binarized++;
  }
  assert.ok(binarized > 0, 'binarized templates are covered');
  const altis = tpl.template('Altis');
  assert.equal(altis.zones.find(z => z.marker === 'airport_2').owner, 'invaders');
  assert.equal(altis.zones.find(z => z.marker === 'outpost_1').owner, 'occupants');
  assert.ok(altis.hq);
});

test('scenario defaults validate for every world; validation rejects bad input with a readable message', needA3U, () => {
  for (const w of tpl.worlds()) assert.doesNotThrow(() => model.defaults(w.worldId), w.worldId);
  const d = model.defaults('Altis');
  assert.throws(() => model.validate({ ...d, playerSide: 'invaders', playerFaction: { slots: 4, baseMarker: 'outpost_1' } }), /База игрока/);
  assert.throws(() => model.validate({ ...d, start: { ...d.start, factions: { ...d.start.factions, occ: 'Vanilla_FIA' } } }), /Фракция \(occ\)/);
  assert.throws(() => model.validate({ ...d, start: { ...d.start, params: { initialHr: 7 } } }), /initialHr/);
  assert.throws(() => model.validate({ ...d, doctrine: { occupants: { attackCost: 1 } } }), /attackCost/);
  assert.throws(() => model.validate({ ...d, zones: [...d.zones, { marker: 'bad name', position: [1, 1], owner: 'rebels' }] }), /имя новой зоны/);
  assert.throws(() => model.validate({ ...d, conditions: { outcomes: [{ type: 'controlZones', side: 'rebels', result: 'win' }] } }), /типы зон/);
  const ok = model.validate({ ...d, start: { ...d.start, params: { initialHr: 16 } }, conditions: { outcomes: [{ type: 'warTier', atLeast: 5, result: 'win' }] } });
  assert.equal(ok.start.params.initialHr, 16);
  assert.equal(ok.conditions.outcomes[0].id, 'o0');
});

test('store keeps revisions and refuses a stale save', needA3U, () => {
  const dir = tmp('awx-store-');
  process.env.AWX_STORE_DIR = dir;
  try {
    const store = require('../control-center/awx-store');
    const d = model.defaults('Malden');
    const a = store.save(d, 0);
    assert.equal(a.revision, 1);
    assert.equal(store.save({ ...a, title: 'Второй' }, 1).revision, 2);
    assert.throws(() => store.save({ ...a, title: 'Устаревший' }, 1), /изменён в другом окне/);
    assert.equal(store.list()[0].title, 'Второй');
    assert.throws(() => store.remove(a.id, 1), /изменён/);
    store.remove(a.id, 2);
    assert.equal(store.list().length, 0);
  } finally { delete process.env.AWX_STORE_DIR; fs.rmSync(dir, { recursive: true, force: true }); }
});

function configBlock(ext) {
  const i = ext.indexOf('class CfgWarArchitectAWX');
  let depth = 0;
  for (let j = ext.indexOf('{', i); j < ext.length; j++) { if (ext[j] === '{') depth++; if (ext[j] === '}') { depth--; if (depth === 0) return ext.slice(i, ext.indexOf(';', j) + 1); } }
  throw Error('unbalanced');
}

test('generator writes the AWX contract, prelude and playable slots; mission.sqm stays balanced', needA3U, () => {
  const out = tmp('awx-build-');
  try {
    const d = model.defaults('Altis');
    d.zones.find(z => z.marker === 'outpost_1').enabled = false;
    d.zones.push({ marker: 'outpost_awx_1', position: [12000, 15000], size: [80, 80], owner: 'rebels', garrison: 'none' });
    const occ = { ...d, playerSide: 'occupants', playerFaction: { slots: 3, baseMarker: d.playerFaction.baseMarker }, doctrine: { occupants: { maxWaves: 2, allowedTargets: ['airport'] }, invaders: {} }, conditions: { outcomes: [{ type: 'rebelsEliminated', result: 'win' }] } };
    const r = builder.build(occ, out);
    assert.match(r.name, /^WA_AWX_[a-z0-9]+\.Altis$/);
    const ext = fs.readFileSync(path.join(r.output, 'description.ext'), 'utf8');
    assert.match(ext, /#include "\\x\\A3A\\addons\\maps\\MissionDescription\\master\.hpp"/);
    assert.match(ext, /class AWX_Win/); assert.match(ext, /class AWX_Lose/);
    const cfg = configBlock(ext);
    assert.match(cfg, /playerSide = "occupants";/);
    assert.match(cfg, /removedMarkers\[\] = \{"outpost_1"\};/);
    assert.match(cfg, /marker = "outpost_awx_1";[\s\S]*?created = 1;/);
    assert.match(cfg, /class Occupants \{\s*maxWaves = 2;\s*allowedTargets\[\] = \{"airport"\};/);
    assert.match(cfg, /class RebelAI \{\s*enabled = 1;/);
    assert.match(cfg, /factions\[\] = \{"[^"]+","[^"]+","[^"]+","[^"]+","[^"]+"\};/);
    for (const line of cfg.split(/\r?\n/).map(l => l.trim()).filter(Boolean)) assert.ok(/[;{]$/.test(line) || /^};$/.test(line), 'config line: ' + line);
    assert.equal(fs.readFileSync(path.join(r.output, 'initServer.sqf'), 'utf8'), 'if (!isNil "AWX_fnc_prelude") then { call AWX_fnc_prelude; };\r\ncall A3A_fnc_initServer;\r\n');
    const sqm = fs.readFileSync(path.join(r.output, 'mission.sqm'), 'utf8');
    assert.equal((sqm.match(/name="awx_p_\d+"/g) || []).length, 3);
    assert.equal((sqm.match(/\{/g) || []).length, (sqm.match(/\}/g) || []).length);
    assert.ok(fs.existsSync(path.join(r.output, 'navGrid.sqf')), 'template files copied');
    const rebels = builder.build(d, out);
    assert.equal((fs.readFileSync(path.join(rebels.output, 'mission.sqm'), 'utf8').match(/awx_p_/g) || []).length, 0, 'no extra slots in the classic variant');
    const st = model.defaults('Stratis');
    const inv = st.zones.find(z => z.owner === 'invaders') || st.zones[0];
    inv.owner = 'invaders';
    const b = builder.build({ ...st, playerSide: 'invaders', playerFaction: { slots: 2, baseMarker: inv.marker } }, out);
    const bin = fs.readFileSync(path.join(b.output, 'mission.sqm'), 'utf8');
    assert.equal((bin.match(/name="awx_p_\d+"/g) || []).length, 2, 'slots added to a binarized template');
  } finally { fs.rmSync(out, { recursive: true, force: true }); }
});

test('API answers catalog, defaults and validation; launch path refuses without the addon source', needA3U, async () => {
  const api = require('../control-center/awx-api');
  const call = (method, route, body) => api.handle({ method }, new URL('http://127.0.0.1/api/awx/' + route), async () => body || {});
  const cat = await call('GET', 'catalog');
  assert.ok(cat.worlds.length > 60 && cat.params.length >= 130 && cat.factions.Occ.length > 10);
  const d = await call('POST', 'defaults', { world: 'Malden' });
  assert.equal(d.worldId, 'Malden');
  await assert.rejects(call('POST', 'validate', { scenario: { ...d, playerSide: 'pirates' } }), /Сторона игрока/);
  await assert.rejects(call('GET', 'nope'), /Не найдено/);
});

test('editor page and routes are wired behind the panel session', () => {
  const server = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'server.js'), 'utf8');
  const session = server.indexOf('x-nero-session');
  assert.ok(server.indexOf("url.pathname.startsWith('/api/awx/')") > session, '/api/awx after the session check');
  assert.ok(server.includes("url.pathname==='/antistasi-awx'") && server.includes("url.pathname==='/awx.js'"));
  const html = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.html'), 'utf8');
  assert.ok(html.includes('const SESSION="__SESSION_TOKEN__"') && html.includes('<script src="/awx.js">') && html.includes('<!-- military-ui:start -->'));
  const index = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'index.html'), 'utf8');
  assert.ok(index.includes("src=\\x27/antistasi-awx?embedded=1\\x27\">Конструктор сценария (AWX)"), 'Antistasi tab opens the AWX editor');
  assert.ok(index.includes("by('antistasiFrame').src='/antistasi-awx?embedded=1';"), 'the AWX editor is the default page of the tab');
  for (const id of ['awxModStatus', 'awxModBuild', 'antistasiOpenAwx', 'antistasiOpenPlan']) assert.ok(index.includes(`id="${id}"`), id);
  assert.ok(index.includes("awxCall('mod-status')") && index.includes("awxCall('build-mod',true)"));
});

test('mod status: version, function counts per category, build and Arma copy', async () => {
  const launch = require('../control-center/awx-launch');
  const s = launch.modStatus();
  assert.equal(s.source, true);
  assert.equal(s.name, '@WarArchitect_AWX');
  assert.equal(s.version, '0.4.0');
  const dir = sub => fs.readdirSync(path.join(__dirname, '..', 'awx', 'addons', 'awx_core', 'functions', sub)).filter(f => f.endsWith('.sqf')).length;
  assert.deepEqual([s.counts.overrides, s.counts.strategic, s.counts.build, s.counts.missions, s.counts.command], [dir('overrides'), dir('strategic'), dir('build'), dir('missions'), dir('command')]);
  assert.ok(s.counts.core >= 30 && s.counts.build >= 40);
  assert.equal(typeof s.upToDate, 'boolean');
  if (s.built) assert.match(s.built.sha256, /^[a-f0-9]{64}$/);
  const api = require('../control-center/awx-api');
  assert.deepEqual(Object.keys(await api.handle({ method: 'GET' }, new URL('http://127.0.0.1/api/awx/mod-status'), async () => ({}))).sort(), Object.keys(s).sort());
  await assert.rejects(api.handle({ method: 'POST' }, new URL('http://127.0.0.1/api/awx/build-mod'), async () => ({}), { job: { status: 'running' } }), /Уже идёт подготовка или запуск/);
});

// ---- strategic weapons and neural air defence (doc §5b) -------------------
test('strategic defaults: air defence on, strikes and artillery off; validation messages are Russian', needA3U, () => {
  const d = model.defaults('Altis');
  for (const side of ['occupants', 'invaders']) {
    const s = d.strategic[side];
    assert.equal(s.airDefense, true);
    assert.deepEqual([s.tu95, s.missiles, s.ballistic, s.artillery], [false, false, false, false]);
    assert.equal(s.visualRange, 4000); assert.equal(s.radarLink, 3000);
    assert.ok(s.tu95Classes.length && s.missileLaunchers.length && s.ballisticLaunchers.length);
  }
  assert.ok(d.strategic.invaders.tu95Classes.includes('RHS_TU95MS_vvs_dubna'), 'campaign Tu-95 (RHS) for invaders');
  assert.ok(d.strategic.occupants.missileLaunchers.includes('B_FP5_Launcher_F'), 'campaign FP-5 for occupants');
  assert.equal(d.strategic.playerStrikes, false);
  // an old scenario without the section gets the same defaults
  const { strategic, ...old } = d;
  assert.deepEqual(model.validate(old).strategic, d.strategic);
  const set = (side, patch, extra = {}) => ({ ...d, ...extra, strategic: { ...d.strategic, [side]: { ...d.strategic[side], ...patch } } });
  assert.throws(() => model.validate(set('invaders', { visualRange: 50 })), /visualRange: от 500 до 10000 \(сейчас: 50\)/);
  assert.throws(() => model.validate(set('invaders', { tu95: true, tu95Classes: [] })), /Ту-95 включены, но список классов tu95Classes пуст/);
  assert.throws(() => model.validate(set('occupants', { missileLaunchers: ['bad class'] })), /missileLaunchers: список до 20 имён классов/);
  assert.throws(() => model.validate(set('occupants', { ballistic: true, targets: [] })), /не выбрана ни одна цель/);
  assert.throws(() => model.validate(set('occupants', { targets: ['moon'] })), /цели ударов/);
  assert.throws(() => model.validate({ ...d, strategic: { ...d.strategic, playerStrikes: true } }), /только в варианте «игрок за сторону»/);
  const base = d.playerFaction.baseMarker;
  const occ = { ...d, playerSide: 'occupants', playerFaction: { slots: 2, baseMarker: base } };
  assert.throws(() => model.validate({ ...occ, strategic: { ...d.strategic, playerStrikes: true } }), /хотя бы один вид удара/);
  const ok = model.validate({ ...occ, strategic: { ...d.strategic, playerStrikes: true, occupants: { ...d.strategic.occupants, missiles: true } } });
  assert.equal(ok.strategic.playerStrikes, true);
  assert.equal(ok.strategic.occupants.missiles, true);
});

test('generator writes class Strategic: flags, limits, class lists and the campaign radar classes', needA3U, () => {
  const d = model.defaults('Altis');
  const t = tpl.template('Altis');
  const plain = configBlock(builder.descriptionExt(d, t));
  const strat = plain.slice(plain.indexOf('class Strategic {'));
  assert.match(strat, /playerStrikes = 0;/);
  assert.match(strat, /interceptNative = 1;/);
  assert.match(strat, /radarClasses\[\] = \{[^}]*"B_Radar_System_01_F"[^}]*"O_Radar_System_02_F"/);
  assert.ok((strat.match(/radarClasses\[\] = \{([^}]*)\}/)[1].split(',').length) >= 8, 'radar class list');
  assert.match(strat, /class Occupants \{\s*airDefense = 1;\s*tu95 = 0;\s*missiles = 0;\s*ballistic = 0;\s*artillery = 0;/);
  assert.match(strat, /class Invaders \{[\s\S]*?radarLink = 3000;[\s\S]*?visualRange = 4000;[\s\S]*?tu95Classes\[\] = \{"RHS_TU95MS_vvs_dubna"/);
  const occ = { ...d, playerSide: 'occupants', playerFaction: { slots: 2, baseMarker: d.playerFaction.baseMarker },
    strategic: { ...d.strategic, playerStrikes: true, extraRadarClasses: ['my_radar_F'],
      occupants: { ...d.strategic.occupants, tu95: true, tu95PerHour: 4, ballistic: true, artillery: true, artilleryReplaceSupport: false },
      invaders: { ...d.strategic.invaders, airDefense: false } } };
  const cfg = configBlock(builder.descriptionExt(model.validate(occ), t));
  const s2 = cfg.slice(cfg.indexOf('class Strategic {'));
  assert.match(s2, /playerStrikes = 1;/);
  assert.match(s2, /"my_radar_F"/);
  assert.match(s2, /class Occupants \{\s*airDefense = 1;\s*tu95 = 1;\s*missiles = 0;\s*ballistic = 1;\s*artillery = 1;\s*artilleryReplaceSupport = 0;/);
  assert.match(s2, /tu95PerHour = 4;/);
  assert.match(s2, /class Invaders \{\s*airDefense = 0;/);
  assert.match(s2, /targets\[\] = \{"hq","airport","milbase","factory","artillery"\};/);
  for (const line of cfg.split(/\r?\n/).map(l => l.trim()).filter(Boolean)) assert.ok(/[;{]$/.test(line) || /^};$/.test(line), 'config line: ' + line);
});

test('AWX modline: strategic asset mods only when enabled; @NeroAI_Flight kept; missing mod fails in Russian', () => {
  const launch = require('../control-center/awx-launch');
  const dir = tmp('awx-mods-');
  try {
    const mk = name => { const p = path.join(dir, name); fs.mkdirSync(p); return p; };
    const rhs = mk('@RHSAFRF'), fp5 = mk('@FP-5 -Flamingo-'), flight = mk('@NeroAI_Flight'), pook = mk('1595678775');
    const index = {
      file: path.join(dir, 'mod-assets.json'),
      classes: new Map([['rhs_tu95ms_vvs_dubna', rhs], ['rhs_9k79', rhs], ['b_fp5_launcher_f', fp5], ['pook_tu95_blufor', pook]]),
      aliases: new Map([[path.win32.normalize(path.join(dir, '@Pook Soviet Air Force Pack')).toLowerCase(), pook]]),
    };
    const settings = { armaRoot: 'C:\\Arma 3', mods: [rhs, path.join(dir, '@NeroAI_Antistasi'), flight] };
    const strategic = model.strategicDefaults();
    const scenario = { strategic };
    const plain = launch.modline(settings, scenario, index);
    assert.deepEqual(plain, [rhs, flight, path.win32.join('C:\\Arma 3', '@WarArchitect_AWX')], 'no strategic feature: only the A3U modline minus NeroAI_Antistasi plus AWX');
    assert.deepEqual(launch.modline(settings, undefined, index), plain, 'no scenario: unchanged behaviour');
    strategic.invaders.tu95 = true; strategic.invaders.ballistic = true;
    assert.deepEqual(launch.strategicMods(scenario, settings.mods, index).add, [], 'RHS already loaded: nothing added');
    assert.deepEqual(launch.strategicMods(scenario, settings.mods, index).chosen.map(c => c.class), ['RHS_TU95MS_vvs_dubna', 'rhs_9k79']);
    strategic.occupants.missiles = true; strategic.occupants.tu95 = true;
    const withMods = launch.modline(settings, scenario, index);
    assert.ok(withMods.includes(fp5), 'FP-5 mod added for occupant cruise missiles');
    assert.ok(withMods.includes(pook), 'Pook Tu-95 mod added for occupant Tu-95');
    assert.ok(withMods.includes(flight), '@NeroAI_Flight stays in the modline');
    assert.equal(withMods.at(-1), path.win32.join('C:\\Arma 3', '@WarArchitect_AWX'));
    strategic.invaders.missiles = true;
    const pick = idx => launch.strategicMods(scenario, settings.mods, idx).chosen.find(c => c.side === 'invaders' && c.feature === 'missiles');
    if (fs.existsSync(launch.NERO_STRATEGIC)) {
      assert.equal(pick(index).class, 'NeroOP_FP5_Launcher_E', 'campaign East FP-5 needs @NeroAI_Strategic');
      assert.ok(launch.modline(settings, scenario, index).includes(launch.NERO_STRATEGIC), '@NeroAI_Strategic added only for that class');
    }
    const noFp5 = { ...index, classes: new Map([...index.classes].filter(([k]) => k !== 'b_fp5_launcher_f')) };
    const s0 = structuredClone(strategic); s0.occupants.missiles = false;
    assert.equal(launch.strategicMods({ strategic: s0 }, settings.mods, noFp5).chosen.find(c => c.side === 'invaders' && c.feature === 'missiles').class, 'B_Ship_MRLS_01_F', 'vanilla VLS when FP-5 is not installed');
    strategic.occupants.ballisticLaunchers = ['nope_launcher'];
    strategic.occupants.ballistic = true;
    assert.throws(() => launch.strategicMods(scenario, settings.mods, index), e => e.statusCode === 409 && /баллистические ракеты» \(оккупанты\) нужен хотя бы один из классов nope_launcher/.test(e.message));
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('editor has the strategic pane wired to the model', () => {
  const html = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.html'), 'utf8');
  const js = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.js'), 'utf8');
  assert.ok(html.includes('data-pane="strategic"') && html.includes('id="pane-strategic"') && html.includes('Стратегическое оружие и ПВО'));
  for (const id of ['stPlayerStrikes', 'stIntercept', 'stRadius', 'stTick', 'stDelay', 'stRadars', 'stOcc', 'stInv']) {
    assert.ok(html.includes(`id="${id}"`), id);
    assert.ok(js.includes(`$('${id}')`) || js.includes(`'${id}'`), 'awx.js uses ' + id);
  }
  for (const id of ['docOcc', 'docInv', 'outcomes', 'baseMarker', 'raTick', 'saveScenario', 'launchScenario']) assert.ok(html.includes(`id="${id}"`), 'existing id kept: ' + id);
  for (const field of [...Object.keys(model.STRATEGIC_FLAGS), ...model.STRATEGIC_LISTS]) assert.ok(js.includes(`'${field}'`), 'awx.js edits ' + field);
  for (const field of Object.keys(model.STRATEGIC_NUMBERS)) assert.ok(js.includes(field + ':') || js.includes(`'${field}'`), 'awx.js labels ' + field);
  const api = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx-api.js'), 'utf8');
  assert.match(api, /strategicFields: model\.STRATEGIC_NUMBERS/);
});

test('base building: defaults, validation and class Build only for the player-as-faction variant', needA3U, () => {
  const d = model.defaults('Altis');
  assert.equal(d.build.enabled, true);
  assert.equal(d.build.pool, 'defence');
  assert.deepEqual(Object.keys(d.build.types), ['fob', 'barracks', 'lightDepot', 'heavyDepot', 'hangar', 'helipad', 'radar', 'airDefense', 'observation', 'checkpoint']);
  assert.equal(model.BUILD_TYPES.hangar[1], 'airport', 'aviation only at airfields');
  assert.equal(model.BUILD_TYPES.helipad[1], 'field', 'helipad anywhere');
  const t = tpl.template('Altis');
  const reb = configBlock(builder.descriptionExt(model.validate(d), t));
  assert.match(reb.slice(reb.indexOf('class Build {')), /^class Build \{\s*enabled = 0;\s*\};/, 'rebels: class Build disabled');
  const occ = model.validate({ ...d, playerSide: 'occupants', playerFaction: { slots: 2, baseMarker: d.playerFaction.baseMarker },
    build: { ...d.build, pool: 'attack', dropMax: 3, types: { ...d.build.types, hangar: { enabled: false, cost: 900, time: 90, limit: 1 } } } });
  const cfg = configBlock(builder.descriptionExt(occ, t));
  const b = cfg.slice(cfg.indexOf('class Build {'));
  assert.match(b, /enabled = 1;\s*pool = "attack";\s*zoneBuild = 1;\s*capture = 1;\s*drops = 1;\s*persist = 1;/);
  assert.match(b, /dropMax = 3;/);
  assert.match(b, /class Types \{[\s\S]*class hangar \{\s*enabled = 0;\s*cost = 900;\s*time = 90;\s*limit = 1;\s*\};/);
  assert.match(b, /class checkpoint \{\s*enabled = 1;\s*cost = 150;\s*time = 30;\s*limit = 6;/);
  for (const line of cfg.split(/\r?\n/).map(l => l.trim()).filter(Boolean)) assert.ok(/[;{]$/.test(line) || /^};$/.test(line), 'config line: ' + line);
  const bad = (patch, re) => assert.throws(() => model.validate({ ...d, build: { ...d.build, ...patch } }), e => re.test(e.message));
  bad({ pool: 'money' }, /Строительство: пул ресурсов/);
  bad({ dropMax: 99 }, /Строительство: dropMax: целое от 1 до 10 \(сейчас: 99\)/);
  bad({ types: { ...d.build.types, bunker: {} } }, /неизвестная постройка bunker/);
  bad({ types: { ...d.build.types, fob: { cost: -1 } } }, /Передовая база \(ПБ\): стоимость/);
  assert.deepEqual(model.validate({ ...d, build: undefined }).build, model.buildDefaults(), 'old scenarios get the defaults');
});

test('editor has the base building pane wired to the model; addon declares class Build', () => {
  const html = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.html'), 'utf8');
  const js = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.js'), 'utf8');
  assert.ok(html.includes('data-pane="build"') && html.includes('id="pane-build"') && html.includes('Строительство базы'));
  for (const id of ['bdNote', 'bdFlags', 'bdPool', 'bdNumbers', 'bdTypes']) { assert.ok(html.includes(`id="${id}"`), id); assert.ok(js.includes(`$('${id}')`), 'awx.js uses ' + id); }
  for (const field of [...Object.keys(model.BUILD_FLAGS), ...Object.keys(model.BUILD_NUMBERS)]) assert.ok(js.includes(field + ':'), 'awx.js labels ' + field);
  assert.match(js, /renderBuild\(\); renderCommand\(\); fitView\(\)/);
  const cpp = fs.readFileSync(path.join(__dirname, '..', 'awx', 'addons', 'awx_core', 'config.cpp'), 'utf8');
  assert.match(cpp, /class Build \{\s*file = "\\x\\wa_awx\\addons\\awx_core\\functions\\build";/);
  const dir = path.join(__dirname, '..', 'awx', 'addons', 'awx_core', 'functions', 'build');
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.sqf'))) assert.ok(cpp.includes(`class ${f.slice(3, -4)} {};`), 'declared: ' + f);
  const fn = name => fs.readFileSync(path.join(dir, `fn_${name}.sqf`), 'utf8');
  assert.match(fn('buildRequest'), /A3A_fnc_addEnemyResources/);
  assert.match(fn('captureRequest'), /A3A_fnc_markerChange/);
  assert.match(fn('buildSpawn'), /A3A_fnc_createVehicleCrew/);
  assert.match(fs.readFileSync(path.join(dir, '..', 'fn_serverStart.sqf'), 'utf8'), /call AWX_fnc_buildInit;/);
});
test('A3UE map ports: Australia and other ports are templates; catalog has real sizes and 8K flags; terrain lookup ignores case', needA3U, async () => {
  const ports = tpl.worlds().filter(w => w.source.mod);
  const australia = tpl.worlds().find(w => w.worldId.toLowerCase() === 'australia');
  if (!australia) return; // the port is not installed on this machine
  assert.match(australia.source.label, /\[A3UE\] Australia/);
  assert.ok(ports.length >= 1);
  const t = tpl.template('Australia');
  assert.equal(t.port, '[A3UE] Australia');
  assert.ok(t.zones.length > 50, 'zones from the port mission.sqm');
  const v = model.validate(model.defaults('australia'));
  const dir = tmp('awx-au-');
  try {
    const built = builder.build({ ...v, id: 'autest01', revision: 1 }, dir);
    assert.ok(fs.readdirSync(built.output).some(f => /navgrid/i.test(f)), 'navGrid copied from the port');
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
  const launch = require('../control-center/awx-launch');
  const mods = launch.modline({ armaRoot: 'C:\\Arma 3', mods: [] }, v).map(m => path.basename(m));
  assert.ok(mods.includes('@[A3UE] Australia'), 'port mod added to the launch');
  assert.equal(launch.modline({ armaRoot: 'C:\\Arma 3', mods: [australia.source.mod] }, v).filter(m => m === australia.source.mod).length, 1, 'no duplicate');
  const cat = await require('../control-center/awx-api').handle({ method: 'GET' }, new URL('http://127.0.0.1/api/awx/catalog'), async () => ({}));
  const row = cat.worlds.find(w => w.worldId === australia.worldId);
  assert.equal(row.port, '[A3UE] Australia');
  assert.ok(row.size > 30000, 'real terrain size for the map image');
  assert.ok(!('source' in row), 'no local paths in the catalog');
  const design = require('../control-center/scenario-design');
  assert.equal(design.world('takistan').id, design.world('Takistan').id, 'A3U name resolves the terrain');
  const js = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.js'), 'utf8');
  assert.match(js, /worldSize = w && w\.size > 0 \? w\.size :/, 'the image covers the real terrain size');
  assert.match(js, /\$\('newWorld'\)\.onchange = \(\) => \$\('newScenario'\)\.onclick\(\);/, 'choosing a map opens it');
});
test('editor keeps an unsaved draft in browser storage and offers it back after a reload', () => {
  const js = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'awx.js'), 'utf8');
  assert.match(js, /const DRAFT_KEY = 'wa-awx-draft-v1';/);
  assert.match(js, /function mark\(\) \{ dirty = true; [^}]*keepDraft\(\); \}/, 'every change refreshes the draft');
  assert.match(js, /dropDraft\(\); load\(saved\);/, 'a successful save clears the draft');
  assert.match(js, /Найден несохранённый черновик/, 'the draft is offered back on open');
  assert.match(js, /beforeunload[\s\S]{0,120}localStorage\.setItem\(DRAFT_KEY/, 'written synchronously when the page unloads');
  assert.ok((js.match(/try \{[^}]*localStorage/g) || []).length >= 3, 'storage access is guarded');
});
test('officer missions and three-tier command: defaults, validation, class Missions / ThreeTier / CfgJevLuna', needA3U, () => {
  const d = model.defaults('Altis');
  assert.equal(d.missions.enabled, true);
  assert.deepEqual(Object.keys(d.missions.types), ['capture', 'recon', 'hunt', 'delivery']);
  assert.equal(d.threeTier.enabled, false, 'the three-tier command needs external services, so it is opt-in');
  assert.equal(d.threeTier.overlord, true);
  const t = tpl.template('Altis');
  const faction = { playerSide: 'occupants', playerFaction: { slots: 2, baseMarker: d.playerFaction.baseMarker } };

  // rebels: both classes are off and no CfgJevLuna is written
  const reb = builder.descriptionExt(model.validate({ ...d, threeTier: { ...d.threeTier, enabled: true } }), t);
  const rebCfg = configBlock(reb);
  assert.match(rebCfg.slice(rebCfg.indexOf('class Missions {')), /^class Missions \{\s*enabled = 0;\s*\};/);
  assert.match(rebCfg.slice(rebCfg.indexOf('class ThreeTier {')), /^class ThreeTier \{\s*enabled = 0;\s*\};/);
  assert.ok(!reb.includes('CfgJevLuna'), 'no Jev-Luna block for a rebel player');

  // occupants, three-tier off: Missions on, ThreeTier off, still no CfgJevLuna
  const occ = model.validate({ ...d, ...faction });
  const ext = builder.descriptionExt(occ, t);
  const cfg = configBlock(ext);
  const m = cfg.slice(cfg.indexOf('class Missions {'));
  assert.match(m, /enabled = 1;\s*pool = "both";\s*offers = 4;\s*maxActive = 3;/);
  assert.match(m, /class Types \{[\s\S]*class capture \{\s*enabled = 1;\s*reward = 400;\s*\};[\s\S]*class delivery \{\s*enabled = 1;\s*reward = 200;/);
  assert.match(cfg.slice(cfg.indexOf('class ThreeTier {')), /^class ThreeTier \{\s*enabled = 0;\s*\};/);
  assert.ok(!ext.includes('CfgJevLuna'));

  // occupants, three-tier on: GUER only, STORY mode, Overlord settings
  const on = model.validate({ ...d, ...faction, threeTier: { ...d.threeTier, enabled: true, overlordMode: 'DIRECTOR', overlordSeconds: 300, maxObjectives: 12 }, missions: { ...d.missions, pool: 'attack', timeLimit: 900, types: { ...d.missions.types, hunt: { enabled: false, reward: 300 } } } });
  const extOn = builder.descriptionExt(on, t);
  const cfgOn = configBlock(extOn);
  assert.match(cfgOn.slice(cfgOn.indexOf('class ThreeTier {')), /^class ThreeTier \{\s*enabled = 1;\s*overlord = 1;\s*maxObjectives = 12;/);
  assert.match(cfgOn, /pool = "attack";/);
  assert.match(cfgOn, /timeLimit = 900;/);
  assert.match(cfgOn, /class hunt \{\s*enabled = 0;\s*reward = 300;/);
  const jl = extOn.slice(extOn.indexOf('class CfgJevLuna'));
  assert.match(jl, /enabled = 1;\s*forceMode = "STORY";\s*sides\[\] = \{"GUER"\};/);
  assert.match(jl, /overlordEnabled = 1;\s*overlordMode = "DIRECTOR";\s*overlordSeconds = 300;/);
  const noOverlord = builder.descriptionExt(model.validate({ ...d, ...faction, threeTier: { ...d.threeTier, enabled: true, overlord: false } }), t);
  assert.match(noOverlord.slice(noOverlord.indexOf('class CfgJevLuna')), /overlordEnabled = 0;/);
  assert.match(configBlock(noOverlord).slice(configBlock(noOverlord).indexOf('class ThreeTier {')), /overlord = 0;/);
  for (const text of [cfgOn, jl]) for (const line of text.split(/\r?\n/).map(l => l.trim()).filter(Boolean)) assert.ok(/[;{]$/.test(line) || /^};$/.test(line), 'config line: ' + line);

  const bad = (patch, re) => assert.throws(() => model.validate({ ...d, ...faction, ...patch }), e => re.test(e.message));
  bad({ missions: { ...d.missions, pool: 'gold' } }, /Задания: пул наград/);
  bad({ missions: { ...d.missions, maxActive: 20 } }, /Задания: maxActive: целое от 1 до 8 \(сейчас: 20\)/);
  bad({ missions: { ...d.missions, types: { ...d.missions.types, bomb: {} } } }, /неизвестный вид bomb/);
  bad({ missions: { ...d.missions, types: { ...d.missions.types, hunt: { reward: -5 } } } }, /Зачистка района: награда/);
  bad({ threeTier: { ...d.threeTier, overlordMode: 'GOD' } }, /Верховный стратег: режим/);
  bad({ threeTier: { ...d.threeTier, tacticSeconds: 1 } }, /Командование: tacticSeconds/);
  const old = { ...d }; delete old.missions; delete old.threeTier;
  assert.deepEqual(model.validate(old).missions, model.missionDefaults(), 'older scenarios get the mission defaults');
  assert.deepEqual(model.validate(old).threeTier, model.commandDefaults(), 'older scenarios keep the three-tier command off');
});

test('three-tier launch: Jev-Luna mods join the modline only when asked, with clear errors', needA3U, async () => {
  const launch = require('../control-center/awx-launch');
  const d = model.defaults('Altis');
  const faction = { playerSide: 'occupants', playerFaction: { slots: 2, baseMarker: d.playerFaction.baseMarker } };
  const settings = { armaRoot: 'C:\\Arma 3', mods: [] };
  const off = model.validate({ ...d, ...faction });
  assert.equal(launch.commandWanted(off), false);
  assert.deepEqual(launch.commandMods(off), []);
  assert.ok(!launch.modline(settings, off).some(m => /JevLuna/i.test(m)));
  assert.equal(launch.commandWanted(model.validate({ ...d, threeTier: { ...d.threeTier, enabled: true } })), false, 'a rebel player never uses it');

  const dir = tmp('awx-jl-');
  const keep = process.env.NEROAI_JEVLUNA_DIR;
  const keepPort = process.env.JLC_CONTROL_PORT;
  process.env.JLC_CONTROL_PORT = '59812';   // never talk to the real centre
  try {
    const jl = path.join(dir, 'JevLuna_Commander');
    const arma = path.join(dir, 'Arma 3'), ini = path.join(dir, 'INIDBI2');
    fs.mkdirSync(path.join(jl, 'control'), { recursive: true });
    fs.mkdirSync(ini, { recursive: true });
    fs.writeFileSync(path.join(jl, 'control', 'ctl.ps1'), '# fake launcher for the test');
    fs.writeFileSync(path.join(jl, 'control', 'settings.json'), JSON.stringify({ paths: { armaDir: arma, inidbi2Dir: ini }, overlord: { enabled: false } }));
    process.env.NEROAI_JEVLUNA_DIR = jl;
    const on = model.validate({ ...d, ...faction, threeTier: { ...d.threeTier, enabled: true } });
    assert.throws(() => launch.commandMods(on), e => e.statusCode === 409 && /нет мода .*@JevLuna_Commander/.test(e.message));
    fs.mkdirSync(path.join(arma, '@JevLuna_Commander'), { recursive: true });
    assert.throws(() => launch.commandMods(on), e => /@JevLuna_Overlord/.test(e.message), 'Overlord requested but not installed');
    fs.mkdirSync(path.join(arma, '@JevLuna_Overlord'), { recursive: true });
    assert.deepEqual(launch.commandMods(on).map(m => path.basename(m)), ['@JevLuna_Commander', '@JevLuna_Overlord', 'INIDBI2']);
    const line = launch.modline(settings, on).map(m => path.basename(m));
    assert.ok(line.includes('@JevLuna_Commander') && line.includes('INIDBI2') && line.at(-1) === '@WarArchitect_AWX');
    const two = model.validate({ ...d, ...faction, threeTier: { ...d.threeTier, enabled: true, overlord: false } });
    assert.deepEqual(launch.commandMods(two).map(m => path.basename(m)), ['@JevLuna_Commander', 'INIDBI2'], 'two tiers without Overlord');
    const dup = launch.modline({ armaRoot: 'C:\\Arma 3', mods: [path.join(arma, '@JevLuna_Commander')] }, two);
    assert.equal(dup.filter(m => /@JevLuna_Commander$/.test(m)).length, 1, 'no duplicate');
    const status = await launch.commandStatus();
    assert.equal(status.commander, true);
    assert.equal(status.overlordMod, true);
    assert.equal(status.inidbi, true);
    assert.equal(status.overlordEnabled, false);
    assert.equal(status.campaign, null, 'no campaign agent in these settings');
    assert.equal('overlordModel' in status, false, 'MACS 0.2 has no overlord.model: the status reads its agents');
    assert.equal(typeof status.online, 'boolean');
    const api = await require('../control-center/awx-api').handle({ method: 'GET' }, new URL('http://127.0.0.1/api/awx/command-status'), async () => ({}));
    assert.deepEqual(Object.keys(api).sort(), Object.keys(status).sort());
  } finally {
    if (keep === undefined) delete process.env.NEROAI_JEVLUNA_DIR; else process.env.NEROAI_JEVLUNA_DIR = keep;
    if (keepPort === undefined) delete process.env.JLC_CONTROL_PORT; else process.env.JLC_CONTROL_PORT = keepPort;
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test('editor has the missions and command pane; addon wires the officer and the three-tier command', () => {
  const root = path.join(__dirname, '..');
  const html = fs.readFileSync(path.join(root, 'control-center', 'awx.html'), 'utf8');
  const js = fs.readFileSync(path.join(root, 'control-center', 'awx.js'), 'utf8');
  assert.ok(html.includes('data-pane="command"') && html.includes('id="pane-command"') && html.includes('Задания и командование ИИ'));
  for (const id of ['cmNote', 'msFlags', 'msPool', 'msNumbers', 'msTypes', 'cmFlags', 'cmMode', 'cmNumbers', 'cmStatus', 'cmCheck']) { assert.ok(html.includes(`id="${id}"`), id); assert.ok(js.includes(`$('${id}')`), 'awx.js uses ' + id); }
  for (const field of [...Object.keys(model.MISSION_NUMBERS), ...Object.keys(model.COMMAND_NUMBERS)]) assert.ok(js.includes(field + ':'), 'awx.js labels ' + field);
  assert.match(js, /renderBuild\(\); renderCommand\(\); fitView\(\)/);
  assert.match(js, /bindBuild\(\); bindCommand\(\);/);
  assert.match(js, /if \(name === 'command'\) checkCommand\(\);/);

  const cpp = fs.readFileSync(path.join(root, 'awx', 'addons', 'awx_core', 'config.cpp'), 'utf8');
  assert.match(cpp, /class Missions \{\s*file = "\\x\\wa_awx\\addons\\awx_core\\functions\\missions";/);
  assert.match(cpp, /class Command \{\s*file = "\\x\\wa_awx\\addons\\awx_core\\functions\\command";/);
  for (const sub of ['missions', 'command']) {
    const dir = path.join(root, 'awx', 'addons', 'awx_core', 'functions', sub);
    for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.sqf'))) assert.ok(cpp.includes(`class ${f.slice(3, -4)} {};`), 'declared: ' + f);
  }
  const fn = (dir, name) => fs.readFileSync(path.join(root, 'awx', 'addons', 'awx_core', 'functions', dir, `fn_${name}.sqf`), 'utf8');
  const start = fn('.', 'serverStart');
  assert.ok(start.indexOf('call AWX_fnc_missionInit;') > start.indexOf('call AWX_fnc_buildInit;'));
  assert.ok(start.indexOf('call AWX_fnc_cmdInit;') < start.indexOf('spawn AWX_fnc_rebelAILoop'), 'command is decided before the rebel squads are recruited');
  assert.match(fn('missions', 'missionNpc'), /unitOfficial/);
  assert.match(fn('missions', 'missionNpc'), /A3A_fnc_spawnGroup/);
  assert.match(fn('missions', 'missionFinish'), /A3A_fnc_addEnemyResources/);
  assert.match(fn('missions', 'missionAccept'), /AWX_fnc_missionGate/);
  assert.match(fn('missions', 'missionLoop'), /AWX_fnc_missionCheck/);
  assert.match(fn('command', 'cmdRegister'), /JLC_fnc_registerGroup/);
  assert.match(fn('command', 'cmdObjectives'), /JLC_fnc_addObjective[\s\S]*JLC_fnc_removeObjective|JLC_fnc_removeObjective[\s\S]*JLC_fnc_addObjective/);
  assert.match(fn('command', 'cmdInit'), /JLC_fnc_setStoryBeat/);
  const loop = fn('.', 'rebelAILoop');
  assert.match(loop, /AWX_cmdActive/);
  assert.match(loop, /AWX_fnc_cmdRegister/);
  assert.match(loop, /_role == "cmd"/);
  assert.ok(!/exitWith \{\};\s*\n\s*\[_group\] call AWX_fnc_cmdRegister/.test(loop), 'no exitWith inside the nested recruit branches');
});