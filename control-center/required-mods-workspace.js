'use strict';

(() => {
  const sharedFields = new Set(['world', 'playerSide', 'duration', 'reinforcementDelay', 'hour', 'overcast']);
  const fieldTimers = new Map();
  const pendingFields = new Set();
  const localOnlyFields = new Set();
  const pendingRequests = new Set();
  const queuedValues = new Map();
  let state = null;
  let appliedRevision = -1;
  let initialized = false;
  let localModsOnly = false;
  let pollTimer = null;
  let channel = null;

  const byFieldId = {
    world: 'world', playerSide: 'playerSide', duration: 'duration',
    reinforcementDelay: 'reinforcementDelay', hour: 'hour', overcast: 'overcast'
  };
  const labelFor = { world: 'карта', playerSide: 'сторона игрока', duration: 'длительность', reinforcementDelay: 'интервал подкреплений', hour: 'время начала', overcast: 'облачность', extraMods: 'список модов' };

  function el(id) { return document.getElementById(id); }
  function sameList(a, b) { return Array.isArray(a) && Array.isArray(b) && a.length === b.length && [...a].sort().every((value, index) => value === [...b].sort()[index]); }
  function statusText(text, error = false) {
    const target = el('operationsSharedStatus');
    if (!target) return;
    target.textContent = text;
    target.dataset.state = error ? 'error' : 'ok';
  }
  function makeStatus() {
    if (el('operationsSharedStatus')) return;
    const box = document.createElement('section');
    box.id = 'operationsSharedSettings';
    box.setAttribute('aria-label', 'Общие настройки и единый список модов');
    box.style.cssText = 'display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin:10px 0;padding:10px 13px;border:1px solid #56624c;background:#1c271e;color:#e2e6db;font-size:12px';
    const title = document.createElement('strong');
    title.textContent = 'ПРЕДПРОСМОТР · ОБЩИЙ ПРОФИЛЬ';
    title.style.cssText = 'color:#c2ba8a;letter-spacing:1px';
    const nav = document.createElement('nav');
    nav.setAttribute('aria-label', 'Режимы операций');
    nav.style.cssText = 'display:flex;gap:6px;flex-wrap:wrap';
    for (const [route, label] of [['/operations','Воздушные'],['/ground','Штурм'],['/campaign','Кампания'],['/becti','BECTI']]) {
      const link = document.createElement('a'); link.href = route; link.textContent = label;
      link.style.cssText = 'padding:4px 8px;border:1px solid #56624c;color:#d9decf;text-decoration:none';
      if (location.pathname === route || (route === '/operations' && location.pathname === '/')) { link.setAttribute('aria-current','page'); link.style.background = '#394733'; }
      nav.append(link);
    }
    const info = document.createElement('span');
    info.textContent = 'Настройки и моды синхронизируются между редакторами. Сборка, установка миссии и запуск игры в этой копии отключены.';
    info.style.flex = '1 1 520px';
    const live = document.createElement('span');
    live.id = 'operationsSharedStatus';
    live.setAttribute('aria-live', 'polite');
    live.textContent = 'Подключение общих настроек…';
    box.append(title, nav, info, live);
    const header = document.querySelector('body > header');
    (header || document.body.firstElementChild || document.body).insertAdjacentElement('afterend', box);
  }

  function api(url, data) {
    if (typeof globalThis.api !== 'function') return Promise.reject(Error('Связь с Operations ещё не готова.'));
    return globalThis.api(url, data);
  }
  async function updateApi(data) {
    for (let attempt = 0; ; attempt++) {
      try { return await api('/api/workspace-settings', data); }
      catch (error) {
        if (attempt >= 5 || !error.message.includes('сохраняются в другом окне')) throw error;
        await new Promise(resolve => setTimeout(resolve, 90 * (attempt + 1)));
      }
    }
  }

  function compatible(field, value) {
    if (field !== 'world') return true;
    if (location.pathname === '/becti') return false;
    return Array.isArray(bootstrap.worlds) && bootstrap.worlds.some(world => world.size >= 18000 && world.id.toLowerCase() === String(value).toLowerCase());
  }

  function applySettings(next, source = 'обновлены') {
    if (!next || !Number.isSafeInteger(next.revision) || next.revision < appliedRevision) return false;
    if (state && next.revision === state.revision && JSON.stringify(next.values) === JSON.stringify(state.values) && sameList(next.extraMods, state.extraMods)) return false;
    state = structuredClone(next);
    appliedRevision = Math.max(appliedRevision, next.revision);
    const changed = [];
    for (const [field, value] of Object.entries(state.values || {})) {
      if (!sharedFields.has(field) || !Object.hasOwn(draft, field) || pendingFields.has(field) || localOnlyFields.has(field)) continue;
      if (!compatible(field, value)) continue;
      if (draft[field] !== value) { draft[field] = value; changed.push(field); }
    }
    if (Array.isArray(state.extraMods) && !localModsOnly && !pendingFields.has('extraMods') && !sameList(draft.extraMods || [], state.extraMods)) {
      draft.extraMods = [...state.extraMods];
      changed.push('extraMods');
    }
    if (changed.length) {
      if (typeof mark === 'function' && typeof record !== 'undefined' && record) mark();
      if (typeof fill === 'function') fill();
      else if (typeof summary === 'function') summary();
    }
    renderMods();
    statusText(`Общие настройки ${source} · версия ${state.revision}${changed.length ? ' · изменено: ' + changed.map(key => labelFor[key] || key).join(', ') : ''}.`);
    return true;
  }

  async function fetchLatest() {
    const latest = await api('/api/workspace-settings');
    applySettings(latest, 'проверены');
  }

  async function commitField(field, value) {
    queuedValues.delete(field);
    if (!state || !sharedFields.has(field)) { pendingFields.delete(field); return; }
    if (field === 'world' && !compatible(field, value)) {
      pendingFields.delete(field); localOnlyFields.add(field);
      statusText('Эта карта доступна не во всех режимах. Она останется настройкой текущего сценария.', false);
      return;
    }
    if (state.values?.[field] === value) { pendingFields.delete(field); localOnlyFields.delete(field); return; }
    const request = updateApi({ field, value }).then(next => {
      localOnlyFields.delete(field);
      applySettings(next, 'сохранены');
      try { channel?.postMessage({ revision: next.revision }); } catch {}
    }).catch(error => {
      localOnlyFields.add(field);
      statusText(`Не удалось синхронизировать ${labelFor[field] || field}; значение останется в этом сценарии: ${error.message}`, true);
    }).finally(() => pendingFields.delete(field));
    pendingRequests.add(request);
    try { await request; } finally { pendingRequests.delete(request); }
  }

  function queueField(field) {
    if (!initialized || !sharedFields.has(field) || !Object.hasOwn(draft, field)) return;
    const value = draft[field];
    queuedValues.set(field, value);
    pendingFields.add(field);
    clearTimeout(fieldTimers.get(field));
    if (field === 'world' && !compatible(field, value)) {
      pendingFields.delete(field); localOnlyFields.add(field);
      statusText('Эта карта доступна не во всех режимах. Она остаётся локальной для текущего сценария.', false);
      return;
    }
    fieldTimers.set(field, setTimeout(() => { void commitField(field, queuedValues.get(field)); }, 320));
  }

  async function flush() {
    for (const [field, value] of [...queuedValues]) {
      clearTimeout(fieldTimers.get(field));
      void commitField(field, value);
    }
    while (pendingRequests.size) await Promise.all([...pendingRequests]);
    if (localModsOnly) throw Error('Список модов пока не сохранён: устраните отмеченный конфликт перед сохранением операции.');
  }

  async function changeMods(add, remove, current) {
    draft.extraMods = [...current];
    for (const id of remove) draft.extraMods = draft.extraMods.filter(item => item !== id);
    for (const id of add) if (!draft.extraMods.includes(id)) draft.extraMods.push(id);
    if (typeof mark === 'function') mark();
    renderMods();
    pendingFields.add('extraMods'); localModsOnly = false;
    const request = updateApi({ add, remove, baseExtraMods: current }).then(next => {
      localModsOnly = false;
      applySettings(next, 'сохранены');
      try { channel?.postMessage({ revision: next.revision }); } catch {}
    }).catch(error => {
      localModsOnly = true;
      statusText(`Набор модов не сохранён: ${error.message}`, true);
    }).finally(() => pendingFields.delete('extraMods'));
    pendingRequests.add(request);
    try { await request; } finally { pendingRequests.delete(request); }
  }

  function requiredMods() {
    const rows = NeroModPolicy.requirements(draft, bootstrap.mods || []);
    const required = new Set(rows.filter(row => row.id).map(row => row.id));
    const catalogs = [...(bootstrap.catalog || []), ...(bootstrap.equipmentCatalog || []), ...(bootstrap.trucks || [])];
    for (const side of draft.sides || []) {
      for (const id of [...(side.classes || []), side.truckClass, ...(side.shop || []).map(row => row.class)]) {
        const item = catalogs.find(entry => entry.class === id);
        if (item?.modPath) required.add(item.modPath);
      }
      for (const gear of side.gear || []) {
        const item = bootstrap.gearCatalog?.find(entry => entry.class === gear.class && entry.kind === gear.kind);
        if (item?.modPath) required.add(item.modPath);
      }
    }
    return { rows, required };
  }

  function renderMods() {
    if (!bootstrap || !draft || !Array.isArray(bootstrap.mods) || typeof NeroModPolicy === 'undefined') return;
    let root = el('extraMods');
    if (!root) {
      let panel = document.querySelector('[data-required-mod-panel]');
      if (!panel) {
        panel = document.createElement('details');
        panel.dataset.requiredModPanel = '';
        const title = document.createElement('summary');
        title.textContent = 'Единый профиль модов';
        panel.append(title);
        document.querySelector('[data-page="main"] .card')?.append(panel);
      }
      root = panel.querySelector('.required-mod-content');
      if (!root) { root = document.createElement('div'); root.className = 'required-mod-content'; panel.append(root); }
    }
    root.replaceChildren();
    const { rows, required } = requiredMods();
    const notice = document.createElement('p');
    notice.className = 'small';
    notice.textContent = 'Этот список один для воздушного, наземного, кампанийного и BECTI редакторов. Обязательные зависимости добавляются автоматически; одинаковые пути сводятся к одной записи.';
    root.append(notice);
    const row = (name, checked, disabled, reason, onchange) => {
      const label = document.createElement('label'), checkbox = document.createElement('input');
      label.className = 'check'; checkbox.type = 'checkbox'; checkbox.checked = checked; checkbox.disabled = disabled; checkbox.setAttribute('aria-label', name);
      if (onchange) checkbox.onchange = onchange;
      const text = document.createElement('span'), help = document.createElement('small');
      text.textContent = name; help.style.display = 'block'; help.textContent = reason; label.append(checkbox, text); text.append(help); root.append(label);
      return checkbox;
    };
    const lock = document.createElement('label'), lockBox = document.createElement('input');
    lock.className = 'check'; lockBox.type = 'checkbox'; lockBox.checked = true; lockBox.disabled = true;
    lockBox.setAttribute('aria-label', 'Обязательные моды включены всегда');
    lock.append(lockBox, document.createTextNode('Обязательные моды включены автоматически')); root.append(lock);
    for (const entry of rows) row(entry.label + (entry.generated ? ' · собирается автоматически' : entry.id ? ' · обязательно' : ' · не установлено'), !!entry.id || !!entry.generated, true, entry.reason);
    const listed = new Set(rows.map(entry => entry.id).filter(Boolean));
    for (const mod of bootstrap.mods.filter(item => required.has(item.id) && !listed.has(item.id))) row(mod.label + ' · требуется составом', true, true, 'Используется выбранной техникой, пехотой или снаряжением.');

    const selected = new Set(localModsOnly ? (draft.extraMods || []) : Array.isArray(state?.extraMods) ? state.extraMods : (draft.extraMods || []));
    const optional = bootstrap.mods.filter(mod => !required.has(mod.id));
    const compatibleOptional = optional.filter(mod => !mod.excludedFromAll);
    const excludedOptional = optional.filter(mod => mod.excludedFromAll);
    const all = row('Включить все совместимые дополнительные моды', compatibleOptional.length > 0 && compatibleOptional.every(mod => selected.has(mod.id)), compatibleOptional.length === 0, `Обязательные моды включаются отдельно. Из списка исключены ${excludedOptional.length} взаимоисключающих версий; их причины указаны ниже.`, async () => {
      const next = new Set(selected);
      if (all.checked) {
        for (const mod of compatibleOptional) next.add(mod.id);
        for (const mod of excludedOptional) next.delete(mod.id);
      } else for (const mod of optional) next.delete(mod.id);
      const add = [...next].filter(id => !selected.has(id)), remove = [...selected].filter(id => !next.has(id));
      await changeMods(add, remove, [...selected]);
    });
    all.indeterminate = compatibleOptional.some(mod => selected.has(mod.id)) && !all.checked;
    for (const mod of optional) {
      const suffix = mod.excludedFromAll ? ' · конфликтующий вариант' : '';
      const reason = mod.excludedFromAll ? mod.conflictReason : 'Выбор сохраняется в общем профиле и сразу появляется в остальных редакторах.';
      const checkbox = row(mod.label + suffix, selected.has(mod.id), false, reason, async () => {
        const add = checkbox.checked ? [mod.id] : [], remove = checkbox.checked ? [] : [mod.id];
        await changeMods(add, remove, [...selected]);
      });
    }
    const installedIds = new Set(bootstrap.mods.map(mod => mod.id));
    for (const missing of selected) if (!installedIds.has(missing) && !required.has(missing)) {
      const label = String(missing).split(/[\\/]/).filter(Boolean).pop() || 'Неизвестный мод';
      const checkbox = row('Не найден: ' + label, true, false, 'Папка мода переместилась или удалена. Снимите отметку, чтобы убрать устаревшую запись из общего профиля.', async () => {
        await changeMods([], [missing], [...selected]);
      });
      checkbox.dataset.missingMod = 'true';
    }
    let preflight = el('operationsModPreflight');
    if (!preflight) {
      preflight = document.createElement('button'); preflight.type = 'button'; preflight.id = 'operationsModPreflight';
      preflight.textContent = 'Проверить совместимость модов'; preflight.style.marginTop = '10px'; root.append(preflight);
      const result = document.createElement('p'); result.id = 'operationsModPreflightResult'; result.className = 'small'; root.append(result);
      preflight.onclick = async () => {
        preflight.disabled = true; result.textContent = 'Проверяю обязательные зависимости и единый список…';
        try {
          await flush();
          const report = await api('/api/operation-preflight', { design: structuredClone(draft) });
          result.textContent = `Готово: ${report.count} уникальных папок · обязательных ${report.requiredCount} · выбранных ${report.selectedCount} · Workshop ${report.workshopCount}.`;
          statusText('Предварительная проверка модов пройдена. Список проверяется ещё раз перед сборкой.');
        } catch (error) {
          result.textContent = error.message; statusText(`Сборка заблокирована: ${error.message}`, true);
        } finally { preflight.disabled = false; }
      };
    }
    if (state?.extraMods === null) {
      const legacy = document.createElement('p'); legacy.className = 'small';
      legacy.textContent = 'При открытии старой операции её выбор модов переносится в общий список; дальнейшие изменения видны во всех режимах.';
      root.append(legacy);
    }
  }

  async function initialize() {
    if (initialized || typeof bootstrap === 'undefined' || !bootstrap || typeof draft === 'undefined' || !draft) return false;
    initialized = true;
    makeStatus();
    window.NeroOP_renderMods = renderMods;
    if (typeof fill === 'function') {
      const originalFill = fill;
      fill = function (...args) { const result = originalFill.apply(this, args); renderMods(); return result; };
    }
    if (typeof renderAdvanced === 'function') {
      const originalAdvanced = renderAdvanced;
      renderAdvanced = function (...args) { const result = originalAdvanced.apply(this, args); renderMods(); return result; };
    }
    try {
      state = await api('/api/workspace-settings');
      const seedValues = {};
      for (const field of sharedFields) if (Object.hasOwn(draft, field) && !Object.hasOwn(state.values || {}, field) && compatible(field, draft[field])) seedValues[field] = draft[field];
      if (Object.keys(seedValues).length) state = await updateApi({ seedValues });
      if (state.extraMods === null && typeof record !== 'undefined' && Array.isArray(record?.design?.extraMods)) {
        state = await updateApi({ seedExtraMods: record.design.extraMods });
      }
      applySettings(state, 'подключены');
    } catch (error) {
      statusText(`Общий профиль временно недоступен: ${error.message}`, true);
    }
    document.addEventListener('input', event => {
      const field = byFieldId[event.target?.id];
      if (field && event.target.tagName !== 'SELECT') queueField(field);
    });
    document.addEventListener('change', event => {
      const field = byFieldId[event.target?.id];
      if (field && event.target.tagName === 'SELECT') queueField(field);
      if (event.target?.dataset?.experiment) renderMods();
    });
    try { channel = new BroadcastChannel('neroai-operations-workspace-v1'); channel.onmessage = () => void fetchLatest().catch(() => {}); } catch {}
    pollTimer = setInterval(() => { if (!pendingFields.size) void fetchLatest().catch(error => statusText(`Синхронизация приостановлена: ${error.message}`, true)); }, 1800);
    if (typeof save === 'function') {
      const originalSave = save;
      save = async function (...args) { await flush(); return originalSave.apply(this, args); };
    }
    renderMods();
    return true;
  }

  window.NeroOP_flushShared = flush;
  window.NeroOP_renderMods = renderMods;
  let attempts = 0;
  const ready = setInterval(() => {
    if (++attempts > 100 || initialize()) clearInterval(ready);
  }, 100);
})();
