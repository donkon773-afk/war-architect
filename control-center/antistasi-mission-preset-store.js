'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const { SCHEMA_ID, VERSION, sourceFingerprint } = require('./antistasi-mission-preset');
const defaultDir = path.join(__dirname, 'data', 'antistasi', 'mission-presets');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const MAX_LIST_ERRORS = 20;
function fail(message) { throw Error(message); }
function canonical(value) { return JSON.stringify(durable.stable(value)); }
function digest(value) { return crypto.createHash('sha256').update(value).digest('hex'); }
function hashBody(record) { const { presetSha256, ...body } = record; return digest(canonical(body)); }
function validate(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) || input.schemaId !== SCHEMA_ID || input.schemaVersion !== VERSION || input.status !== 'draft' || input.sourceEvidence !== 'source-only' || input.runtimeAvailability !== 'unknown') fail('Unsupported Antistasi mission preset schema or evidence status.');
  if (!uuid.test(input.id || '') || !Number.isInteger(input.revision) || input.revision < 0) fail('Invalid mission preset id/revision.');
  if (!input.sourceRefs?.campaign || !input.sourceRefs?.worldSelection || ![input.sourceRefs.campaign, input.sourceRefs.worldSelection].every(ref => uuid.test(ref.id || '') && Number.isInteger(ref.revision) && ref.revision >= 1 && /^[a-f0-9]{64}$/.test(ref.sha256 || ''))) fail('Invalid stable source revision references.');
  if (input.sourceFingerprint !== sourceFingerprint(input.catalogPins)) fail('Mission preset source fingerprint does not match its pinned catalogs.');
  if (input.eligibility?.status !== 'source-eligible' || !Array.isArray(input.eligibility.conflicts) || input.eligibility.conflicts.length) fail('Mission preset has unresolved eligibility conflicts.');
  if (input.delivery?.status !== 'not-delivered' || input.delivery?.gate !== 'user-runtime-acceptance-required') fail('Mission preset delivery status is invalid.');
  if (input.presetSha256 !== hashBody(input)) fail('Mission preset content fingerprint mismatch.');
  return input;
}
function readRecord(file, expectedId) {
  let parsed;
  try { parsed = JSON.parse(fs.readFileSync(file, 'utf8')); }
  catch { fail('Mission preset JSON is invalid.'); }
  const record = validate(parsed);
  if (record.id.toLowerCase() !== expectedId.toLowerCase()) fail('Mission preset record ID does not match its UUID filename.');
  return record;
}
function storageIssue(fileName, code, message) {
  return {
    kind: 'storage-error', id: '', revision: 0, updatedAt: '', worldId: `Storage issue: ${fileName}`,
    sourceFingerprint: '', runtimeAvailability: 'unknown', deliveryStatus: 'warning',
    storageError: { fileName, code, message: String(message).replace(/[\r\n\t]/g, ' ').slice(0, 200) }
  };
}
function createStore(directory = defaultDir) {
  const dir = path.resolve(directory);
  function fileFor(id) { if (!uuid.test(id || '')) fail('Mission preset ID must be a UUID.'); return path.join(dir, id.toLowerCase() + '.json'); }
  function get(id) { const file = fileFor(id); if (!fs.existsSync(file)) fail('Mission preset not found.'); return readRecord(file, id); }
  function list() {
    if (!fs.existsSync(dir)) return [];
    const rows = [], errors = [];
    const names = fs.readdirSync(dir).filter(name => /^[0-9a-f-]{36}\.json$/i.test(name));
    for (const name of names) {
      const file = path.join(dir, name), filenameId = name.slice(0, -5);
      try {
        const p = readRecord(file, filenameId);
        rows.push({ id: p.id, revision: p.revision, updatedAt: p.updatedAt, worldId: p.target.worldId, sourceFingerprint: p.sourceFingerprint, runtimeAvailability: 'unknown', deliveryStatus: 'not-delivered' });
      } catch (error) {
        const code = /JSON is invalid/.test(error.message) ? 'INVALID_JSON'
          : /record ID/.test(error.message) ? 'ID_FILENAME_MISMATCH' : 'INVALID_RECORD';
        errors.push(storageIssue(name, code, error.message));
      }
    }
    rows.sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
    const visibleErrors = errors.slice(0, MAX_LIST_ERRORS);
    if (errors.length > MAX_LIST_ERRORS) visibleErrors[MAX_LIST_ERRORS - 1] = storageIssue('', 'ERROR_LIMIT_REACHED', `${errors.length - MAX_LIST_ERRORS + 1} additional invalid files were omitted.`);
    // Preserve the established array response consumed by the Control Center UI.
    // Diagnostic rows are explicitly tagged and never masquerade as presets.
    return [...rows, ...visibleErrors];
  }
  function save(input) {
    const preset = validate(input), file = fileFor(preset.id), old = fs.existsSync(file) ? readRecord(file, preset.id) : null;
    if (old && old.revision !== preset.revision) fail('Mission preset changed elsewhere; reload before saving.');
    if (!old && preset.revision !== 0) fail('New mission preset must start at revision 0.');
    const now = new Date().toISOString();
    preset.revision = (old?.revision || 0) + 1; preset.createdAt = old?.createdAt || now; preset.updatedAt = now;
    const { presetSha256, ...body } = preset; preset.presetSha256 = digest(canonical(body));
    fs.mkdirSync(dir, { recursive: true }); return durable.write(file, preset);
  }
  return { get, list, save };
}
const store = createStore();
module.exports = { validate, createStore, get: store.get, list: store.list, save: store.save, MAX_LIST_ERRORS };
