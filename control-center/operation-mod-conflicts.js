'use strict';

// Workshop config scan on 2026-10-24 found different PBO contents declaring
// the same CfgPatches in these pairs. Identical bundled copies are left alone.
const pairs = [
  { ids: ['1382810018', '485417177'], reason: 'Старые пакеты Australia повторяют одни и те же конфиги.' },
  { ids: ['1382810018', '3353444531'], reason: 'Пакет Australia пересекается с исправленной версией карты.' },
  { ids: ['485417177', '3353444531'], reason: 'Пакет Australia пересекается с исправленной версией карты.' },
  { ids: ['1382810018', '583496184'], reason: 'Старая сборка Australia и CUP Terrains Core содержат разные версии общих CfgPatches.' },
  { ids: ['485417177', '583496184'], reason: 'Старая сборка Australia и CUP Terrains Core содержат разные версии общих CfgPatches.' },
  { ids: ['3014489307', '1858075458'], reason: 'Это две несовместимые версии одних и тех же модулей LAMBS.' },
  { ids: ['3518125184', '3385996210'], reason: 'Оба мода заменяют один и тот же T-80BVM конфиг.' },
  { ids: ['1446500688', '3353444531'], reason: 'Angola Maps поставляет другую версию brg_africa, нужную карте Australia.' },
  { ids: ['1446500688', '714149065'], reason: 'Angola Maps поставляет другую версию brg_africa, чем Isla Duala.' },
  { ids: ['1446500688', '718649903'], reason: 'Angola Maps поставляет другую версию brg_africa, чем Lingor.' },
  { ids: ['3667101730', '3353444531'], reason: 'Walzton Objects переопределяет общие объекты, используемые Australia FIXED.' },
  { ids: ['3667101730', '583496184'], reason: 'Walzton Objects содержит другие PBO общих конфигов CUP Terrains Core.' },
  { ids: ['3667101730', '2288691268'], reason: 'Walzton Objects содержит другую версию rhs_structures_misc.' },
  { ids: ['1425442364', '718649903'], reason: 'Napf и Lingor поставляют разные PBO с одним именем MBG_Buildings_2.' },
  { ids: ['1425442364', '714149065'], reason: 'Napf и Isla Duala поставляют разные версии mbg_african_buildings.' },
  { ids: ['3583496722', '721359761'], reason: 'Одновременно включается только одна сборка VCOM AI.' }
];

// VCOM owns autonomous squad movement in BECTI. These BECTI-only exclusions
// keep the user's saved selection intact for other modes.
const vcomBectiExclusions = new Map([
  ['3014489307', 'BECTI использует VCOM как единственный автономный контроллер. Пакет содержит LAMBS Danger FSM, который дублирует управление угрозами.'],
  ['1858075458', 'BECTI использует VCOM как единственный автономный контроллер; LAMBS Danger FSM конфликтует с ним.'],
  ['3315301903', 'VCOM остаётся единственным контроллером ИИ в BECTI. В установленном Battle AI пуст каталог functions, хотя config.cpp и init.sqf ссылаются на отсутствующие файлы инициализации.'],
  ['721359761', 'Выбрана основная для BECTI сборка VCOM AI b0s edit.']
]);
const vcomBectiSoftConflictIds = new Set(['3014489307', '1858075458', '3583496722', '721359761']);

// Prefer the edition already used by the common profile, the repaired default
// Australia map, or the more complete shared map set.
const excludedFromAll = new Map([
  ['1382810018', 'Не включена вместе с @Australia FIXED и CUP Terrains Core: есть разные версии общих CfgPatches.'],
  ['485417177', 'Не включена вместе с @Australia FIXED и CUP Terrains Core: есть разные версии общих CfgPatches.'],
  ['1858075458', 'Оставлена более новая сборка @CTDL Lambs.'],
  ['3385996210', 'Оставлена исправленная сборка @T-80BVM FIX.'],
  ['1446500688', 'Оставлены совместимые Australia FIXED, Isla Duala и Lingor.'],
  ['3667101730', 'Есть конфликты с Australia FIXED, CUP Terrains Core и RHSTERRACORE.'],
  ['1425442364', 'Оставлены совместимые Isla Duala и Lingor.'],
  ['721359761', 'В общем профиле уже сохранена сборка @VCOM AI b0s edit.'],
  ['3315301903', 'В установленном пакете отсутствует обязательный скрипт autoInit; пакет не загружается.']
]);

// O_T80BVM is defined by both packages. The generated inventory sees the old
// package last, so prefer the selected FIX provider when that package is active.
const assetProviderIds = new Map([['o_t80bvm', '3518125184']]);

function workshopId(mod) {
  if (mod && typeof mod === 'object' && mod.workshopId) return String(mod.workshopId);
  const value = String(mod?.id || mod?.path || mod || '');
  return value.match(/(?:^|[\\/])(\d{5,20})$/)?.[1] || '';
}

function metadata(mod) {
  const id = workshopId(mod), reason = excludedFromAll.get(id) || '';
  const conflictsWith = [...new Set(pairs.filter(pair => pair.ids.includes(id))
    .flatMap(pair => pair.ids.filter(other => other !== id)))];
  return { excludedFromAll: Boolean(reason), conflictReason: reason, conflictWorkshopIds: conflictsWith, vcomBectiConflictReason: vcomBectiExclusions.get(id) || '' };
}

function applyAiPolicy(paths, mods, operationType) {
  const selected = [...(paths || [])];
  if (operationType !== 'becti') return { paths: selected, excluded: [], controller: null };
  const identity = require('./mod-paths').identity;
  const inventory = mods || [];
  const controller = inventory.find(mod => workshopId(mod) === '3583496722');
  if (!controller) throw Error('Для режима BECTI нужен установленный основной мод @VCOM AI b0s edit (Workshop 3583496722).');
  const included = new Set(selected.map(identity));
  const inventoryPaths = new Set(inventory.map(mod => identity(mod.path)));
  const passthrough = selected.filter(p => !inventoryPaths.has(identity(p)));
  included.add(identity(controller.path));
  const excluded = [];
  for (const mod of inventory) {
    if (!included.has(identity(mod.path))) continue;
    const id = workshopId(mod);
    if (!['3014489307', '1858075458', '3315301903', '721359761'].includes(id)) continue;
    included.delete(identity(mod.path));
    excluded.push({ path: mod.path, name: mod.name || mod.label || id, reason: vcomBectiExclusions.get(id) });
  }
  const resolved = require('./mod-paths').launchPaths(
    [...inventory.filter(mod => included.has(identity(mod.path))).map(mod => mod.path), ...passthrough], inventory
  );
  return { paths: resolved, excluded, controller: controller.path };
}

function assetProvider(classId, selectedPaths, mods) {
  const preferredId = assetProviderIds.get(String(classId || '').toLowerCase());
  if (!preferredId) return null;
  const identity = require('./mod-paths').identity, selected = new Set((selectedPaths || []).map(identity));
  const provider = (mods || []).find(mod => workshopId(mod) === preferredId);
  return provider ? provider.path : null;
}

function findConflicts(paths, mods) {
  const identity = require('./mod-paths').identity;
  const selected = new Set((paths || []).map(identity));
  const selectedIds = new Map((mods || []).filter(mod => selected.has(identity(mod.path)))
    .map(mod => [workshopId(mod), mod]));
  return pairs.filter(pair => pair.ids.every(id => selectedIds.has(id))).map(pair => ({
    ids: pair.ids,
    first: selectedIds.get(pair.ids[0]).name || selectedIds.get(pair.ids[0]).label || pair.ids[0],
    second: selectedIds.get(pair.ids[1]).name || selectedIds.get(pair.ids[1]).label || pair.ids[1],
    reason: pair.reason
  }));
}

module.exports = { metadata, findConflicts, assetProvider, applyAiPolicy, pairs, vcomBectiExclusions, vcomBectiSoftConflictIds };
