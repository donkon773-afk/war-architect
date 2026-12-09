(() => {
  'use strict';
  // ScenarioDocument v2 editor. Additive to the existing Russian campaign
  // editor: it reads the same catalogs and never writes v1 drafts/presets.
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  const P = () => window.ANTISTASI_PRESENTATION || null;
  const M = window.ANTISTASI_SCENARIO_MODEL;
  const SIDES = ['Occ', 'Inv', 'Reb', 'Riv', 'Civ'];
  const SIDE_RU = { Occ: 'Оккупанты', Inv: 'Захватчики', Reb: 'Повстанцы — игроки', Riv: 'Соперники', Civ: 'Гражданские' };
  const SUPPORT_RU = { 'native-a3u': 'штатная A3U', 'war-architect-extension': 'расширение War Architect · запуск пока недоступен', blocked: 'заблокирована' };
  const NS_RU = { bases: 'Базы', radar: 'Радары', airDefense: 'ПВО', artillery: 'Артиллерия', cruiseMissiles: 'Крылатые ракеты', ballisticMissiles: 'Баллистические ракеты', aircraft: 'Авиация', dynamicSpawn: 'Динамический спавн' };
  const PERF_RU = { maxLlmRequestsPerMinute: 'Запросов к LLM в минуту', maxPendingLlmRequests: 'Одновременных запросов к LLM', snapshotIntervalSec: 'Интервал снимка, с', maxTrackedContacts: 'Отслеживаемых контактов', maxExtensionPlansPerSide: 'Планов расширений на сторону', serverFpsFloor: 'Нижний порог FPS сервера' };
  const AI_RU = { native: 'Штатный ИИ A3U — без LLM и без внешних узлов', 'one-llm': 'Одна LLM — стратегия и тактика', 'two-llm': 'Две LLM — стратегия и тактика раздельно' };
  const LEGACY_RU = { campaignDraft: 'Черновик кампании', worldSelectionDraft: 'Черновик выбора карты', missionPreset: 'Пресет миссии', controlPreset: 'Пресет запуска Antistasi' };
  const GATE_RU = { 'user-runtime-acceptance-required': 'нужна ручная проверка в игре' };
  const statusRu = code => P()?.formatStatus?.(code) || String(code);
  const withCode = (map, code) => map[code] ? `${map[code]} (${code})` : String(code);
  let doc = null, catalog = null, mapCompat = null, nodes = [], lastCompile = null, mapsWorld = null, dirty = false;
  // Controls that only browse or filter; changing them does not edit the document.
  const NON_DOCUMENT_CONTROLS = new Set(['sdList', 'sdImportCampaign', 'sdImportWorld', 'sdImportPreset', 'sdImportControl', 'sdParamFilter', 'sdMapFilter', 'sdRawJson', 'sdUseLauncherModline']);
  const confirmDiscard = () => !dirty || window.confirm('В документе есть несохранённые изменения. Отбросить их?');

  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, { method, headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) }, body: value ? JSON.stringify(value) : undefined, cache: 'no-store' });
    const data = await response.json();
    if (!response.ok) { const e = Error(data.error || `Код ${response.status}`); e.issues = data.issues || []; throw e; }
    return data;
  };
  const status = text => { $('sdStatus').textContent = text; };
  const el = (tag, props = {}, ...children) => { const n = Object.assign(document.createElement(tag), props); for (const c of children) n.append(c); return n; };
  const paramTitle = p => P()?.formatParamTitle?.(p.key) || p.title || p.key;
  const paramValue = (p, v, i) => { const t = P()?.formatParamValue?.(p.key, v); return t && t !== String(v) ? t : (p.texts[i] || String(v)); };
  const categoryTitle = c => P()?.formatCategoryTitle?.(c) || c;
  const modLines = M.modLines;

  function renderMapOptions() {
    const select = $('sdWorld');
    select.replaceChildren(new Option('— карта не выбрана —', ''));
    const options = mapCompat?.options || [];
    for (const o of options) {
      const opt = new Option(M.mapOptionLabel(o), o.worldId);
      opt.dataset.missionClass = o.missionClass || '';
      select.append(opt);
    }
    if (doc?.world.worldId && !options.some(o => o.worldId === doc.world.worldId)) {
      const orphan = new Option(`${doc.world.worldId} · нет в реестре карт`, doc.world.worldId); orphan.dataset.missionClass = doc.world.missionClass || ''; select.append(orphan);
    }
    $('sdMapStatus').textContent = M.manifestSummary(mapCompat);
    renderMapTable();
  }

  function renderMapTable() {
    const options = mapCompat?.options || [], counts = M.statusCounts(options);
    $('sdMapCounts').textContent = options.length ? M.STATUS_ORDER.map(s => `${M.MAP_STATUS_RU[s].split(' · ')[0]}: ${counts[s]}`).join(' · ') : 'реестр недоступен';
    const rows = M.mapRows(options, $('sdMapFilter').value);
    $('sdMapRows').replaceChildren(...rows.map(r => { const tr = el('tr', {}, el('td', { textContent: `${r.title} (${r.worldId})` }), el('td', { textContent: r.missionClass }), el('td', { textContent: r.statusText }), el('td', { textContent: r.mods }), el('td', { textContent: r.detail })); tr.dataset.status = r.status; return tr; }));
    if (!rows.length) $('sdMapRows').append(el('tr', {}, el('td', { colSpan: 5, textContent: options.length ? 'Нет карт с этим статусом.' : 'Реестр карт недоступен — список карт пуст.' })));
  }

  function renderMapDetail() {
    const worldId = doc?.world.worldId || null;
    $('sdMapDetail').textContent = M.mapDetailLines((mapCompat?.options || []).find(o => o.worldId === worldId) || null, worldId).join('\n');
  }

  async function loadProjectPath() {
    try { $('sdProjectPath').textContent = M.projectPathText(await api('/api/antistasi-project-path')); }
    catch (error) { $('sdProjectPath').textContent = `Папка NeroAI 5.0 [Antistasi]: проверка не выполнена (${error.message}).`; }
  }

  function renderFactions() {
    const root = $('sdFactions'); root.replaceChildren();
    for (const side of SIDES) {
      const select = el('select', { id: `sdFaction${side}` });
      select.append(new Option('— не выбрано —', ''));
      for (const t of catalog?.factionTemplates?.[side] || []) select.append(new Option(`${t.displayName} (${t.key})${t.maps?.length ? ' · карты: ' + t.maps.length : ''}`, t.key));
      root.append(el('label', {}, `${SIDE_RU[side]} (${side})`, select));
    }
  }

  function renderParams() {
    const root = $('sdParams'); root.replaceChildren();
    const params = catalog?.campaignParams || [];
    const groups = new Map();
    for (const p of params) { if (!groups.has(p.category)) groups.set(p.category, []); groups.get(p.category).push(p); }
    for (const [category, list] of groups) {
      const box = el('details', { className: 'sd-param-group' }, el('summary', { textContent: `${categoryTitle(category)} · ${list.length}` }));
      for (const p of list) {
        const select = el('select', { id: `sdParam:${p.key}` });
        select.dataset.key = p.key;
        const defIndex = p.values.findIndex(v => Object.is(v, p.defaultValue));
        select.append(new Option(`— по умолчанию A3U: ${paramValue(p, p.defaultValue, defIndex)} —`, ''));
        p.values.forEach((v, i) => select.append(new Option(paramValue(p, v, i), String(v))));
        const label = el('label', { className: 'sd-param', title: `${p.key}${P()?.formatParamDescription?.(p.key) ? ' — ' + P().formatParamDescription(p.key) : ''}` }, paramTitle(p), select);
        label.dataset.search = `${paramTitle(p)} ${p.key} ${categoryTitle(category)}`.toLowerCase();
        box.append(label);
      }
      root.append(box);
    }
    $('sdParamCount').textContent = `${params.length} выбираемых параметров A3U; ${catalog?.blockedParamKeys?.length || 0} неоднозначных недоступны: ${(catalog?.blockedParamKeys || []).join(', ')}.`;
  }

  function renderNodes() {
    for (const role of ['strategy', 'tactical']) {
      const select = $(`sdNode-${role}`), current = select.value;
      select.replaceChildren(new Option('— узел не выбран —', ''));
      for (const n of nodes) select.append(new Option(n.label || n.id, n.id));
      select.value = current;
    }
  }

  function renderExtensions() {
    const root = $('sdExtensions'); root.replaceChildren();
    for (const ns of Object.keys(NS_RU)) {
      root.append(el('fieldset', { className: 'sd-extension' },
        el('legend', { textContent: `${NS_RU[ns]} · только черновик · в игре не исполняется` }),
        el('label', { className: 'check' }, el('input', { type: 'checkbox', id: `sdExtPlanned-${ns}` }), ' Запланировано (только замысел, в игре ничего не включается)'),
        el('label', {}, 'Заметки', el('textarea', { id: `sdExtNotes-${ns}`, rows: 2, maxLength: 2000 })),
        el('label', {}, 'Записи (JSON-массив объектов)', el('textarea', { id: `sdExtEntries-${ns}`, rows: 3, spellcheck: false }))));
    }
  }

  function renderPerformance() {
    const root = $('sdPerformance'); root.replaceChildren();
    for (const [key, label] of Object.entries(PERF_RU)) root.append(el('label', {}, label, el('input', { type: 'number', id: `sdPerf-${key}`, step: 1 })));
  }

  function fillMods() {
    const policy = doc.mods.perWorld[doc.world.worldId || ''] || { requiredMods: [], allowedMods: [], conflicts: [], unlistedMods: 'block' };
    $('sdModsWorld').textContent = doc.world.worldId ? `Политика модов для ${doc.world.worldId}` : 'Выберите карту, чтобы задать её моды.';
    for (const id of ['sdModsRequired', 'sdModsAllowed', 'sdModsConflicts', 'sdModsUnlisted', 'sdModsFromLauncher']) $(id).disabled = !doc.world.worldId;
    $('sdModsRequired').value = policy.requiredMods.join('\n');
    $('sdModsAllowed').value = policy.allowedMods.join('\n');
    $('sdModsConflicts').value = policy.conflicts.map(c => `${c.a} | ${c.b}${c.reason ? ' | ' + c.reason : ''}`).join('\n');
    $('sdModsUnlisted').value = policy.unlistedMods;
    const option = (mapCompat?.options || []).find(o => o.worldId === doc.world.worldId), required = option?.requiredModRefs || option?.requiredMods || [];
    $('sdModsManifest').textContent = required.length ? `Из реестра карт обязательны: ${required.map(M.modRefText).join('; ')}. Workshop ID сверяется с meta.cpp папок из списка запуска.` : 'Реестр карт не требует дополнительных модов (или карта не выбрана).';
    mapsWorld = doc.world.worldId;
  }

  function fill() {
    $('sdTitle').value = doc.title;
    $('sdWorld').value = doc.world.worldId || '';
    $('sdMissionClass').textContent = doc.world.missionClass || '—';
    for (const side of SIDES) { const s = $(`sdFaction${side}`); if (s) s.value = doc.sides.factionTemplates[side] || ''; }
    for (const select of document.querySelectorAll('#sdParams select')) select.value = Object.hasOwn(doc.a3uParams, select.dataset.key) ? String(doc.a3uParams[select.dataset.key]) : '';
    for (const radio of document.querySelectorAll('input[name="sdAiMode"]')) radio.checked = radio.value === doc.ai.mode;
    for (const role of ['strategy', 'tactical']) { const p = doc.ai.profiles[role]; $(`sdNode-${role}`).value = p?.nodeId || ''; $(`sdModel-${role}`).value = p?.model || ''; }
    $('sdTemperature').value = doc.ai.temperature; $('sdMaxTokens').value = doc.ai.maxTokens;
    for (const key of Object.keys(PERF_RU)) $(`sdPerf-${key}`).value = doc.performance.values[key];
    for (const ns of Object.keys(NS_RU)) { const e = doc.extensions[ns]; $(`sdExtPlanned-${ns}`).checked = e.planned; $(`sdExtNotes-${ns}`).value = e.notes; $(`sdExtEntries-${ns}`).value = JSON.stringify(e.entries, null, 1); }
    fillMods(); updateAiVisibility(); renderLegacy(); renderMapDetail();
    $('sdSave').disabled = false; $('sdValidate').disabled = false; $('sdCompile').disabled = false; $('sdExport').disabled = false;
    dirty = false;
    $('sdDocInfo').textContent = `${doc.id.slice(0, 8)} · рев. ${doc.revision}${doc.revision === 0 ? ' · не сохранён' : ''}`;
  }

  function collectMods() {
    if (!mapsWorld) return;
    const conflicts = M.parseConflicts($('sdModsConflicts').value);
    const policy = { requiredMods: modLines($('sdModsRequired').value), allowedMods: modLines($('sdModsAllowed').value), conflicts, unlistedMods: $('sdModsUnlisted').value };
    if (!policy.requiredMods.length && !policy.allowedMods.length && !conflicts.length && policy.unlistedMods === 'block') delete doc.mods.perWorld[mapsWorld];
    else doc.mods.perWorld[mapsWorld] = policy;
  }

  function collect() {
    const next = structuredClone(doc);
    const prev = doc; doc = next;
    try {
      next.title = $('sdTitle').value;
      collectMods();
      for (const side of SIDES) next.sides.factionTemplates[side] = $(`sdFaction${side}`)?.value || null;
      next.a3uParams = {};
      for (const select of document.querySelectorAll('#sdParams select')) if (select.value !== '') next.a3uParams[select.dataset.key] = Number(select.value);
      next.ai.mode = document.querySelector('input[name="sdAiMode"]:checked')?.value || 'native';
      for (const role of ['strategy', 'tactical']) { const nodeId = $(`sdNode-${role}`).value, model = $(`sdModel-${role}`).value.trim(); next.ai.profiles[role] = nodeId && model ? { nodeId, model } : null; }
      next.ai.temperature = Number($('sdTemperature').value); next.ai.maxTokens = Number($('sdMaxTokens').value);
      for (const key of Object.keys(PERF_RU)) next.performance.values[key] = Number($(`sdPerf-${key}`).value);
      for (const ns of Object.keys(NS_RU)) {
        let entries;
        try { entries = JSON.parse($(`sdExtEntries-${ns}`).value || '[]'); } catch { throw Error(`${NS_RU[ns]}: записи должны быть JSON-массивом.`); }
        next.extensions[ns] = { status: 'draft-only', actuator: 'disabled', planned: $(`sdExtPlanned-${ns}`).checked, notes: $(`sdExtNotes-${ns}`).value, entries };
      }
      return next;
    } catch (error) { doc = prev; throw error; }
  }

  function updateAiVisibility() {
    const mode = document.querySelector('input[name="sdAiMode"]:checked')?.value || 'native';
    $('sdProfile-strategy').hidden = mode === 'native';
    $('sdProfile-tactical').hidden = mode !== 'two-llm';
    $('sdAiNote').textContent = mode === 'native' ? 'Штатный режим: мост, модели и аддон NeroAI не используются; ботами управляет только штатный ИИ A3U. Сохранённые настройки LLM не удаляются.' : mode === 'one-llm' ? 'Одна модель через мост NeroAI. Доступна ли модель, выяснится только при запуске игры.' : 'Две модели через мост NeroAI: отдельные узлы для стратегии и тактики. Доступность моделей выяснится только при запуске игры.';
  }

  function renderLegacy() {
    const l = doc.legacy;
    $('sdLegacy').textContent = l.imports.length ? l.imports.map(r => `${LEGACY_RU[r.kind] || r.kind}${r.id ? ' ' + r.id.slice(0, 8) : ''}${r.revision ? ' · рев. ' + r.revision : ''} · sha256 ${r.sha256.slice(0, 12)}…`).join('\n') + '\nИсходные записи сохранены в документе без изменений; старые файлы не перезаписаны.' : 'Документ создан без импорта старых записей.';
  }

  function compileSummary(r) {
    const lines = [`Проверка запуска: ${r.status === 'ready' ? 'пройдена — эту ревизию можно выбрать для запуска (в игру ещё ничего не передано)' : 'есть блокеры — запуск невозможен'}`];
    if (r.world) lines.push(`Карта: ${r.world.worldId}${r.world.missionClass ? ' / ' + r.world.missionClass : ''} · ${SUPPORT_RU[r.world.supportMode] || r.world.supportMode}`);
    lines.push(`Реестр карт: ${withCode(M.MANIFEST_STATUS_RU, r.mapManifest.status)}`);
    lines.push(`ИИ: ${AI_RU[r.ai.mode]}${r.ai.endpoints.length ? ' · ' + r.ai.endpoints.map(e => `${e.role}=${e.nodeId}/${e.model}`).join(', ') : ''} · обращений к LLM при проверке: ${r.ai.llmCallsDuringCompile}`);
    lines.push(`Параметры A3U: изменено ${r.overrideCount}, итоговых ${r.effectiveParams ? Object.keys(r.effectiveParams).length : '—'}`);
    lines.push(`Моды: обязательны ${r.modLock.requiredMods.join(', ') || '—'} · моды вне списков: ${r.modLock.unlistedMods === 'block' ? 'запрещены' : 'разрешены'} · проверка модов: ${statusRu(r.modPreflight.status)}`);
    lines.push('Расширения War Architect: только черновик, в игре ничего не исполняется.');
    if (r.blockers.length) { lines.push('', 'Блокеры (коды):'); for (const b of r.blockers) lines.push(`  • ${b.code}${b.side ? ' ' + b.side : ''}${b.role ? ' ' + b.role : ''}${b.modId ? ' ' + b.modId : ''}${b.modIds ? ' ' + b.modIds.join(' ↔ ') : ''}${b.key ? ' ' + b.key : ''}${b.worldId ? ' ' + b.worldId : ''}${b.reasons?.length ? ' — ' + b.reasons.join('; ') : ''}${b.message ? ' — ' + b.message : ''}`); }
    lines.push('', `Передача в игру: ${statusRu(r.delivery.status)} · условие: ${withCode(GATE_RU, r.delivery.gate)}`, 'Факт реального запуска здесь не фиксируется: его подтверждает только сама игра.');
    return lines.join('\n');
  }
  function showCompile() { if (lastCompile) $('sdPreview').textContent = $('sdRawJson').checked ? JSON.stringify(lastCompile, null, 2) : compileSummary(lastCompile); }

  async function loadList() {
    const select = $('sdList');
    select.replaceChildren(new Option('Загрузка…', ''));
    try {
      const rows = await api('/api/antistasi-scenario-documents');
      select.replaceChildren(new Option(rows.length ? 'Выберите сохранённый документ' : 'Сохранённых документов нет', ''));
      for (const r of rows) select.append(new Option(r.kind === 'storage-error' ? `⚠ ${r.fileName} · ${r.code}` : `${r.title} · ${r.worldId || 'без карты'} · ${AI_RU[r.aiMode]?.split(' — ')[0] || r.aiMode} · рев. ${r.revision}`, r.kind === 'storage-error' ? '' : r.id));
    } catch (error) { select.replaceChildren(new Option('Список недоступен', '')); status(`Не удалось загрузить список: ${error.message}`); }
  }

  async function loadImportSources() {
    const fillSelect = (id, rows, label) => { const s = $(id); s.replaceChildren(new Option('— не импортировать —', '')); for (const r of rows) if (r.id && r.kind !== 'storage-error') s.append(new Option(label(r), r.id)); };
    try {
      const [campaigns, worlds, presets, state] = await Promise.all([api('/api/antistasi-campaign-drafts'), api('/api/antistasi-world-selection-drafts'), api('/api/antistasi-mission-presets'), api('/api/state')]);
      fillSelect('sdImportCampaign', campaigns, r => `${r.id.slice(0, 8)} · рев. ${r.revision} · фракций: ${r.factionCount} · параметров: ${r.parameterCount}`);
      fillSelect('sdImportWorld', worlds, r => `${r.id.slice(0, 8)} · рев. ${r.revision} · ${r.worldId || 'карта не выбрана'}`);
      fillSelect('sdImportPreset', presets, r => `${r.id.slice(0, 8)} · рев. ${r.revision} · ${r.worldId}`);
      const s = $('sdImportControl'); s.replaceChildren(new Option('— не импортировать —', ''));
      for (const [name, value] of Object.entries(state.presets || {})) if (value?.scenario === 'antistasi') s.append(new Option(`${name} · ${value.mode}`, name));
    } catch (error) { status(`Источники импорта недоступны: ${error.message}`); }
  }

  async function load() {
    status('Загрузка каталога A3U, реестра карт и узлов…');
    try {
      [catalog, mapCompat, nodes] = await Promise.all([api('/api/antistasi-campaign-source-catalog'), api('/api/antistasi-map-compat'), api('/api/antistasi-ai-nodes')]);
      if (!catalog.ready) status(`Каталог A3U недоступен (${catalog.status}); сохранение документа заблокировано.`);
      renderFactions(); renderParams(); renderNodes(); renderExtensions(); renderPerformance(); renderMapOptions();
      doc = await api('/api/antistasi-scenario-document-blank'); fill();
      if (catalog.ready) status('Новый документ (не сохранён). Правки меняют только черновик в Control Center, не игру.');
      await Promise.all([loadList(), loadImportSources(), loadProjectPath()]);
    } catch (error) { status(`Редактор недоступен: ${error.message}`); }
  }

  // 30.10 (A19): tell the main panel a new revision exists, so its launch binding to an older revision is dropped.
  function notifySaved(saved) { try { if (window.parent && window.parent !== window) window.parent.postMessage({ source: 'nero-scenario-document', type: 'saved', id: saved.id, revision: saved.revision }, window.location.origin); } catch { /* standalone page */ } }

  $('sdNew').onclick = async () => { if (!confirmDiscard()) return; try { doc = await api('/api/antistasi-scenario-document-blank'); renderMapOptions(); fill(); lastCompile = null; $('sdPreview').textContent = 'Проверка запуска ещё не выполнялась. Она ничего не запускает и не передаёт в игру.'; status('Новый документ (не сохранён).'); } catch (e) { status(e.message); } };
  $('sdOpen').onclick = async () => { const id = $('sdList').value; if (!id || !confirmDiscard()) return; try { doc = await api(`/api/antistasi-scenario-document?id=${encodeURIComponent(id)}`); renderMapOptions(); fill(); status(`Открыт документ, рев. ${doc.revision}.`); } catch (e) { status(`Не удалось открыть: ${e.message}`); } };
  $('sdSave').onclick = async () => {
    try { const value = collect(); doc = await api('/api/antistasi-scenario-document', 'POST', value); fill(); status(`Сохранено · рев. ${doc.revision}. Это черновик в Control Center: старые черновики и пресеты не изменялись, в игру ничего не передано.`); notifySaved(doc); await loadList(); }
    catch (e) { status(`Не сохранено: ${e.message}${e.issues?.length ? ' · ' + e.issues.map(i => i.code).join(', ') : ''}${/другом окне/.test(e.message) ? ' Несохранённые правки остаются на экране; сохранённая версия на диске не изменена.' : ''}`); }
  };
  $('sdValidate').onclick = async () => {
    try {
      const r = await api('/api/antistasi-scenario-document-validate', 'POST', collect());
      status(r.valid ? 'Документ проходит проверку структуры и каталога A3U (не сохранён, в игру ничего не передано).' : `Документ не проходит проверку (${r.stage === 'structure' ? 'структура' : 'каталог A3U'}): ${r.error}${r.issues.length ? ' · ' + r.issues.map(i => i.code + (i.key ? ':' + i.key : i.side ? ':' + i.side : '')).join(', ') : ''}`);
    } catch (e) { status(`Проверка не выполнена: ${e.message}`); }
  };
  $('sdImport').onclick = async () => {
    const refs = {};
    if ($('sdImportCampaign').value) refs.campaignDraft = { id: $('sdImportCampaign').value };
    if ($('sdImportWorld').value) refs.worldSelectionDraft = { id: $('sdImportWorld').value };
    if ($('sdImportPreset').value) refs.missionPreset = { id: $('sdImportPreset').value };
    if ($('sdImportControl').value) refs.controlPreset = { name: $('sdImportControl').value };
    if (!Object.keys(refs).length) { status('Выберите хотя бы одну запись для импорта.'); return; }
    if (!confirmDiscard()) return;
    try { doc = await api('/api/antistasi-scenario-document-import', 'POST', refs); renderMapOptions(); fill(); status('Импортировано в новый документ (не сохранён). Исходные записи не изменены.'); }
    catch (e) { status(`Импорт не выполнен: ${e.message}`); }
  };
  $('sdCompile').onclick = async () => {
    try {
      const value = collect(); status('Сборка и проверка запуска (игра не запускается, к LLM не обращаемся)…');
      lastCompile = await api('/api/antistasi-scenario-document-compile', 'POST', { document: value, useLauncherModline: $('sdUseLauncherModline').checked });
      showCompile(); status(lastCompile.status === 'ready' ? 'Проверка запуска пройдена: документ собирается без блокеров. В игру ничего не передано, игра не запускалась.' : `Проверка запуска не пройдена, блокеров: ${lastCompile.blockers.length}. Подробности ниже.`);
    } catch (e) { status(`Проверка запуска не выполнена: ${e.message}`); }
  };
  $('sdExport').onclick = async () => {
    try { const r = await api('/api/antistasi-scenario-document-export', 'POST', collect()); lastCompile = null; $('sdPreview').textContent = Object.keys(r).length ? JSON.stringify(r, null, 2) : 'В документе нет импортированных записей v1.'; status('Предпросмотр выгрузки в старые записи (v1). Файлы не записываются; изменённые записи сохраняйте в их собственных редакторах.'); }
    catch (e) { status(`Выгрузка не выполнена: ${e.message}`); }
  };
  $('sdWorld').addEventListener('change', () => {
    try { collectMods(); } catch (e) { $('sdWorld').value = doc.world.worldId || ''; status(e.message); return; }
    const opt = $('sdWorld').selectedOptions[0];
    doc.world = $('sdWorld').value ? { worldId: $('sdWorld').value, missionClass: opt?.dataset.missionClass || null } : { worldId: null, missionClass: null };
    $('sdMissionClass').textContent = doc.world.missionClass || '—'; fillMods(); renderMapDetail(); dirty = true;
  });
  $('sdModsFromLauncher').onclick = async () => {
    try {
      const value = collect();
      const r = await api('/api/antistasi-scenario-document-compile', 'POST', { document: value, useLauncherModline: true });
      const extra = M.launcherExtras(r);
      $('sdModsAllowed').value = [...new Set([...modLines($('sdModsAllowed').value), ...extra])].join('\n');
      dirty = true; status(`В разрешённые добавлено ${extra.length} модов из текущего списка запуска (только в документ; список запуска не изменён).`);
    } catch (e) { status(`Список модов запуска недоступен: ${e.message}`); }
  };
  for (const radio of document.querySelectorAll('input[name="sdAiMode"]')) radio.addEventListener('change', updateAiVisibility);
  $('sdParamFilter').addEventListener('input', () => { const q = $('sdParamFilter').value.trim().toLowerCase(); for (const l of document.querySelectorAll('#sdParams .sd-param')) l.hidden = Boolean(q) && !l.dataset.search.includes(q); for (const g of document.querySelectorAll('#sdParams details')) { if (q) g.open = true; } });
  $('sdRawJson').addEventListener('change', showCompile);
  $('sdMapFilter').addEventListener('change', renderMapTable);
  const editor = document.querySelector('.scenario-document-editor');
  for (const type of ['input', 'change']) editor.addEventListener(type, event => { const key = event.target?.id || event.target?.name; if (doc && key && !NON_DOCUMENT_CONTROLS.has(key)) dirty = true; });
  window.addEventListener('beforeunload', event => { if (dirty) { event.preventDefault(); event.returnValue = ''; } });
  load();
})();
