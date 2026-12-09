'use strict';

// Per-world Antistasi mod lock and preflight. Fail-closed: a missing modline,
// a missing required mod, an explicit conflict, a mod outside the world's
// allowlist (when unlisted mods are blocked) or a second AI controller in
// native mode all block. Nothing here reads or changes the Arma install.

const { normalizeModId, modKey, KNOWN_WORKSHOP_FOLDERS } = require('./antistasi-map-compat-manifest');

// Mods every A3U session needs regardless of world; always allowed.
const BASELINE_MODS = Object.freeze(['@CBA_A3', '@Antistasi Ultimate - Mod']);
// War Architect's own optional AI controller. In native mode it must be absent
// so A3U keeps sole control; in LLM modes it is the single bridge client.
const NERO_CONTROLLER_MODS = Object.freeze(['@NeroAI_Antistasi']);
const WORKSHOP_BY_FOLDER = Object.freeze(Object.fromEntries(Object.entries(KNOWN_WORKSHOP_FOLDERS).map(([id, folder]) => [modKey(folder), id])));

function ids(list) { return (list || []).map(entry => typeof entry === 'string' ? normalizeModId(entry) : normalizeModId(entry?.id)).filter(Boolean); }
function uniqueSorted(list) {
  const map = new Map();
  for (const id of list) if (!map.has(modKey(id))) map.set(modKey(id), id);
  return [...map.values()].sort((a, b) => modKey(a).localeCompare(modKey(b)));
}

// A requirement names one mod by its canonical folder plus every identity the
// registry gives for it. Registry refs that only carry a Workshop ID resolve to
// the pinned baseline folder or to the folder named in the map's evidence.
function requirement(ref, source) {
  if (typeof ref === 'string') ref = { id: ref };
  const workshopId = ref.workshopId || WORKSHOP_BY_FOLDER[modKey(ref.id)] || null;
  const id = (workshopId && KNOWN_WORKSHOP_FOLDERS[workshopId]) || (ref.id.startsWith('@') ? ref.id : ref.folder || ref.id);
  // A Steam content folder is named by the Workshop ID itself, so that ID is an alias too.
  const aliases = uniqueSorted(ids([id, ref.id, ref.folder, workshopId, ref.name ? '@' + ref.name : null]));
  return { id, workshopId, name: ref.name || null, aliases, sources: [source] };
}
function mergeRequirements(list) {
  const map = new Map();
  for (const r of list) {
    const key = modKey(r.id), old = map.get(key);
    if (!old) { map.set(key, { ...r, aliases: [...r.aliases], sources: [...r.sources] }); continue; }
    old.aliases = uniqueSorted([...old.aliases, ...r.aliases]);
    old.sources = [...new Set([...old.sources, ...r.sources])];
    old.workshopId = old.workshopId || r.workshopId; old.name = old.name || r.name;
  }
  return [...map.values()].sort((a, b) => modKey(a.id).localeCompare(modKey(b.id)));
}

function buildModLock({ worldId, manifestWorld = null, worldPolicy = null, aiMode = 'native' }) {
  const policy = worldPolicy || { requiredMods: [], allowedMods: [], conflicts: [], unlistedMods: 'block' };
  const manifestRefs = (manifestWorld?.requiredMods || []).map(m => typeof m === 'string' ? { id: normalizeModId(m) } : { ...m, id: normalizeModId(m?.id) }).filter(m => m.id);
  const manifestRequirements = manifestRefs.map(m => requirement(m, 'manifest'));
  const requirements = mergeRequirements([
    ...BASELINE_MODS.map(id => requirement(id, 'baseline')),
    ...manifestRequirements,
    ...ids(policy.requiredMods).map(id => requirement(id, 'document')),
    ...(aiMode === 'native' ? [] : NERO_CONTROLLER_MODS.map(id => requirement(id, 'ai-mode')))
  ]);
  const requiredMods = requirements.map(r => r.id);
  const allowedMods = uniqueSorted([...requiredMods, ...ids(policy.allowedMods)]);
  const conflicts = (policy.conflicts || []).map(c => ({ a: normalizeModId(c.a), b: normalizeModId(c.b), reason: c.reason || '' })).filter(c => c.a && c.b);
  const forbiddenMods = aiMode === 'native' ? [...NERO_CONTROLLER_MODS] : [];
  return { worldId, aiMode, unlistedMods: policy.unlistedMods === 'allow' ? 'allow' : 'block', requiredMods, requirements, manifestRequiredMods: uniqueSorted(manifestRequirements.map(r => r.id)), allowedMods, conflicts, forbiddenMods };
}

// options.workshopIds: { [lower-case folder leaf]: publishedid } read from the
// modline folders' meta.cpp by the caller. It lets a Workshop-only registry
// requirement match whatever folder name the local install uses.
function preflightModLock(lock, modline, { workshopIds = {} } = {}) {
  const blockers = [];
  if (!Array.isArray(modline)) return { status: 'blocked', blockers: [{ code: 'MODLINE_NOT_PROVIDED', message: 'Список модов для запуска не передан; preflight не может подтвердить конфигурацию.' }], activeMods: [], requirementMatches: [] };
  const active = uniqueSorted(ids(modline));
  if (active.length !== modline.length) blockers.push({ code: 'MODLINE_INVALID_OR_DUPLICATE', message: 'В списке модов есть пустые, некорректные или повторяющиеся элементы.' });
  const present = new Set(active.map(modKey));
  const workshopOf = id => (Object.hasOwn(workshopIds, modKey(id)) ? workshopIds[modKey(id)] : null) || WORKSHOP_BY_FOLDER[modKey(id)] || null;
  const requirements = lock.requirements || lock.requiredMods.map(id => requirement(id, 'lock'));
  const requirementMatches = [], satisfied = new Set();
  for (const r of requirements) {
    let matched = active.find(a => r.aliases.some(al => modKey(al) === modKey(a))), by = matched ? (modKey(matched) === modKey(r.id) ? 'folder' : 'alias') : null;
    if (!matched && r.workshopId) { matched = active.find(a => workshopOf(a) === r.workshopId); if (matched) by = 'workshopId'; }
    if (!matched) { blockers.push({ code: 'MOD_REQUIRED_MISSING', modId: r.id, worldId: lock.worldId, ...(r.workshopId ? { workshopId: r.workshopId } : {}), ...(r.name ? { name: r.name } : {}) }); continue; }
    satisfied.add(modKey(matched));
    requirementMatches.push({ required: r.id, matchedMod: matched, by });
  }
  for (const id of lock.forbiddenMods) if (present.has(modKey(id))) blockers.push({ code: 'MOD_SECOND_AI_CONTROLLER', modId: id, aiMode: lock.aiMode, message: 'В режиме native штатный ИИ A3U управляет один; второй контроллер не допускается.' });
  const required = new Set(lock.requiredMods.map(modKey));
  for (const c of lock.conflicts) {
    if (present.has(modKey(c.a)) && present.has(modKey(c.b))) blockers.push({ code: 'MOD_CONFLICT', modIds: [c.a, c.b], reason: c.reason, worldId: lock.worldId });
    if (required.has(modKey(c.a)) && required.has(modKey(c.b))) blockers.push({ code: 'MOD_POLICY_REQUIRES_CONFLICTING_PAIR', modIds: [c.a, c.b], worldId: lock.worldId });
  }
  if (lock.unlistedMods === 'block') {
    const allowed = new Set([...lock.allowedMods.map(modKey), ...satisfied]);
    for (const id of active) if (!allowed.has(modKey(id)) && !lock.forbiddenMods.some(f => modKey(f) === modKey(id))) blockers.push({ code: 'MOD_NOT_ALLOWED_FOR_WORLD', modId: id, worldId: lock.worldId });
  }
  return { status: blockers.length ? 'blocked' : 'pass', blockers, activeMods: active, requirementMatches };
}

module.exports = { BASELINE_MODS, NERO_CONTROLLER_MODS, buildModLock, preflightModLock };
