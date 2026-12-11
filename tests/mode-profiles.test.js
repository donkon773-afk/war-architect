'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const {createRequire} = require('node:module');
const profiles = require('../control-center/mode-profiles');
const root = path.join(__dirname, '../control-center');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const json = value => JSON.parse(JSON.stringify(value));

function bridge(source, extra = {}) {
  const listeners = {}, replies = [], elements = new Map();
  const parent = {postMessage: (message, origin) => replies.push({message: json(message), origin})};
  const context = {
    URL, structuredClone, crypto: require('node:crypto'), parent,
    document: {referrer: 'http://127.0.0.1:18780/?tab=modes'},
    addEventListener: (name, fn) => { listeners[name] = fn; },
    $: id => { if (!elements.has(id)) elements.set(id, {}); return elements.get(id); },
    ...extra
  };
  context.window = context;
  vm.createContext(context); vm.runInContext(source, context);
  const request = async (mode, action, values = {}, event = {}) => {
    await listeners.message({source: parent, origin: 'http://127.0.0.1:18780', data: {type: 'aw-mode-profile-request', mode, action, id: 'request', ...values}, ...event});
    return replies.at(-1)?.message;
  };
  return {context, request, replies, listeners, parent};
}

test('all pages and served AWX/classic scripts parse; ops pages contain the maintained receiver', () => {
  for (const file of ['shell.html', 'operations.html', 'ground-operations.html', 'campaign-operations.html', 'index.html']) {
    const html = file === 'index.html' ? profiles.embedClassic(read(file)) : read(file);
    for (const script of html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/g)) new vm.Script(script[1], {filename: file});
    if (file.includes('operations.html')) assert(html.includes(profiles.operationsBridge));
  }
  new vm.Script(profiles.embedAwx(read('awx.js')));
  assert.throws(() => profiles.embedAwx('changed source'), /точка подключения/);
});

test('native Warlords catalogue excludes Antistasi, and invalid mode/method is rejected', () => {
  const core = {load: () => ({revision: 8, activePreset: 'Другой', presets: {
    '__proto__': null, 'Свой': {scenario: 'warlords', commanders: null}, 'Другой': {scenario: 'antistasi'}
  }})};
  const result = profiles.api('GET', new URL('http://local/api/mode-profiles?mode=warlords'), core);
  assert.deepEqual(result.profiles, [{id: 'Свой', name: 'Свой', selected: {scenario: 'warlords', commanders: null}}]);
  assert.equal(result.selected, null); assert.equal(result.revision, 8);
  for (const [method, mode] of [['POST', 'warlords'], ['GET', '../air'], ['GET', 'antistasi']]) {
    assert.throws(() => profiles.api(method, new URL('http://local/api/mode-profiles?mode=' + mode), core), /Неизвестный/);
  }
});

for (const [mode, route, type] of [['becti','/becti','becti'], ['frontline','/campaign','frontlineCampaign'], ['ground','/ground','assaultDefense'], ['air','/operations','airBattle']]) {
  test(mode + ': list is isolated, named save uses native save/copy, load verifies the type', async () => {
    const rows = [{id: 'own', type, title: 'Первый', revision: 3}, {id: 'other', type: 'another', title: 'Чужой', revision: 1}];
    const saves = [];
    const b = bridge(profiles.operationsBridge, {
      location: {pathname: route}, bootstrap: {}, draft: {type, title: 'Первый', unknown: null}, record: {id: 'own', revision: 2},
      busy: false, saving: false, dirty: true, undos: {}, fill() {}, tab() {}, mark() { b.context.dirty = true; },
      async api(url) {
        if (url === '/api/operations') return {operations: rows};
        const id = new URL(url, 'http://local').searchParams.get('id');
        return {id, revision: 3, design: {type: id === 'other' ? 'another' : type, title: 'Первый', unknown: null}};
      },
      async save(copy) { saves.push({copy, record: json(b.context.record), draft: json(b.context.draft)}); return {id: copy ? 'new' : b.context.record.id, design: json(b.context.draft)}; }
    });
    assert.deepEqual((await b.request(mode, 'list')).result.profiles, [{id: 'own', name: 'Первый'}]);
    await b.request(mode, 'save', {name: 'Первый'});
    assert.equal(saves[0].copy, false); assert.equal(saves[0].record.revision, 2, 'retain loaded revision, so native save can reject stale edits');
    await b.request(mode, 'save', {name: 'Второй'});
    assert.equal(saves[1].copy, true); assert.equal(saves[1].draft.title, 'Второй'); assert.equal(saves[1].draft.unknown, null);
    assert.match((await b.request(mode, 'load', {profileId: 'other'})).error, /другому режиму/);
    const loaded = await b.request(mode, 'load', {profileId: 'own'});
    assert.equal(loaded.result.id, 'own'); assert.equal(b.context.dirty, false);
    b.context.save = async () => { throw Error('Конфликт ревизии'); };
    assert.match((await b.request(mode, 'save', {name: 'Первый'})).error, /Конфликт/);
    assert.match((await b.request(mode, 'save', {name: '  '})).error, /имя профиля/);
  });
}

test('receiver rejects foreign origins, windows and modes and forwards Ctrl+S only to the parent', async () => {
  const b = bridge(profiles.operationsBridge, {location: {pathname: '/ground'}, bootstrap: {}, draft: {type: 'assaultDefense'}});
  await b.request('ground', 'list', {}, {origin: 'http://evil.example'});
  await b.request('ground', 'list', {}, {source: {}});
  await b.request('air', 'list');
  assert.equal(b.replies.length, 0);
  let prevented = false, stopped = false;
  b.listeners.keydown({ctrlKey: true, code: 'KeyS', preventDefault() { prevented = true; }, stopImmediatePropagation() { stopped = true; }});
  assert(prevented && stopped);
  assert.equal(b.replies[0].origin, 'http://127.0.0.1:18780');
  assert.deepEqual(b.replies[0].message, {type: 'aw-mode-profile-shortcut', mode: 'ground'});
});

test('Warlords saves through native save-all and loads through native applyPreset', async () => {
  const calls = [];
  const b = bridge(profiles.classicBridge, {
    state: {revision: 3, presets: {'Занято': {scenario: 'antistasi'}}}, viewedPreset: '',
    selection: () => ({scenario: 'warlords'}), save: async name => { calls.push(name); },
    api: async () => ({profiles: [{id: 'Профиль', name: 'Профиль'}], presets: {'Профиль': {scenario: 'warlords'}, 'Занято': {scenario: 'antistasi'}}, revision: 4}),
    applyPreset: async id => { calls.push(id); b.context.viewedPreset = id; }
  });
  assert.equal((await b.request('warlords', 'save', {name: 'Профиль'})).result.id, 'Профиль');
  assert.match((await b.request('warlords', 'save', {name: 'Занято'})).error, /другого режима/);
  assert.equal((await b.request('warlords', 'load', {profileId: 'Профиль'})).result.name, 'Профиль');
  assert.deepEqual(calls, ['Профиль', 'Профиль']);
  assert.equal(b.context.state.revision, 4);
  assert.equal(b.context.state.presets['Занято'].scenario, 'antistasi');
});

test('AWX copies under a new name, keeps stale revisions and retains edits during save', async () => {
  const writes = [];
  let changeWhileSaving = false;
  const b = bridge(profiles.awxBridge, {
    catalog: {}, scenario: {id: 'existing', title: 'Первый', revision: 2, zones: [], unknown: null},
    mark() {}, dropDraft() {}, refreshList: async () => {}, load: saved => { b.context.scenario = saved; },
    async api(url, data) {
      if (url === '/api/awx/scenarios') return {scenarios: [{id: 'existing', title: 'Первый', revision: 3}]};
      if (data) { writes.push(json(data)); if (changeWhileSaving) b.context.scenario.unknown = 'новое изменение'; return {...data.scenario, revision: 4}; }
      return {id: 'existing', title: 'Первый', revision: 3};
    }
  });
  await b.request('antistasi', 'save', {name: 'Первый'});
  assert.equal(writes[0].expectedRevision, 2);
  assert.equal(writes[0].scenario.unknown, null);
  changeWhileSaving = true;
  const saved = await b.request('antistasi', 'save', {name: 'Копия'});
  assert.notEqual(saved.result.id, 'existing'); assert.equal(writes[1].expectedRevision, 0);
  assert.equal(b.context.scenario.unknown, 'новое изменение');
  await b.request('antistasi', 'load', {profileId: 'existing'});
  assert.equal(b.context.scenario.title, 'Первый');
});

test('server routes serve native adapters after authentication without starting services', async () => {
  let handler;
  const realRequire = createRequire(path.join(root, 'server.js'));
  const server = {address: () => ({port: 18780})};
  const context = {URL, Buffer, process, console, __dirname: root, module: {exports: {}}, setTimeout, clearTimeout};
  context.require = name => {
    if (name === 'node:http') return {createServer: fn => { handler = fn; return server; }};
    if (name === './mode-profiles') return {...profiles, api: (method, url) => profiles.api(method, url, {load: () => ({presets: {'Тест': {scenario: 'warlords'}}, revision: 2})})};
    return realRequire(name);
  };
  vm.runInNewContext(read('server.js'), context);
  async function get(url, token) {
    const response = {writeHead(status, headers) { this.status = status; this.headers = headers; }, end(body) { this.body = String(body); }};
    await handler({method: 'GET', url, socket: {remoteAddress: '127.0.0.1'}, headers: {host: '127.0.0.1:18780', ...(token ? {'x-nero-session': token} : {})}}, response);
    return response;
  }
  const shell = await get('/');
  const token = shell.body.match(/const SESSION="([a-f0-9]+)"/)[1];
  assert.equal((await get('/api/mode-profiles?mode=warlords')).status, 403);
  const list = await get('/api/mode-profiles?mode=warlords', token);
  assert.equal(list.status, 200); assert.equal(JSON.parse(list.body).profiles[0].name, 'Тест');
  assert.equal((await get('/api/mode-profiles?mode=air', token)).status, 400);
  assert((await get('/classic?shell=1&tab=launch')).body.includes(profiles.classicBridge));
  const awx = await get('/awx.js'); assert.equal(awx.status, 200); new vm.Script(awx.body);
});

function shellPage() {
  const elements = new Map(), listeners = {}, posts = [], timers = new Map(); let timerId = 0;
  function element(tag = '') {
    return {tag, dataset: {}, children: [], value: '', attrs: {}, hidden: false,
      append(...items) { this.children.push(...items); }, replaceChildren(...items) { this.children = items; },
      setAttribute(name, value) { this.attrs[name] = value; }, getAttribute(name) { return this.attrs[name] || this[name] || null; },
      querySelectorAll() { return []; }, addEventListener(name, fn) { this['on' + name] = fn; }, focus() {},
      contentWindow: {postMessage(message, origin) { posts.push({message: json(message), origin}); }}
    };
  }
  const context = {
    URL, URLSearchParams, Map, Promise, Error,
    document: {getElementById(id) { if (!elements.has(id)) elements.set(id, element()); return elements.get(id); }, createElement: element, querySelectorAll: () => []},
    location: {search: '?tab=modes&mode=napf', href: 'http://127.0.0.1:18780/'}, history: {replaceState() {}},
    localStorage: {getItem: () => null, setItem() {}}, addEventListener(name, fn) { listeners[name] = fn; },
    setTimeout(fn) { timers.set(++timerId, fn); return timerId; }, clearTimeout(id) { timers.delete(id); },
    fetch: async url => { assert.equal(url, '/api/operations-panel'); return {ok: true, json: async () => ({origin: 'http://127.0.0.1:18786'})}; }
  };
  vm.createContext(context); vm.runInContext(read('shell.html').match(/<script>([\s\S]*?)<\/script>/)[1], context);
  const run = source => vm.runInContext(source, context);
  const tick = () => new Promise(resolve => setImmediate(resolve));
  async function reply(result, overrides = {}) {
    const post = posts.at(-1), frame = run(`frames.get('mode:'+${JSON.stringify(post.message.mode)})`);
    listeners.message({source: frame.contentWindow, origin: post.origin, data: {type: 'aw-mode-profile-response', mode: post.message.mode, id: post.message.id, result}, ...overrides});
    await tick();
  }
  return {elements, listeners, posts, timers, run, reply, tick};
}

test('shell saves the originating mode even when tabs switch; dropdowns and names remain separate', async () => {
  const shell = shellPage(); await shell.tick();
  // 2026-12-11: в меню два конструктора — «Фронт (движок Напфа)» и Antistasi
  const napfFrame = shell.run("frames.get('mode:napf')");
  napfFrame.onload(); await shell.reply({profiles: [{id: 'g1', name: 'Штурм'}], selected: 'g1'});
  assert.equal(shell.elements.get('profileName').value, 'Штурм');
  shell.elements.get('profileName').value = 'Новый штурм'; shell.elements.get('profileName').oninput();
  const saving = shell.run('saveProfile()');
  assert.equal(shell.posts.at(-1).message.name, 'Новый штурм');
  assert.equal(shell.posts.at(-1).origin, 'http://127.0.0.1:18780');
  shell.run("mode='antistasi';show()"); await shell.tick();
  assert.equal(shell.elements.get('profileName').value, '');
  await shell.reply({id: 'g2', name: 'Новый штурм'});
  assert.equal(shell.posts.at(-1).message.mode, 'napf', 'post-save refresh stays with the saved frame');
  await shell.reply({profiles: [{id: 'g2', name: 'Новый штурм'}], selected: 'g2'}); await saving;
  assert.equal(shell.elements.get('profileName').value, '');
  shell.run("mode='napf';show()");
  assert.equal(shell.elements.get('profileName').value, 'Новый штурм');
  assert.equal(shell.elements.get('savedProfiles').children[1].value, 'g2');
  const loading = shell.run("loadProfile('g2')");
  assert.equal(shell.posts.at(-1).message.action, 'load');
  await shell.reply({id: 'g2', name: 'Новый штурм'}); await loading;
  assert.match(shell.elements.get('profileStatus').textContent, /загружен/);
});

test('shell ignores forged responses and reports a missing iframe receiver on timeout', async () => {
  const shell = shellPage(); await shell.tick();
  const request = shell.run("profileCall('napf','list')");
  await shell.reply({profiles: [], selected: null}, {origin: 'http://127.0.0.1:19999'});
  assert.equal(shell.run('pendingProfiles.size'), 1);
  await shell.reply({profiles: [], selected: null}); await request;
  assert.equal(shell.run('pendingProfiles.size'), 0);
  const timedOut = shell.run("profileCall('napf','save',{name:'Тест'})");
  const rejected = assert.rejects(timedOut, /не ответил/);
  [...shell.timers.values()].at(-1)(); await rejected;
  assert.equal(shell.run('pendingProfiles.size'), 0);
});
