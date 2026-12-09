(() => {
  'use strict';

  const ANTISTASI_PRESENTATION = window.ANTISTASI_PRESENTATION;

  const $ = id => document.getElementById(id);
  const token = window.NERO_SESSION_TOKEN;
  const sides = ['Occ', 'Inv', 'Reb', 'Riv', 'Civ'];
  let catalog = null, draft = null, savedSnapshot = '';

  const api = async (url, method = 'GET', value) => {
    const response = await fetch(url, {
      method,
      headers: {
        'x-nero-session': token,
        ...(value ? { 'content-type': 'application/json' } : {})
      },
      body: value ? JSON.stringify(value) : undefined,
      cache: 'no-store'
    });
    const data = await response.json();
    if (!response.ok) throw Error(data.message || data.error || `Запрос завершился с кодом ${response.status}.`);
    return data;
  };

  const json = value => JSON.stringify(value, null, 2);

  function snapshot(d) {
    if (!d) return '';
    return JSON.stringify({
      factionTemplates: d.factionTemplates || {},
      a3uParams: d.a3uParams || {}
    });
  }

  function hasChanges() {
    return !!draft && snapshot(draft) !== savedSnapshot;
  }

  function syncDirty() {
    $('saveCampaignDraft').disabled = !catalog?.ready || !draft || !hasChanges();
  }

  function setPreview(message) {
    if (!draft) return;
    const isRaw = $('toggleRawDraftJson')?.checked;
    $('campaignDraftPreview').textContent = isRaw
      ? json(draft)
      : ANTISTASI_PRESENTATION.formatDraftPreview(draft, catalog);
    $('campaignDraftStatus').textContent = message || `${draft.id} · рев. ${draft.revision} · черновик по исходникам · доступность в игре неизвестна`;
    syncDirty();
  }

  function updateDraftFromControls() {
    if (!draft || !catalog?.ready) return;
    draft.factionTemplates = Object.fromEntries(sides.map(side => [side, $(`campaignFaction${side}`).value || null]));
    const params = {};
    for (const select of $('campaignParamGroups').querySelectorAll('select[data-param]')) {
      if (select.value !== '') params[select.dataset.param] = Number(select.value);
    }
    draft.a3uParams = params;
    setPreview('Есть несохранённые изменения черновика. В миссию они не передаются.');
    renderFactionEvidence();
  }

  function renderFactionEvidence() {
    if (!catalog) return;
    const selected = sides.map(side => {
      const key = draft?.factionTemplates?.[side];
      const template = key ? catalog.factionTemplates[side].find(item => item.key === key) : null;
      return template ? {
        side,
        sideRu: ANTISTASI_PRESENTATION.sideNamesRu[side] || side,
        key,
        name: template.displayName,
        file: template.file,
        requiredAddons: template.requiredAddons,
        maps: template.maps,
        climate: template.climate,
        forceDLC: template.forceDLC,
        equipFlags: template.equipFlags,
        source: template.source,
        availability: 'только по исходникам; A3A_setup_loadedPatches не проверялся'
      } : null;
    }).filter(Boolean);
    $('campaignFactionEvidence').textContent = selected.length
      ? json({ gate: catalog.runtimeGates.factionTemplates, selectedTemplates: selected })
      : 'Шаблоны не выбраны. Загруженные в игре аддоны (A3A_setup_loadedPatches) не проверяются.';
  }

  function renderFactionSelectors() {
    for (const side of sides) {
      const select = $(`campaignFaction${side}`);
      const sideRu = ANTISTASI_PRESENTATION.sideNamesRu[side] || side;
      select.replaceChildren(new Option(`— не выбрано: ${sideRu} —`, ''));
      for (const item of catalog.factionTemplates[side]) {
        select.append(new Option(`${item.displayName} · ${item.key}`, item.key));
      }
      select.disabled = false;
    }
  }

  function renderParamGroups() {
    const groups = new Map();
    for (const param of catalog.campaignParams) {
      if (!groups.has(param.category)) groups.set(param.category, []);
      groups.get(param.category).push(param);
    }
    const root = $('campaignParamGroups');
    root.replaceChildren();

    for (const [category, params] of groups) {
      const catPres = ANTISTASI_PRESENTATION.getCategory(category) || { title: category, description: '' };
      const details = document.createElement('details');
      details.className = 'campaign-param-group';

      const summary = document.createElement('summary');
      summary.textContent = `${catPres.title} · ${params.length}`;
      summary.title = catPres.description || catPres.title;
      details.append(summary);

      if (catPres.description) {
        const catDesc = document.createElement('p');
        catDesc.className = 'campaign-param-group-desc hint';
        catDesc.textContent = catPres.description;
        details.append(catDesc);
      }

      for (const param of params) {
        const pres = ANTISTASI_PRESENTATION.getParam(param.key);
        const title = pres ? pres.title : param.title;
        const desc = pres ? pres.description : '';
        const tech = pres ? pres.technicalTerm : param.key;
        const defaultLabel = pres ? pres.defaultLabel : String(param.defaultValue);

        const row = document.createElement('label');
        row.className = 'campaign-param-row';
        row.dataset.search = `${param.key} ${title} ${desc} ${catPres.title} ${category} ${tech}`.toLocaleLowerCase();

        const caption = document.createElement('div');
        caption.className = 'campaign-param-caption';

        const titleSpan = document.createElement('strong');
        titleSpan.className = 'campaign-param-title';
        titleSpan.textContent = title;

        const descSpan = document.createElement('span');
        descSpan.className = 'campaign-param-desc';
        descSpan.textContent = desc;

        const meta = document.createElement('small');
        meta.className = 'campaign-param-meta';
        meta.textContent = `${tech} · по умолчанию: ${defaultLabel}`;

        caption.append(titleSpan, descSpan, meta);

        const select = document.createElement('select');
        select.dataset.param = param.key;
        select.disabled = !draft;

        select.append(new Option(`— по умолчанию (${defaultLabel}) —`, ''));

        param.values.forEach(value => {
          const optLabel = pres?.optionsByValue[String(value)] !== undefined
            ? pres.optionsByValue[String(value)]
            : String(value);
          select.append(new Option(optLabel, String(value)));
        });

        select.value = draft && Object.hasOwn(draft.a3uParams, param.key) ? String(draft.a3uParams[param.key]) : '';
        select.onchange = updateDraftFromControls;

        row.append(caption, select);
        details.append(row);
      }
      root.append(details);
    }
    $('campaignParamFilter').disabled = false;
  }

  function applyDraft(value, status) {
    draft = value;
    savedSnapshot = snapshot(value);

    for (const side of sides) $(`campaignFaction${side}`).value = value.factionTemplates[side] || '';
    for (const select of $('campaignParamGroups').querySelectorAll('select[data-param]')) {
      select.disabled = false;
      select.value = Object.hasOwn(value.a3uParams, select.dataset.param) ? String(value.a3uParams[select.dataset.param]) : '';
    }

    const isRaw = $('toggleRawDraftJson')?.checked;
    $('campaignDraftPreview').textContent = isRaw
      ? json(value)
      : ANTISTASI_PRESENTATION.formatDraftPreview(value, catalog);

    $('campaignDraftStatus').textContent = status || `${value.id} · рев. ${value.revision} · черновик по исходникам · доступность в игре неизвестна`;
    renderFactionEvidence();
    syncDirty();
  }

  async function loadDraftList() {
    const root = $('campaignDraftList');
    root.replaceChildren();
    if (!catalog?.ready) {
      $('campaignDraftListStatus').textContent = 'Каталог исходников A3U недоступен.';
      return;
    }
    try {
      const items = await api('/api/antistasi-campaign-drafts');
      for (const item of items) {
        const button = document.createElement('button');
        button.type = 'button';
        button.className = 'session-manifest-item';
        button.textContent = `${item.id.slice(0, 8)} · рев. ${item.revision} · фракций: ${item.factionCount} · параметров: ${item.parameterCount}`;
        button.onclick = async () => {
          if (hasChanges() && !confirm('Есть несохранённые изменения. Открыть другой черновик?')) return;
          try {
            applyDraft(await api('/api/antistasi-campaign-draft?id=' + encodeURIComponent(item.id)));
          } catch (error) {
            $('campaignDraftStatus').textContent = error.message;
          }
        };
        root.append(button);
      }
      $('campaignDraftListStatus').textContent = items.length
        ? `Сохранённых черновиков: ${items.length}. Совместимость и доступность в игре не проверялись.`
        : 'Сохранённых черновиков кампании пока нет.';
    } catch (error) {
      $('campaignDraftListStatus').textContent = `Список черновиков недоступен: ${error.message}`;
    }
  }

  async function initialize() {
    try {
      catalog = await api('/api/antistasi-campaign-source-catalog');
      if (!catalog.ready) throw Error(`каталог не прошёл проверку (${catalog.status}): ${catalog.message}`);
      $('campaignCatalogStatus').textContent = `Каталог исходников закреплён · A3U ${catalog.target.version} · шаблонов фракций: ${catalog.counts.factionTemplates} · настраиваемых параметров: ${catalog.counts.selectableParams}. Доступность в игре неизвестна.`;
      $('campaignCatalogProvenance').textContent = json({
        catalogRef: catalog.catalogRef,
        capturedAt: catalog.capturedAt,
        counts: catalog.counts,
        runtimeGates: catalog.runtimeGates,
        limitations: catalog.limitations
      });
      $('campaignBlockedParams').textContent = json({
        blockedParamKeys: catalog.blockedParamKeys,
        explanationRu: '3 неоднозначных параметра исходников A3U v12.0.3 заблокированы от редактирования для предотвращения ошибок конфигурации: EGVAR(ultimate,allowLockpickKits), EGVAR(ultimate,lockpickKitBreakChance), A3A_flagGarageBlock.',
        reason: 'Неоднозначные объявления в исходниках нельзя редактировать; черновик их не принимает.',
        runtimeAvailability: 'unknown'
      });
      renderFactionSelectors();
      renderParamGroups();
      for (const side of sides) $(`campaignFaction${side}`).onchange = updateDraftFromControls;
      const initial = await api('/api/antistasi-campaign-draft?new=1');
      $('newCampaignDraft').disabled = false;
      applyDraft(initial, 'Новый черновик по исходникам. Выберите шаблоны фракций и/или параметры.');
      await loadDraftList();
    } catch (error) {
      catalog = null;
      $('campaignCatalogStatus').textContent = `Каталог кампании недоступен: ${error.message} Выбор заблокирован.`;
      for (const side of sides) $(`campaignFaction${side}`).disabled = true;
      $('campaignParamFilter').disabled = true;
      $('newCampaignDraft').disabled = true;
      $('saveCampaignDraft').disabled = true;
      $('campaignBlockedParams').textContent = error.message;
    }
  }

  $('campaignParamFilter').addEventListener('input', event => {
    const query = event.target.value.trim().toLocaleLowerCase();
    for (const row of $('campaignParamGroups').querySelectorAll('.campaign-param-row')) {
      row.hidden = !!query && !row.dataset.search.includes(query);
    }
    for (const group of $('campaignParamGroups').querySelectorAll('.campaign-param-group')) {
      const visible = [...group.querySelectorAll('.campaign-param-row')].some(row => !row.hidden);
      group.hidden = !!query && !visible;
      if (query && visible) group.open = true;
    }
  });

  $('toggleRawDraftJson')?.addEventListener('change', () => {
    if (!draft) return;
    const isRaw = $('toggleRawDraftJson').checked;
    $('campaignDraftPreview').textContent = isRaw
      ? json(draft)
      : ANTISTASI_PRESENTATION.formatDraftPreview(draft, catalog);
  });

  $('newCampaignDraft').onclick = async () => {
    if (hasChanges() && !confirm('Есть несохранённые изменения. Создать новый черновик?')) return;
    try {
      applyDraft(await api('/api/antistasi-campaign-draft?new=1'), 'Новый черновик кампании (по исходникам, в игру не передаётся).');
    } catch (error) {
      $('campaignDraftStatus').textContent = error.message;
    }
  };

  $('saveCampaignDraft').onclick = async () => {
    const button = $('saveCampaignDraft');
    button.disabled = true;
    try {
      const saved = await api('/api/antistasi-campaign-draft', 'POST', draft);
      applyDraft(saved, `${saved.id} · рев. ${saved.revision} · черновик сохранён; к миссии не применён.`);
      await loadDraftList();
    } catch (error) {
      $('campaignDraftStatus').textContent = error.message;
      syncDirty();
    }
  };

  initialize();
})();
