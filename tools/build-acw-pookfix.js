'use strict';
/* Local fix-up addon for script errors in the Pook packs (workshop PBOs stay untouched).
   - radarScan.sqf: a fire-control radar without launchers of its own type picked "nothing" as shooter.
   - pook_SovAF incoming.sqf: closing brace of the main loop sat inside a comment, the script never compiled.
   - pook_S60 init.sqf: stray quotes.
   Fixed copies are produced from the installed originals, so a mod update is picked up by a rebuild. */
const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const root = path.resolve(__dirname, '..');
const { decodeRap } = require('./read-world-config'), { readEntry, indexEntries } = require('./read-pbo-entry');
const OUT = path.join(root, 'dist/acw-pookfix'), SRC = path.join(OUT, 'source');
fs.rmSync(OUT, { recursive: true, force: true }); fs.mkdirSync(SRC, { recursive: true });
const mods = fs.readFileSync(path.join(root, 'launch/southern-cross-mods.txt'), 'utf8').split(/\r?\n/).filter(x => /pook/i.test(x));
const report = { scripts: [], configs: [], classes: 0, errors: [] };

function pbos() {
  const list = [];
  for (const m of mods) { const d = path.join(m, 'addons'); if (!fs.existsSync(d)) continue;
    for (const f of fs.readdirSync(d).filter(x => /\.pbo$/i.test(x))) list.push(path.join(d, f)); }
  return list;
}
function original(pboName, entryRe) {
  const p = pbos().find(x => path.basename(x).toLowerCase() === pboName.toLowerCase());
  if (!p) throw Error('PBO not found: ' + pboName);
  const e = indexEntries(p).find(x => entryRe.test(x.name));
  if (!e) throw Error('Entry not found in ' + pboName + ': ' + entryRe);
  return readEntry(p, e.name).toString('latin1').replace(/\r\n/g, '\n');
}
function patch(text, pairs, label) {
  for (const [a, b] of pairs) {
    const n = text.split(a).length - 1;
    if (n < 1) throw Error(label + ': anchor not found: ' + a.slice(0, 60));
    text = text.split(a).join(b);
  }
  return text;
}

// --- fixed scripts ------------------------------------------------------------------------------
const FIXES = [
  { out: 'radarScan.sqf', pbo: 'pook_SAM.pbo', entry: /^functions\\radarScan\.sqf$/i, game: null,
    pairs: [['\t\t_shooter = selectRandom _s;\n',
      '\t\t_shooter = selectRandom _s;\n' +
      '\t\t// ACW fix: a radar that has no launcher of its own type nearby (or lost them) has nobody to command.\n' +
      '\t\tif (isNil "_shooter" || {isNil "_tgt"} || {!(_tgt isEqualType objNull)}) exitWith {};\n' +
      '\t\tif (!alive _shooter || {!alive _tgt}) exitWith {};\n']] },
  { out: 'sovaf_incoming.sqf', pbo: 'pook_SovAF.pbo', entry: /^scripts\\incoming\.sqf$/i, game: 'pook_sovaf\\scripts\\incoming.sqf',
    pairs: [['///////////////////////////////////////////////////////////////////  end spoofing section\n',
      '///////////////////////////////////////////////////////////////////  end spoofing section\n\n' +
      '}; // ACW fix: end of the "while alive missile" loop (the original closing brace is inside a comment below)\n'],
      ['_rng = _pMsl distance _p;\n', '_rng = _pMsl distance _p;\nif (isNull _msl) exitWith {}; // ACW fix: the missile object was not found\n'],
      // the script calls helper names that no Pook pack defines; this pack's own helpers are pook_SOV_*
      ['EF2K_RWR_getpb', 'pook_SOV_getpb'], ['EF2K_RWR_pitchbank', 'pook_SOV_pitchbank'],
      ['if (_ECM) then {\n\n\twhile', 'if (isNil "pook_SOV_getpb" || {isNil "pook_SOV_pitchbank"}) then {_ECM = false;}; // ACW fix\nif (_ECM) then {\n\n\twhile']] },
  { out: 's60_init.sqf', pbo: 'pook_S60.pbo', entry: /^scripts\\init\.sqf$/i, game: 'pook_s60\\scripts\\init.sqf',
    pairs: [["_vehicle animate ['plants1',1]\";", "_vehicle animate ['plants1',1];"], ["_vehicle animate ['plants1',0]\";", "_vehicle animate ['plants1',0];"]] },
];
for (const f of FIXES) {
  try {
    fs.writeFileSync(path.join(SRC, f.out), patch(original(f.pbo, f.entry), f.pairs, f.out).replace(/\n/g, '\r\n'), 'latin1');
    report.scripts.push(f.out);
  } catch (e) { report.errors.push(String(e.message)); f.failed = true; }
}

fs.writeFileSync(path.join(SRC, 'fn_preInit.sqf'), [
  '// The Pook radar init scripts compile radarScan only while the flag below is unset: hand them the fixed one.',
  'pook_radarScan = compile preprocessFileLineNumbers "\\acw_pookfix\\radarScan.sqf";',
  'missionNamespace setVariable ["pook_radar", true];',
  'diag_log "[ACWPF] Pook script fixes active";', ''].join('\r\n'));
fs.writeFileSync(path.join(SRC, 'config.cpp'), [
  'class CfgPatches {', ' class ACW_PookFix_Core {', '  name="ACW Pook script fixes";author="Architect War";requiredVersion=2.18;',
  '  requiredAddons[]={"A3_Functions_F"};units[]={};weapons[]={};', ' };', '};',
  'class CfgFunctions {', ' class ACWPF {', '  tag="ACWPF";', '  class Main {', '   file="acw_pookfix";', '   class preInit {preInit=1;};', '  };', ' };', '};', ''].join('\r\n'));

// --- event handlers that start the broken scripts --------------------------------------------------
const norm = s => String(s).replace(/\\+/g, '\\').toLowerCase();
const targets = FIXES.filter(f => f.game && !f.failed);
const swap = v => {
  let s = String(v).replace(/\\+/g, '\\'), hit = false;
  for (const t of targets) { const i = s.toLowerCase().indexOf('\\' + t.game); if (i >= 0) { s = s.slice(0, i) + '\\acw_pookfix\\' + t.out + s.slice(i + t.game.length + 1); hit = true; } }
  return hit ? s : null;
};
let serial = 0;
for (const p of pbos()) {
  let es; try { es = indexEntries(p); } catch { continue; }
  for (const e of es.filter(x => /config\.bin$/i.test(x.name))) {
    const raw = readEntry(p, e.name); const low = norm(raw.toString('latin1'));
    if (!targets.some(t => low.includes(t.game))) continue;
    let c; try { c = decodeRap(raw); } catch { continue; }
    const get = (node, name) => Object.entries(node.classes || {}).find(([k]) => k.toLowerCase() === name);
    const veh = get(c, 'cfgvehicles'), pat = get(c, 'cfgpatches'); if (!veh || !pat) continue;
    const all = veh[1].classes, emitted = new Set(), forward = new Set(), body = []; let needDefault = false;
    for (const [name, cls] of Object.entries(all)) {
      const eh = Object.entries(cls.classes || {}).find(([k]) => k.toLowerCase() === 'eventhandlers'); if (!eh) continue;
      const lines = [];
      for (const [k, v] of Object.entries(eh[1].values || {})) { const s = typeof v === 'string' ? swap(v) : null; if (s) lines.push(`${k}="${s.replace(/"/g, '""')}";`); }
      for (const [sub, sc] of Object.entries(eh[1].classes || {})) {
        const inner = []; for (const [k, v] of Object.entries(sc.values || {})) { const s = typeof v === 'string' ? swap(v) : null; if (s) inner.push(`${k}="${s.replace(/"/g, '""')}";`); }
        if (inner.length) lines.push(`class ${sub}${sc.parent ? ':' + sc.parent : ''} {${inner.join('')}};`);
      }
      if (!lines.length) continue;
      const parent = cls.parent, ehParent = eh[1].parent;
      if (!parent || !ehParent) { report.errors.push('unsupported layout: ' + name); continue; }
      if (ehParent.toLowerCase() === 'defaulteventhandlers') needDefault = true;
      else if (!emitted.has(parent)) {            // handlers inherited from the parent class: expose them
        const pc = all[parent];
        if (!pc || !pc.parent) { report.errors.push('parent not in the same config: ' + name); continue; }
        if (!emitted.has(pc.parent)) forward.add(pc.parent);
        body.push(`class ${parent}: ${pc.parent} {class ${eh[0]};};`); emitted.add(parent);
      }
      if (!emitted.has(parent)) forward.add(parent);
      body.push(`class ${name}: ${parent} {class ${eh[0]}: ${ehParent} {${lines.join('')}};};`); emitted.add(name); report.classes++;
    }
    if (!body.length) continue;
    const id = 'P' + String(++serial).padStart(2, '0'), dir = path.join(SRC, id); fs.mkdirSync(dir);
    const req = Object.keys(pat[1].classes).map(x => `"${x}"`).join(',');
    fs.writeFileSync(path.join(dir, 'config.cpp'), [
      `// ${path.basename(p)}`,
      `class CfgPatches {class ACW_PookFix_${id} {name="ACW Pook script fixes";author="Architect War";requiredVersion=2.18;requiredAddons[]={${req}};units[]={};weapons[]={};skipWhenMissingDependencies=1;};};`,
      needDefault ? 'class DefaultEventHandlers;' : '',
      'class CfgVehicles {', ...[...forward].filter(x => !emitted.has(x)).map(x => `class ${x};`), ...body, '};', ''].join('\r\n'));
    report.configs.push({ id, pbo: path.basename(p), classes: body.length });
  }
}

// --- syntax check and pack ------------------------------------------------------------------------
const vm = path.join(root, 'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const sqf = fs.readdirSync(SRC).filter(x => x.endsWith('.sqf'));
const r = cp.spawnSync(vm, ['-a', '--parse-only', '--suppress-welcome', '--no-work-print', ...sqf.flatMap(f => ['--input-sqf', path.join(SRC, f)])], { cwd: SRC, encoding: 'utf8', windowsHide: true, timeout: 60000 });
const log = (r.stdout || '') + (r.stderr || '');
report.parse = !r.error && r.status === 0 && !/\[(ERR|FAT)\]/.test(log) ? 'ok' : log.slice(0, 1500);
const dest = path.join(OUT, '@ACW_PookFix/addons'); fs.mkdirSync(dest, { recursive: true });
const pk = cp.spawnSync('powershell.exe', ['-NoProfile', '-File', path.join(root, 'tools/pack-pbo.ps1'), '-SourceDir', SRC, '-OutputDir', dest, '-OutputPbo', 'acw_pookfix.pbo', '-Prefix', 'acw_pookfix'], { encoding: 'utf8', windowsHide: true });
report.packed = pk.status === 0 && fs.existsSync(path.join(dest, 'acw_pookfix.pbo'));
if (!report.packed) report.errors.push((pk.stdout || '') + (pk.stderr || ''));
fs.writeFileSync(path.join(OUT, 'report.json'), JSON.stringify(report, null, 1));
console.log(JSON.stringify(report, null, 1));
