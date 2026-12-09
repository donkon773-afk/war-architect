/* simplify (02.11.2026): fewer places doing the same thing in the launcher.
 * - Launch presets live in the Missions library (one list of everything you can open): the presets
 *   panel moves under the mission cards as a fold; its own tab is hidden. ?tab=presets opens it there.
 * - The links that only repeated the tabs (map editor, operations) are hidden; the tabs stay.
 * - Short tab names. Ids and handlers are untouched: tests and other modules keep working.
 * Runs after workspace.js. */
(() => {
  const by = id => document.getElementById(id);
  const missions = by('missionsPanel'), presetsPanel = by('presetsPanel');
  let fold = null;
  if (missions && presetsPanel) {
    fold = document.createElement('details');
    fold.className = 'wa-fold'; fold.id = 'presetsFold';
    const summary = document.createElement('summary');
    summary.textContent = 'Пресеты запуска Warlords — сохранить текущие настройки, перезаписать, удалить';
    fold.append(summary, ...presetsPanel.children);
    missions.append(fold);
    if (by('presetsTab')) by('presetsTab').hidden = true;
  }
  for (const id of ['designerEntry']) if (by(id)) by(id).hidden = true;
  const names = { missionsTab: 'Миссии', launchTab: 'Сценарий', mapPresetsTab: 'Карта', setupsTab: 'Войска', operationsTab: 'Операции', jevlunaTab: 'MACS', antistasiTab: 'Antistasi', devmodeTab: 'Эксперименты' };
  for (const [id, text] of Object.entries(names)) if (by(id)) by(id).textContent = text;
  // presets were reached through their tab: now the Missions tab with the fold open
  if (by('presetsTab')) by('presetsTab').addEventListener('click', () => { by('missionsTab')?.click(); if (fold) fold.open = true; });
  if (new URLSearchParams(location.search).get('tab') === 'presets') { by('missionsTab')?.click(); if (fold) { fold.open = true; fold.scrollIntoView({ block: 'start' }); } }
})();
