'use strict';
// A3U mission templates read from the installed mod (maps.pbo) and A3UE map ports: the list of
// worlds, zone markers from mission.sqm and starting ownership from mapInfo.
const fs = require('node:fs');
const path = require('node:path');
const pbo = require('./awx-pbo');
const rap = require('./awx-rap');

const ZONE_TYPES = ['airport', 'milbase', 'outpost', 'resource', 'factory', 'seaport', 'control'];
const HELPER_TYPES = ['spawnpoint', 'seapatrol', 'seaspawn', 'seaattackspawn', 'detectplayer'];
const DEFAULT_A3U = 'H:\\SteamLibrary\\steamapps\\workshop\\content\\107410\\3020755032';

function a3uDir() {
  const candidates = [process.env.AWX_A3U_DIR];
  try {
    const core = require('./core');
    const settings = core.read(path.join(core.projects.antistasi, 'tools', 'antistasi-launch.json'));
    for (const m of settings.mods || []) if (/3020755032|antistasi.?ultimate/i.test(m) && !/@NeroAI/i.test(m)) candidates.push(m);
  } catch { /* launcher settings are optional here */ }
  candidates.push(DEFAULT_A3U);
  const found = candidates.find(d => d && fs.existsSync(path.join(d, 'addons', 'maps.pbo')));
  if (!found) throw Error('Не найден установленный Antistasi Ultimate (addons\\maps.pbo). Укажите папку в AWX_A3U_DIR.');
  return found;
}

// Community map ports for A3U ("[A3UE] <map>" Workshop mods) carry their own addons\maps.pbo
// with the same Antistasi_<map>.<world> template layout (mission.sqm, mapInfo.hpp, navGrid.sqf).
// They are found in the Workshop folder next to the Arma root (AWX_A3UE_DIRS overrides, ";"-separated).
function portDirs() {
  if (process.env.AWX_A3UE_DIRS !== undefined) return process.env.AWX_A3UE_DIRS.split(';').filter(Boolean);
  let arma = 'H:\\SteamLibrary\\steamapps\\common\\Arma 3';
  try { const core = require('./core'); arma = core.read(path.join(core.projects.antistasi, 'tools', 'antistasi-launch.json')).armaRoot || arma; } catch { /* default root */ }
  const workshop = path.join(arma, '!Workshop');
  if (!fs.existsSync(workshop)) return [];
  return fs.readdirSync(workshop).filter(n => /^@\[A3UE\]/i.test(n)).map(n => path.join(workshop, n)).filter(d => fs.existsSync(path.join(d, 'addons', 'maps.pbo')));
}

const caches = new Map();
function readMaps(file) {
  const stamp = fs.statSync(file).mtimeMs;
  let c = caches.get(file);
  if (!c || c.stamp !== stamp) { c = { file, stamp, pbo: pbo.read(file), templates: new Map() }; caches.set(file, c); }
  return c;
}
// maps.pbo of the A3U mod itself, or of the source a template comes from
function mapsPbo(template) {
  return readMaps(template && template.source ? template.source.pbo : path.join(a3uDir(), 'addons', 'maps.pbo'));
}

function worlds() {
  const seen = new Map();
  const sources = [{ pbo: path.join(a3uDir(), 'addons', 'maps.pbo'), mod: null, label: 'A3U' }];
  for (const dir of portDirs()) sources.push({ pbo: path.join(dir, 'addons', 'maps.pbo'), mod: dir, label: path.basename(dir).replace(/^@/, '') });
  for (const source of sources) {
    let entries;
    try { entries = readMaps(source.pbo).pbo.entries; } catch { continue; }
    for (const e of entries) {
      const m = e.name.match(/^Antistasi_([^\\.]+)\.([^\\]+)\\mission\.sqm$/i);
      // A3U's own template wins over a port of the same world
      if (m && !seen.has(m[2].toLowerCase())) seen.set(m[2].toLowerCase(), { worldId: m[2], missionClass: `Antistasi_${m[1]}.${m[2]}`, source });
    }
  }
  return [...seen.values()].sort((a, b) => a.worldId.localeCompare(b.worldId));
}

// Top-level marker items of mission.sqm: class ItemN { dataType="Marker"; position[]={x,z,y}; name="…"; … };
function parseMarkers(sqm) {
  const out = [];
  const re = /class Item\d+\s*\{\s*dataType="Marker";([\s\S]*?)\n\s*\};/g;
  let m;
  while ((m = re.exec(sqm))) {
    const body = m[1];
    const get = k => (body.match(new RegExp(`\\b${k}=("?)([^;\\n]*)\\1;`)) || [])[2];
    const pos = (body.match(/position\[\]=\{([^}]*)\}/) || [])[1];
    if (!pos) continue;
    const [x, , y] = pos.split(',').map(Number);
    out.push({ name: get('name'), shape: get('markerType') || 'ICON', type: get('type') || '', position: [round(x), round(y)], size: [num(get('a'), 1), num(get('b'), 1)], angle: num(get('angle'), 0) });
  }
  return out;
}
const num = (v, d) => (v === undefined || v === '' || Number.isNaN(Number(v)) ? d : Number(v));
const round = v => Math.round(v * 10) / 10;

function zoneType(name) { const first = String(name).split('_')[0].toLowerCase(); return ZONE_TYPES.includes(first) ? first : null; }

// mapInfo garrison[] = {{…},{invader zones},{…},{invader roadblocks}}
function invaderZones(mapInfo) {
  const g = (mapInfo || '').match(/garrison\[\]\s*=\s*\{([\s\S]*?)\};/);
  if (!g) return [];
  const groups = [];
  let depth = 0, cur = '';
  for (const ch of g[1]) {
    if (ch === '{') { depth++; if (depth === 1) { cur = ''; continue; } }
    if (ch === '}') { depth--; if (depth === 0) { groups.push(cur); continue; } }
    if (depth >= 1) cur += ch;
  }
  return (groups[1] || '').match(/"([^"]+)"/g)?.map(s => s.slice(1, -1)) || [];
}

function template(worldId) {
  const w = worlds().find(x => x.worldId.toLowerCase() === String(worldId).toLowerCase());
  if (!w) throw Error(`В установленном A3U нет шаблона карты ${worldId}.`);
  const c = mapsPbo(w);
  if (c.templates.has(w.worldId)) return c.templates.get(w.worldId);
  const sqmEntry = c.pbo.entries.find(e => e.name.toLowerCase() === `${w.missionClass}\\mission.sqm`.toLowerCase());
  const sqm = rap.sqmText(pbo.content(c.pbo, sqmEntry));
  const mapInfo = pbo.text(c.pbo, `${w.missionClass}\\mapInfo.hpp`) || '';
  const markers = parseMarkers(sqm);
  const inv = new Set(invaderZones(mapInfo));
  const zones = markers.filter(m => zoneType(m.name)).map(m => ({ marker: m.name, type: zoneType(m.name), position: m.position, size: m.size, angle: m.angle, shape: m.shape === 'ELLIPSE' ? 'ELLIPSE' : 'RECTANGLE', owner: inv.has(m.name) ? 'invaders' : 'occupants' }));
  const hq = markers.find(m => m.name === 'Synd_HQ');
  const result = { ...w, a3uVersion: '12.0.3', port: w.source.mod ? w.source.label : '', hq: hq ? hq.position : null, zones, helpers: markers.filter(m => HELPER_TYPES.includes(String(m.name).split('_')[0].toLowerCase())).map(m => ({ marker: m.name, position: m.position })) };
  c.templates.set(w.worldId, result);
  return result;
}

module.exports = { ZONE_TYPES, a3uDir, portDirs, worlds, template, parseMarkers, invaderZones, zoneType, mapsPbo };
