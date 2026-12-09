'use strict';
// Read-only survey of installed mods: armed ships, SAM launchers and radar vehicles with the facts needed
// to wire them into the mission (side, weapons, missile lock data, sensors). Output: dist/acw-naval-sam.json
const fs = require('node:fs'), path = require('node:path');
const { decodeRap } = require('./read-world-config'), { readEntry, indexEntries } = require('./read-pbo-entry');
const ARMA = 'H:/SteamLibrary/steamapps/common/Arma 3';
const mods = fs.readFileSync(path.join(__dirname, '..', 'launch', 'southern-cross-mods.txt'), 'utf8').split(/\r?\n/).filter(Boolean);
const dirs = [['Arma 3', ARMA], ...fs.readdirSync(ARMA, { withFileTypes: true }).filter(e => e.isDirectory() && !e.name.startsWith('@') && e.name !== '!Workshop').map(e => ['Arma 3', path.join(ARMA, e.name)]), ...mods.map(m => [path.basename(m), m])];
const T = { cfgvehicles: new Map(), cfgweapons: new Map(), cfgammo: new Map(), cfgmagazines: new Map() };
const sub = (n, name) => Object.entries(n?.classes || {}).find(([k]) => k.toLowerCase() === name.toLowerCase())?.[1];
for (const [mod, dir] of dirs) for (const a of ['addons', 'Addons']) {
  const d = path.join(dir, a); if (!fs.existsSync(d)) continue;
  for (const f of fs.readdirSync(d).filter(x => /\.pbo$/i.test(x) && !/^acw_|^ACW_|^blackfox/i.test(x))) {
    let es; try { es = indexEntries(path.join(d, f)); } catch { continue; }
    for (const e of es.filter(x => /(^|[\\/])config\.bin$/i.test(x.name))) {
      let raw; try { raw = readEntry(path.join(d, f), e.name); } catch { continue; }
      if (!/cfgvehicles|cfgweapons|cfgammo|cfgmagazines/i.test(raw.toString('latin1'))) continue;
      let cfg; try { cfg = decodeRap(raw); } catch { continue; }
      for (const [k, tab] of Object.entries(cfg.classes || {})) { const map = T[k.toLowerCase()]; if (!map) continue;
        for (const [id, node] of Object.entries(tab.classes || {})) { const key = id.toLowerCase(); const row = map.get(key) || { name: id, defs: [], mod }; row.defs.push(node); if (Object.keys(node.values || {}).length > 3) row.mod = mod; map.set(key, row); } }
    }
  }
}
const cache = new Map();
function res(table, id, depth = 0) {
  const key = table + ':' + String(id).toLowerCase(); if (cache.has(key)) return cache.get(key);
  const row = T[table].get(String(id).toLowerCase()); if (!row || depth > 40) return { v: {}, c: {}, chain: [String(id)] };
  const parent = row.defs.map(d => d.parent).find(Boolean); const base = parent ? res(table, parent, depth + 1) : { v: {}, c: {}, chain: [] };
  const v = { ...base.v }, c = { ...base.c };
  for (const d of row.defs) { for (const [k, x] of Object.entries(d.values || {})) v[k.toLowerCase()] = x; for (const [k, x] of Object.entries(d.classes || {})) c[k.toLowerCase()] = x; }
  const out = { v, c, chain: [row.name, ...base.chain], mod: row.mod }; cache.set(key, out); return out;
}
const lower = o => Object.fromEntries(Object.entries(o || {}).map(([k, v]) => [k.toLowerCase(), v]));
function turretWeapons(node, acc = []) {            // all weapons in the vehicle's turret tree (own definitions only)
  const t = sub(node, 'Turrets'); for (const tn of Object.values(t?.classes || {})) { const v = lower(tn.values); if (Array.isArray(v.weapons)) acc.push(...v.weapons); turretWeapons(tn, acc); } return acc;
}
function weaponsOf(id) { const r = res('cfgvehicles', id); const acc = [...(Array.isArray(r.v.weapons) ? r.v.weapons : [])]; for (const cls of r.chain) { const row = T.cfgvehicles.get(cls.toLowerCase()); if (!row) continue; const before = acc.length; for (const d of row.defs) turretWeapons(d, acc); if (acc.length > before) break; } return [...new Set(acc)]; }
function weaponInfo(w) {
  const r = res('cfgweapons', w); const mags = Array.isArray(r.v.magazines) ? r.v.magazines : [];
  const ammo = mags.map(m => res('cfgmagazines', m).v.ammo).filter(Boolean)[0]; const a = ammo ? res('cfgammo', ammo) : { v: {}, c: {}, chain: [] };
  const missile = a.chain.some(x => /^missile(core|base)$/i.test(x)) || String(a.v.simulation).toLowerCase() === 'shotmissile';
  const sens = Object.keys(lower(sub(sub(a.c.components, 'SensorsManagerComponent'), 'Components')?.classes));
  return { weapon: w, canLock: r.v.canlock, lockDelay: r.v.weaponlockdelay, ammo, missile, airLock: a.v.airlock, wls: a.v.weaponlocksystem, lockMax: a.v.missilelockmaxdistance, ammoSensors: sens, arty: (r.v.artilleryscanner || 0) > 0 };
}
function sensorsOf(id) { const r = res('cfgvehicles', id); const list = sub(sub(r.c.components, 'SensorsManagerComponent'), 'Components'); return Object.entries(list?.classes || {}).map(([k, n]) => ({ id: k, parent: n.parent || '', air: lower(sub(n, 'AirTarget')?.values).maxrange, h: lower(n.values).anglerangehorizontal })); }
const kind = (id, base) => res('cfgvehicles', id).chain.some(c => c.toLowerCase() === base.toLowerCase());
const out = { ships: [], sams: [], radars: [] };
for (const [key, row] of T.cfgvehicles) {
  const r = res('cfgvehicles', row.name); if (r.v.scope !== 2) continue;
  const name = String(r.v.displayname || ''), side = r.v.side;
  if (kind(row.name, 'Ship') && [0, 1, 2].includes(side)) {
    const ws = weaponsOf(row.name).map(weaponInfo).filter(w => w.ammo);
    if (!ws.length) continue;
    out.ships.push({ class: row.name, name, side, faction: r.v.faction, mod: r.mod, aa: ws.filter(w => w.missile && w.airLock > 0).map(w => w.weapon), missiles: ws.filter(w => w.missile && !(w.airLock > 0)).map(w => w.weapon), guns: ws.filter(w => !w.missile).length, size: r.v.mapsize || 0, uav: r.v.isuav || 0 });
  } else if (kind(row.name, 'LandVehicle') && /pook|sam|patriot|nasams|s-?300|s-?400|buk|tor\b|osa|strela|pantsir|tunguska|radar|рлс|зрк/i.test(row.name + ' ' + name)) {
    const ws = weaponsOf(row.name).map(weaponInfo).filter(w => w.missile && w.airLock > 0);
    const sens = sensorsOf(row.name); const radar = sens.some(s => /ActiveRadar/i.test(s.id + s.parent));
    if (ws.length) out.sams.push({ class: row.name, name, side, mod: r.mod, radar, sensors: sens.map(s => s.id + (s.air ? ':' + s.air : '')), weapons: ws.map(w => ({ w: w.weapon, canLock: w.canLock, delay: w.lockDelay, ammo: w.ammo, airLock: w.airLock, wls: w.wls, lockMax: w.lockMax, ammoSensors: w.ammoSensors })) });
    else if (radar && !weaponsOf(row.name).length) out.radars.push({ class: row.name, name, side, mod: r.mod, sensors: sens.map(s => s.id + ':' + (s.air || '') + ':' + (s.h || '')) });
  }
}
fs.writeFileSync(path.join(__dirname, '..', 'dist', 'acw-naval-sam.json'), JSON.stringify(out, null, 1));
const by = (a, f) => a.reduce((o, x) => (o[f(x)] = (o[f(x)] || 0) + 1, o), {});
console.log(JSON.stringify({ ships: out.ships.length, shipSides: by(out.ships, s => s.side), shipMods: by(out.ships, s => s.mod), sams: out.sams.length, samNoRadar: out.sams.filter(s => !s.radar).length, radars: out.radars.length, radarMods: by(out.radars, s => s.mod) }, null, 1));
