'use strict';
// AWX scenarios on disk: one JSON per scenario with a revision counter, so a
// stale editor cannot silently overwrite a newer save.
const fs = require('node:fs');
const path = require('node:path');
const durable = require('./durable');
const model = require('./awx-scenario');

const dir = () => process.env.AWX_STORE_DIR || path.join(__dirname, 'data', 'awx-scenarios');
const file = id => { if (!/^[a-z0-9]{4,24}$/.test(String(id))) { const e = Error('Неверный идентификатор сценария.'); e.statusCode = 400; throw e; } return path.join(dir(), id + '.json'); };

function list() {
  if (!fs.existsSync(dir())) return [];
  return fs.readdirSync(dir()).filter(f => f.endsWith('.json')).map(f => {
    try { const s = JSON.parse(fs.readFileSync(path.join(dir(), f), 'utf8')); return { id: s.id, title: s.title, worldId: s.worldId, playerSide: s.playerSide, revision: s.revision, savedAt: s.savedAt, zones: s.zones.filter(z => z.enabled).length }; }
    catch { return null; }
  }).filter(Boolean).sort((a, b) => String(b.savedAt).localeCompare(String(a.savedAt)));
}

function get(id) {
  const f = file(id);
  if (!fs.existsSync(f)) { const e = Error('Сценарий не найден.'); e.statusCode = 404; throw e; }
  return JSON.parse(fs.readFileSync(f, 'utf8'));
}

function save(value, expectedRevision) {
  const v = model.validate(value);
  const f = file(v.id);
  const current = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, 'utf8')) : null;
  if (current && expectedRevision !== current.revision) { const e = Error(`Сценарий изменён в другом окне (ревизия ${current.revision}). Обновите его перед сохранением.`); e.statusCode = 409; throw e; }
  if (!current && expectedRevision) { const e = Error('Сценарий был удалён. Сохраните его как новый.'); e.statusCode = 409; throw e; }
  const saved = { ...v, revision: (current?.revision || 0) + 1, savedAt: new Date().toISOString() };
  fs.mkdirSync(dir(), { recursive: true });
  durable.write(f, saved);
  return saved;
}

function remove(id, expectedRevision) {
  const current = get(id);
  if (expectedRevision !== current.revision) { const e = Error('Сценарий изменён в другом окне.'); e.statusCode = 409; throw e; }
  fs.renameSync(file(id), file(id) + '.deleted-' + Date.now());
  return { removed: id };
}

module.exports = { dir, list, get, save, remove };
