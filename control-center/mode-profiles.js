'use strict';
// All six constructors already have named records. Keep those stores and their
// revision checks; this module only adapts them to the shell's small protocol.
function receiver(handle, mode) {
  if (parent === window || !document.referrer) return;
  const origin = new URL(document.referrer).origin;
  if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(origin)) return;
  let running = false;
  addEventListener('message', async event => {
    const message = event.data;
    if (event.source !== parent || event.origin !== origin || message?.type !== 'aw-mode-profile-request' || message.mode !== mode) return;
    if (!['list', 'save', 'load'].includes(message.action) || typeof message.id !== 'string') return;
    const reply = value => parent.postMessage({type: 'aw-mode-profile-response', id: message.id, mode, ...value}, origin);
    if (running) return reply({error: 'Дождитесь завершения работы с профилем.'});
    running = true;
    try { reply({result: await handle(message)}); }
    catch (error) { reply({error: error.message}); }
    finally { running = false; }
  });
  addEventListener('keydown', event => {
    if ((event.ctrlKey || event.metaKey) && (event.code === 'KeyS' || event.key?.toLowerCase() === 's')) {
      event.preventDefault(); event.stopImmediatePropagation();
      parent.postMessage({type: 'aw-mode-profile-shortcut', mode}, origin);
    }
  }, true);
}

function operationsHandler() {
  const mode = {'/becti': 'becti', '/campaign': 'frontline', '/ground': 'ground', '/operations': 'air', '/': 'air'}[location.pathname];
  const type = {becti: 'becti', frontline: 'frontlineCampaign', ground: 'assaultDefense', air: 'airBattle'}[mode];
  return [async message => {
    if (!bootstrap || !draft) throw Error('Конструктор ещё загружается.');
    if (draft.type !== type) throw Error('В окне открыт другой режим.');
    if (message.action === 'list') {
      const {operations} = await api('/api/operations');
      return {profiles: operations.filter(row => row.type === type).map(row => ({id: row.id, name: row.title})), selected: record?.id || null};
    }
    if (busy || saving) throw Error('Дождитесь завершения текущей операции.');
    if (message.action === 'load') {
      const saved = await api('/api/operation?id=' + encodeURIComponent(message.profileId));
      if (saved.design.type !== type) throw Error('Профиль принадлежит другому режиму.');
      await window.NeroOP_flushShared?.();
      record = saved; draft = structuredClone(saved.design); dirty = false; undos = {};
      fill(); tab('main');
      return {id: saved.id, name: saved.design.title};
    }
    const name = String(message.name || '').trim();
    if (!name || name.length > 60) throw Error('Введите имя профиля до 60 символов.');
    const {operations} = await api('/api/operations');
    const matches = operations.filter(row => row.type === type && row.title === name);
    const target = matches.find(row => row.id === record?.id) || matches[0];
    if (matches.length > 1 && !matches.some(row => row.id === record?.id)) throw Error('Есть несколько профилей с таким именем. Сначала выберите нужный в списке.');
    const previous = record;
    if (target && target.id !== record?.id) record = target;
    draft.title = name; $('title').value = name; mark();
    try {
      const saved = await save(!target);
      return {id: saved.id, name: saved.design.title};
    } catch (error) { record = previous; throw error; }
  }, mode];
}

function warlordsHandler() {
  return [async message => {
    if (!state) throw Error('Конструктор ещё загружается.');
    if (message.action === 'list') return api('/api/mode-profiles?mode=warlords');
    if (message.action === 'load') {
      const fresh = await api('/api/mode-profiles?mode=warlords');
      const profile = fresh.profiles.find(row => row.id === message.profileId);
      if (!profile) throw Error('Профиль не найден.');
      state.presets = fresh.presets; state.revision = fresh.revision;
      await applyPreset(profile.id);
      if (viewedPreset !== profile.id) throw Error('Загрузка профиля отменена или не завершена.');
      return {id: profile.id, name: profile.name};
    }
    const name = String(message.name || '').trim();
    if (!name || name.length > 60) throw Error('Введите имя профиля до 60 символов.');
    if (selection().scenario !== 'warlords') throw Error('Выберите сценарий Warlords в конструкторе.');
    if (Object.hasOwn(state.presets, name) && state.presets[name].scenario !== 'warlords') throw Error('Это имя занято пресетом другого режима.');
    await save(name);
    return {id: name, name};
  }, 'warlords'];
}

function awxHandler() {
  return [async message => {
    if (!catalog || !scenario) throw Error('Конструктор ещё загружается.');
    if (message.action === 'list') {
      const {scenarios} = await api('/api/awx/scenarios');
      return {profiles: scenarios.map(row => ({id: row.id, name: row.title})), selected: scenario.id};
    }
    if (message.action === 'load') {
      const saved = await api('/api/awx/scenario?id=' + encodeURIComponent(message.profileId));
      dropDraft(); load(saved); await refreshList(saved.id);
      return {id: saved.id, name: saved.title};
    }
    const name = String(message.name || '').trim();
    if (!name || name.length > 60) throw Error('Введите имя профиля до 60 символов.');
    const {scenarios} = await api('/api/awx/scenarios');
    const matches = scenarios.filter(row => row.title === name);
    const target = matches.find(row => row.id === scenario.id) || matches[0];
    if (matches.length > 1 && !matches.some(row => row.id === scenario.id)) throw Error('Есть несколько профилей с таким именем. Сначала выберите нужный в списке.');
    scenario.title = name; $('title').value = name; mark();
    const before = JSON.stringify(scenario), snapshot = structuredClone(scenario);
    snapshot.id = target?.id || crypto.randomUUID().replace(/-/g, '').slice(0, 16);
    const expectedRevision = target ? (target.id === scenario.id ? scenario.revision || 0 : target.revision) : 0;
    const saved = await api('/api/awx/scenario', {scenario: snapshot, expectedRevision});
    if (JSON.stringify(scenario) === before) { dropDraft(); load(saved); }
    else { scenario.id = saved.id; scenario.revision = saved.revision; mark(); }
    await refreshList(saved.id);
    return {id: saved.id, name: saved.title};
  }, 'antistasi'];
}

const script = factory => `(${receiver.toString()})(...(${factory.toString()})());`;
const operationsBridge = script(operationsHandler);
const classicBridge = script(warlordsHandler);
const awxBridge = script(awxHandler);
function embedClassic(html) { return html.replace('</body>', `<script>\n${classicBridge}\n</script></body>`); }
function embedAwx(source) {
  const marker = /\n  init\(\);\r?\n\}\)\(\);\s*$/;
  if (!marker.test(source)) throw Error('Не найдена точка подключения профилей AWX.');
  return source.replace(marker, `\n${awxBridge}\n  init();\n})();\n`);
}
// Authenticated, read-only native preset catalogue. No game status probes or
// duplicate data/mode-profiles store: core.saveSelected remains the writer.
function api(method, url, core = require('./core')) {
  if (method !== 'GET' || url.pathname !== '/api/mode-profiles' || url.searchParams.get('mode') !== 'warlords') throw Error('Неизвестный маршрут профилей режима.');
  const state = core.load();
  const presets = Object.fromEntries(Object.entries(state.presets || {}).filter(([, value]) => value.scenario === 'warlords'));
  // Native applyPreset/save use the complete library, including name-collision
  // checks. Only profiles (the shell dropdown) is filtered by scenario.
  return {profiles: Object.entries(presets).map(([name, selected]) => ({id: name, name, selected})), presets: state.presets || {}, revision: state.revision || 0, selected: Object.hasOwn(presets, state.activePreset) ? state.activePreset : null};
}
module.exports = {api, embedClassic, embedAwx, operationsBridge, classicBridge, awxBridge};
