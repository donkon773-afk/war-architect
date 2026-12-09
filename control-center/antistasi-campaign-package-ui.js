(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  let validatedPackage = null;
  let publishedPackage = null;
  let receiptTerminal = false;
  let selectionVersion = 0;
  let publishPending = false;
  const usedSessionIds = new Set();
  const statusRu = code => window.ANTISTASI_PRESENTATION?.formatStatus?.(code) || String(code);
  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, {
      method,
      headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) },
      body: value ? JSON.stringify(value) : undefined,
      cache: 'no-store'
    });
    const data = await response.json();
    if (!response.ok) throw Error(data.error || `Запрос завершился с кодом ${response.status}.`);
    return data;
  };

  function optionLabel(item, type) {
    const id = typeof item.id === 'string' ? item.id : '';
    const revision = Number.isInteger(item.revision) ? item.revision : 0;
    const extra = type === 'campaign'
      ? `фракций: ${item.factionCount || 0} · параметров: ${item.parameterCount || 0}`
      : (item.worldId || 'карта не выбрана');
    return { id, revision, label: `${id.slice(0, 8)} · рев. ${revision} · ${extra}` };
  }

  function fill(select, records, type) {
    select.replaceChildren(new Option(type === 'campaign' ? 'Выберите черновик кампании' : 'Выберите черновик выбора карты', ''));
    for (const item of records) {
      const entry = optionLabel(item, type);
      if (!entry.id || entry.revision < 1) continue;
      const option = new Option(entry.label, entry.id);
      option.dataset.revision = String(entry.revision);
      select.append(option);
    }
    select.disabled = select.children.length < 2;
  }

  function renderPackagePreviewText(pkg) {
    if (!pkg) return 'Пакет не создан.';
    const isRaw = $('toggleRawPackageJson')?.checked;
    if (isRaw) return JSON.stringify(pkg, null, 2);
    return window.ANTISTASI_PRESENTATION
      ? window.ANTISTASI_PRESENTATION.formatPackagePreview(pkg)
      : JSON.stringify(pkg, null, 2);
  }

  function invalidate(message = 'Выберите две сохранённые ревизии.') {
    selectionVersion++;
    validatedPackage = null;
    $('campaignPackagePreview').textContent = renderPackagePreviewText(null);
    $('campaignPackageStatus').textContent = message;
    $('buildCampaignPackage').disabled = !selectedRefs();
    $('publishCampaignPackage').disabled = true;
    $('checkCampaignPackageStatus').disabled = !publishedPackage || receiptTerminal;
  }

  function selectedRefs() {
    const campaign = $('campaignPackageCampaignDraft');
    const world = $('campaignPackageWorldDraft');
    const campaignOption = campaign.selectedOptions?.[0];
    const worldOption = world.selectedOptions?.[0];
    if (!campaign.value || !world.value || !campaignOption?.dataset?.revision || !worldOption?.dataset?.revision) return null;
    const campaignRevision = Number(campaignOption.dataset.revision);
    const worldRevision = Number(worldOption.dataset.revision);
    if (!Number.isInteger(campaignRevision) || campaignRevision < 1 || !Number.isInteger(worldRevision) || worldRevision < 1) return null;
    return {
      campaignDraft: { id: campaign.value, revision: campaignRevision },
      worldSelectionDraft: { id: world.value, revision: worldRevision }
    };
  }

  async function loadDrafts() {
    const campaignSelect = $('campaignPackageCampaignDraft');
    const worldSelect = $('campaignPackageWorldDraft');
    try {
      const [campaigns, worlds] = await Promise.all([
        api('/api/antistasi-campaign-drafts'),
        api('/api/antistasi-world-selection-drafts')
      ]);
      fill(campaignSelect, campaigns, 'campaign');
      fill(worldSelect, worlds, 'world');
      const ready = !campaignSelect.disabled && !worldSelect.disabled;
      $('campaignPackageStatus').textContent = ready
        ? 'Выберите две сохранённые ревизии. Предпросмотр ничего не применяет и не передаёт в игру.'
        : 'Для предпросмотра нужны сохранённые черновик кампании и черновик выбора карты.';
      $('buildCampaignPackage').disabled = true;
    } catch (error) {
      campaignSelect.disabled = true;
      worldSelect.disabled = true;
      $('buildCampaignPackage').disabled = true;
      $('campaignPackageStatus').textContent = `Не удалось загрузить сохранённые черновики: ${error.message}`;
    }
  }

  async function loadRuntimeSessions() {
    const select = $('campaignPackageRuntimeSession');
    try {
      const sessions = await api('/api/antistasi-campaign-runtime-sessions');
      select.replaceChildren(new Option(sessions.length ? 'Выберите запущенную сессию' : 'Нет подтверждённых запущенных сессий', ''));
      for (const item of sessions) {
        if (!/^[a-f0-9]{32}$/.test(item.sessionId || '') || !item.worldName || !item.missionClass) continue;
        const label = `${item.worldName} · ${item.candidate} · ${item.sessionId.slice(0, 8)}`;
        select.append(new Option(label, item.sessionId));
      }
      select.disabled = select.children.length < 2;
    } catch (error) {
      select.replaceChildren(new Option('Сессии недоступны', ''));
      select.disabled = true;
      $('campaignPackageStatus').textContent = `Не удалось проверить запущенные сессии: ${error.message}`;
    }
  }

  function canPublish() {
    const sessionId = $('campaignPackageRuntimeSession').value;
    return Boolean(validatedPackage && selectedRefs() && sessionId && !publishPending && !publishedPackage && !usedSessionIds.has(sessionId));
  }

  $('campaignPackageCampaignDraft').addEventListener('change', () => invalidate());
  $('campaignPackageWorldDraft').addEventListener('change', () => invalidate());
  $('buildCampaignPackage').onclick = async () => {
    const button = $('buildCampaignPackage');
    const refs = selectedRefs();
    if (!refs) { invalidate(); return; }
    const version = ++selectionVersion;
    validatedPackage = null;
    $('publishCampaignPackage').disabled = true;
    button.disabled = true;
    $('campaignPackageStatus').textContent = 'Проверка ревизий по закреплённым каталогам исходников…';
    $('campaignPackagePreview').textContent = 'Пакет проверяется…';
    try {
      const result = await api('/api/antistasi-campaign-package', 'POST', refs);
      if (version !== selectionVersion) return;
      if (!result || result.status !== 'validated-unapplied'
          || result.format !== 'war-architect-antistasi-campaign-package-v1'
          || !/^[a-f0-9]{64}$/i.test(result.packageSha256 || '')) {
        throw Error('Ответ сервера не подтверждает, что пакет проверен по исходникам и не применён.');
      }
      $('campaignPackagePreview').textContent = renderPackagePreviewText(result);
      $('campaignPackageStatus').textContent = `Предпросмотр готов: пакет для ${result.target.worldId} проверен по каталогу; в игре не применён и в Arma не отправлен.`;
      validatedPackage = result;
      $('publishCampaignPackage').disabled = !canPublish();
      $('checkCampaignPackageStatus').disabled = !publishedPackage || receiptTerminal;
    } catch (error) {
      if (version !== selectionVersion) return;
      $('campaignPackagePreview').textContent = 'Пакет не создан; источник или ревизия не прошли проверку.';
      $('campaignPackageStatus').textContent = `Предпросмотр не собран: ${error.message}`;
    } finally {
      if (version === selectionVersion) button.disabled = publishPending || !selectedRefs();
    }
  };

  $('campaignPackageRuntimeSession').addEventListener('change', () => {
    $('checkCampaignPackageStatus').disabled = !publishedPackage || receiptTerminal;
    $('publishCampaignPackage').disabled = !canPublish();
  });
  $('publishCampaignPackage').onclick = async () => {
    const refs = selectedRefs();
    const sessionId = $('campaignPackageRuntimeSession').value;
    if (!refs || !canPublish()) return;
    const packageAtPublish = validatedPackage;
    publishPending = true;
    const selectors = ['campaignPackageCampaignDraft', 'campaignPackageWorldDraft', 'campaignPackageRuntimeSession', 'buildCampaignPackage'];
    const previousDisabled = selectors.map(id => $(id).disabled);
    selectors.forEach(id => { $(id).disabled = true; });
    const button = $('publishCampaignPackage');
    button.disabled = true;
    $('campaignPackageStatus').textContent = 'Повторная проверка ревизий черновиков, хеша сборки и процесса запущенной Arma…';
    try {
      const result = await api('/api/antistasi-campaign-publish', 'POST', { ...refs, sessionId });
      if (result.status !== 'pending-ack' || result.sessionId !== sessionId
          || result.packageSha256 !== packageAtPublish.packageSha256
          || !/^[0-9a-f-]{36}$/i.test(result.packageId || '')) throw Error('Ответ сервера не подтверждает одноразовый пакет, привязанный к этой сессии.');
      publishedPackage = { sessionId, packageId: result.packageId };
      receiptTerminal = false;
      usedSessionIds.add(sessionId);
      $('campaignPackageStatus').textContent = `Пакет передан в игру (входящая папка ${result.setupDbName}), но ещё не применён: администратор должен нажать «Импорт WA» в окне настройки A3U. Срок действия до ${result.expiresAtUtc}.`;
      $('checkCampaignPackageStatus').disabled = false;
      $('campaignPackagePreview').textContent = renderPackagePreviewText({ ...packageAtPublish, transfer: result });
    } catch (error) {
      $('campaignPackageStatus').textContent = `Передача в игру остановлена: ${error.message}`;
    } finally {
      publishPending = false;
      selectors.forEach((id, index) => { $(id).disabled = previousDisabled[index]; });
      button.disabled = !canPublish();
    }
  };
  $('checkCampaignPackageStatus').onclick = async () => {
    if (!publishedPackage) return;
    const button = $('checkCampaignPackageStatus');
    button.disabled = true;
    try {
      const result = await api('/api/antistasi-campaign-package-status', 'POST', publishedPackage);
      const statusText = result.status === 'applied'
        ? `Игра ответила: пакет применён в окне настройки A3U (код ответа: ${result.reasonCode}). Это не запуск кампании: перед стартом убедитесь, что выбрана новая игра; запуск и новый ID кампании не подтверждены.`
        : result.status === 'apply-rejected'
          ? `Игра отклонила пакет (код: ${result.reasonCode}). Часть полей могла измениться — проверьте настройки в окне A3U перед запуском.`
          : result.status === 'expired-no-ack'
            ? 'Срок пакета истёк, игра не ответила. Соберите и передайте новый пакет.'
            : `Ответ игры: ${statusRu(result.status)}.`;
      $('campaignPackageStatus').textContent = statusText;
      $('campaignPackagePreview').textContent = renderPackagePreviewText({ ...validatedPackage, receipt: result });
      if (result.status === 'applied' || result.status === 'apply-rejected' || result.status === 'expired-no-ack') receiptTerminal = true;
    } catch (error) {
      $('campaignPackageStatus').textContent = `Не удалось получить ответ игры (ACK): ${error.message}`;
    } finally {
      button.disabled = !publishedPackage || receiptTerminal;
    }
  };

  $('toggleRawPackageJson')?.addEventListener('change', () => {
    if (validatedPackage) {
      const pkg = publishedPackage ? { ...validatedPackage, transfer: publishedPackage } : validatedPackage;
      $('campaignPackagePreview').textContent = renderPackagePreviewText(pkg);
    }
  });

  loadDrafts();
  loadRuntimeSessions();
})();
