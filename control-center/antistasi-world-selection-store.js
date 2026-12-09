'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const catalogReader = require('./antistasi-campaign-catalog');

const defaultDir = path.join(__dirname, 'data', 'antistasi', 'world-selection-drafts');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function fail(message) { throw Error(message); }
function exactObject(value, name, keys) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).length !== keys.length || keys.some(k => !Object.hasOwn(value, k)) || Object.keys(value).some(k => !keys.includes(k))) fail(`${name}: набор полей не соответствует draft schema.`);
}
function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  return value;
}
function equalJson(a, b) { return JSON.stringify(stable(a)) === JSON.stringify(stable(b)); }
function validateDraft(input, catalog) {
  if (!catalog?.ready || !catalog.catalogRef) fail(`Catalog недоступен (${catalog?.status || 'unknown'}); выбор карты заблокирован.`);
  if (!input || typeof input !== 'object' || Array.isArray(input)) fail('World-selection draft должен быть JSON-объектом.');
  exactObject(input, 'World-selection draft', ['schemaId', 'schemaVersion', 'id', 'revision', 'status', 'createdAt', 'updatedAt', 'catalogRef', 'runtimeAvailability', 'selection']);
  if (input.schemaId !== 'war-architect.antistasi-world-selection-draft' || input.schemaVersion !== 1 || input.status !== 'draft' || input.runtimeAvailability !== 'unknown') fail('Неизвестная версия или статус world-selection draft.');
  if (typeof input.id !== 'string' || !uuid.test(input.id) || !Number.isInteger(input.revision) || input.revision < 0) fail('Некорректные ID или revision у world-selection draft.');
  for (const [field, value] of [['createdAt', input.createdAt], ['updatedAt', input.updatedAt]]) {
    if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) || new Date(value).toISOString() !== value) fail(`${field}: ожидается корректный UTC timestamp.`);
  }
  exactObject(input.catalogRef, 'catalogRef', Object.keys(catalog.catalogRef));
  if (!equalJson(input.catalogRef, catalog.catalogRef)) fail('Catalog hash/version/source mismatch; сохранённый выбор карты заблокирован. Создайте новый draft по текущему catalog.');
  if (input.selection === null) return { ...input, id: input.id.toLowerCase(), runtimeAvailability: 'unknown' };
  exactObject(input.selection, 'selection', ['worldId', 'missionClass', 'title', 'dependencies', 'scanAvailability', 'missionProvenance']);
  const selected = catalog.worlds.find(w => w.worldId === input.selection.worldId);
  if (!selected) fail(`World «${String(input.selection.worldId)}» отсутствует в pinned catalog.`);
  const expected = {
    worldId: selected.worldId, missionClass: selected.missionClass, title: selected.title,
    dependencies: {
      addonConfigRequiredAddons: selected.dependencies.addonConfigRequiredAddons,
      missionAddons: selected.dependencies.missionAddons,
        missionAddonsAuto: selected.dependencies.missionAddonsAuto,
        localPboScan: selected.dependencies.localPboScan
    },
    scanAvailability: selected.availability,
    missionProvenance: selected.provenance
  };
  if (!equalJson(input.selection, expected)) fail('World selection/dependencies do not match current catalog. Reload the catalog and choose again.');
  return { ...input, id: input.id.toLowerCase(), selection: expected, runtimeAvailability: 'unknown' };
}

function blank(catalog) {
  if (!catalog?.ready) fail(`Catalog недоступен (${catalog?.status || 'unknown'}); черновик выбора пока создать нельзя.`);
  const now = new Date().toISOString();
  return {
    schemaId: 'war-architect.antistasi-world-selection-draft', schemaVersion: 1,
    id: crypto.randomUUID(), revision: 0, status: 'draft', createdAt: now, updatedAt: now,
    catalogRef: structuredClone(catalog.catalogRef), runtimeAvailability: 'unknown', selection: null
  };
}

function createStore(directory = defaultDir, loadCatalog = catalogReader.loadCatalog) {
  const dir = path.resolve(directory);
  function fileFor(id) {
    if (typeof id !== 'string' || !uuid.test(id)) fail('World-selection draft ID должен быть UUID.');
    return path.join(dir, id.toLowerCase() + '.json');
  }
  async function get(id) {
    const file = fileFor(id);
    if (!fs.existsSync(file)) fail('World-selection draft не найден.');
    return validateDraft(JSON.parse(fs.readFileSync(file, 'utf8')), await loadCatalog());
  }
  async function list() {
    if (!fs.existsSync(dir)) return [];
    const catalog = await loadCatalog();
    return fs.readdirSync(dir).filter(name => /^[0-9a-f-]{36}\.json$/i.test(name)).map(name => {
      const draft = validateDraft(JSON.parse(fs.readFileSync(path.join(dir, name), 'utf8')), catalog);
      return { id: draft.id, revision: draft.revision, updatedAt: draft.updatedAt, worldId: draft.selection?.worldId || null, runtimeAvailability: 'unknown' };
    }).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
  }
  async function save(input) {
    const catalog = await loadCatalog(), draft = validateDraft(input, catalog);
    const file = fileFor(draft.id), old = fs.existsSync(file) ? validateDraft(JSON.parse(fs.readFileSync(file, 'utf8')), catalog) : null;
    if (old && old.revision !== draft.revision) fail('Draft изменён в другом окне; перечитайте его перед сохранением.');
    if (!old && draft.revision !== 0) fail('Новый world-selection draft должен начинаться с revision 0.');
    const now = new Date().toISOString();
    draft.revision = (old?.revision || 0) + 1;
    draft.createdAt = old?.createdAt || now;
    draft.updatedAt = now;
    fs.mkdirSync(dir, { recursive: true });
    durable.write(file, draft);
    return draft;
  }
  return { blank, get, list, save };
}

const defaultStore = createStore();
module.exports = { blank, validateDraft, createStore, get: defaultStore.get, list: defaultStore.list, save: defaultStore.save };
