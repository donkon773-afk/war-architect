(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  let plan = null, selectedMarker = null, dirty = false, busy = false, defenseProfile = null, defenseDirty = false, navGridSourceSqf = null;
  const uid = () => crypto.randomUUID();
  const clone = value => structuredClone(value);
  const setMessage = (text, error = false) => { $('message').textContent = text; $('message').style.color = error ? 'var(--error)' : ''; };
  async function api(path, method = 'GET', value) {
    const response = await fetch(path, { method, headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) }, body: value ? JSON.stringify(value) : undefined, cache: 'no-store' });
    const result = await response.json();
    if (!response.ok) throw Error(result.error || `Запрос завершился с кодом ${response.status}.`);
    return result;
  }
  function setDirty(value = true) {
    dirty = value;
    if (plan && dirty && plan.status === 'validated') plan.status = 'draft';
    renderStatus(); renderPreview(); renderDefenseProfile();
  }
  function renderStatus() {
    if (!plan) return;
    const label = plan.status === 'validated' ? 'Структура JSON проверена · совместимость с миссией не проверялась' : 'Черновик' + (dirty ? ' · есть несохранённые изменения' : '');
    $('planStatus').textContent = label;
    $('planStatus').style.color = dirty ? 'var(--muted)' : '';
    $('deletePlan').hidden = !plan.id;
    $('exportSavedPlan').disabled = !plan.id || dirty || busy;
    $('exportMarkerSqf').disabled = !plan.id || dirty || busy;
  }
  function collectInputs() {
    plan.title = $('title').value;
    plan.map = $('mapName').value;
    plan.mapWidth = Number($('mapWidth').value);
    plan.mapHeight = Number($('mapHeight').value);
  }
  function renderPreview() {
    if (!plan) return;
    collectInputs();
    $('jsonPreview').textContent = JSON.stringify(plan, null, 2);
  }
  function renderLayers() {
    $('activeLayer').replaceChildren(); $('markerLayer').replaceChildren(); $('layerList').replaceChildren();
    for (const layer of plan.layers) {
      const option = document.createElement('option'); option.value = layer.id; option.textContent = layer.name; $('activeLayer').append(option);
      const markerOption = option.cloneNode(true); $('markerLayer').append(markerOption);
      const item = document.createElement('label'); item.className = 'layer-item';
      const visible = document.createElement('input'); visible.type = 'checkbox'; visible.checked = layer.visible; visible.title = 'Показывать слой';
      visible.onchange = () => { layer.visible = visible.checked; renderMap(); setDirty(); };
      const name = document.createElement('span'); name.textContent = layer.name;
      const rename = document.createElement('button'); rename.type = 'button'; rename.textContent = 'Переименовать'; rename.onclick = () => {
        const next = prompt('Название слоя', layer.name); if (next === null) return; layer.name = next; renderLayers(); renderMap(); setDirty();
      };
      const remove = document.createElement('button'); remove.type = 'button'; remove.textContent = '×'; remove.title = 'Удалить слой'; remove.disabled = plan.layers.length <= 1;
      remove.onclick = () => {
        if (plan.markers.some(marker => marker.layerId === layer.id) && !confirm('В слое есть маркеры. Удалить слой и эти маркеры из плана?')) return;
        plan.layers = plan.layers.filter(item => item.id !== layer.id); plan.markers = plan.markers.filter(marker => marker.layerId !== layer.id); selectedMarker = null; renderAll(); setDirty();
      };
      item.append(visible, name, rename, remove); $('layerList').append(item);
    }
    if (!plan.layers.some(layer => layer.id === $('activeLayer').value)) $('activeLayer').value = plan.layers[0].id;
    renderMarkerLayerOptions();
  }
  function renderMarkerLayerOptions() {
    if (!selectedMarker) return;
    $('markerLayer').value = selectedMarker.layerId;
  }
  function renderMap() {
    if (!plan) return;
    const canvas = $('mapCanvas');
    canvas.replaceChildren();
    const width = Number($('mapWidth').value), height = Number($('mapHeight').value);
    $('scaleX').textContent = `X: 0 — ${Number.isFinite(width) ? width.toLocaleString('ru-RU') : 0} м`;
    $('scaleY').textContent = `Y: 0 — ${Number.isFinite(height) ? height.toLocaleString('ru-RU') : 0} м`;
    for (const marker of plan.markers) {
      const layer = plan.layers.find(item => item.id === marker.layerId);
      const button = document.createElement('button'); button.type = 'button'; button.className = 'marker';
      button.textContent = String(plan.markers.indexOf(marker) + 1); button.title = `${marker.name} · X ${marker.x}, Y ${marker.y}`;
      button.style.left = `${100 * marker.x / Math.max(1, width)}%`; button.style.top = `${100 * (1 - marker.y / Math.max(1, height))}%`;
      if (!layer?.visible) button.classList.add('hidden-layer');
      if (marker.id === selectedMarker) button.classList.add('selected');
      button.onclick = event => { event.stopPropagation(); selectMarker(marker.id); };
      canvas.append(button);
    }
  }
  function selectMarker(id) {
    selectedMarker = id;
    const marker = plan.markers.find(item => item.id === id), enabled = !!marker;
    for (const field of ['markerName','markerCategory','markerLayer','markerX','markerY','markerNote','deleteMarker']) $(field).disabled = !enabled;
    $('markerHelp').textContent = marker ? 'Поля описывают маркер плана; они не создают объект в миссии.' : 'Выберите маркер или щёлкните по координатной плоскости.';
    if (marker) {
      $('markerName').value = marker.name; $('markerCategory').value = marker.category;
      $('markerLayer').value = marker.layerId; $('markerX').value = marker.x; $('markerY').value = marker.y; $('markerNote').value = marker.note;
    }
    renderMap(); renderPreview();
  }
  function addMarker(x, y) {
    const layerId = $('activeLayer').value || plan.layers[0].id;
    const n = plan.markers.length + 1;
    const marker = { id: uid(), layerId, name: `Маркер ${n}`, category: 'note', x, y, note: '' };
    plan.markers.push(marker); selectMarker(marker.id); setDirty();
  }
  function updateMarkerFromInputs() {
    const marker = plan.markers.find(item => item.id === selectedMarker); if (!marker) return;
    marker.name = $('markerName').value; marker.category = $('markerCategory').value; marker.layerId = $('markerLayer').value;
    marker.x = Number($('markerX').value); marker.y = Number($('markerY').value); marker.note = $('markerNote').value;
    renderMap(); setDirty();
  }
  function renderAll() {
    $('title').value = plan.title; $('mapName').value = plan.map; $('mapWidth').value = plan.mapWidth; $('mapHeight').value = plan.mapHeight;
    renderLayers(); renderMap(); selectMarker(selectedMarker); renderStatus(); renderPreview(); renderDefenseProfile();
  }
  function blankDefenseProfile(planId) {
    const side = () => ({ posture: 'layered', radarNetwork: 'sector', trackAircraft: true, trackCruiseMissiles: true, trackBallisticMissiles: false });
    return { version: 1, planId, revision: 0, status: 'draft-only', sides: { occupants: side(), invaders: side() } };
  }
  function collectDefenseProfile() {
    if (!defenseProfile) defenseProfile = blankDefenseProfile(plan?.id || null);
    const read = prefix => ({ posture: $(`${prefix}Posture`).value, radarNetwork: $(`${prefix}Radar`).value, trackAircraft: $(`${prefix}Aircraft`).checked, trackCruiseMissiles: $(`${prefix}Cruise`).checked, trackBallisticMissiles: $(`${prefix}Ballistic`).checked });
    defenseProfile.sides = { occupants: read('occ'), invaders: read('inv') };
    if (plan?.id) defenseProfile.planId = plan.id;
  }
  function renderDefenseProfile() {
    const saved = !!plan?.id;
    $('saveDefenseProfile').disabled = !saved || dirty || busy;
    $('defenseStatus').textContent = !saved ? 'Сначала сохраните план карты.' : dirty ? 'Сначала сохраните изменения плана карты.' : `${defenseDirty ? 'Есть несохранённые настройки' : 'Черновик'} · рев. ${defenseProfile?.revision || 0} · в игру не передан`;
    if (!defenseProfile) return;
    for (const [key, prefix] of [['occupants','occ'], ['invaders','inv']]) {
      const value = defenseProfile.sides[key];
      $(`${prefix}Posture`).value = value.posture; $(`${prefix}Radar`).value = value.radarNetwork;
      $(`${prefix}Aircraft`).checked = value.trackAircraft; $(`${prefix}Cruise`).checked = value.trackCruiseMissiles; $(`${prefix}Ballistic`).checked = value.trackBallisticMissiles;
    }
  }
  async function loadDefenseProfile() {
    if (!plan?.id) { defenseProfile = blankDefenseProfile(null); renderDefenseProfile(); return; }
    const planId = plan.id;
    try {
      const loaded = await api('/api/antistasi-air-defense?planId=' + encodeURIComponent(planId));
      if (plan?.id !== planId || defenseDirty) return;
      defenseProfile = loaded; defenseDirty = false; renderDefenseProfile();
    } catch (error) { if (plan?.id === planId) $('defenseStatus').textContent = `Не удалось загрузить профиль: ${error.message}`; }
  }
  function beginNew() { plan = { version: 1, id: null, revision: 0, title: 'Новый план Antistasi', map: '', mapWidth: 20000, mapHeight: 20000, status: 'draft', layers: [{ id: uid(), name: 'Основной слой', visible: true }], markers: [] }; selectedMarker = null; dirty = false; defenseProfile = blankDefenseProfile(null); defenseDirty = false; renderAll(); setMessage('Создан новый черновик.'); }
  async function loadList() {
    $('listStatus').textContent = 'Обновление списка…';
    try {
      const plans = await api('/api/antistasi-plans'); $('planList').replaceChildren();
      for (const item of plans) {
        const button = document.createElement('button'); button.type = 'button'; button.className = 'plan-item' + (item.id === plan?.id ? ' active' : '');
        const title = document.createElement('strong'), detail = document.createElement('small');
        title.textContent = item.title; detail.textContent = `${item.map} · ${item.status === 'validated' ? 'JSON проверен' : 'черновик'} · маркеров: ${item.markerCount} · рев. ${item.revision}`;
        button.append(title, detail); button.onclick = () => openPlan(item.id); $('planList').append(button);
      }
      $('listStatus').textContent = plans.length ? `${plans.length} сохранённых планов` : 'Пока нет сохранённых планов.';
    } catch (error) { $('listStatus').textContent = error.message; }
  }
  async function openPlan(id) {
    if ((dirty || defenseDirty) && !confirm('Есть несохранённые изменения. Открыть план без сохранения?')) return;
    try { plan = await api('/api/antistasi-plan?id=' + encodeURIComponent(id)); selectedMarker = null; dirty = false; defenseProfile = blankDefenseProfile(plan.id); defenseDirty = false; renderAll(); await loadDefenseProfile(); await loadList(); setMessage(`Открыт план «${plan.title}».`); }
    catch (error) { setMessage(error.message, true); }
  }
  async function persist(validateOnly) {
    if (busy) return; busy = true;
    for (const id of ['saveDraft','validatePlan','newPlan','deletePlan','reloadPlans']) $(id).disabled = true;
    try {
      collectInputs();
      const wasNew = !plan.id;
      const targetPlan = plan;
      const snapshot = JSON.stringify(plan);
      const saved = await api(validateOnly ? '/api/antistasi-plan-validate' : '/api/antistasi-plan', 'POST', JSON.parse(snapshot));
      if (plan !== targetPlan) {
        await loadList();
        setMessage('Предыдущий план сохранён; текущий открытый план не изменён.');
        return;
      }
      const changedDuringSave = JSON.stringify(plan) !== snapshot;
      if (changedDuringSave) {
        // Retain later edits but advance the persisted identity and optimistic revision.
        Object.assign(plan, { id: saved.id, revision: saved.revision, createdAt: saved.createdAt, updatedAt: saved.updatedAt, status: 'draft' });
        dirty = true;
      } else { plan = saved; dirty = false; }
      if (wasNew && defenseProfile) defenseProfile.planId = saved.id;
      renderAll(); await loadList();
      setMessage(changedDuringSave ? 'Предыдущая версия сохранена; новые изменения ещё не сохранены.' : validateOnly ? 'Структура JSON проверена и сохранена. Совместимость с миссией не проверялась.' : 'Черновик плана сохранён.');
    } catch (error) { setMessage(error.message, true); }
    finally { busy = false; for (const id of ['saveDraft','validatePlan','newPlan','deletePlan','reloadPlans']) $(id).disabled = false; renderStatus(); }
  }
  $('previewA3ue').onclick = async () => {
    const button = $('previewA3ue'); button.disabled = true;
    $('a3ueStatus').textContent = 'Проверка схемы A3UE…';
    try {
      collectInputs();
      const request = clone(plan);
      if (navGridSourceSqf !== null) request.navGridInput = { worldId: plan.map, sourceSqf: navGridSourceSqf };
      const result = await api('/api/antistasi-plan-a3ue-preview', 'POST', request);
      $('a3uePreview').textContent = JSON.stringify(result, null, 2);
      $('a3uePreviewPanel').hidden = false;
      $('a3ueStatus').textContent = `Схема A3UE прошла проверку для ${result.targetWorld}; файлов в предпросмотре: ${result.files.length}. В игру ничего не выгружалось.`;
      setMessage('Предпросмотр A3UE готов; файлы на диск не записывались.');
    } catch (error) {
      $('a3uePreviewPanel').hidden = false;
      $('a3uePreview').textContent = error.message;
      $('a3ueStatus').textContent = 'Предпросмотр A3UE не прошёл проверку.';
      setMessage(error.message, true);
    } finally { button.disabled = false; }
  };
  $('a3ueNavGridFile').addEventListener('change', async () => {
    const file = $('a3ueNavGridFile').files?.[0];
    navGridSourceSqf = null;
    if (!file) {
      $('a3ueNavGridStatus').textContent = 'Штатный navGrid.sqf не выбран; в предпросмотре дорожный граф останется пустым.';
      return;
    }
    if (!/\.sqf$/i.test(file.name) || file.size > 2_000_000) {
      $('a3ueNavGridStatus').textContent = 'Нужен файл .sqf размером не более 2 000 000 байт.';
      $('a3ueNavGridFile').value = '';
      return;
    }
    try {
      navGridSourceSqf = await file.text();
      $('a3ueNavGridStatus').textContent = `Выбран ${file.name} (${file.size.toLocaleString('ru-RU')} байт). При предпросмотре будут проверены идентификатор карты (world ID), структура и связи; код не выполняется.`;
    } catch (error) {
      navGridSourceSqf = null;
      $('a3ueNavGridStatus').textContent = `Файл не удалось прочитать: ${error.message}`;
    }
  });
  for (const id of ['occPosture','occRadar','occAircraft','occCruise','occBallistic','invPosture','invRadar','invAircraft','invCruise','invBallistic']) $(id).addEventListener('change', () => { collectDefenseProfile(); defenseDirty = true; renderDefenseProfile(); });
  $('saveDefenseProfile').onclick = async () => {
    if (!plan?.id || dirty) return setMessage('Сначала сохраните план карты перед профилем ПВО.', true);
    collectDefenseProfile(); const button = $('saveDefenseProfile'); button.disabled = true;
    try { defenseProfile = await api('/api/antistasi-air-defense', 'POST', defenseProfile); defenseDirty = false; renderDefenseProfile(); setMessage('Черновик профиля ПВО сохранён; на игру он не влияет.'); }
    catch (error) { $('defenseStatus').textContent = error.message; setMessage(error.message, true); }
    finally { renderDefenseProfile(); }
  };
  $('newPlan').onclick = () => { if ((dirty || defenseDirty) && !confirm('Есть несохранённые изменения. Создать новый план без сохранения?')) return; beginNew(); };
  $('reloadPlans').onclick = loadList;
  $('addLayer').onclick = () => { const name = prompt('Название слоя', `Слой ${plan.layers.length + 1}`); if (name === null) return; const layer = { id: uid(), name, visible: true }; plan.layers.push(layer); renderAll(); $('activeLayer').value = layer.id; setDirty(); };
  $('activeLayer').onchange = () => {};
  $('mapCanvas').addEventListener('mousemove', event => {
    const box = $('mapCanvas').getBoundingClientRect(), fx = Math.max(0, Math.min(1, (event.clientX - box.left) / box.width)), fy = Math.max(0, Math.min(1, (event.clientY - box.top) / box.height));
    $('cursorPosition').textContent = `X ${Math.round(fx * Number($('mapWidth').value) || 0)} · Y ${Math.round((1 - fy) * Number($('mapHeight').value) || 0)} м`;
  });
  $('mapCanvas').onclick = event => {
    const box = $('mapCanvas').getBoundingClientRect(), fx = Math.max(0, Math.min(1, (event.clientX - box.left) / box.width)), fy = Math.max(0, Math.min(1, (event.clientY - box.top) / box.height));
    const width = Number($('mapWidth').value), height = Number($('mapHeight').value);
    if (!Number.isFinite(width) || !Number.isFinite(height) || width < 100 || height < 100) return setMessage('Укажите размеры карты перед добавлением маркеров.', true);
    addMarker(Math.round(fx * width), Math.round((1 - fy) * height));
  };
  for (const id of ['title','mapName','mapWidth','mapHeight']) $(id).addEventListener('input', () => { collectInputs(); renderMap(); setDirty(); });
  for (const id of ['markerName','markerCategory','markerLayer','markerX','markerY','markerNote']) $(id).addEventListener('input', updateMarkerFromInputs);
  $('deleteMarker').onclick = () => { plan.markers = plan.markers.filter(marker => marker.id !== selectedMarker); selectedMarker = null; selectMarker(null); setDirty(); };
  $('saveDraft').onclick = () => persist(false); $('validatePlan').onclick = () => persist(true);
  $('importSavedPlan').addEventListener('change', async event => {
    const input = event.target, file = input.files?.[0];
    input.value = '';
    if (!file || busy) return;
    if (file.size > 2_000_000 || !/\.json$/i.test(file.name)) return setMessage('Выберите JSON размером не более 2 МБ.', true);
    if ((dirty || defenseDirty) && !confirm('Есть несохранённые изменения. Импортировать новый черновик без их сохранения?')) return;
    const originalPlan = JSON.stringify(plan), originalDefense = JSON.stringify(defenseProfile);
    const originalDirty = dirty, originalDefenseDirty = defenseDirty;
    input.disabled = true;
    try {
      const data = JSON.parse(await file.text());
      const imported = await api('/api/antistasi-plan-import-preview', 'POST', data);
      if (busy || JSON.stringify(plan) !== originalPlan || JSON.stringify(defenseProfile) !== originalDefense || dirty !== originalDirty || defenseDirty !== originalDefenseDirty) {
        throw Error('План изменился во время импорта. Повторите операцию.');
      }
      plan = imported; selectedMarker = null; dirty = true;
      defenseProfile = blankDefenseProfile(null); defenseDirty = false;
      renderAll(); setMessage('План импортирован как новый черновик; сохраните его отдельно.');
    } catch (error) { setMessage(`Импорт не выполнен: ${error.message}`, true); }
    finally { input.disabled = false; }
  });
  $('exportSavedPlan').onclick = async () => {
    if (!plan?.id || dirty || busy) return;
    const id = plan.id, revision = plan.revision;
    $('exportSavedPlan').disabled = true;
    try {
      const saved = await api('/api/antistasi-plan?id=' + encodeURIComponent(id));
      if (plan?.id !== id || plan.revision !== revision || dirty || saved.id !== id || saved.revision !== revision) {
        throw Error('План изменился. Откройте актуальную ревизию и повторите экспорт.');
      }
      const url = URL.createObjectURL(new Blob([JSON.stringify(saved, null, 2) + '\n'], { type: 'application/json' }));
      try {
        const link = document.createElement('a');
        link.href = url; link.download = `antistasi-plan-${id}-r${revision}.json`;
        document.body.append(link); link.click(); link.remove();
      } finally { setTimeout(() => URL.revokeObjectURL(url), 1000); }
      setMessage('Сохранённая ревизия плана скачана. Файл не является игровой миссией.');
    } catch (error) { setMessage(error.message, true); }
    finally { renderStatus(); }
  };
  $('exportMarkerSqf').onclick = async () => {
    if (!plan?.id || dirty || busy) return;
    const id = plan.id, revision = plan.revision;
    $('exportMarkerSqf').disabled = true;
    try {
      const result = await api('/api/antistasi-plan-marker-export', 'POST', { id, revision });
      if (plan?.id !== id || plan.revision !== revision || dirty || result.planId !== id || result.revision !== revision || result.format !== 'war-architect-visual-markers-sqf-v1') throw Error('План изменился во время экспорта.');
      const url = URL.createObjectURL(new Blob([result.content], { type: 'text/plain' }));
      try { const link = document.createElement('a'); link.href = url; link.download = result.filename; document.body.append(link); link.click(); link.remove(); }
      finally { setTimeout(() => URL.revokeObjectURL(url), 1000); }
      setMessage(`Скачан SQF для ${result.markerCount} визуальных маркеров. Для работы его нужно отдельно подключить к серверной миссии.`);
    } catch (error) { setMessage(error.message, true); }
    finally { renderStatus(); }
  };
  $('deletePlan').onclick = async () => {
    if (!plan?.id || !confirm(`Удалить план «${plan.title}»?`)) return;
    try { await api('/api/antistasi-plan-delete', 'POST', { id: plan.id, revision: plan.revision }); beginNew(); await loadList(); setMessage('План перемещён в корзину.'); }
    catch (error) { setMessage(error.message, true); }
  };
  $('title').addEventListener('input', renderPreview); $('mapName').addEventListener('input', renderPreview);
  window.addEventListener('beforeunload', event => { if (dirty || defenseDirty) { event.preventDefault(); event.returnValue = ''; } });
  beginNew(); loadList();
})();
