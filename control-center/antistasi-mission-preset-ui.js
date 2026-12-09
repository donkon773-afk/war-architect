(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  const receiptStorageKey = 'wa.antistasi.missionPresetReceipts.v1';
  const deliveredPackages = new Map();
  const packageIdPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  const terminalReceiptStatuses = new Set(['applied', 'apply-rejected', 'expired-no-ack', 'unknown-package', 'receipt-invalid']);
  const receiptKey = receipt => `${receipt.presetId.toLowerCase()}:${receipt.presetRevision}:${receipt.sessionId.toLowerCase()}`;
  let activePreset = null;
  const statusRu = code => window.ANTISTASI_PRESENTATION?.formatStatus?.(code) || String(code);

  function renderPresetPreviewText(preset) {
    if (!preset) return 'Пресет ещё не создан.';
    const isRaw = $('toggleRawPresetJson')?.checked;
    if (isRaw) return JSON.stringify(preset, null, 2);
    return window.ANTISTASI_PRESENTATION
      ? window.ANTISTASI_PRESENTATION.formatPresetPreview(preset)
      : JSON.stringify(preset, null, 2);
  }

  function persistReceipts() {
    try {
      const receipts = [...deliveredPackages.values()].slice(-128);
      window.sessionStorage?.setItem(receiptStorageKey, JSON.stringify(receipts));
    } catch { /* Storage is optional; current page still retains its in-memory receipts. */ }
  }

  function restoreReceipts() {
    try {
      const saved = JSON.parse(window.sessionStorage?.getItem(receiptStorageKey) || '[]');
      if (!Array.isArray(saved)) return;
      for (const receipt of saved.slice(-128)) {
        if (!receipt || !packageIdPattern.test(receipt.presetId || '') || !Number.isInteger(receipt.presetRevision) || receipt.presetRevision < 1
            || !/^[a-f0-9]{32}$/.test(receipt.sessionId || '') || !packageIdPattern.test(receipt.packageId || '')
            || !['pending-ack', ...terminalReceiptStatuses].includes(receipt.status)) continue;
        deliveredPackages.set(receiptKey(receipt), receipt);
      }
    } catch { /* Ignore unavailable or malformed sessionStorage and fail closed on receipt actions. */ }
  }

  function selectedSessionId() {
    const select = $('missionPresetRuntimeSession');
    const option = select.selectedOptions?.[0];
    const value = select.value;
    return option && option.value === value && /^[a-f0-9]{32}$/.test(value) ? value : '';
  }

  function getReceipt(item, sessionId = selectedSessionId()) {
    if (!item || !sessionId || !packageIdPattern.test(item.id || '') || !Number.isInteger(item.revision)) return null;
    return deliveredPackages.get(receiptKey({ presetId: item.id, presetRevision: item.revision, sessionId })) || null;
  }

  function setReceipt(receipt) {
    deliveredPackages.set(receiptKey(receipt), receipt);
    while (deliveredPackages.size > 128) deliveredPackages.delete(deliveredPackages.keys().next().value);
    persistReceipts();
  }

  restoreReceipts();
  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, {
      method,
      headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) },
      body: value ? JSON.stringify(value) : undefined,
      cache: 'no-store'
    });
    const data = await response.json();
    if (!response.ok) {
      const error = Error(data.error || `Запрос завершился с кодом ${response.status}.`);
      error.status = response.status;
      error.conflicts = Array.isArray(data.conflicts) ? data.conflicts : [];
      throw error;
    }
    return data;
  };

  function fill(select, records, type) {
    select.replaceChildren(new Option(type === 'campaign' ? 'Выберите черновик кампании' : 'Выберите черновик выбора карты', ''));
    for (const item of records) {
      if (typeof item.id !== 'string' || !Number.isInteger(item.revision) || item.revision < 1) continue;
      const detail = type === 'campaign'
        ? `фракций: ${item.factionCount || 0} · параметров: ${item.parameterCount || 0}`
        : (item.worldId || 'карта не выбрана');
      const option = new Option(`${item.id.slice(0, 8)} · рев. ${item.revision} · ${detail}`, item.id);
      option.dataset.revision = String(item.revision);
      select.append(option);
    }
    select.disabled = select.children.length < 2;
  }

  function refs() {
    const campaign = $('missionPresetCampaignDraft'), world = $('missionPresetWorldDraft');
    const c = campaign.selectedOptions?.[0], w = world.selectedOptions?.[0];
    const campaignRevision = Number(c?.dataset?.revision), worldRevision = Number(w?.dataset?.revision);
    if (!campaign.value || !world.value || !Number.isInteger(campaignRevision) || campaignRevision < 1 || !Number.isInteger(worldRevision) || worldRevision < 1) return null;
    return { campaignDraft: { id: campaign.value, revision: campaignRevision }, worldSelectionDraft: { id: world.value, revision: worldRevision } };
  }

  function updateButton() { $('buildMissionPreset').disabled = !refs(); }

  async function loadSessions() {
    const select = $('missionPresetRuntimeSession');
    select.replaceChildren(new Option('Поиск подтверждённых запущенных сессий…', ''));
    select.disabled = true;
    try {
      const sessions = await api('/api/antistasi-campaign-runtime-sessions');
      select.replaceChildren(new Option(sessions.length ? 'Выберите подтверждённую сессию' : 'Нет подтверждённых запущенных сессий', ''));
      for (const item of sessions) {
        if (!/^[a-f0-9]{32}$/.test(item.sessionId || '') || !item.worldName || !item.missionClass) continue;
        select.append(new Option(`${item.worldName} · ${item.candidate} · ${item.sessionId.slice(0, 8)}`, item.sessionId));
      }
      select.disabled = select.children.length < 2;
    } catch (error) {
      select.replaceChildren(new Option('Сессии недоступны', ''));
      select.disabled = true;
      $('missionPresetStatus').textContent = `Не удалось проверить запущенные сессии: ${error.message}`;
    }
  }

  async function publishPreset(item, publishButton, ackButton) {
    const sessionId = selectedSessionId();
    if (!sessionId || !item.id || !Number.isInteger(item.revision) || getReceipt(item, sessionId)) return;
    publishButton.disabled = true;
    $('missionPresetStatus').textContent = 'Повторная проверка пресета, исходных ревизий и запущенной сессии Arma…';
    try {
      const result = await api('/api/antistasi-mission-preset-publish', 'POST', {
        missionPresetId: item.id, presetRevision: item.revision, sessionId
      });
      if (result.status !== 'pending-ack' || result.sessionId !== sessionId || !packageIdPattern.test(result.packageId || '')) {
        throw Error('Ответ сервера не подтверждает одноразовый пакет, привязанный к этой сессии, и ожидание ответа игры.');
      }
      setReceipt({ presetId: item.id, presetRevision: item.revision, packageId: result.packageId, sessionId, status: 'pending-ack' });
      const stillSelected = selectedSessionId() === sessionId;
      if (stillSelected) $('missionPresetStatus').textContent = `Пресет передан в игру (входящая папка ${result.setupDbName}, пакет ${result.packageId}), но ещё не применён: администратор должен вручную импортировать его в окне настройки A3U. Кампания не запущена.`;
      await loadPresets();
      if (!stillSelected) $('missionPresetStatus').textContent = 'Передача завершена для предыдущей сессии. Выберите её, чтобы проверить ответ игры.';
    } catch (error) {
      $('missionPresetStatus').textContent = `Пресет не передан в игру: ${error.message}`;
      publishButton.disabled = false;
    }
  }

  async function checkPresetAck(item, button) {
    const sessionId = selectedSessionId();
    const receipt = getReceipt(item, sessionId);
    if (!receipt || receipt.status !== 'pending-ack' || receipt.sessionId !== sessionId) {
      button.disabled = true;
      $('missionPresetStatus').textContent = 'Для этого пресета и выбранной сессии нет ожидаемого ответа игры.';
      return;
    }
    button.disabled = true;
    try {
      const result = await api('/api/antistasi-campaign-package-status', 'POST', { packageId: receipt.packageId, sessionId: receipt.sessionId });
      if (result.packageId !== receipt.packageId || result.sessionId !== receipt.sessionId
          || !['applied', 'apply-rejected', 'expired-no-ack', 'unknown-package', 'pending-ack'].includes(result.status)) {
        setReceipt({ ...receipt, status: 'receipt-invalid' });
        $('missionPresetStatus').textContent = 'Ответ игры не совпал с пресетом, сессией или пакетом. Квитанция помечена недействительной; повторная передача заблокирована.';
        await loadPresets();
        return;
      }
      setReceipt({ ...receipt, status: result.status });
      if (selectedSessionId() !== sessionId) {
        $('missionPresetStatus').textContent = 'Ответ игры получен для предыдущей сессии. Выберите её, чтобы посмотреть статус.';
      } else {
        $('missionPresetStatus').textContent = result.status === 'applied'
          ? `Игра подтвердила импорт настроек в окне настройки A3U. Это не означает запуск кампании. Ответ (ACK): ${JSON.stringify(result)}`
          : `Статус пакета: ${statusRu(result.status)}${result.reasonCode ? ` · код: ${result.reasonCode}` : ''}. Ответ игры подтверждает только импорт настроек, не запуск миссии.`;
      }
      await loadPresets();
    } catch (error) {
      $('missionPresetStatus').textContent = `Не удалось получить ответ игры (ACK): ${error.message}`;
      button.disabled = selectedSessionId() !== sessionId;
    }
  }

  async function loadPresets() {
    const root = $('missionPresetList');
    root.replaceChildren();
    const presets = await api('/api/antistasi-mission-presets');
    if (!presets.length) {
      root.textContent = 'Сохранённых пресетов пока нет.';
      return;
    }
    for (const item of presets) {
      const row = document.createElement('div');
      row.className = 'mission-preset-row';
      const label = document.createElement('span');
      label.style.cursor = 'pointer';
      label.title = 'Нажмите для просмотра настроек пресета';
      label.textContent = item.kind === 'storage-error'
        ? `${item.worldId} · ${item.storageError?.code || 'ошибка хранилища'}`
        : `${item.worldId || 'Карта не указана'} · рев. ${item.revision} · ${item.id.slice(0, 8)} · ${statusRu(item.deliveryStatus || 'not-delivered')}`;
      label.addEventListener('click', async () => {
        try {
          const detail = await api(`/api/antistasi-mission-preset?id=${encodeURIComponent(item.id)}`);
          activePreset = detail;
          $('missionPresetPreview').textContent = renderPresetPreviewText(detail);
          $('missionPresetStatus').textContent = `Пресет ${detail.target?.worldId || ''} · рев. ${detail.revision} открыт для просмотра.`;
        } catch (err) {
          $('missionPresetStatus').textContent = `Не удалось загрузить пресет: ${err.message}`;
        }
      });
      row.append(label);
      if (item.kind !== 'storage-error' && item.id && Number.isInteger(item.revision)) {
        const sessionId = selectedSessionId();
        const receipt = getReceipt(item, sessionId);
        const publish = document.createElement('button');
        publish.type = 'button';
        publish.textContent = receipt
          ? receipt.status === 'pending-ack' ? 'Передан · ждём ответа игры' : `Статус: ${statusRu(receipt.status)}`
          : 'Передать в игру';
        publish.disabled = !sessionId || Boolean(receipt);
        publish.addEventListener('click', () => publishPreset(item, publish, ack));
        const ack = document.createElement('button');
        ack.type = 'button';
        ack.textContent = 'Проверить ответ игры';
        ack.disabled = !receipt || receipt.status !== 'pending-ack';
        ack.addEventListener('click', () => checkPresetAck(item, ack));
        row.append(publish, ack);
      }
      root.append(row);
    }
  }

  async function load() {
    const button = $('buildMissionPreset');
    button.disabled = true;
    $('missionPresetStatus').textContent = 'Загрузка сохранённых черновиков и пресетов…';
    try {
      const [campaigns, worlds] = await Promise.all([
        api('/api/antistasi-campaign-drafts'),
        api('/api/antistasi-world-selection-drafts')
      ]);
      fill($('missionPresetCampaignDraft'), campaigns, 'campaign');
      fill($('missionPresetWorldDraft'), worlds, 'world');
      await Promise.all([loadPresets(), loadSessions()]);
      $('missionPresetStatus').textContent = 'Соберите пресет из сохранённых ревизий. Передать его можно только в подтверждённую запущенную сессию; затем его нужно вручную импортировать в A3U.';
    } catch (error) {
      $('missionPresetStatus').textContent = `Не удалось загрузить данные: ${error.message}`;
      $('missionPresetCampaignDraft').disabled = true;
      $('missionPresetWorldDraft').disabled = true;
    }
    updateButton();
  }

  $('missionPresetCampaignDraft').addEventListener('change', updateButton);
  $('missionPresetWorldDraft').addEventListener('change', updateButton);
  $('reloadMissionPresets').onclick = async () => {
    try {
      await loadPresets();
      $('missionPresetStatus').textContent = 'Список обновлён. Для передачи нужна подтверждённая запущенная сессия; импорт и запуск кампании автоматически не выполняются.';
    } catch (error) {
      $('missionPresetStatus').textContent = `Не удалось обновить список: ${error.message}`;
    }
  };
  $('reloadMissionPresetSessions').onclick = loadSessions;
  $('missionPresetRuntimeSession').addEventListener('change', async () => {
    const sessionId = selectedSessionId();
    await loadPresets();
    $('missionPresetStatus').textContent = sessionId
      ? `Выбрана сессия ${sessionId.slice(0, 8)}. Показаны только её квитанции передачи; ответы других сессий не учитываются.`
      : 'Сессия не выбрана. Передача в игру и проверка ответа отключены.';
  });
  $('buildMissionPreset').onclick = async () => {
    const selection = refs();
    if (!selection) { updateButton(); return; }
    const button = $('buildMissionPreset');
    button.disabled = true;
    $('missionPresetStatus').textContent = 'Проверка ревизий и совместимости по исходникам…';
    try {
      const result = await api('/api/antistasi-mission-preset', 'POST', selection);
      if (result.schemaId !== 'war-architect.antistasi-mission-preset' || result.schemaVersion !== 1
          || result.runtimeAvailability !== 'unknown' || result.delivery?.status !== 'not-delivered'
          || result.eligibility?.status !== 'source-eligible' || !/^[a-f0-9]{64}$/.test(result.presetSha256 || '')) {
        throw Error('Ответ сервера не подтверждает корректный пресет-черновик, не переданный в миссию.');
      }
      activePreset = result;
      $('missionPresetPreview').textContent = renderPresetPreviewText(result);
      $('missionPresetStatus').textContent = `Пресет ${result.target.worldId} сохранён как черновик · рев. ${result.revision} · проверен по исходникам. Для передачи в игру выберите подтверждённую запущенную сессию.`;
      await loadPresets();
    } catch (error) {
      const detail = error.conflicts?.length
        ? ` Конфликты (коды): ${error.conflicts.map(conflict => conflict.code || 'unknown').join(', ')}.`
        : '';
      $('missionPresetStatus').textContent = `Пресет не создан: ${error.message}${detail}`;
      $('missionPresetPreview').textContent = error.conflicts?.length
        ? JSON.stringify({ status: 'blocked', conflicts: error.conflicts }, null, 2)
        : 'Пресет не создан; исправьте входные данные и повторите.';
    } finally {
      button.disabled = !refs();
    }
  };

  $('toggleRawPresetJson')?.addEventListener('change', () => {
    if (activePreset) $('missionPresetPreview').textContent = renderPresetPreviewText(activePreset);
  });

  load();
})();
