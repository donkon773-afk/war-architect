'use strict';
// Antistasi Architect (AWX): build the mission and the AWX mod, pack and verify
// both, install them into Arma and start the game through awx-launch.ps1.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFile } = require('node:child_process');
const { promisify } = require('node:util');
const run = promisify(execFile);
const store = require('./awx-store');
const builder = require('../tools/build-awx-mission');

const root = path.resolve(__dirname, '..');
const runtime = () => path.join(__dirname, 'data', 'runtime', 'awx');
const MOD_NAME = '@WarArchitect_AWX';
const ADDON_SOURCE = path.join(root, 'awx', 'addons', 'awx_core');
const MOD_DIST = path.join(root, 'dist', MOD_NAME);
const shell = [process.env.NEROAI_PWSH, 'C:\\Program Files\\PowerShell\\7\\pwsh.exe', path.join(process.env.USERPROFILE || '', '.cache', 'codex-runtimes', 'codex-primary-runtime', 'dependencies', 'native', 'powershell', 'pwsh.exe')].find(p => p && fs.existsSync(p)) || 'powershell.exe';
const sha = f => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const fail = (m, code = 400) => { const e = Error(m); e.statusCode = code; throw e; };

function launcherSettings() {
  const core = require('./core');
  const file = path.join(core.projects.antistasi, 'tools', 'antistasi-launch.json');
  if (!fs.existsSync(file)) fail(`Нет настроек запуска Antistasi: ${file}.`);
  const s = core.read(file);
  if (!s.armaRoot || !Array.isArray(s.mods)) fail('Настройки запуска Antistasi неполные (armaRoot, mods).');
  return s;
}

// ---- strategic weapons: asset mods (doc §5b) -------------------------------
// The logic lives in awx_core; only the aircraft/launcher classes come from mods.
// Each enabled feature needs one class of its list: the first class (scenario order) whose
// mods are loaded or installed is used and its missing mods are added, so
// AWX_fnc_stratClass picks the same class in game.
const VANILLA_CLASSES = new Set(['b_ship_mrls_01_f']);
const NERO_STRATEGIC = path.join(root, 'dist', 'strategic-compat', '@NeroAI_Strategic');
// Classes defined by @NeroAI_Strategic (addons/NeroStrategic/config.cpp); it requires FP-5 and RHS AFRF.
const NERO_STRATEGIC_CLASSES = new Map([['neroop_fp5_launcher_e', ['B_FP5_Launcher_F', 'RHS_TU95MS_vvs_dubna']]]);
const FEATURES = [['tu95', 'tu95Classes', 'Ту-95 (Х-555)'], ['missiles', 'missileLaunchers', 'крылатые ракеты'], ['ballistic', 'ballisticLaunchers', 'баллистические ракеты']];
let assetCache = null;
function assetIndex() {
  if (assetCache) return assetCache;
  const file = process.env.AWX_MOD_ASSETS || path.join(root, 'dist', 'mod-assets.json');
  const classes = new Map(), aliases = new Map();
  if (fs.existsSync(file)) {
    const data = JSON.parse(fs.readFileSync(file, 'utf8'));
    for (const m of data.mods || []) for (const a of [m.path, ...(m.aliases || [])].filter(Boolean)) aliases.set(path.win32.normalize(a).toLowerCase(), m.path);
    for (const a of data.assets || []) if (a.class && a.modPath && !classes.has(a.class.toLowerCase())) classes.set(a.class.toLowerCase(), a.modPath);
  }
  assetCache = { classes, aliases, file };
  return assetCache;
}
const modKey = (p, idx) => idx.aliases.get(path.win32.normalize(p).toLowerCase()) || path.win32.normalize(p);

function strategicMods(scenario, mods, index) {
  const st = scenario && scenario.strategic;
  if (!st) return { add: [], chosen: [] };
  const idx = index || assetIndex();
  const loaded = new Set(mods.map(m => modKey(m, idx).toLowerCase()));
  // mods a class needs, or null when the class is unknown
  const needs = cls => {
    const key = cls.toLowerCase();
    if (VANILLA_CLASSES.has(key)) return [];
    if (NERO_STRATEGIC_CLASSES.has(key)) {
      const parts = NERO_STRATEGIC_CLASSES.get(key).map(c => idx.classes.get(c.toLowerCase()));
      return parts.includes(undefined) ? null : [NERO_STRATEGIC, ...parts];
    }
    const mod = idx.classes.get(key);
    return mod ? [mod] : null;
  };
  const add = [], chosen = [];
  for (const [sideKey, sideLabel] of [['occupants', 'оккупанты'], ['invaders', 'захватчики']]) {
    for (const [flag, list, label] of FEATURES) {
      const d = st[sideKey];
      if (!d || !d[flag]) continue;
      const options = (d[list] || []).map(cls => ({ cls, mods: needs(cls) })).filter(o => o.mods);
      // scenario order wins: the first class whose mods are loaded or installed
      const installable = options.find(o => o.mods.every(m => loaded.has(modKey(m, idx).toLowerCase()) || fs.existsSync(m)));
      if (!installable) fail(`Сценарий AWX: для «${label}» (${sideLabel}) нужен хотя бы один из классов ${(d[list] || []).join(', ')}, но ни один мод с этими классами не установлен (или классы неизвестны в ${path.relative(root, idx.file)}). Установите мод или измените список классов.`, 409);
      for (const m of installable.mods) {
        const k = modKey(m, idx).toLowerCase();
        if (!loaded.has(k)) { loaded.add(k); add.push(modKey(m, idx)); }
      }
      chosen.push({ side: sideKey, feature: flag, class: installable.cls, mods: installable.mods });
    }
  }
  return { add, chosen };
}

// A3U modline without the NeroAI Antistasi addon (AWX replaces its role), plus the asset
// mods the scenario's strategic weapons need (only when enabled), plus the AWX mod.
// @NeroAI_Flight (generic flight envelope) stays as it is in the Antistasi modline.
// A world from an A3UE port needs that port mod and the terrain mod, which the plain
// Antistasi modline usually does not have.
function worldMods(scenario) {
  if (!scenario || !scenario.worldId) return [];
  const out = [];
  try { const t = require('./awx-template').worlds().find(w => w.worldId.toLowerCase() === String(scenario.worldId).toLowerCase()); if (t && t.source.mod) out.push(t.source.mod); } catch { /* no A3U installed: nothing to add */ }
  try { const w = require('./scenario-design').world(scenario.worldId); if (w.modPath) out.push(w.modPath); } catch { /* vanilla or unknown terrain */ }
  return out;
}

// Three-tier command of the rebel AI (ThreeTier.enabled, player-as-faction only): the Multi-Agent Combat
// Simulator (MACS, folder JevLuna_Commander: side headquarters and squads), INIDBI2 and, with Overlord on,
// the campaign mod. The folders come from the simulator's own settings.
function commandWanted(scenario) {
  return !!(scenario && scenario.playerSide && scenario.playerSide !== 'rebels' && scenario.threeTier && scenario.threeTier.enabled);
}
function commandMods(scenario) {
  if (!commandWanted(scenario)) return [];
  let settings;
  try { settings = require('./jevluna').settings(); } catch (e) { fail(e.message, 409); }
  const arma = settings.paths && settings.paths.armaDir;
  if (!arma) fail('В настройках боевого симулятора MACS не указана папка Arma 3: откройте симулятор (127.0.0.1:5812) и сохраните её.', 409);
  const list = [path.join(arma, '@JevLuna_Commander')];
  if (scenario.threeTier.overlord) list.push(path.join(arma, '@JevLuna_Overlord'));
  if (settings.paths.inidbi2Dir) list.push(settings.paths.inidbi2Dir);
  for (const m of list) if (!fs.existsSync(m)) fail(`Трёхуровневое командование: нет мода ${m}. Установите моды кнопкой «Установить моды» во вкладке MACS.`, 409);
  return list;
}

// 02.11.2026: mods that the chosen A3U faction templates require (template requiredAddons, e.g. 3CBBAF_Temperate ->
// UK3CB_BAF_Weapons / Units_Common): the launch list used to miss them and the factions failed in game.
function factionMods(scenario) {
  const keys = Object.values((scenario && scenario.start && scenario.start.factions) || {}).filter(Boolean);
  if (!keys.length) return [];
  let raw, mods;
  try { raw = require(path.join(__dirname, '..', 'a3ue-extender', 'addons', 'maps', 'catalog', 'antistasi-ultimate-v12.0.3-campaign.json')); mods = require('./warlords-editor').inventory().mods || []; } catch { return []; }
  const provider = new Map();
  for (const m of mods) for (const p of m.patches || []) if (!provider.has(p.toLowerCase())) provider.set(p.toLowerCase(), m.path);
  const out = [];
  for (const key of keys) {
    const t = raw.factionTemplates.find(f => f.key === key);
    for (const addon of (t && t.fields && t.fields.requiredAddons && t.fields.requiredAddons.value) || []) {
      const p = provider.get(String(addon).toLowerCase());
      if (p && !out.includes(p)) out.push(p);
    }
  }
  return out;
}

function modline(settings, scenario, index) {
  const mods = settings.mods.filter(m => !/[\\/]@NeroAI_Antistasi$/i.test(m));
  const has = m => mods.some(x => path.win32.normalize(x).toLowerCase() === path.win32.normalize(m).toLowerCase());
  for (const m of worldMods(scenario)) if (!has(m)) mods.push(m);
  for (const m of commandMods(scenario)) if (!has(m)) mods.push(m);
  for (const m of factionMods(scenario)) if (!has(m)) mods.push(m);
  for (const m of strategicMods(scenario, mods, index).add) mods.push(m);
  const awx = path.win32.join(settings.armaRoot, MOD_NAME);
  if (!mods.some(m => m.toLowerCase() === awx.toLowerCase())) mods.push(awx);
  return mods;
}

async function pack(sourceDir, outputDir, outputPbo, prefix, mission) {
  fs.mkdirSync(outputDir, { recursive: true });
  const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(root, 'tools', 'pack-pbo.ps1'), '-SourceDir', sourceDir, '-OutputDir', outputDir, '-OutputPbo', outputPbo];
  if (mission) args.push('-Mission'); else args.push('-Prefix', prefix);
  await run(shell, args, { windowsHide: true, timeout: 120000, maxBuffer: 4 * 1024 * 1024 });
  const pbo = path.join(outputDir, outputPbo);
  await run(process.execPath, [path.join(root, 'tools', 'verify-pbo.js'), pbo, sourceDir, ...(mission ? ['--mission'] : [prefix])], { windowsHide: true, timeout: 60000, maxBuffer: 4 * 1024 * 1024 });
  return pbo;
}

async function buildMod() {
  if (!fs.existsSync(path.join(ADDON_SOURCE, 'config.cpp'))) fail('Исходники аддона AWX не найдены (awx\\addons\\awx_core). Аддон ещё не собран.', 409);
  const prefix = fs.readFileSync(path.join(ADDON_SOURCE, '$PBOPREFIX$'), 'utf8').trim();
  const pbo = await pack(ADDON_SOURCE, path.join(MOD_DIST, 'addons'), 'awx_core.pbo', prefix, false);
  const modCpp = path.join(root, 'awx', 'mod.cpp');
  if (fs.existsSync(modCpp)) fs.copyFileSync(modCpp, path.join(MOD_DIST, 'mod.cpp'));
  return { dir: MOD_DIST, pbo, sha256: sha(pbo) };
}

// State of the AWX mod for the control centre: version, function counts per category,
// whether dist/@WarArchitect_AWX is newer than every source file and whether the copy
// installed in Arma matches it. Read-only.
function modStatus() {
  const list = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? list(path.join(dir, e.name)) : [path.join(dir, e.name)]);
  if (!fs.existsSync(path.join(ADDON_SOURCE, 'config.cpp'))) return { source: false };
  const cpp = fs.readFileSync(path.join(ADDON_SOURCE, 'config.cpp'), 'utf8');
  const version = (cpp.match(/version\s*=\s*"([^"]+)"/) || [])[1] || '';
  const functions = dir => { const d = path.join(ADDON_SOURCE, 'functions', dir); return fs.existsSync(d) ? fs.readdirSync(d).filter(f => /^fn_.*\.sqf$/i.test(f)).length : 0; };
  const counts = { core: fs.readdirSync(path.join(ADDON_SOURCE, 'functions')).filter(f => /^fn_.*\.sqf$/i.test(f)).length, overrides: functions('overrides'), strategic: functions('strategic'), build: functions('build'), missions: functions('missions'), command: functions('command') };
  const sourceTime = Math.max(...list(ADDON_SOURCE).map(f => fs.statSync(f).mtimeMs));
  const pbo = path.join(MOD_DIST, 'addons', 'awx_core.pbo');
  const built = fs.existsSync(pbo) ? { at: new Date(fs.statSync(pbo).mtimeMs).toISOString(), sha256: sha(pbo), bytes: fs.statSync(pbo).size } : null;
  let installed = null, armaRoot = '';
  try { armaRoot = launcherSettings().armaRoot; } catch { armaRoot = ''; }
  if (armaRoot) {
    const target = path.join(armaRoot, MOD_NAME, 'addons', 'awx_core.pbo');
    installed = fs.existsSync(target) ? { path: path.join(armaRoot, MOD_NAME), matches: !!built && sha(target) === built.sha256 } : { path: path.join(armaRoot, MOD_NAME), missing: true };
  }
  return { source: true, name: MOD_NAME, version, counts, built, upToDate: !!built && fs.statSync(pbo).mtimeMs >= sourceTime, sourceChangedAt: new Date(sourceTime).toISOString(), installed };
}

// Build everything without touching Arma. Returns paths, hashes and the modline.
async function prepare(id) {
  const scenario = store.get(id);
  // Mods first: a missing asset mod for an enabled strategic feature fails before any build
  const settings = launcherSettings();
  const valid = require('./awx-scenario').validate(scenario);
  const mods = modline(settings, valid);
  const strategic = strategicMods(valid, settings.mods.filter(m => !/[\\/]@NeroAI_Antistasi$/i.test(m))).chosen;
  const missions = path.join(runtime(), 'missions');
  const built = builder.build(scenario, missions);
  const missionPbo = await pack(built.output, path.join(runtime(), 'pbo'), built.name + '.pbo', null, true);
  const mod = await buildMod();
  return { scenario: { id: scenario.id, revision: scenario.revision, title: scenario.title, worldId: scenario.worldId, playerSide: scenario.playerSide }, mission: { name: built.name, pbo: missionPbo, sha256: sha(missionPbo) }, mod, armaRoot: settings.armaRoot, modline: mods, strategic };
}

function copyVerified(from, to) {
  fs.mkdirSync(path.dirname(to), { recursive: true });
  if (fs.existsSync(to)) { const backup = path.join(runtime(), 'backup', new Date().toISOString().replace(/[:.]/g, '-')); fs.mkdirSync(backup, { recursive: true }); fs.copyFileSync(to, path.join(backup, path.basename(to))); }
  fs.copyFileSync(from, to);
  if (sha(from) !== sha(to)) fail(`Копия не совпала: ${to}`, 500);
}

// Install mission + mod into Arma and start the game (awx-launch.ps1 refuses while Arma runs).
async function launch(id, { profile = 'donko' } = {}) {
  if (typeof profile !== 'string' || !profile.trim() || /["\r\n\\/;<>]/.test(profile)) fail('Некорректное имя профиля Arma.');
  // Three-tier command: Overlord switched on if the scenario asks for it, the centre, its mods and bridges started.
  // Before prepare(): on a fresh setup the MACS mods exist only after the centre installed them (commandMods checks them).
  const scenario = require('./awx-scenario').validate(store.get(id));
  let command = null;
  if (commandWanted(scenario)) {
    const j = require('./jevluna');
    const notes = [];
    if (scenario.threeTier.overlord && await j.ensureOverlord(run, shell)) notes.push('Overlord включён в настройках MACS');
    try { notes.push(...(await j.prepare(run, shell)).steps); } catch (e) { fail(e.message, 409); }
    command = { overlord: scenario.threeTier.overlord, notes };
  }
  const p = await prepare(id);
  const request = path.join(runtime(), 'launch-request.json');
  fs.mkdirSync(runtime(), { recursive: true });
  fs.writeFileSync(request, JSON.stringify({ armaRoot: p.armaRoot, missionPbo: p.mission.pbo, missionSha256: p.mission.sha256, modDir: p.mod.dir, modPbo: p.mod.pbo, modSha256: p.mod.sha256, modName: MOD_NAME, mods: p.modline, profile }, null, 2));
  const log = path.join(__dirname, 'logs', 'awx-launch.log');
  fs.mkdirSync(path.dirname(log), { recursive: true });
  try {
    const r = await run(shell, ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'awx-launch.ps1'), '-RequestFile', request], { windowsHide: true, timeout: 120000, maxBuffer: 4 * 1024 * 1024 });
    fs.writeFileSync(log, r.stdout + r.stderr);
  } catch (e) { fs.writeFileSync(log, String(e.stdout || '') + String(e.stderr || e.message)); fail(String(e.stderr || e.stdout || e.message).trim().split(/\r?\n/).slice(-3).join(' '), 409); }
  const extra = command ? `\nТрёхуровневое командование ИИ повстанцев: ${command.overlord ? 'Overlord → Luna → Jev' : 'Luna → Jev'}${command.notes.length ? ' (' + command.notes.join('; ') + ')' : ''}.` : '';
  return { launched: true, ...p, command, message: `Arma запускается. В игре: Мультиплеер → Создать сервер → карта ${p.scenario.worldId} → «${p.scenario.title}». Экран настройки A3U пропускается: фракции и параметры берутся из сценария.${extra}` };
}

// What the editor shows next to the three-tier switch: Jev-Luna folders, Overlord setting, centre online and
// its own readiness list (keys, INIDBI2). Read-only; never starts anything.
async function commandStatus() {
  const j = require('./jevluna');
  const out = { installed: false, online: false, commander: false, overlordMod: false, inidbi: false, overlordEnabled: false, issues: [] };
  try { const st = await j.status(); out.installed = st.installed; out.online = st.online; out.port = st.port; } catch { /* centre not reachable */ }
  if (!out.installed) { out.issues.push('Не найден боевой симулятор MACS (папка JevLuna_Commander рядом с проектом или NEROAI_JEVLUNA_DIR).'); return out; }
  let settings;
  try { settings = j.settings(); } catch (e) { out.issues.push(e.message); return out; }
  const arma = (settings.paths && settings.paths.armaDir) || '';
  out.commander = !!arma && fs.existsSync(path.join(arma, '@JevLuna_Commander'));
  out.overlordMod = !!arma && fs.existsSync(path.join(arma, '@JevLuna_Overlord'));
  out.inidbi = !!(settings.paths && settings.paths.inidbi2Dir) && fs.existsSync(settings.paths.inidbi2Dir);
  out.overlordEnabled = !!(settings.overlord && settings.overlord.enabled);
  /* MACS 0.2: models live in its agents and role rules, not in luna / overlord sections any more */
  out.campaign = j.campaignAgent(settings, 'GUER');
  if (!out.commander) out.issues.push('Мод @JevLuna_Commander не установлен в папку Arma (кнопка «Установить моды» во вкладке MACS).');
  if (!out.overlordMod) out.issues.push('Мод @JevLuna_Overlord не установлен в папку Arma: третий уровень не заработает.');
  if (!out.inidbi) out.issues.push('Не найден мод INIDBI2: связь игры с мостом невозможна.');
  if (out.online) {
    try { for (const r of (await j.api(out.port, '/api/status')).readiness || []) if (!/^Сценарий не выбран/.test(r)) out.issues.push(r); } catch { /* status is optional */ }
  } else out.issues.push('Боевой симулятор MACS сейчас не запущен: при запуске сценария он стартует сам.');
  return out;
}

module.exports = { prepare, launch, buildMod, modStatus, commandStatus, commandWanted, commandMods, modline, strategicMods, assetIndex, NERO_STRATEGIC, MOD_NAME, copyVerified, worldMods, factionMods, launcherSettings, ADDON_SOURCE };
