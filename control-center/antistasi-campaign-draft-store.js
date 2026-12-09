'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');
const campaignCatalog = require('./antistasi-campaign-source-catalog');

const SIDES = campaignCatalog.SIDES;
const defaultDir = path.join(__dirname, 'data', 'antistasi', 'campaign-drafts');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function fail(message) { throw Error(message); }
function exactObject(value, name, keys) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).length !== keys.length || keys.some(k => !Object.hasOwn(value, k)) || Object.keys(value).some(k => !keys.includes(k))) fail(`${name}: fields do not match the draft contract.`);
}
function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(k => [k, stable(value[k])]));
  return value;
}
function equal(a, b) { return JSON.stringify(stable(a)) === JSON.stringify(stable(b)); }
function validateDraft(input, catalog) {
  if (!catalog?.ready || !catalog.catalogRef) fail(`Campaign catalog unavailable (${catalog?.status || 'unknown'}); draft save blocked.`);
  exactObject(input, 'Campaign draft', ['schemaId', 'schemaVersion', 'id', 'revision', 'status', 'createdAt', 'updatedAt', 'catalogRef', 'sourceEvidence', 'runtimeAvailability', 'factionTemplates', 'a3uParams']);
  if (input.schemaId !== 'war-architect.antistasi-campaign-draft' || input.schemaVersion !== 1 || input.status !== 'draft' || input.sourceEvidence !== 'source-only' || input.runtimeAvailability !== 'unknown') fail('Unsupported campaign draft schema or evidence status.');
  if (typeof input.id !== 'string' || !uuid.test(input.id) || !Number.isInteger(input.revision) || input.revision < 0) fail('Invalid campaign draft id/revision.');
  for (const [key, value] of [['createdAt', input.createdAt], ['updatedAt', input.updatedAt]]) if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) || new Date(value).toISOString() !== value) fail(`${key}: expected valid UTC timestamp.`);
  exactObject(input.catalogRef, 'catalogRef', Object.keys(catalog.catalogRef));
  if (!equal(input.catalogRef, catalog.catalogRef)) fail('Campaign catalog hash/version/source mismatch; saved draft is blocked. Create a new draft.');
  exactObject(input.factionTemplates, 'factionTemplates', SIDES);
  for (const side of SIDES) {
    const key = input.factionTemplates[side];
    if (key === null) continue;
    if (typeof key !== 'string' || !catalog.factionTemplates[side].some(item => item.key === key)) fail(`Faction template is not in current source catalog for ${side}.`);
  }
  if (!input.a3uParams || typeof input.a3uParams !== 'object' || Array.isArray(input.a3uParams)) fail('a3uParams must be a typed object.');
  const paramMap = new Map(catalog.campaignParams.map(item => [item.key, item]));
  for (const [key, value] of Object.entries(input.a3uParams)) {
    const param = paramMap.get(key);
    if (!param) fail(`A3U parameter ${key} is blocked or absent from source catalog.`);
    if (typeof value !== 'number' || !Number.isFinite(value) || !param.values.some(allowed => Object.is(allowed, value))) fail(`A3U parameter ${key} must match a source-defined numeric enum value.`);
  }
  return { ...input, id: input.id.toLowerCase(), factionTemplates: { ...input.factionTemplates }, a3uParams: { ...input.a3uParams }, runtimeAvailability: 'unknown' };
}
function blank(catalog) {
  if (!catalog?.ready) fail(`Campaign catalog unavailable (${catalog?.status || 'unknown'}); draft cannot be created.`);
  const now = new Date().toISOString();
  return { schemaId: 'war-architect.antistasi-campaign-draft', schemaVersion: 1, id: crypto.randomUUID(), revision: 0, status: 'draft', createdAt: now, updatedAt: now, catalogRef: structuredClone(catalog.catalogRef), sourceEvidence: 'source-only', runtimeAvailability: 'unknown', factionTemplates: Object.fromEntries(SIDES.map(side => [side, null])), a3uParams: {} };
}
function createStore(directory = defaultDir, loadCatalog = campaignCatalog.loadCampaignCatalog) {
  const dir = path.resolve(directory);
  function fileFor(id) { if (typeof id !== 'string' || !uuid.test(id)) fail('Campaign draft ID must be a UUID.'); return path.join(dir, id.toLowerCase() + '.json'); }
  async function get(id) { const file = fileFor(id); if (!fs.existsSync(file)) fail('Campaign draft not found.'); return validateDraft(JSON.parse(fs.readFileSync(file, 'utf8')), await loadCatalog()); }
  async function list() {
    if (!fs.existsSync(dir)) return [];
    const catalog = await loadCatalog();
    return fs.readdirSync(dir).filter(name => /^[0-9a-f-]{36}\.json$/i.test(name)).map(name => {
      const draft = validateDraft(JSON.parse(fs.readFileSync(path.join(dir, name), 'utf8')), catalog);
      return { id: draft.id, revision: draft.revision, updatedAt: draft.updatedAt, factionCount: Object.values(draft.factionTemplates).filter(Boolean).length, parameterCount: Object.keys(draft.a3uParams).length, runtimeAvailability: 'unknown' };
    }).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
  }
  async function save(input) {
    const catalog = await loadCatalog(), draft = validateDraft(input, catalog), file = fileFor(draft.id);
    const old = fs.existsSync(file) ? validateDraft(JSON.parse(fs.readFileSync(file, 'utf8')), catalog) : null;
    if (old && old.revision !== draft.revision) fail('Campaign draft changed elsewhere; reload before saving.');
    if (!old && draft.revision !== 0) fail('New campaign draft must start at revision 0.');
    const now = new Date().toISOString(); draft.revision = (old?.revision || 0) + 1; draft.createdAt = old?.createdAt || now; draft.updatedAt = now;
    fs.mkdirSync(dir, { recursive: true }); durable.write(file, draft); return draft;
  }
  return { blank, get, list, save };
}

const store = createStore();
module.exports = { blank, validateDraft, createStore, get: store.get, list: store.list, save: store.save };
