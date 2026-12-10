'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const real = require('../control-center/real-vehicles');
const catalog = require('../control-center/armies-catalog');
const vm = require('node:vm');

const asset = (id, label, kind, category, extra = {}) => ({ class: id, label, kind, category, side: 1, faction: 'Test_F', mod: '@Test', ...extra });
function fixture(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-catalog-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const file = path.join(dir, 'catalog.json');
  const assets = [asset('B_Soldier_F', 'Стрелок', 'INFANTRY', 'INFANTRY'), asset('mod_bmp2', 'БМП-2', 'TANK', 'MBT'), asset('mod_t90m', 'Т-90М', 'TANK', 'MBT'), asset('mod_M2', 'M2 HMG', 'STATIC', 'STATIC'), asset('mod_Civil', 'Civil car', 'CAR', 'CAR', { side: 3 }), asset('CBA_AI_Target', 'Target', 'CAR', 'CAR')];
  fs.writeFileSync(file, '\uFEFF' + JSON.stringify({ assets }));
  return catalog.createCatalog({ file });
}

test('real models override Arma purchase classes across armour, artillery, air and static weapons', () => {
  const rows = [
    ['rhs_bmp2', 'БМП-2', 'TANK', 'MBT', 'IFV'],
    ['rhs_btr80', 'BTR-80', 'TANK', 'MBT', 'APC_WHEELED'],
    ['rhs_2s19', '2S19', 'TANK', 'MBT', 'SPG'],
    ['rhs_bm21', 'BM-21 Grad', 'CAR', 'CAR', 'MLRS'],
    ['rhs_gepard', 'Gepard', 'TANK', 'MBT', 'SPAAG'],
    ['rhs_tor', 'Tor-M1', 'TANK', 'MBT', 'SAM_SHORT'],
    ['mod_S300_Radar', 'S-300 Radar', 'STATIC', 'STATIC', 'RADAR'],
    ['mod_Tigr', 'GAZ-2330 Tigr', 'CAR', 'CAR', 'ARMORED_CAR'],
    ['mod_Ship', 'Unknown ship', 'SHIP', 'BOAT', 'BOAT'],
    ['rhs_su27', 'Su-27', 'PLANE', 'PLANE', 'FIGHTER'],
    ['rhs_su25', 'Su-25', 'PLANE', 'PLANE', 'ATTACK'],
    ['rhs_tu95', 'Tu-95', 'PLANE', 'PLANE', 'BOMBER'],
    ['rhs_mi24', 'Mi-24', 'HELICOPTER', 'HELI_TRANSPORT', 'HELI_ATTACK'],
    ['rhs_mi8', 'Mi-8', 'HELICOPTER', 'HELI_ATTACK', 'HELI_TRANSPORT'],
    ['mod_mq9', 'MQ-9', 'PLANE', 'PLANE', 'UCAV'],
    ['mod_M2', 'M2 HMG', 'STATIC', 'STATIC', 'HMG'],
    ['mod_kornet', 'Kornet', 'STATIC', 'STATIC', 'ATGM']
  ];
  for (const [id, label, kind, category, expected] of rows) assert.equal(catalog.describe(asset(id, label, kind, category)).realClass, expected, id);
  assert.equal(real.match({ class: 'rhs_t90m', label: 'Т-90М', kind: 'TANK' }).sample.id, 't90m');
  assert.equal(real.match({ class: 'CUP_B_M1A2C', label: 'M1A2SEPv3', kind: 'TANK' }).sample.id, 'm1a2sepv3');
  assert.equal(real.match({ class: 'mod_Hilux_BMP1', label: 'Hilux (BMP-1)', kind: 'CAR' }).sample.cls, 'TECHNICAL');
  assert.equal(real.match({ class: 'mod_S300_Radar', label: 'S-300 Radar', kind: 'STATIC', ancestors: ['S300_Base'] }).sample.cls, 'RADAR');
  assert.equal(real.match({ class: 'mod_S300_64N6E', label: 'S-300 Radar', kind: 'STATIC' }).sample.cls, 'RADAR');
});

test('catalog keeps infantry, vehicles and static weapons separate and exposes readable model names', t => {
  const c = fixture(t);
  assert.deepEqual(c.query({ section: 'infantry' }).items.map(x => x.class), ['B_Soldier_F']);
  assert.deepEqual(c.query({ section: 'statics' }).items.map(x => x.class), ['mod_M2']);
  assert.equal(c.query({ section: 'vehicles', group: 'IFV' }).items[0].class, 'mod_bmp2');
  assert.equal(c.query({ q: 'Т-90М' }).items[0].real, 't90m');
  assert.equal(c.sectionOf('mod_M2'), 'statics');
  assert.equal(c.sectionOf('Unknown'), null);
  assert.equal(c.get('mod_Civil').side, null);
  const army = c.factionArmy('west', 'Test_F');
  assert.deepEqual(army.infantry, ['B_Soldier_F']);
  assert.deepEqual(army.statics, ['mod_M2']);
  assert.equal(army.vehicles.length, 2);
  assert.equal(c.factionPresets().length, 1);
  assert(!c.get('CBA_AI_Target'));
});

test('unknown numbers remain null; missing classes survive; previews take precedence when available', t => {
  const c = fixture(t);
  const cards = c.resolve(['mod_t90m', 'Unavailable_Mod_Class'], 'vehicles', { has: id => id === 'mod_t90m' });
  assert.equal(cards[0].preview, true);
  assert.equal(cards[0].cargo, null);
  assert.equal(cards[1].preview, false);
  assert.equal(cards[1].missing, true);
  assert.equal(cards[1].cargo, null);
  assert.equal(catalog.describe(asset('empty', 'Unknown', 'CAR', 'CAR', { cargo: 0 })).cargo, 0);
  for (const sample of real.SAMPLES.filter(s => s.generic || s.fict)) for (const key of ['mass', 'crew', 'troops', 'year', 'speed']) assert.equal(sample[key], null, sample.id + '.' + key);
});

test('the served script parses and every armies URL used by the page has an API handler', async t => {
  const api = require('../control-center/armies-api');
  const storage = require('../control-center/armies-store');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-api-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const store = storage.createStore(path.join(dir, 'armies'), { sectionOf: catalog.sectionOf, setups: require('../control-center/side-setups').createStore(path.join(dir, 'setups')) });
  for (const key of ['get', 'list', 'save', 'remove', 'exportSetup']) t.mock.method(api.store, key, store[key]);
  const html = fs.readFileSync(path.join(__dirname, '../control-center/armies.html'), 'utf8').replace('__SESSION_TOKEN__', 'test-session');
  const scripts = [...html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/g)].map(x => x[1]).filter(Boolean);
  assert.equal(scripts.length, 1);
  new Function(scripts[0]);
  assert(!html.includes('__SESSION_TOKEN__'));
  const routes = new Set([...html.matchAll(/['"](\/api\/armies\/[a-z-]+)\b/g)].map(x => x[1]));
  const checked = new Set();
  const call = async (route, data) => {
    checked.add(route.split('?')[0]);
    const result = await api.api(data ? 'POST' : 'GET', new URL(route, 'http://localhost'), data);
    assert.notEqual(result, undefined, route);
    return result;
  };
  const ref = await call('/api/armies/reference');
  const realworld = await call('/api/armies/realworld');
  for (const group of ['aircraft', 'missiles', 'air_defense']) assert(realworld.some(row => row.group === group && row.photoKey === row.id));
  assert.deepEqual(ref.sections.map(x => x.id), ['infantry', 'vehicles', 'statics']);
  const presets = await call('/api/armies/presets');
  assert(presets.factions.length > 0);
  const preset = await call('/api/armies/preset?id=' + encodeURIComponent(presets.factions[0].id));
  for (const section of catalog.SECTIONS) assert(preset.units[section].every(x => x.section === section));
  await call('/api/armies/facets?section=infantry&side=west');
  const result = await call('/api/armies/catalog?section=vehicles&group=MBT&limit=1');
  assert.equal(result.items.length, 1);
  assert.equal(result.items[0].realClass, 'MBT');
  assert.deepEqual(await call('/api/armies/list'), []);
  const saved = await call('/api/armies/save', { army: { ...preset.army, name: 'API тест' } });
  assert.equal(saved.list.length, 1);
  assert.equal((await call('/api/armies/army?id=' + saved.army.id)).army.id, saved.army.id);
  const conflict = await call('/api/armies/save', { army: { ...preset.army, name: 'API тест' } });
  assert.equal(conflict.nameTaken, true);
  const exported = await call('/api/armies/export-setup', { id: saved.army.id });
  await call('/api/armies/delete', { id: exported.army.id, revision: exported.army.revision });
  assert.deepEqual(store.list(), []);
  const res = { writeHead(status, headers) { this.status = status; this.headers = headers; }, end(body) { this.body = body; } };
  assert.equal(api.page({ method: 'GET' }, res, new URL('http://localhost/vehicle-art.js')), true);
  assert.equal(res.status, 200);
  new Function(res.body);
  assert.equal(api.raw({ method: 'GET' }, res, new URL('http://localhost/api/armies/preview/Unknown_Class')), true);
  assert.equal(res.status, 404);
  checked.add('/api/armies/preview');
  assert.deepEqual([...routes].sort(), [...checked].sort());
  await assert.rejects(api.api('DELETE', new URL('http://localhost/api/armies/save'), {}));
  await assert.rejects(api.api('GET', new URL('http://localhost/api/armies/not-found')));
});

test('preview route serves indexed JPEG bytes and rejects paths outside the index', async t => {
  const api = require('../control-center/armies-api');
  const { Readable, Writable } = require('node:stream');
  const { finished } = require('node:stream/promises');
  const dir = path.resolve(__dirname, '../control-center/data/previews');
  const indexFile = path.join(dir, 'index.json'), imageFile = path.join(dir, 'Test_Preview.jpg');
  const bytes = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
  const original = { statSync: fs.statSync, readFileSync: fs.readFileSync, existsSync: fs.existsSync, createReadStream: fs.createReadStream };
  t.mock.method(fs, 'statSync', (file, ...args) => file === indexFile ? { mtimeMs: 123 } : original.statSync(file, ...args));
  t.mock.method(fs, 'readFileSync', (file, ...args) => file === indexFile ? JSON.stringify({ classes: { Test_Preview: 'Test_Preview.jpg', Invalid: '../outside.jpg' } }) : original.readFileSync(file, ...args));
  t.mock.method(fs, 'existsSync', file => file === imageFile || original.existsSync(file));
  t.mock.method(fs, 'createReadStream', (file, ...args) => file === imageFile ? Readable.from([bytes]) : original.createReadStream(file, ...args));
  assert.equal(api.previews().has('test_preview'), true);
  assert.equal(api.previews().has('Invalid'), false);
  const chunks = [];
  const res = new Writable({ write(chunk, encoding, next) { chunks.push(chunk); next(); } });
  res.writeHead = (status, headers) => { res.status = status; res.headers = headers; };
  assert.equal(api.raw({ method: 'GET' }, res, new URL('http://localhost/api/armies/preview/Test_Preview')), true);
  await finished(res);
  assert.equal(res.status, 200);
  assert.equal(res.headers['Content-Type'], 'image/jpeg');
  assert.deepEqual(Buffer.concat(chunks), bytes);
});

// Минимальный DOM нужен для прогона обработчиков страницы без браузера, сетевого сервера и игры.
function ui(source, fetch) {
  class Element {
    constructor() { this.childNodes = []; this.dataset = {}; this.value = ''; this.events = {}; this.content = { firstChild: null }; }
    append(...nodes) { this.childNodes.push(...nodes); }
    prepend(...nodes) { this.childNodes.unshift(...nodes); }
    replaceChildren(...nodes) { this.childNodes = nodes; }
    setAttribute(key, value) { this[key] = value; if (key === 'data-cls') this.dataset.cls = value; }
    addEventListener(name, fn) { this.events[name] = fn; }
    focus() {}
  }
  const elements = new Map();
  const by = id => { if (!elements.has(id)) elements.set(id, new Element()); return elements.get(id); };
  const tabs = catalog.SECTIONS.map(section => { const e = new Element(); e.dataset.section = section; return e; });
  const document = { getElementById: by, createElement: () => new Element(), createTextNode: text => ({ textContent: text }), createDocumentFragment: () => new Element(), querySelector: () => by('app'), querySelectorAll: () => tabs };
  const context = vm.createContext({ document, fetch, window: { addEventListener() {} }, IntersectionObserver: class { observe() {} unobserve() {} }, URL, URLSearchParams, setTimeout, clearTimeout, confirm: () => true });
  vm.runInContext(source.replace('action(start);', 'globalThis.armiesUI = { start, action, open, save, startBlank, addUnit, switchSection, get army() { return army; }, get dirty() { return dirty; } };'), context);
  return { api: context.armiesUI, by, tabs };
}

test('page handlers open a preset, edit separate blocks, save, reload and lock input during a pending save', async t => {
  const backend = require('../control-center/armies-api');
  const storage = require('../control-center/armies-store');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-ui-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const store = storage.createStore(dir, { sectionOf: catalog.sectionOf });
  for (const key of ['get', 'list', 'save', 'remove']) t.mock.method(backend.store, key, store[key]);
  const source = fs.readFileSync(path.join(__dirname, '../control-center/armies.html'), 'utf8').replace('__SESSION_TOKEN__', 'test-session').match(/<script>\s*([\s\S]*?)<\/script>/)[1];
  let release = null, pause = false;
  const page = ui(source, async (route, init) => {
    assert.equal(init.headers['x-nero-session'], 'test-session');
    if (pause && route === '/api/armies/save') await new Promise(resolve => { release = resolve; });
    const body = init.body ? JSON.parse(init.body) : undefined;
    return { ok: true, json: () => backend.api(init.method, new URL(route, 'http://localhost'), body) };
  });
  await page.api.action(page.api.start);
  await page.api.action(() => page.api.open('faction:west:BLU_F'));
  assert.equal(page.api.army.id, null);
  assert.equal(page.api.dirty, true);
  assert(page.api.army.infantry.length > 0);
  await page.api.action(page.api.startBlank);
  page.api.army.faction = 'BLU_F';
  page.by('name').value = 'С нуля';
  page.api.addUnit(catalog.resolve(['B_Soldier_F'], 'infantry')[0]);
  const tank = catalog.query({ section: 'vehicles', group: 'MBT', limit: 1 }).items[0];
  page.api.addUnit(tank);
  const weapon = catalog.query({ section: 'statics', limit: 1 }).items[0];
  page.api.addUnit(weapon);
  pause = true;
  const saving = page.by('save').events.click();
  assert.equal(page.by('app').inert, true);
  assert.equal(typeof release, 'function');
  await page.by('blank').events.click();
  assert.equal(page.api.army.infantry.length, 1);
  release(); await saving;
  assert.equal(page.by('app').inert, false);
  assert.equal(store.list().length, 1);
  const saved = store.get(page.api.army.id);
  assert.deepEqual(saved.infantry, ['B_Soldier_F']);
  assert.deepEqual(saved.vehicles, [tank.class]);
  assert.deepEqual(saved.statics, [weapon.class]);
  assert.equal(page.api.dirty, false);
  await page.api.action(page.api.startBlank);
  await page.api.action(() => page.api.open('army:' + saved.id));
  assert.equal(page.api.army.id, saved.id);
  await page.api.action(() => page.api.switchSection('statics'));
  assert.equal(page.by('autoBox').hidden, true);
  await page.api.action(() => page.api.switchSection('infantry'));
  assert.equal(page.by('autoBox').hidden, false);
  assert(!page.by('mine').childNodes.includes(null));
});

test('every installed faction preset can be saved without truncating its three sections', () => {
  const storage = require('../control-center/armies-store');
  const campaign = require('../control-center/campaign-equipment');
  for (const row of campaign.catalog().filter(x => !/invisibletarget|^cba_ai_/i.test(x.class))) assert(catalog.get(row.class), row.class);
  for (const preset of catalog.factionPresets()) {
    const army = catalog.factionArmy(preset.side, preset.faction);
    const validated = storage.validate(army, { sectionOf: catalog.sectionOf });
    for (const key of catalog.SECTIONS) assert.deepEqual(validated[key], army[key], preset.id + '.' + key);
  }
  const ordered = campaign.fullArmy('WEST', 'BLU_F').classes;
  assert.deepEqual(catalog.factionArmy('west', 'BLU_F').infantry.slice(0, 8), ordered.slice(0, 8));
});

test('local editorPreview extraction follows inheritance, reuses images outside preview folders and preserves its index', t => {
  const extractor = require('../tools/extract-editor-previews');
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-armies-previews-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'Addons'));
  const jpg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
  const entries = [
    ['config.cpp', Buffer.from('class CfgVehicles { class Base { editorPreview = "test/image.jpg"; }; class Child: Base {}; class Second: Base {}; class Other { editorPreview = "test/other.jpg"; }; };')],
    ['test/image.jpg', jpg], ['test/other.jpg', jpg]
  ];
  const header = entries.map(([name, data]) => { const meta = Buffer.alloc(20); meta.writeUInt32LE(data.length, 16); return Buffer.concat([Buffer.from(name + '\0'), meta]); });
  fs.writeFileSync(path.join(root, 'Addons', 'test.pbo'), Buffer.concat([...header, Buffer.alloc(21), ...entries.map(([, data]) => data)]));
  const outDir = path.join(root, 'extracted');
  const options = { armaRoot: root, outDir, classes: new Set(['child', 'second']) };
  assert.equal(extractor.run({ ...options, dry: true }).stats.extracted, 2);
  assert.equal(fs.existsSync(outDir), false);
  const result = extractor.run(options);
  assert.equal(result.stats.errors, 0);
  assert.equal(result.stats.extracted, 2);
  assert.equal(result.stats.files, 1);
  const first = JSON.parse(fs.readFileSync(path.join(outDir, 'index.json'))).classes;
  assert.equal(first.child, first.second);
  assert.deepEqual(fs.readFileSync(path.join(outDir, first.child)), jpg);
  extractor.run({ ...options, classes: new Set(['other']) });
  const second = JSON.parse(fs.readFileSync(path.join(outDir, 'index.json'))).classes;
  assert.deepEqual({ child: second.child, second: second.second }, first);
  assert(second.other);
});
