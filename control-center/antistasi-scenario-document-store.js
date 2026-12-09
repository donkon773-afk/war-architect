'use strict';

// Storage for ScenarioDocument v2. Lives in its own directory; v1 campaign,
// world-selection and mission-preset directories are never written here.
// Reads are structural (catalog drift never hides a saved document); saves
// also require the pinned A3U campaign catalog, like the v1 stores.

const fs = require('node:fs');
const path = require('node:path');
const durable = require('./durable');
const doc = require('./antistasi-scenario-document');
const campaignSource = require('./antistasi-campaign-source-catalog');

const defaultDir = path.join(__dirname, 'data', 'antistasi', 'scenario-documents');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const MAX_LIST_ERRORS = 20;
function fail(message, statusCode = 400) { const e = new Error(message); e.statusCode = statusCode; throw e; }

function createStore(directory = defaultDir, loadCampaignCatalog = campaignSource.loadCampaignCatalog) {
  const dir = path.resolve(directory);
  function fileFor(id) { if (typeof id !== 'string' || !UUID.test(id)) fail('ScenarioDocument ID должен быть UUID.'); return path.join(dir, id.toLowerCase() + '.json'); }
  function read(file, expectedId) {
    let parsed;
    try { parsed = JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, '')); }
    catch { fail('ScenarioDocument: JSON на диске повреждён.'); }
    const record = doc.validateStructure(parsed);
    if (record.id !== expectedId.toLowerCase()) fail('ScenarioDocument: id записи не совпадает с именем файла.');
    return record;
  }
  function get(id) { const file = fileFor(id); if (!fs.existsSync(file)) fail('ScenarioDocument не найден.', 404); return read(file, id); }
  function list() {
    if (!fs.existsSync(dir)) return [];
    const rows = [], errors = [];
    for (const name of fs.readdirSync(dir).filter(n => /^[0-9a-f-]{36}\.json$/i.test(n))) {
      try {
        const d = read(path.join(dir, name), name.slice(0, -5));
        rows.push({ id: d.id, revision: d.revision, updatedAt: d.updatedAt, title: d.title, worldId: d.world.worldId, aiMode: d.ai.mode, overrideCount: Object.keys(d.a3uParams).length, legacyImports: d.legacy.imports.map(r => r.kind) });
      } catch (error) {
        errors.push({ kind: 'storage-error', fileName: name, code: /повреждён/.test(error.message) ? 'INVALID_JSON' : /имени файла/.test(error.message) ? 'ID_FILENAME_MISMATCH' : 'INVALID_RECORD', message: String(error.message).replace(/[\r\n\t]/g, ' ').slice(0, 200) });
      }
    }
    rows.sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
    const shown = errors.slice(0, MAX_LIST_ERRORS);
    if (errors.length > MAX_LIST_ERRORS) shown[MAX_LIST_ERRORS - 1] = { kind: 'storage-error', fileName: '', code: 'ERROR_LIMIT_REACHED', message: `Ещё ${errors.length - MAX_LIST_ERRORS + 1} повреждённых файлов не показаны.` };
    return [...rows, ...shown];
  }
  async function save(input) {
    const record = doc.validateDocument(input, await loadCampaignCatalog());
    const file = fileFor(record.id), old = fs.existsSync(file) ? read(file, record.id) : null;
    if (old && old.revision !== record.revision) fail('ScenarioDocument изменён в другом окне; перечитайте его перед сохранением.', 409);
    if (!old && record.revision !== 0) fail('Новый ScenarioDocument должен начинаться с revision 0.', 409);
    const now = new Date().toISOString();
    record.revision = (old?.revision || 0) + 1; record.createdAt = old?.createdAt || record.createdAt; record.updatedAt = now;
    fs.mkdirSync(dir, { recursive: true });
    return durable.write(file, record);
  }
  return { dir, get, list, save };
}

const store = createStore();
module.exports = { defaultDir, createStore, MAX_LIST_ERRORS, get: store.get, list: store.list, save: store.save };
