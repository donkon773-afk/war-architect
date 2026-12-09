(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  let currentId = null, savedJson = '';
  const statusRu = code => window.ANTISTASI_PRESENTATION?.formatStatus?.(code) || String(code);
  const yesNo = value => value === true ? 'да' : value === false ? 'нет' : 'неизвестно';
  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, { method, headers: { 'x-nero-session': token, ...(value ? { 'content-type': 'application/json' } : {}) }, body: value ? JSON.stringify(value) : undefined, cache: 'no-store' });
    const result = await response.json();
    if (!response.ok) throw Error(result.error || `Запрос завершился с кодом ${response.status}.`);
    return result;
  };
  function show(record, message) {
    currentId = record.id;
    savedJson = JSON.stringify(record, null, 2);
    $('sessionManifestJson').value = savedJson;
    $('sessionManifestStatus').textContent = message || `${record.id} · рев. ${record.revision} · готовность записи: ${statusRu(record.readiness)} — только по метаданным, запуск игры не подтверждён`;
  }
  function allowDiscard() { return $('sessionManifestJson').value === savedJson || confirm('Есть несохранённые изменения записи. Продолжить без сохранения?'); }
  async function reloadList() {
    try {
      const records = await api('/api/antistasi-session-manifests');
      const list = $('sessionManifestList'); list.replaceChildren();
      for (const record of records) {
        const button = document.createElement('button'); button.type = 'button'; button.className = 'session-manifest-item'; button.setAttribute('aria-current', record.id === currentId ? 'true' : 'false');
        button.textContent = `${record.id.slice(0, 8)} · рев. ${record.revision} · ${statusRu(record.readiness)}`;
        button.onclick = async () => { if (!allowDiscard()) return; try { show(await api('/api/antistasi-session-manifest?id=' + encodeURIComponent(record.id))); await reloadList(); } catch (error) { $('sessionManifestStatus').textContent = error.message; } };
        list.append(button);
      }
      $('sessionManifestListStatus').textContent = records.length ? `Сохранённых записей: ${records.length}. Факт запуска игры этот список не проверяет.` : 'Сохранённых записей пока нет.';
    } catch (error) { $('sessionManifestListStatus').textContent = error.message; }
  }
  $('newSessionManifest').onclick = async () => {
    if (!allowDiscard()) return;
    try { show(await api('/api/antistasi-session-manifest?new=1'), 'Новая запись: все неизвестные значения оставлены null.'); await reloadList(); }
    catch (error) { $('sessionManifestStatus').textContent = error.message; }
  };
  $('reloadSessionManifests').onclick = reloadList;
  $('saveSessionManifest').onclick = async () => {
    const button = $('saveSessionManifest'); button.disabled = true;
    try {
      const record = JSON.parse($('sessionManifestJson').value);
      if (currentId && record.id !== currentId) throw Error('UUID не совпадает с открытой записью. Создайте новую запись для другого ID.');
      show(await api('/api/antistasi-session-manifest', 'POST', record));
      await reloadList();
    } catch (error) { $('sessionManifestStatus').textContent = error.message; }
    finally { button.disabled = false; }
  };
  $('previewAntistasiModProfile').onclick = async () => {
    const button = $('previewAntistasiModProfile'); button.disabled = true;
    $('antistasiPreflightStatus').textContent = 'Проверка запуска по метаданным профиля и исходников. Процессы не запускаются.';
    try {
      const manifest = JSON.parse($('sessionManifestJson').value);
      const preview = await api('/api/antistasi-launch-preflight', 'POST', manifest);
      $('antistasiPreflightPreview').textContent = JSON.stringify(preview, null, 2);
      $('antistasiPreflightStatus').textContent = `Проверка запуска выполнена (без запуска) · можно запускать: ${yesNo(preview.launchReady)} (launchReady) · профиль совпадает с ожидаемым: ${yesNo(preview.expectedParity.exact)} · совпадает с текущим лаунчером: ${yesNo(preview.expectedParity.observedLauncherParity)}. Запуск сервера и HC с этого экрана не предусмотрен.`;
    } catch (error) {
      $('antistasiPreflightStatus').textContent = `Проверка запуска не пройдена: ${error.message}`;
      $('antistasiPreflightPreview').textContent = 'Профиль некорректен или не хватает подтверждённых метаданных. Лаунчер не вызывался.';
    } finally { button.disabled = false; }
  };
  const stage11DryRunBtn = $('planIsolatedSessionDryRun') || $('prepareIsolatedSessionPlan');
  if (stage11DryRunBtn) {
    stage11DryRunBtn.onclick = async () => {
      stage11DryRunBtn.disabled = true;
      $('antistasiPreflightStatus').textContent = 'Составляется план изолированной сессии без запуска (этап 11, dry-run)…';
      try {
        const result = await api('/api/antistasi-isolated-session-plan', 'POST', {
          missionTemplate: 'Antistasi_Altis.Altis',
          port: 23701
        });
        if (!result || result.verified !== true || result.launchRequested !== false
            || !Array.isArray(result.spawnedProcesses) || result.spawnedProcesses.length !== 0) {
          throw Error(result?.error || 'Сервер не подтвердил, что план составлен без запуска процессов.');
        }
        $('antistasiPreflightPreview').textContent = JSON.stringify(result, null, 2);
        $('antistasiPreflightStatus').textContent = `План изолированной сессии проверен · порт ${result.port} · процессов Arma: 0. Arma не запускалась.`;
      } catch (error) {
        $('antistasiPreflightStatus').textContent = `План изолированной сессии не составлен: ${error.message}. Arma не запускалась.`;
        $('antistasiPreflightPreview').textContent = `Игровые процессы не запускались.\nОшибка: ${error.message}`;
      } finally {
        stage11DryRunBtn.disabled = false;
      }
    };
  }
  reloadList();
})();
