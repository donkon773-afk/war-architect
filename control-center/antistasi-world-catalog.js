(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  let catalogReport = null, draft = null, savedText = '', compatibilityRequest = 0;
  const statusRu = code => window.ANTISTASI_PRESENTATION?.formatStatus?.(code) || String(code);
  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, { method, headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) }, body: value ? JSON.stringify(value) : undefined, cache: 'no-store' });
    const result = await response.json();
    if (!response.ok) throw Error(result.message || result.error || `Запрос завершился с кодом ${response.status}.`);
    return result;
  };
  function snapshot(value) { return JSON.stringify(value, null, 2); }
  function syncDirty() {
    const dirty = draft && $('worldDraftPreview').textContent !== savedText;
    $('saveWorldSelectionDraft').disabled = !catalogReport?.ready || !draft?.selection || !dirty;
  }
  function showDraft(value, message) {
    draft = value;
    $('worldDraftPreview').textContent = snapshot(value);
    savedText = $('worldDraftPreview').textContent;
    $('worldDraftStatus').textContent = message || `${value.id} · рев. ${value.revision} · черновик · доступность в игре неизвестна`;
    const select = $('worldCatalogSelect'); select.value = value.selection?.worldId || '';
    renderDependencies(value.selection?.worldId || '');
    $('newWorldSelectionDraft').disabled = !catalogReport?.ready;
    syncDirty();
  }
  function renderDependencies(worldId) {
    const request = ++compatibilityRequest;
    $('worldCompatibilityStatus').textContent = worldId ? 'Проверка по данным каталога; активный список модов не виден…' : 'Выберите карту для оценки зависимостей.';
    if (worldId) api('/api/antistasi-world-compatibility?worldId=' + encodeURIComponent(worldId)).then(result => {
      if (request !== compatibilityRequest) return;
      $('worldCompatibilityStatus').textContent = `Совместимость ${result.worldId}: ${statusRu(result.status)}; версия: ${statusRu(result.versionStatus)}; активные зависимости: ${statusRu(result.patchStatus)}. Каталог A3UE ${result.expectedVersion}; установленная версия и загруженные аддоны не проверялись.`;
    }).catch(error => {
      if (request === compatibilityRequest) $('worldCompatibilityStatus').textContent = `Оценка совместимости недоступна: ${error.message}`;
    });
    const world = catalogReport?.worlds.find(item => item.worldId === worldId);
    $('worldCatalogDependencies').textContent = world ? JSON.stringify({
      missionClass: world.missionClass,
      scanAvailability: world.availability,
      runtimeAvailability: 'unknown',
      dependencies: {
        addonConfigRequiredAddons: world.dependencies.addonConfigRequiredAddons,
        missionAddons: world.dependencies.missionAddons,
        missionAddonsAuto: world.dependencies.missionAddonsAuto,
        localPboScan: world.dependencies.localPboScan
      },
      installedPatchInventoryResolution: world.availability.installedPatchInventoryResolution,
      dependencyScanStatus: world.dependencies.localPboScan.missingFromLocalPboScan.length ? 'часть ID миссии не найдена в просканированных локальных PBO аддонов' : 'все ID миссии найдены в просканированных локальных PBO аддонов',
      dependencyScanMissingIds: world.dependencies.localPboScan.missingFromLocalPboScan,
      missionProvenance: world.provenance
    }, null, 2) : 'Выберите карту после проверки каталога.';
  }
  function selectWorld(worldId) {
    if (!draft) return;
    const world = catalogReport.worlds.find(item => item.worldId === worldId);
    draft.selection = world ? {
      worldId: world.worldId, missionClass: world.missionClass, title: world.title,
      dependencies: {
        addonConfigRequiredAddons: world.dependencies.addonConfigRequiredAddons,
        missionAddons: world.dependencies.missionAddons,
        missionAddonsAuto: world.dependencies.missionAddonsAuto,
        localPboScan: world.dependencies.localPboScan
      },
      scanAvailability: world.availability,
      missionProvenance: world.provenance
    } : null;
    $('worldDraftPreview').textContent = snapshot(draft);
    renderDependencies(worldId);
    $('worldDraftStatus').textContent = 'Черновик не сохранён. В миссию ничего не передаётся.';
    syncDirty();
  }
  async function loadDraftList() {
    const list = $('worldDraftList'); list.replaceChildren();
    if (!catalogReport?.ready) { $('worldDraftListStatus').textContent = 'Нужен проверенный закреплённый каталог карт.'; return; }
    try {
      const drafts = await api('/api/antistasi-world-selection-drafts');
      for (const item of drafts) {
        const button = document.createElement('button'); button.type = 'button'; button.className = 'session-manifest-item';
        button.textContent = `${item.id.slice(0, 8)} · рев. ${item.revision} · ${item.worldId || '(карта не выбрана)'}`;
        button.onclick = async () => {
          if ($('worldDraftPreview').textContent !== savedText && !confirm('Есть несохранённые изменения выбора. Продолжить без сохранения?')) return;
          try { showDraft(await api('/api/antistasi-world-selection-draft?id=' + encodeURIComponent(item.id))); }
          catch (error) { $('worldDraftStatus').textContent = error.message; }
        };
        list.append(button);
      }
      $('worldDraftListStatus').textContent = drafts.length ? `Сохранённых черновиков: ${drafts.length}. Доступность в игре не проверяется.` : 'Пока нет сохранённых черновиков.';
    } catch (error) { $('worldDraftListStatus').textContent = `Черновики недоступны: ${error.message}`; }
  }
  async function makeNewDraft() {
    if ($('worldDraftPreview').textContent !== savedText && !confirm('Есть несохранённый выбор. Создать новый черновик без сохранения?')) return;
    try { showDraft(await api('/api/antistasi-world-selection-draft?new=1'), 'Новый черновик. Выберите мир и сохраните его.'); }
    catch (error) { $('worldDraftStatus').textContent = error.message; }
  }
  async function loadCatalog() {
    try {
      catalogReport = await api('/api/antistasi-world-catalog');
      if (!catalogReport.ready) {
        $('worldCatalogStatus').textContent = `Каталог карт не прошёл проверку (${catalogReport.status}): ${catalogReport.message} Выбор заблокирован.`;
        $('worldCatalogProvenance').textContent = JSON.stringify(catalogReport, null, 2);
        $('worldCatalogSelect').disabled = true; $('newWorldSelectionDraft').disabled = true; $('saveWorldSelectionDraft').disabled = true;
        $('worldDraftListStatus').textContent = 'Закреплённый каталог карт не прошёл проверку.'; return;
      }
      $('worldCatalogStatus').textContent = `Каталог проверен: Workshop ${catalogReport.catalogRef.workshopId} · A3U ${catalogReport.catalogRef.sourceVersion} · коммит ${catalogReport.catalogRef.sourceCommit} · карт: ${catalogReport.worlds.length}. Список миссий получен только сканированием файлов; доступность в игре неизвестна.`;
      $('worldCatalogProvenance').textContent = JSON.stringify({
        catalogFile: catalogReport.catalogFile, catalogBytes: catalogReport.catalogBytes,
        catalogRef: catalogReport.catalogRef, provenance: catalogReport.provenance,
        installedPboHashEvidenceMode: catalogReport.installedPboHashEvidenceMode,
        limitations: catalogReport.limitations
      }, null, 2);
      const select = $('worldCatalogSelect'); select.replaceChildren(new Option('Выберите карту из каталога', ''));
      for (const world of catalogReport.worlds) {
        const option = new Option(`${world.title} · ${world.worldId} · ${world.missionClass}`, world.worldId);
        option.disabled = world.availability.missionFilePresentInInstalledMapsPbo !== true || world.availability.evidence !== 'scan-evidence-only';
        select.append(option);
      }
      select.disabled = false; $('newWorldSelectionDraft').disabled = false;
      draft = await api('/api/antistasi-world-selection-draft?new=1'); showDraft(draft, 'Выберите карту; выбор сохранится только как черновик.');
      await loadDraftList();
    } catch (error) {
      catalogReport = null; $('worldCatalogStatus').textContent = `Каталог карт не готов: ${error.message} Выбор заблокирован.`;
      $('worldCatalogSelect').disabled = true; $('newWorldSelectionDraft').disabled = true; $('saveWorldSelectionDraft').disabled = true;
      $('worldCatalogProvenance').textContent = error.message;
    }
  }
  $('worldCatalogSelect').onchange = event => selectWorld(event.target.value);
  $('newWorldSelectionDraft').onclick = makeNewDraft;
  $('saveWorldSelectionDraft').onclick = async () => {
    const button = $('saveWorldSelectionDraft'); button.disabled = true;
    try {
      const saved = await api('/api/antistasi-world-selection-draft', 'POST', draft);
      showDraft(saved, `${saved.selection.worldId} сохранена как черновик, рев. ${saved.revision}. Доступность в игре неизвестна.`);
      await loadDraftList();
    } catch (error) { $('worldDraftStatus').textContent = error.message; syncDirty(); }
  };
  loadCatalog();
})();
