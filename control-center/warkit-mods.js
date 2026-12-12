'use strict';
/* WarKit: моды, которые нужны собранному сценарию на сервере и у клиентов.
 *
 * Источники (dist/mod-assets.json — сканер tools/scan-mod-assets.js; dist/worlds.json — tools/scan-worlds.js):
 *   — мод карты (worlds.json → modPath) и моды, которые карте нужны по requiredAddons её CfgPatches;
 *   — моды классов армий сценария (пехота, техника, статика: assets[].modPath) и моды их фракций;
 *   — зависимости всех этих модов по цепочке: requires (requiredAddons) → мод, который объявляет этот CfgPatches.
 * Ванильные и DLC-патчи (их нет ни в одном моде) пропускаются. Неизвестные внешние патчи попадают в missingPatches.
 * Ничего не запускает и не пишет: только считает список, поэтому всё проверяется тестами. */
const path = require('node:path');

const norm = p => path.win32.normalize(String(p || '')).replace(/[\\/]+$/, '').toLowerCase();
// патчи игры и DLC: в модах их нет, но мод на них ссылается
const VANILLA = /^(a3_|a3data$|cba_xeh_a3$|ca_|core$|map_vr$|loadorder_f_|curator_f$|3den$)/i;

function indexOf(assets) {
  const mods = (assets && assets.mods) || [];
  const byPath = new Map(), patchOwner = new Map(), classMod = new Map(), factionMod = new Map();
  for (const m of mods) {
    if (!m || !m.path) continue;
    byPath.set(norm(m.path), m);
    for (const a of m.aliases || []) byPath.set(norm(a), m);
    for (const p of m.patches || []) if (!patchOwner.has(String(p).toLowerCase())) patchOwner.set(String(p).toLowerCase(), m);
  }
  for (const a of (assets && assets.assets) || []) {
    if (!a || !a.modPath) continue;
    const key = String(a.class || '').toLowerCase();
    if (key && !classMod.has(key)) classMod.set(key, a.modPath);
    const f = String(a.faction || '').toLowerCase();
    if (f && a.kind === 'INFANTRY' && !factionMod.has(f)) factionMod.set(f, a.modPath);
  }
  return {byPath, patchOwner, classMod, factionMod};
}

/* scenario — сценарий «Фронта» (napf-scenario.js) или любой объект {world, sides:[{role,name,armyId,faction}]};
 * world — строка worlds.json; armies — {get(id)} (armies-store) или null; assets — содержимое mod-assets.json.
 * Возвращает {mods:[{path,name,reasons}], missingClasses, missingPatches}. Порядок: зависимости раньше зависящих. */
function required(scenario, {world = null, armies = null, assets = null, extraClasses = []} = {}) {
  const idx = indexOf(assets);
  const found = new Map();            // norm(path) → {path,name,reasons:Set}
  const missingClasses = [], missingPatches = new Set();
  const order = [];
  const add = (modPath, reason) => {
    if (!modPath) return null;
    const m = idx.byPath.get(norm(modPath));
    const real = m ? m.path : modPath;
    const k = norm(real);
    let row = found.get(k);
    if (!row) { row = {path: real, name: m ? m.name : path.win32.basename(real), reasons: new Set(), mod: m || null}; found.set(k, row); }
    row.reasons.add(reason);
    return row;
  };
  if (world && world.modPath) add(world.modPath, `карта ${world.label || world.id}`);
  const armyOf = s => { if (!s || !s.armyId || !armies) return null; try { return armies.get(s.armyId); } catch { return null; } };
  for (const s of (scenario && scenario.sides) || []) {
    const army = armyOf(s);
    const label = army ? `армия «${army.name}» (${s.name || s.role})` : `фракция ${s.faction || ''} (${s.name || s.role})`;
    const classes = army ? [...(army.infantry || []), ...(army.vehicles || []), ...(army.statics || [])] : [];
    for (const cls of classes) {
      const mp = idx.classMod.get(String(cls).toLowerCase());
      if (mp) add(mp, label); else if (mp === undefined && !/_F$/i.test(cls)) missingClasses.push(cls);
    }
    const faction = (army && army.faction) || s.faction;
    if (faction) { const mp = idx.factionMod.get(String(faction).toLowerCase()); if (mp) add(mp, label); }
  }
  for (const cls of extraClasses) { const mp = idx.classMod.get(String(cls).toLowerCase()); if (mp) add(mp, 'класс ' + cls); }
  // зависимости по цепочке, в порядке «сначала то, от чего зависят»
  const done = new Set(), visiting = new Set();
  const visit = row => {
    const k = norm(row.path);
    if (done.has(k) || visiting.has(k)) return;
    visiting.add(k);
    for (const patch of (row.mod && row.mod.requires) || []) {
      const p = String(patch).toLowerCase();
      const owner = idx.patchOwner.get(p);
      if (!owner) { if (!VANILLA.test(p)) missingPatches.add(patch); continue; }
      if (norm(owner.path) === k) continue;
      const dep = add(owner.path, `нужен моду ${row.name}`);
      visit(dep);
    }
    visiting.delete(k);
    done.add(k);
    order.push(row);
  };
  for (const row of [...found.values()]) visit(row);
  return {
    mods: order.map(r => ({path: r.path, name: r.name, reasons: [...r.reasons]})),
    missingClasses: [...new Set(missingClasses)],
    missingPatches: [...missingPatches]
  };
}

/* Итоговый список -mod: набор лаунчера, затем недостающие обязательные, затем выбранные вручную; без повторов. */
function merge(...lists) {
  const seen = new Set(), out = [];
  for (const list of lists) for (const p of list || []) {
    const k = norm(p);
    if (!p || seen.has(k)) continue;
    seen.add(k); out.push(p);
  }
  return out;
}

module.exports = {required, merge, norm};
