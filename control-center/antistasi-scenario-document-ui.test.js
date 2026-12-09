'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const model = require('./antistasi-scenario-document-model');

const html = fs.readFileSync(path.join(__dirname, 'antistasi.html'), 'utf8');
const ui = fs.readFileSync(path.join(__dirname, 'antistasi-scenario-document-ui.js'), 'utf8');
const server = fs.readFileSync(path.join(__dirname, 'server.js'), 'utf8');
const sdApi = require('./antistasi-scenario-document-api');

test('every element the ScenarioDocument editor addresses exists in antistasi.html', () => {
  const ids = [...new Set([...ui.matchAll(/\$\('([A-Za-z0-9:_-]+)'\)/g)].map(m => m[1]))];
  assert(ids.length > 20);
  for (const id of ids) assert(html.includes(`id="${id}"`), `missing #${id}`);
  for (const mode of ['native', 'one-llm', 'two-llm']) assert(html.includes(`name="sdAiMode" value="${mode}"`));
  for (const id of ['sdValidate', 'sdProjectPath', 'sdMapDetail', 'sdMapRows', 'sdMapFilter']) assert(ids.includes(id), `editor uses #${id}`);
});

test('existing localized editor and script order are preserved; the new scripts load last', () => {
  const scripts = [...html.matchAll(/<script src="([^"]+)"><\/script>/g)].map(m => m[1]);
  assert.deepEqual(scripts, ['/antistasi-world-catalog.js', '/antistasi-campaign-presentation.js', '/antistasi-campaign-source.js', '/antistasi-campaign-package-ui.js', '/antistasi-mission-preset-ui.js', '/antistasi-session-manifest.js', '/antistasi-plan.js', '/antistasi-scenario-document-model.js', '/antistasi-scenario-document-ui.js']);
  for (const id of ['campaignParamGroups', 'campaignFactionOcc', 'worldCatalogSelect', 'missionPresetList', 'buildMissionPreset']) assert(html.includes(`id="${id}"`), `existing editor element #${id} kept`);
  for (const script of scripts) assert(server.includes(`'${script}'`), `server serves ${script}`);
});

// Machine contract of the page: every tag that carries an id, form value, data-*, link or label target,
// with all its attributes except human text (title, placeholder). Visible Russian text may change.
function pageContract(text) {
  return [...text.matchAll(/<([a-z][a-z0-9]*)\b([^>]*)>/gi)]
    .map(([, tag, attrs]) => [tag.toLowerCase(), [...attrs.matchAll(/\s([a-z][a-z0-9-]*)(?:="([^"]*)")?/gi)].filter(([, name]) => !['title', 'placeholder'].includes(name.toLowerCase())).map(([, name, value = '']) => `${name}=${value}`)])
    .filter(([, attrs]) => attrs.some(a => /^(id|name|value|for|src|href|data-[a-z-]+)=/.test(a)))
    .map(([tag, attrs]) => `${tag} ${attrs.join(' ')}`);
}

test('Antistasi page keeps its DOM ids, form values and data-side outside the ScenarioDocument section (text may be localized)', () => {
  const backup = path.join(__dirname, '..', 'backups', 'a19-scenario-document-20261030', 'antistasi.html');
  if (!fs.existsSync(backup)) return;
  // Line-based: drop the additive v2 section and its scripts; the remaining machine contract must match the pre-v2 page.
  const strip = text => {
    const lines = text.split('\n'), start = lines.findIndex(l => l.includes('<!-- A19: ScenarioDocument v2 editor'));
    if (start >= 0) { let end = start; while (!lines[end + 1].includes('<div class="layout">')) end++; lines.splice(start, end - start + 1); }
    return lines.filter(l => !/<script src="\/antistasi-scenario-document-[a-z]+\.js"><\/script>/.test(l)).join('\n');
  };
  assert.deepEqual(pageContract(strip(html)), pageContract(strip(fs.readFileSync(backup, 'utf8'))));
});

test('Russian localization pass changed only visible text: the whole page contract matches the pre-localization backup', () => {
  const backup = path.join(__dirname, '..', 'backups', 'claude-ru-antistasi-ui-20261030', 'control-center', 'antistasi.html');
  if (!fs.existsSync(backup)) return;
  const before = pageContract(fs.readFileSync(backup, 'utf8')), after = pageContract(html);
  assert(after.length > 100, 'contract covers the page');
  assert.deepEqual(after, before);
});

test('editor only uses text APIs for catalog/document data', () => {
  assert(!/innerHTML|insertAdjacentHTML|outerHTML|eval\(|new Function/.test(ui));
  const modelSource = fs.readFileSync(path.join(__dirname, 'antistasi-scenario-document-model.js'), 'utf8');
  assert(!/innerHTML|insertAdjacentHTML|outerHTML|eval\(|new Function|document\./.test(modelSource));
});

test('every editor button calls a route the server actually handles', () => {
  const calls = [...ui.matchAll(/api\(\s*[`'](\/api\/[a-z-]+)[^`']*[`'](?:\s*,\s*'(GET|POST)')?/g)].map(m => ({ path: m[1], method: m[2] || 'GET' }));
  const own = calls.filter(c => c.path.startsWith('/api/antistasi-scenario-document') || ['/api/antistasi-map-compat', '/api/antistasi-ai-nodes', '/api/antistasi-project-path'].includes(c.path));
  assert(own.length >= 9);
  for (const c of own) assert((c.method === 'GET' ? sdApi.GET_ROUTES : sdApi.POST_ROUTES).has(c.path), `${c.method} ${c.path} handled`);
  assert(server.includes("handleRoute({method:'GET'"), 'server delegates GETs'); assert(server.includes("handleRoute({method:'POST'"), 'server delegates POSTs');
  for (const other of calls.filter(c => !own.includes(c))) assert(server.includes(`'${other.path}'`) || server.includes(`"${other.path}"`), `server handles ${other.path}`);
  for (const id of ['sdNew', 'sdOpen', 'sdSave', 'sdValidate', 'sdImport', 'sdCompile', 'sdExport', 'sdModsFromLauncher']) assert(ui.includes(`$('${id}').onclick`), `#${id} is wired`);
});

test('New, Open and Import ask before discarding unsaved edits; browse controls do not mark the document dirty', () => {
  for (const handler of ['sdNew', 'sdOpen', 'sdImport']) {
    const start = ui.indexOf(`$('${handler}').onclick`), body = ui.slice(start, ui.indexOf('\n  $(', start + 10));
    assert(body.includes('confirmDiscard()'), `${handler} guards unsaved edits`);
  }
  assert(/dirty = false;/.test(ui.slice(ui.indexOf('function fill()'), ui.indexOf('function collectMods()'))), 'loading a document clears the dirty flag');
  for (const id of ['sdList', 'sdMapFilter', 'sdParamFilter', 'sdRawJson']) assert(ui.includes(`'${id}'`) && /NON_DOCUMENT_CONTROLS = new Set\(\[[^\]]*'sdMapFilter'/.test(ui));
  assert(ui.includes("event.target?.id || event.target?.name"), 'radio buttons (name only) count as edits');
  assert(ui.includes("addEventListener('beforeunload'"));
});

test('map statuses are distinct and never present downgraded, extension or blocked maps as ready', () => {
  const options = [
    { worldId: 'Altis', title: 'Altis', missionClass: 'Antistasi_Altis', supportMode: 'native-a3u', status: 'native-ready', launchable: true, blockers: [], reasons: [], requiredModRefs: [{ id: '3020755032', workshopId: '3020755032', name: 'Antistasi Ultimate' }] },
    { worldId: 'Tanoa', missionClass: 'Antistasi_Tanoa', supportMode: 'native-a3u', launchable: false, blockers: ['NATIVE_MISSION_CLASS_MISMATCH'], reasons: [] },
    { worldId: 'Ext', missionClass: 'WA_Ext', supportMode: 'war-architect-extension', launchable: false, blockers: ['MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED'], reasons: ['plan only'] },
    { worldId: 'Farabad', missionClass: null, supportMode: 'blocked', status: 'blocked', launchable: false, blockers: ['MAP_BLOCKED_BY_MANIFEST'], reasons: ['Missing NavGrid'], mapInfoStatus: 'missing', navGridStatus: 'missing', requiredModRefs: [{ id: '3667101730', workshopId: '3667101730', name: 'MDE Walzton Objects', folder: '@Walzton, USA Objects' }] }
  ];
  assert.deepEqual(options.map(model.mapStatus), ['native-ready', 'native-downgraded', 'extension-not-implemented', 'blocked']);
  assert.equal(new Set(options.map(o => model.MAP_STATUS_RU[model.mapStatus(o)])).size, 4);
  assert(!model.mapOptionLabel(options[0]).includes('⛔'));
  for (const o of options.slice(1)) assert(model.mapOptionLabel(o).includes('⛔'), `${o.worldId} marked as not launchable`);
  assert.deepEqual(model.statusCounts(options), { 'native-ready': 1, 'native-downgraded': 1, 'extension-not-implemented': 1, blocked: 1 });
  assert.deepEqual(model.mapRows(options, 'blocked').map(r => r.worldId), ['Farabad']);
  const farabad = model.mapDetailLines(options[3], 'Farabad').join('\n');
  assert.match(farabad, /Заблокирована · нужен источник/); assert.match(farabad, /navGrid: missing/); assert.match(farabad, /@Walzton, USA Objects · MDE Walzton Objects · Workshop 3667101730/); assert.match(farabad, /• Missing NavGrid/);
  assert.match(model.mapDetailLines(null, 'Gone').join(''), /Нет в реестре карт/);
  assert.equal(model.mapStatus(undefined), 'not-in-manifest');
});

test('manifest summary text distinguishes missing, invalid and ready registries', () => {
  assert.equal(model.manifestSummary(null), 'Реестр карт не загружен.');
  assert.match(model.manifestSummary({ manifest: { ready: false, status: 'manifest-missing', message: 'нет файла' } }), /manifest-missing: файл реестра не найден\). нет файла .*заблокированы/);
  assert.match(model.manifestSummary({ manifest: { ready: false, status: 'manifest-invalid', message: 'плохо' } }), /не проходит проверку контракта/);
  const ready = { manifest: { ready: true, status: 'ready', warnings: [{ field: 'totalWorlds', declared: 3, actual: 2 }] }, coverage: { status: 'complete', manifestWorlds: 2, counts: { 'native-a3u': 1, blocked: 1 }, missingPinnedWorlds: [], downgradedNative: [] }, options: [{ worldId: 'A', supportMode: 'native-a3u', launchable: true }, { worldId: 'F', supportMode: 'blocked' }] };
  const text = model.manifestSummary(ready);
  assert.match(text, /2 миров/); assert.match(text, /Доступно: 1, понижено: 0/); assert.match(text, /totalWorlds 3≠2/);
});

test('mod helpers parse conflicts strictly and keep launcher extras apart from requirements', () => {
  assert.deepEqual(model.parseConflicts('@a | @b | дубль | и ещё\n\n'), [{ a: '@a', b: '@b', reason: 'дубль | и ещё' }]);
  assert.throws(() => model.parseConflicts('@a'), /строка 1/);
  const compiled = { modLock: { requiredMods: ['@CBA_A3', '@Antistasi Ultimate - Mod', '@Walzton, USA Objects'], forbiddenMods: ['@NeroAI_Antistasi'] }, modPreflight: { activeMods: ['@cba_a3', '@Antistasi Ultimate - Mod', '@Farabad Local', '@ace', '@NeroAI_Antistasi'], requirementMatches: [{ required: '@Walzton, USA Objects', matchedMod: '@Farabad Local', by: 'workshopId' }] } };
  assert.deepEqual(model.launcherExtras(compiled), ['@ace']);
});

test('project path line shows the verified folder, a restart hint or the fail-closed reason', () => {
  assert.match(model.projectPathText({ ready: true, root: 'C:/AI/NeroAI_5.0-antistasi', source: 'desktop-ii', inUse: 'C:/AI/NeroAI_5.0-antistasi', restartRequired: false, launcherModCount: 3 }), /C:\/AI\/NeroAI_5.0-antistasi \(источник: desktop-ii\) · модов в списке запуска: 3/);
  assert.match(model.projectPathText({ ready: true, root: 'C:/new', source: 'env:WA_NEROAI_ANTISTASI_ROOT', inUse: 'C:/old', restartRequired: true, launcherModCount: null }), /перезапустите панель/);
  const missing = model.projectPathText({ ready: false, checked: [{ root: 'C:/x', source: 'legacy-sibling', missing: ['AGENTS.md'] }] });
  assert.match(missing, /не найдена — запуск Antistasi заблокирован/); assert.match(missing, /C:\/x \(legacy-sibling; нет: AGENTS.md\)/);
});
