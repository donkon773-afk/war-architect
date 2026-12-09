(root => {
  'use strict';
  // Pure helpers for the ScenarioDocument v2 editor: map-status labels,
  // registry summary, mod-list parsing and the Antistasi folder line. No DOM
  // access, so the same file is loaded by the page and by the node tests.

  const MAP_STATUS_RU = Object.freeze({
    'native-ready': 'Штатная A3U · доступна',
    'native-downgraded': 'Помечена штатной, но понижена · запуск заблокирован',
    'extension-not-implemented': 'Расширение War Architect · в игре не реализовано',
    blocked: 'Заблокирована · нужен источник',
    'not-in-manifest': 'Нет в реестре карт · запуск заблокирован'
  });
  const MANIFEST_STATUS_RU = Object.freeze({
    ready: 'загружен',
    'manifest-missing': 'файл реестра не найден',
    'manifest-invalid-json': 'некорректный JSON',
    'manifest-invalid': 'не проходит проверку контракта',
    'manifest-read-error': 'файл не читается'
  });
  const STATUS_ORDER = Object.freeze(['native-ready', 'native-downgraded', 'extension-not-implemented', 'blocked']);

  function mapStatus(option) {
    if (!option) return 'not-in-manifest';
    if (STATUS_ORDER.includes(option.status)) return option.status;
    if (option.supportMode === 'blocked') return 'blocked';
    if (option.supportMode === 'war-architect-extension') return 'extension-not-implemented';
    return option.launchable ? 'native-ready' : 'native-downgraded';
  }

  function mapOptionLabel(option) {
    const status = mapStatus(option);
    return `${option.title || option.worldId} · ${option.worldId}${option.missionClass ? ' / ' + option.missionClass : ''} · ${MAP_STATUS_RU[status]}${status === 'native-ready' ? '' : ' · ⛔'}`;
  }

  function modRefText(ref) {
    if (typeof ref === 'string') return ref;
    const parts = [ref.folder || ref.id];
    if (ref.name) parts.push(ref.name);
    if (ref.workshopId) parts.push(`Workshop ${ref.workshopId}`);
    return parts.join(' · ');
  }

  // Lines describing the selected world: status, blockers, registry reasons.
  function mapDetailLines(option, worldId) {
    if (!worldId) return ['Карта не выбрана.'];
    if (!option) return [`${worldId}: ${MAP_STATUS_RU['not-in-manifest']}. Выбор сохранён в документе, компиляция его заблокирует.`];
    const lines = [`${option.worldId}: ${MAP_STATUS_RU[mapStatus(option)]}`];
    lines.push(`местность (terrainId): ${option.terrainId || '—'} · класс миссии: ${option.missionClass || 'нет'} · mapInfo: ${option.mapInfoStatus || 'не указан'} · navGrid: ${option.navGridStatus || 'не указан'}`);
    const refs = option.requiredModRefs || option.requiredMods || [];
    if (refs.length) lines.push(`Моды из реестра: ${refs.map(modRefText).join('; ')}`);
    if (option.blockers?.length) lines.push(`Блокеры: ${option.blockers.join(', ')}`);
    for (const reason of option.reasons || []) lines.push(`• ${reason}`);
    return lines;
  }

  function manifestSummary(mapCompat) {
    const m = mapCompat?.manifest, c = mapCompat?.coverage;
    if (!m) return 'Реестр карт не загружен.';
    if (!m.ready) return `Реестр совместимости карт недоступен (${m.status}${MANIFEST_STATUS_RU[m.status] ? ': ' + MANIFEST_STATUS_RU[m.status] : ''}). ${m.message} Выбор сохраняется в документе, но компиляция и запуск заблокированы.`;
    if (c.status === 'unavailable') return `Реестр карт загружен, но закреплённый каталог карт A3U недоступен (${c.worldCatalogStatus}); запуск заблокирован.`;
    const counts = statusCounts(mapCompat.options);
    const warn = (m.warnings || []).length ? ` · предупреждения реестра: ${m.warnings.map(w => `${w.field} ${w.declared}≠${w.actual}`).join(', ')}` : '';
    return `Реестр карт: ${c.manifestWorlds} миров (штатных A3U: ${c.counts['native-a3u'] || 0}, расширений: ${c.counts['war-architect-extension'] || 0}, заблокировано: ${c.counts.blocked || 0}). Доступно: ${counts['native-ready']}, понижено: ${counts['native-downgraded']}. Покрытие закреплённого каталога A3U: ${c.status === 'complete' ? 'полное' : 'неполное'}${c.missingPinnedWorlds.length ? ` · нет: ${c.missingPinnedWorlds.join(', ')}` : ''}${c.downgradedNative.length ? ` · понижены: ${c.downgradedNative.map(d => d.worldId).join(', ')}` : ''}${warn}.`;
  }

  function statusCounts(options) {
    const counts = Object.fromEntries(STATUS_ORDER.map(s => [s, 0]));
    for (const o of options || []) counts[mapStatus(o)]++;
    return counts;
  }

  // Rows for the all-maps table, filtered by status ('' = all).
  function mapRows(options, filter = '') {
    return (options || []).filter(o => !filter || mapStatus(o) === filter).map(o => ({
      worldId: o.worldId, title: o.title || o.worldId, missionClass: o.missionClass || '—', status: mapStatus(o), statusText: MAP_STATUS_RU[mapStatus(o)],
      mods: (o.requiredModRefs || o.requiredMods || []).map(modRefText).join('; ') || '—', detail: [...(o.blockers || []), ...(o.reasons || [])].join(' · ') || '—'
    }));
  }

  function modLines(text) { return String(text || '').split(/\r?\n/).map(s => s.trim()).filter(Boolean); }

  function parseConflicts(text) {
    return modLines(text).map((line, i) => {
      const [a, b, ...reason] = line.split('|').map(s => s.trim());
      if (!a || !b) throw Error(`Конфликт модов, строка ${i + 1}: формат «@modA | @modB | причина».`);
      return { a, b, reason: reason.join(' | ') };
    });
  }

  // Launcher mods not already covered by a requirement (by folder, alias or Workshop ID).
  function launcherExtras(compiled) {
    const covered = new Set([...(compiled?.modLock?.requiredMods || []), ...(compiled?.modPreflight?.requirementMatches || []).map(m => m.matchedMod)].map(m => m.toLowerCase()));
    const forbidden = new Set((compiled?.modLock?.forbiddenMods || []).map(m => m.toLowerCase()));
    return (compiled?.modPreflight?.activeMods || []).filter(m => !covered.has(m.toLowerCase()) && !forbidden.has(m.toLowerCase()));
  }

  function projectPathText(p) {
    if (!p) return 'Папка NeroAI 5.0 [Antistasi]: не проверена.';
    if (!p.ready) return `Папка NeroAI 5.0 [Antistasi] не найдена — запуск Antistasi заблокирован. Проверено: ${(p.checked || []).map(c => `${c.root} (${c.source}; нет: ${c.missing.join(', ')})`).join('; ') || 'ни одного пути'}. Укажите папку в WA_NEROAI_ANTISTASI_ROOT и перезапустите панель.`;
    return `Папка NeroAI 5.0 [Antistasi]: ${p.root} (источник: ${p.source})${p.restartRequired ? ` · панель использует ${p.inUse} — перезапустите панель` : ''} · модов в списке запуска: ${p.launcherModCount ?? 'список не прочитан'}.`;
  }

  const api = { MAP_STATUS_RU, MANIFEST_STATUS_RU, STATUS_ORDER, mapStatus, mapOptionLabel, modRefText, mapDetailLines, manifestSummary, statusCounts, mapRows, modLines, parseConflicts, launcherExtras, projectPathText };
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.ANTISTASI_SCENARIO_MODEL = Object.freeze(api);
})(typeof window === 'undefined' ? globalThis : window);
