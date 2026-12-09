'use strict';

// Runs the real editor script (antistasi-scenario-document-ui.js) against a
// minimal DOM inside node:vm. fetch() goes straight to the same handleRoute
// server.js uses, backed by temp stores and fixture folders: no HTTP server,
// browser, game or network.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const sd = require('./antistasi-scenario-document');
const api = require('./antistasi-scenario-document-api');
const model = require('./antistasi-scenario-document-model');
const mapManifest = require('./antistasi-map-compat-manifest');
const { createStore } = require('./antistasi-scenario-document-store');
const campaignReader = require('./antistasi-campaign-source-catalog');
const worldReader = require('./antistasi-campaign-catalog');

const html = fs.readFileSync(path.join(__dirname, 'antistasi.html'), 'utf8');
const script = fs.readFileSync(path.join(__dirname, 'antistasi-scenario-document-ui.js'), 'utf8');
const BASE_MODLINE = ['H:/A3/!Workshop/@CBA_A3', 'H:/A3/!Workshop/@Antistasi Ultimate - Mod'];
const SOURCE = { version: '12.0.3', gitTag: 'v12.0.3', gitCommit: 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90' };

class El {
  constructor(tagName, props = {}) { this.tagName = tagName; this.id = ''; this.name = ''; this.className = ''; this.children = []; this.dataset = {}; this.value = ''; this.textContent = ''; this.checked = false; this.disabled = false; this.hidden = false; this.listeners = {}; Object.assign(this, props); }
  append(...items) { for (const x of items) { if (typeof x === 'string') this.textContent += x; else { this.children.push(x); x.parentNode = this; } } }
  replaceChildren(...items) { this.children = []; this.append(...items); }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  get selectedOptions() { return this.children.filter(o => o.value === this.value); }
  *walk() { yield this; for (const c of this.children) yield* c.walk(); }
}

function makePage({ confirmAnswer }) {
  const editor = new El('section', { className: 'scenario-document-editor' });
  const byId = new Map();
  for (const m of html.matchAll(/<(\w+)\b[^>]*\bid="(sd[^"]+)"[^>]*>/g)) { const node = new El(m[1].toLowerCase(), { id: m[2] }); byId.set(m[2], node); editor.append(node); }
  const radios = ['native', 'one-llm', 'two-llm'].map(value => new El('input', { type: 'radio', name: 'sdAiMode', value, checked: value === 'native' }));
  editor.append(...radios);
  const find = id => byId.get(id) || [...editor.walk()].find(n => n.id === id) || null;
  const under = (id, pred) => [...(find(id)?.walk() || [])].slice(1).filter(pred);
  const document = {
    getElementById: find,
    createElement: tag => new El(tag),
    querySelector: sel => sel === '.scenario-document-editor' ? editor : sel === 'input[name="sdAiMode"]:checked' ? radios.find(r => r.checked) || null : null,
    querySelectorAll: sel => sel === 'input[name="sdAiMode"]' ? radios : sel === '#sdParams select' ? under('sdParams', n => n.tagName === 'select') : sel === '#sdParams .sd-param' ? under('sdParams', n => n.className === 'sd-param') : sel === '#sdParams details' ? under('sdParams', n => n.tagName === 'details') : []
  };
  const confirms = [];
  const window = { NERO_SESSION_TOKEN: 'test', ANTISTASI_SCENARIO_MODEL: model, confirm: text => { confirms.push(text); return confirmAnswer(); }, addEventListener: () => {} };
  const fire = (node, type) => { for (const fn of node.listeners[type] || []) fn({ target: node }); for (const fn of editor.listeners[type] || []) fn({ target: node }); };
  const click = async node => { await node.onclick(); };
  return { document, window, find, radios, fire, click, confirms };
}

async function harness(t, { manifest, launcherMods = BASE_MODLINE } = {}) {
  const [campaign, world] = await Promise.all([campaignReader.loadCampaignCatalog(), worldReader.loadCatalog()]);
  const docs = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-sd-ui-docs-')), root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-sd-ui-root-'));
  t.after(() => { fs.rmSync(docs, { recursive: true, force: true }); fs.rmSync(root, { recursive: true, force: true }); });
  fs.mkdirSync(path.join(root, 'tools')); fs.writeFileSync(path.join(root, 'tools', 'antistasi-launch.json'), JSON.stringify({ mods: launcherMods }));
  const m = manifest === undefined ? mapManifest.validateMapCompatManifest({
    schemaVersion: 1, source: SOURCE,
    worlds: [...world.worlds.map(w => ({ worldId: w.worldId, terrainId: w.worldId, missionClass: w.missionClass, supportMode: 'native-a3u', requiredMods: [{ workshopId: '3020755032', modName: 'Antistasi Ultimate' }], sourceEvidence: { sourcePaths: [] }, reasons: [] })),
      { worldId: 'Farabad', terrainId: 'Farabad', missionClass: null, supportMode: 'blocked', requiredMods: [{ workshopId: '3667101730', modName: 'MDE Walzton Objects' }], sourceEvidence: { sourcePaths: ['H:/A3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo'] }, mapInfoStatus: 'missing', navGridStatus: 'missing', reasons: ['Missing NavGrid road navigation graph (navGrid.sqf).'] }]
  }) : manifest;
  const store = createStore(docs, campaignReader.loadCampaignCatalog);
  const overrides = { store, core: { projects: { antistasi: root }, read: f => JSON.parse(fs.readFileSync(f, 'utf8')), load: () => ({ nodes: [{ id: 'node-1', label: 'Узел' }], presets: { 'Antistasi · Mac': { scenario: 'antistasi', mode: 'single' } } }) }, loadMapManifest: () => m, resolveProjectRoot: () => ({ ready: true, root, source: 'test', checked: [] }) };
  const requests = [];
  const fetch = async (url, { method = 'GET', body } = {}) => {
    const u = new URL(url, 'http://127.0.0.1'); requests.push(`${method} ${u.pathname}`);
    let r = await api.handleRoute({ method, pathname: u.pathname, query: u.searchParams, body: body ? JSON.parse(body) : null }, overrides);
    if (!r) r = u.pathname === '/api/antistasi-campaign-source-catalog' ? { status: 200, body: campaign } : u.pathname === '/api/state' ? { status: 200, body: { presets: overrides.core.load().presets } } : { status: 200, body: [] };
    const payload = JSON.parse(JSON.stringify(r.body));
    return { ok: r.status < 400, status: r.status, json: async () => payload };
  };
  let answer = true;
  const page = makePage({ confirmAnswer: () => answer });
  vm.runInNewContext(script, { window: page.window, document: page.document, fetch, Option: function (text, value) { return new El('option', { textContent: text, value }); }, structuredClone, URLSearchParams, Error, Object, Number, String, JSON, Map, Set, Array, Promise, console }, { filename: 'antistasi-scenario-document-ui.js' });
  const $ = page.find;
  for (let i = 0; i < 400 && !/^Новый документ|недоступ/.test($('sdStatus').textContent); i++) await new Promise(r => setTimeout(r, 5));
  for (let i = 0; i < 400 && /Загрузка/.test($('sdList').children[0]?.textContent || 'Загрузка'); i++) await new Promise(r => setTimeout(r, 5));
  return { ...page, $, store, docs, root, campaign, world, requests, setConfirm: v => { answer = v; } };
}

function chooseFactions(h, worldId = 'Altis') {
  for (const side of sd.SIDES) h.$(`sdFaction${side}`).value = h.campaign.factionTemplates[side].find(t => !t.maps?.length || t.maps.includes(worldId)).key;
}
function chooseWorld(h, worldId) { h.$('sdWorld').value = worldId; h.fire(h.$('sdWorld'), 'change'); }

test('editor loads registry, statuses, project folder and a blank document from the real routes', async t => {
  const h = await harness(t);
  assert.match(h.$('sdStatus').textContent, /^Новый документ \(не сохранён\)/);
  assert.match(h.$('sdDocInfo').textContent, /рев\. 0 · не сохранён/);
  assert.equal(h.$('sdSave').disabled, false); assert.equal(h.$('sdValidate').disabled, false);
  assert.equal(h.$('sdWorld').children.length, h.world.worlds.length + 2, 'placeholder + every registry world');
  assert.equal(h.$('sdMapRows').children.length, h.world.worlds.length + 1);
  const farabadRow = h.$('sdMapRows').children.find(r => r.children[0].textContent.includes('Farabad'));
  assert.equal(farabadRow.dataset.status, 'blocked'); assert.equal(farabadRow.children[2].textContent, 'Заблокирована · нужен источник');
  assert.match(h.$('sdMapCounts').textContent, new RegExp(`Штатная A3U: ${h.world.worlds.length} · .* Заблокирована: 1`));
  assert.match(h.$('sdMapStatus').textContent, /Покрытие закреплённого каталога A3U: полное/);
  assert.match(h.$('sdProjectPath').textContent, new RegExp(`${h.root.replace(/\\/g, '\\\\')} \\(источник: test\\) · модов в списке запуска: 2`));
  h.$('sdMapFilter').value = 'blocked'; h.fire(h.$('sdMapFilter'), 'change');
  assert.deepEqual(h.$('sdMapRows').children.map(r => r.dataset.status), ['blocked']);
  assert.equal(h.$('sdParams').children.length > 0, true);
  assert.equal([...h.$('sdParams').walk()].filter(n => n.tagName === 'select').length, h.campaign.campaignParams.length);
});

test('create → edit → validate → save → reopen through the editor buttons', async t => {
  const h = await harness(t);
  h.$('sdTitle').value = 'Altis · тест'; chooseWorld(h, 'Altis'); chooseFactions(h);
  assert.equal(h.$('sdMissionClass').textContent, 'Antistasi_Altis');
  assert.match(h.$('sdMapDetail').textContent, /Altis: Штатная A3U · доступна/);
  assert.match(h.$('sdModsManifest').textContent, /3020755032 · Antistasi Ultimate · Workshop 3020755032/);
  const param = h.campaign.campaignParams[0], select = h.$(`sdParam:${param.key}`);
  select.value = String(param.values.find(v => !Object.is(v, param.defaultValue)));
  await h.click(h.$('sdValidate'));
  assert.match(h.$('sdStatus').textContent, /проходит проверку структуры и каталога/);
  assert.deepEqual(h.store.list(), [], 'validate does not save');
  await h.click(h.$('sdSave'));
  assert.match(h.$('sdStatus').textContent, /^Сохранено · рев\. 1/);
  const [row] = h.store.list();
  assert.equal(row.title, 'Altis · тест'); assert.equal(row.worldId, 'Altis'); assert.equal(row.overrideCount, 1);
  assert(h.$('sdList').children.some(o => o.value === row.id), 'list refreshed');
  await h.click(h.$('sdNew'));
  assert.match(h.$('sdDocInfo').textContent, /рев\. 0/);
  h.$('sdList').value = row.id; await h.click(h.$('sdOpen'));
  assert.equal(h.$('sdTitle').value, 'Altis · тест'); assert.equal(h.$('sdWorld').value, 'Altis'); assert.equal(select.value, String(h.store.get(row.id).a3uParams[param.key]));
  h.$('sdTitle').value = 'Altis · вторая ревизия'; h.fire(h.$('sdTitle'), 'input');
  await h.click(h.$('sdSave'));
  assert.equal(h.store.get(row.id).revision, 2); assert.equal(h.store.get(row.id).title, 'Altis · вторая ревизия');
});

test('unsaved edits survive a declined New/Open, a stale save and an invalid field', async t => {
  const h = await harness(t);
  await h.click(h.$('sdSave'));
  const id = h.store.list()[0].id;
  h.$('sdTitle').value = 'Несохранённая правка'; h.fire(h.$('sdTitle'), 'input');
  h.setConfirm(false);
  await h.click(h.$('sdNew'));
  assert.equal(h.confirms.length, 1); assert.equal(h.$('sdTitle').value, 'Несохранённая правка'); assert.match(h.$('sdDocInfo').textContent, /рев\. 1/);
  h.$('sdList').value = id; await h.click(h.$('sdOpen'));
  assert.equal(h.confirms.length, 2); assert.equal(h.$('sdTitle').value, 'Несохранённая правка');
  h.radios.forEach(r => { r.checked = r.value === 'one-llm'; }); h.fire(h.radios[1], 'change');
  assert.equal(h.$('sdProfile-strategy').hidden, false);
  // Another window saves first; this window's save must be refused and keep the edits.
  await h.store.save({ ...h.store.get(id), title: 'Другое окно' });
  const onDisk = fs.readFileSync(path.join(h.docs, `${id}.json`), 'utf8');
  await h.click(h.$('sdSave'));
  assert.match(h.$('sdStatus').textContent, /другом окне.*Несохранённые правки остаются на экране/);
  assert.equal(fs.readFileSync(path.join(h.docs, `${id}.json`), 'utf8'), onDisk);
  assert.equal(h.$('sdTitle').value, 'Несохранённая правка');
  h.$('sdExtEntries-radar').value = 'не JSON';
  await h.click(h.$('sdSave'));
  assert.match(h.$('sdStatus').textContent, /^Не сохранено: Радары: записи должны быть JSON-массивом/);
  await h.click(h.$('sdValidate'));
  assert.match(h.$('sdStatus').textContent, /^Проверка не выполнена: Радары/);
  chooseWorld(h, 'Altis');
  h.$('sdModsConflicts').value = '@only-one';
  chooseWorld(h, 'Tanoa');
  assert.match(h.$('sdStatus').textContent, /Конфликт модов, строка 1/);
  assert.equal(h.$('sdWorld').value, 'Altis', 'select returns to the document world'); assert.equal(h.$('sdMissionClass').textContent, 'Antistasi_Altis', 'document keeps Altis until the policy is fixed');
  h.setConfirm(true);
  await h.click(h.$('sdNew'));
  assert.match(h.$('sdDocInfo').textContent, /рев\. 0/);
});

test('compile from the editor: native Altis is ready with the launcher modline; Farabad stays blocked', async t => {
  const h = await harness(t);
  chooseWorld(h, 'Altis'); chooseFactions(h);
  h.$('sdUseLauncherModline').checked = true;
  await h.click(h.$('sdCompile'));
  assert.match(h.$('sdStatus').textContent, /Проверка запуска пройдена: документ собирается без блокеров\. В игру ничего не передано, игра не запускалась/, h.$('sdPreview').textContent);
  assert.match(h.$('sdPreview').textContent, /Проверка запуска: пройдена — эту ревизию можно выбрать для запуска \(в игру ещё ничего не передано\)/);
  assert.match(h.$('sdPreview').textContent, /проверка модов: pass/);
  assert.match(h.$('sdPreview').textContent, /Факт реального запуска здесь не фиксируется/);
  assert.doesNotMatch(h.$('sdPreview').textContent, /draft-only|actuator|preflight/);
  chooseWorld(h, 'Farabad');
  assert.match(h.$('sdMapDetail').textContent, /Farabad: Заблокирована · нужен источник/);
  assert.match(h.$('sdMapDetail').textContent, /mapInfo: missing · navGrid: missing/);
  assert.match(h.$('sdModsManifest').textContent, /@Walzton, USA Objects · MDE Walzton Objects · Workshop 3667101730/);
  await h.click(h.$('sdCompile'));
  assert.match(h.$('sdPreview').textContent, /MAP_BLOCKED_BY_MANIFEST Farabad — Missing NavGrid/);
  assert.match(h.$('sdPreview').textContent, /MOD_REQUIRED_MISSING @Walzton, USA Objects/);
  h.$('sdRawJson').checked = true; h.fire(h.$('sdRawJson'), 'change');
  assert.equal(JSON.parse(h.$('sdPreview').textContent).world.launchable, false);
});

test('missing registry: editor states it, offers no maps and compile reports MAP_MANIFEST_UNAVAILABLE', async t => {
  const h = await harness(t, { manifest: { ready: false, status: 'manifest-missing', message: 'Реестр совместимости карт (A20) ещё не создан; запуск любой карты заблокирован.' } });
  assert.match(h.$('sdMapStatus').textContent, /недоступен \(manifest-missing: файл реестра не найден\)/);
  assert.equal(h.$('sdWorld').children.length, 1);
  assert.equal(h.$('sdMapCounts').textContent, 'реестр недоступен');
  assert.match(h.$('sdMapRows').children[0].children[0].textContent, /Реестр карт недоступен/);
  await h.click(h.$('sdCompile'));
  assert.match(h.$('sdPreview').textContent, /Реестр карт: файл реестра не найден \(manifest-missing\)/);
  assert.match(h.$('sdPreview').textContent, /WORLD_NOT_SELECTED/);
  await h.click(h.$('sdSave'));
  assert.match(h.$('sdStatus').textContent, /^Сохранено · рев\. 1/, 'documents remain editable without a registry');
});
