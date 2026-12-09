'use strict';
/* ACW Guidance: one rule set for the guidance and countermeasure resistance of every guided missile
   found in the installed game and mods. Workshop PBOs are only read; the result is a local patch addon.
   Usage: node tools/build-acw-guidance.js [--scan-only]                                              */
const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const { decodeRap } = require('./read-world-config'), { readEntry, indexEntries } = require('./read-pbo-entry');
const root = path.resolve(__dirname, '..');
const ARMA = 'H:/SteamLibrary/steamapps/common/Arma 3';
const OUT = path.join(root, 'dist/acw-guidance');
const SKIP_MODS = /^@(BlackFoxBridge|ACW_Guidance)$/i;

// ---------- rules (game balance by seeker family; values are floors/caps, never a downgrade) ----------
const RULES = {
  // flares/chaff do not fool anti-radiation or laser seekers; ground-attack IR keeps a lower floor so vehicle smoke still matters
  cmImmunity: { ARM: 1, LASER: 0.95, RADAR: 0.92, IR: 0.8, IR_GROUND: 0.6 },
  lockCone: { RADAR: 40, IR: 25, ARM: 60 },                      // degrees, acquisition (anti-air and anti-radiation only)
  keepCone: { RADAR: 90, IR: 90, ARM: 120 },                     // degrees, track retention in a turn
  aaTargetSpeed: { IR: 600, RADAR: 1000 },                       // m/s: a fast jet must stay lockable
  sensorAngles: { IRSensorComponent: [30, 20], ActiveRadarSensorComponent: [60, 45], PassiveRadarSensorComponent: [90, 60] },
  weaponLockDelay: 1.5                                           // seconds cap (vanilla pods: 3)
};
const ARM_NAME = /harm|agm.?88|kh.?58|kh.?31p|kh.?25mp|alarm|shrike|ld.?10|yj.?91|antirad|anti_rad|\barm\b/i;

const get = (obj, key) => { if (!obj) return undefined; const k = Object.keys(obj).find(x => x.toLowerCase() === key.toLowerCase()); return k === undefined ? undefined : obj[k]; };
const sub = (node, name) => { const e = Object.entries(node?.classes || {}).find(([k]) => k.toLowerCase() === name.toLowerCase()); return e ? e[1] : undefined; };
const num = v => { if (typeof v === 'number') return v; if (typeof v === 'string') { const parts = v.split('+').map(s => Number(s.trim())); if (parts.every(Number.isFinite)) return parts.reduce((a, b) => a + b, 0); } return undefined; };

// ---------- scan ----------
function addonDirs() {
  const dirs = [['Arma 3', ARMA]];          // the base game's own Addons folder
  for (const e of fs.readdirSync(ARMA, { withFileTypes: true })) {
    if (!e.isDirectory()) continue;
    if (e.name === '!Workshop') { for (const m of fs.readdirSync(path.join(ARMA, e.name), { withFileTypes: true })) if (m.name.startsWith('@')) dirs.push([m.name, path.join(ARMA, e.name, m.name)]); continue; }
    if (e.name.startsWith('@') && SKIP_MODS.test(e.name)) continue;
    dirs.push([e.name.startsWith('@') ? e.name : 'Arma 3', path.join(ARMA, e.name)]);
  }
  const out = [], seen = new Set();
  for (const [mod, dir] of dirs) for (const n of ['addons', 'Addons']) {
    const d = path.join(dir, n); if (!fs.existsSync(d)) continue;
    let real; try { real = fs.realpathSync(d).toLowerCase(); } catch { continue; }
    if (seen.has(real)) continue; seen.add(real); out.push([mod, d]);
  }
  return out;
}
const ammo = new Map(), weapons = new Map(), vehicles = new Map(), errors = [];
let configs = 0, pbos = 0;
function record(table, id, node, patches, mod, where) {
  const key = id.toLowerCase(); let row = table.get(key);
  if (!row) table.set(key, row = { name: id, defs: [] });
  row.defs.push({ parent: node.parent || '', values: node.values || {}, classes: node.classes || {}, patches, mod, where });
}
function scan() {
  for (const [mod, dir] of addonDirs()) {
    for (const file of fs.readdirSync(dir).filter(f => /\.pbo$/i.test(f))) {
      // our own generated patches must never feed the next generation
      if (/^acw_(guidance|pook_airdefense|sensors)|^ACW_Manpads_|^blackfox_bridge/i.test(file)) continue;
      const pbo = path.join(dir, file); let entries;
      try { entries = indexEntries(pbo); } catch (e) { errors.push({ pbo, error: e.message }); continue; }
      pbos++;
      for (const entry of entries.filter(e => /(^|[\\/])config\.bin$/i.test(e.name))) {
        let raw; try { raw = readEntry(pbo, entry.name); } catch (e) { errors.push({ pbo, entry: entry.name, error: e.message }); continue; }
        const text = raw.toString('latin1'); if (!/cfgammo|cfgweapons|cfgvehicles/i.test(text)) continue;
        let cfg; try { cfg = decodeRap(raw); } catch (e) { errors.push({ pbo, entry: entry.name, error: e.message }); continue; }
        configs++;
        const tab = n => Object.entries(cfg.classes || {}).find(([k]) => k.toLowerCase() === n)?.[1]?.classes || {};
        const patches = Object.keys(tab('cfgpatches')); if (!patches.length) continue;
        for (const [id, node] of Object.entries(tab('cfgammo'))) record(ammo, id, node, patches, mod, file + ':' + entry.name);
        for (const [id, node] of Object.entries(tab('cfgweapons'))) if (node.parent || Object.keys(node.values || {}).length) record(weapons, id, node, patches, mod, file + ':' + entry.name);
        for (const [id, node] of Object.entries(tab('cfgvehicles'))) record(vehicles, id, node, patches, mod, file + ':' + entry.name);
      }
    }
  }
}
function resolved(table, id, depth = 0) {
  const row = table.get(String(id).toLowerCase()); if (!row || depth > 40) return { values: {}, components: undefined, chain: [String(id)] };
  const parent = row.defs.map(d => d.parent).find(Boolean);
  const base = parent ? resolved(table, parent, depth + 1) : { values: {}, components: undefined, chain: [] };
  const values = { ...base.values }; let components = base.components;
  for (const d of row.defs) { for (const [k, v] of Object.entries(d.values)) values[k.toLowerCase()] = v; const c = sub(d, 'Components'); if (c) components = c; }
  return { values, components, chain: [row.name, ...base.chain], parent };
}
const TEMPLATE_TYPE = { ir: 'IRSensorComponent', activeradar: 'ActiveRadarSensorComponent', antiradiation: 'PassiveRadarSensorComponent', passiveradar: 'PassiveRadarSensorComponent', laser: 'LaserSensorComponent', nv: 'NVSensorComponent', visual: 'VisualSensorComponent', man: 'ManSensorComponent', datalink: 'DataLinkSensorComponent' };
function sensorType(node) {
  const own = get(node.values, 'componentType'); if (own) return String(own);
  const t = /^SensorTemplate(\w+)/i.exec(node.parent || '')?.[1]; return t ? (TEMPLATE_TYPE[t.toLowerCase()] || t) : '';
}
function sensorsOf(components) {
  const list = sub(sub(components, 'SensorsManagerComponent'), 'Components');
  return Object.entries(list?.classes || {}).map(([id, node]) => ({ id, node, type: sensorType(node) }));
}
function family(id, r) {
  const v = r.values, wls = num(v.weaponlocksystem) || 0, s = sensorsOf(r.components);
  const has = t => s.some(x => new RegExp(t, 'i').test(x.type + ' ' + (x.node.parent || '')));
  const guided = v.airlock > 0 || v.irlock > 0 || v.laserlock > 0 || v.nvlock > 0 || wls > 0 || s.length > 0;
  if (!guided || v.manualcontrol > 0 && !s.length && !(v.airlock > 0)) return null;
  if (ARM_NAME.test(id + ' ' + (v.displayname || '')) || has('AntiRadiation') || (has('PassiveRadar') && !has('ActiveRadar') && !has('IR'))) return 'ARM';
  if (has('ActiveRadar') || (wls & 8)) return 'RADAR';
  if (s.length && s.every(x => /Visual|Man|DataLink/i.test(x.type))) return 'OTHER';      // optical / predicted line of sight
  if (has('IRSensor|TemplateIR') || (wls & 2) || v.irlock > 0) return 'IR';
  if (has('Laser|NV') || (wls & 4) || v.laserlock > 0 || v.nvlock > 0) return 'LASER';
  return 'OTHER';
}

// ---------- plan ----------
const groups = new Map(), report = { ammo: [], weapons: [], vehicles: [], skippedSensors: [], skippedVehicles: [] };
// Load after the addon that really defines the class and after every addon that sets what we override.
// Addons that only touch sounds, fragmentation or weights do not need to gate the patch.
function owners(row, keys, withComponents) {
  const origin = row.defs.reduce((a, b) => Object.keys(b.values).length > Object.keys(a.values).length ? b : a);
  const lower = keys.map(k => k.toLowerCase());
  const extra = row.defs.filter(d => Object.keys(d.values).some(k => lower.includes(k.toLowerCase())) || (withComponents && sub(d, 'Components')));
  return { origin, patches: [origin, ...extra].flatMap(d => d.patches) };
}
function group(patches) { const key = [...new Set(patches)].sort().join('|'); let g = groups.get(key); if (!g) groups.set(key, g = { patches: key.split('|'), ammo: [], weapons: [], vehicles: [] }); return g; }
// The patch always rides with the addon that defines the class. When another mod overrides the same
// values, a second copy is tied to that mod as well, so it wins there without making the first one optional.
function place(kind, own, item) {
  const base = group(own.origin.patches); base[kind].push(item);
  const full = group(own.patches); if (full !== base) full[kind].push({ ...item });
}
function plan() {
  for (const [key, row] of ammo) {
    const r = resolved(ammo, row.name);
    // MissileCore (simulation=shotMissile) lives in Dta/bin.pbo, outside the addon folders: recognise the family by ancestry too.
    const sim = String(r.values.simulation || '').toLowerCase();
    if (sim ? sim !== 'shotmissile' : !r.chain.some(c => /^missile(core|base)$/i.test(c))) continue;
    const fam = family(row.name, r);
    if (r.chain.some(c => /cruise|tomahawk/i.test(c))) continue;          // cruise missiles keep their original guidance data
    if (process.env.DBG && row.name.toLowerCase() === process.env.DBG.toLowerCase()) console.log('DBG', row.name, 'sim', sim, 'chain', r.chain, 'fam', fam, 'parent', r.parent, 'defs', row.defs.map(d => [d.mod, d.where, d.parent, Object.keys(d.values).length, Object.keys(d.classes)]));
    if (!fam) continue;
    const parent = r.parent; if (!parent) continue;
    const v = r.values, fields = {};
    // anti-air: dedicated (airLock 2) or a dual-role radar/IR missile; anti-tank weapons keep their own cones
    const aa = v.airlock === 2 || (v.airlock === 1 && (fam === 'RADAR' || fam === 'IR') && !/(^|_)(at|pg|nlaw|javelin|tow|atgm|hot|milan|konkurs|kornet|metis|fagot|spike|hellfire|vikhr|ataka|shturm)(_|$|\d)/i.test(row.name));
    const wide = aa || fam === 'ARM';
    const floor = (k, cur, min) => { if (min !== undefined && typeof cur === 'number' && cur > 0 && cur < min) fields[k] = min; };
    const cm = RULES.cmImmunity[fam === 'IR' && !aa ? 'IR_GROUND' : fam]; if (cm !== undefined && (typeof v.cmimmunity !== 'number' || v.cmimmunity < cm)) fields.cmImmunity = cm;
    if (wide) { floor('missileLockCone', v.missilelockcone, RULES.lockCone[fam]); floor('missileKeepLockedCone', v.missilekeeplockedcone, RULES.keepCone[fam]); }
    const speed = RULES.aaTargetSpeed[fam];
    if (aa && speed) floor('missileLockMaxSpeed', v.missilelockmaxspeed, speed);
    // sensors are patched where the class itself declares them; children inherit the result
    let sensorPatch = null;
    const own = row.defs.map(d => sub(d, 'Components')).filter(Boolean).pop();
    if (own) {
      const mgr = sub(own, 'SensorsManagerComponent'), list = sub(mgr, 'Components'), rows = [];
      // "class Components: Components" (container inherited from the parent missile) is supported through a
      // skeleton declaration of that parent; deeper inherited levels are left alone and reported.
      const inherit = /^components$/i.test(own.parent || '');
      const plain = (!own.parent || inherit) && mgr && !mgr.parent && list && !list.parent;
      for (const s of sensorsOf(own)) {
        const p = s.node.parent || '';
        if (p && !/^SensorTemplate/i.test(p)) { rows.length = 0; report.skippedSensors.push(row.name + ' (' + s.id + ':' + p + ')'); break; }
        const sv = {}, inner = {};
        const angles = RULES.sensorAngles[s.type];
        if (angles && wide) {
          const h = get(s.node.values, 'angleRangeHorizontal'), vv = get(s.node.values, 'angleRangeVertical');
          if (typeof h === 'number' && h < angles[0]) sv.angleRangeHorizontal = angles[0];
          if (typeof vv === 'number' && vv < angles[1]) sv.angleRangeVertical = angles[1];
        }
        const mts = get(s.node.values, 'maxTrackableSpeed'); if (aa && speed && typeof mts === 'number' && mts < speed) sv.maxTrackableSpeed = speed;
        for (const t of ['AirTarget', 'GroundTarget']) {
          const n = sub(s.node, t); if (!n || n.parent) continue; const o = {};
          for (const k of ['viewDistanceLimitCoef', 'objectDistanceLimitCoef']) if (get(n.values, k) !== -1 && (get(n.values, 'maxRange') || 0) > 0) o[k] = -1;
          if (Object.keys(o).length) inner[t] = o;
        }
        if (Object.keys(sv).length || Object.keys(inner).length) rows.push({ id: s.id, parent: p, values: sv, inner });
      }
      if (rows.length && plain && (!inherit || resolved(ammo, parent).parent)) { sensorPatch = rows; sensorPatch.inherit = inherit; }
      else if (rows.length) report.skippedSensors.push(row.name + ' (nested sensor container inherits)');
    }
    if (process.env.DBG && row.name.toLowerCase() === process.env.DBG.toLowerCase()) console.log('DBG2', JSON.stringify({ fields, sensorPatch, cone: v.missilelockcone, cm: v.cmimmunity, ownFrom: row.defs.filter(d => sub(d, 'Components')).map(d => d.where), ownShape: own && JSON.stringify(own).slice(0, 700) }));
    if (!Object.keys(fields).length && !sensorPatch) continue;
    const own2 = owners(row, Object.keys(fields), !!sensorPatch);
    place('ammo', own2, { name: row.name, parent: own2.origin.parent || parent, fields, sensorPatch });
    report.ammo.push({ class: row.name, family: fam, mods: [...new Set(row.defs.map(d => d.mod))], fields, sensors: sensorPatch ? sensorPatch.map(s => s.id) : [] });
  }
  for (const [key, row] of weapons) {
    const own = row.defs.map(d => get(d.values, 'weaponLockDelay')).filter(x => typeof x === 'number').pop();
    if (own === undefined || own <= RULES.weaponLockDelay) continue;
    // Stand-off and cruise weapons use their own targeting chain (data link, laser, point track): never touch them.
    if (/vls|cruise|artillery|mortar|torpedo|scalp|storm|taurus|kepd|jassm|tomahawk|bgm|agm_?(84|86|130|154|158)|kh_?(22|32|35|47|55|59|101|555)|3m14|3m55|exocet|asm[123]_|rb15|p15_/i.test(row.name)) continue;
    if (resolved(weapons, row.name).chain.some(c => /cruise|vls/i.test(c))) continue;
    if (!((resolved(weapons, row.name).values.canlock || 0) > 0)) continue;      // only weapons that can lock at all
    const w = owners(row, ['weaponLockDelay'], false); if (!w.origin.parent) continue;
    place('weapons', w, { name: row.name, parent: w.origin.parent, fields: { weaponLockDelay: RULES.weaponLockDelay } });
    report.weapons.push({ class: row.name, from: own, mods: [...new Set(row.defs.map(d => d.mod))] });
  }
}

// SAM launchers that carry no sensor of their own (found by tools/audit-naval-sam.js): the crew, and above all a
// player at the controls, has nothing to acquire a target with. They get a fire-control sensor and a data link.
function planLaunchers() {
  const file = path.join(root, 'dist', 'acw-naval-sam.json'); if (!fs.existsSync(file)) return;
  const wlsOf = v => num(v) || 0;
  for (const s of JSON.parse(fs.readFileSync(file, 'utf8')).sams.filter(x => !x.sensors.length)) {
    const row = vehicles.get(s.class.toLowerCase()); if (!row) { report.skippedVehicles.push(s.class + ' (not found)'); continue; }
    const w = s.weapons[0], radar = (wlsOf(w.wls) & 8) > 0;
    const range = Math.max(radar ? 8000 : 4000, Math.min(Number(w.lockMax) || (radar ? 12000 : 5000), radar ? 24000 : 8000));
    const own = row.defs.map(d => sub(d, 'Components')).filter(Boolean).pop();
    if (own && own.parent && !/^components$/i.test(own.parent)) { report.skippedVehicles.push(s.class + ' (Components:' + own.parent + ')'); continue; }
    const inherit = !own || /^components$/i.test(own.parent || '');
    const o = owners(row, ['receiveRemoteTargets'], true); if (!o.origin.parent || (inherit && !resolved(vehicles, o.origin.parent).parent)) { report.skippedVehicles.push(s.class + ' (no parent chain)'); continue; }
    const air = { minRange: range, maxRange: range, objectDistanceLimitCoef: -1, viewDistanceLimitCoef: -1 }, none = { minRange: 0, maxRange: 0 };
    const sensorPatch = [radar
      ? { id: 'ActiveRadarSensorComponent', parent: 'SensorTemplateActiveRadar', values: { componentType: 'ActiveRadarSensorComponent', angleRangeHorizontal: 360, angleRangeVertical: 100, maxTrackableSpeed: 1200, minTrackableATL: 10, allowsMarking: 1, typeRecognitionDistance: Math.round(range * 0.7), animDirection: '' }, inner: { AirTarget: air, GroundTarget: none } }
      : { id: 'IRSensorComponent', parent: 'SensorTemplateIR', values: { componentType: 'IRSensorComponent', angleRangeHorizontal: 360, angleRangeVertical: 90, maxTrackableSpeed: 600, allowsMarking: 1, typeRecognitionDistance: Math.round(range * 0.6), animDirection: '' }, inner: { AirTarget: air, GroundTarget: none } },
    { id: 'DataLinkSensorComponent', parent: 'SensorTemplateDataLink', values: { allowsMarking: 1 }, inner: {} }];
    sensorPatch.inherit = inherit;
    place('vehicles', o, { name: row.name, parent: o.origin.parent, fields: { receiveRemoteTargets: 1, reportRemoteTargets: 1, ACWG_sensorsAdded: 1 }, sensorPatch });
    report.vehicles.push({ class: row.name, name: s.name, mod: s.mod, sensor: sensorPatch[0].id, range });
  }
}

// ---------- emit ----------
const val = v => typeof v === 'string' ? JSON.stringify(v) : String(v);
const props = o => Object.entries(o).map(([k, v]) => k + '=' + val(v) + ';').join('');
function ordered(rows) { const by = new Map(rows.map(r => [r.name.toLowerCase(), r])), done = new Set(), out = []; const visit = r => { const k = r.name.toLowerCase(); if (done.has(k)) return; done.add(k); const p = by.get(r.parent.toLowerCase()); if (p) visit(p); out.push(r); }; rows.forEach(visit); return out; }
function table(name, rows, map = ammo) {
  if (!rows.length) return '';
  const own = new Set(rows.map(r => r.name.toLowerCase()));
  // parents whose Components must be visible for "class Components: Components"
  const need = new Map();
  for (const r of rows) if (r.sensorPatch?.inherit) {
    const k = r.parent.toLowerCase(), mine = rows.find(x => x.name.toLowerCase() === k);
    if (mine) { if (!mine.sensorPatch) mine.declComponents = true; }
    else need.set(k, [r.parent, resolved(map, r.parent).parent]);
  }
  const names = new Set([...rows.map(r => r.parent), ...[...need.values()].map(x => x[1])]);
  const fwd = [...names].filter(p => !own.has(p.toLowerCase()) && !need.has(p.toLowerCase())).map(p => 'class ' + p + ';').join('')
    + [...need.values()].map(([p, gp]) => 'class ' + p + ':' + gp + ' {class Components;};').join('');
  const body = ordered(rows).map(r => {
    let s = 'class ' + r.name + ':' + r.parent + ' {' + props(r.fields) + (r.declComponents ? 'class Components;' : '');
    if (r.sensorPatch) s += 'class Components' + (r.sensorPatch.inherit ? ':Components' : '') + ' {class SensorsManagerComponent {class Components {' + r.sensorPatch.map(x =>
      'class ' + x.id + (x.parent ? ':' + x.parent : '') + ' {' + props(x.values) + Object.entries(x.inner).map(([t, o]) => 'class ' + t + ' {' + props(o) + '};').join('') + '};').join('') + '};};};';
    return s + '};';
  }).join('\n');
  return 'class ' + name + ' {' + fwd + '\n' + body + '\n};\n';
}
function emit() {
  const src = path.join(OUT, 'source'); fs.rmSync(src, { recursive: true, force: true }); fs.mkdirSync(src, { recursive: true });
  const templates = new Set(); let index = 0; const made = [];
  for (const g of [...groups.values()].sort((a, b) => a.patches.join().localeCompare(b.patches.join()))) {
    index++; const name = 'ACW_Guidance_P' + String(index).padStart(3, '0');
    for (const a of g.ammo) for (const s of a.sensorPatch || []) if (s.parent) templates.add(s.parent);
    const tpl = [...new Set([...g.ammo, ...g.vehicles].flatMap(a => (a.sensorPatch || []).map(s => s.parent).filter(Boolean)))].map(t => 'class ' + t + ';').join('');
    const config = '// Generated by tools/build-acw-guidance.js - do not edit.\nclass CfgPatches {class ' + name + ' {requiredVersion=2.18;requiredAddons[]={' + ['ACW_Guidance_Core', ...g.patches].map(p => JSON.stringify(p)).join(',') + '};skipWhenMissingDependencies=1;units[]={};weapons[]={};};};\n' + tpl + '\n' + table('CfgAmmo', g.ammo) + table('CfgWeapons', g.weapons) + table('CfgVehicles', g.vehicles, vehicles);
    require('./validate-mission').parseConfig(config, { rejectDuplicateDeclarations: true });
    const dir = path.join(src, name); fs.mkdirSync(dir, { recursive: true }); fs.writeFileSync(path.join(dir, 'config.cpp'), config);
    made.push({ name, patches: g.patches, ammo: g.ammo.length, weapons: g.weapons.length, vehicles: g.vehicles.length });
  }
  return made;
}

if (require.main === module) {
  const t0 = Date.now(); scan(); plan(); planLaunchers();
  fs.mkdirSync(OUT, { recursive: true });
  const fam = {}; for (const a of report.ammo) fam[a.family] = (fam[a.family] || 0) + 1;
  const fieldCount = {}; for (const a of report.ammo) { for (const k of Object.keys(a.fields)) fieldCount[k] = (fieldCount[k] || 0) + 1; if (a.sensors.length) fieldCount.sensors = (fieldCount.sensors || 0) + 1; }
  const summary = { date: new Date().toISOString(), seconds: Math.round((Date.now() - t0) / 1000), pbos, configs, ammoClasses: ammo.size, weaponClasses: weapons.size, patchedAmmo: report.ammo.length, patchedWeapons: report.weapons.length, launchersGivenSensors: report.vehicles.length, launchersSkipped: report.skippedVehicles.length, families: fam, fields: fieldCount, groups: groups.size, skippedSensors: report.skippedSensors.length, errors: errors.length, rules: RULES };
  let made = [];
  if (!process.argv.includes('--scan-only')) made = emit();
  fs.writeFileSync(path.join(OUT, 'report.json'), JSON.stringify({ summary, made, ...report, errors }, null, 1));
  if (made.length) {
    // one PBO, one config per sub-folder (the engine loads every config found inside an addon)
    const dest = path.join(OUT, '@ACW_Guidance', 'addons'); fs.mkdirSync(dest, { recursive: true });
    const run = cp.spawnSync('powershell.exe', ['-NoProfile', '-File', path.join(root, 'tools/pack-pbo.ps1'), '-SourceDir', path.join(OUT, 'source'), '-OutputDir', dest, '-OutputPbo', 'acw_guidance_patches.pbo', '-Prefix', 'acw_guidance_patches'], { encoding: 'utf8', windowsHide: true });
    if (run.status !== 0) throw Error(run.stdout + run.stderr);
  }
  console.log(JSON.stringify(summary, null, 1));
}
module.exports = { RULES };
