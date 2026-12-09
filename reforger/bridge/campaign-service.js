'use strict';

const fs = require('node:fs/promises');
const path = require('node:path');
const { createHash, randomUUID } = require('node:crypto');
const campaign = require('../campaign/campaign');
const { ProtocolError } = require('./protocol');

const ACTIONS = new Set(['INIT', 'STATE', 'OPERATIONS', 'SELECT_OPERATION', 'WORLD_EVENT', 'CATALOG', 'REGISTER_CATALOG', 'RESERVE_PURCHASE', 'SETTLE_PURCHASE']);
const READ_ACTIONS = new Set(['STATE', 'OPERATIONS', 'CATALOG']);
const FIELDS = ['requestId', 'sessionId', 'mapId', 'action', 'factionId', 'operationId', 'eventId', 'eventType', 'targetId', 'entryId', 'prefab', 'reservationId', 'receiptId', 'spawned', 'quantity', 'catalog'];
const ID = /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/;
const PREFAB = /^\{[A-Fa-f0-9]{16}\}[A-Za-z0-9_ .\-/]+\.et$/;
const PRICES = Object.freeze({ infantry: 35, cars: 100, logistics: 140, armor: 360, artillery: 420, mlrs: 500, air_defence: 450, static: 110, helicopters: 600, planes: 850, uav: 300, building: 70, camp: 100 });
const OBJECTIVES = Object.freeze({
  'main-01': 'rescue', 'main-02': 'clear', 'main-03': 'recon', 'main-04': 'defend',
  'main-05': 'defend', 'main-06': 'clear', 'main-07': 'defend', 'main-08': 'clear',
  rescue_patrol: 'rescue', hostage_release: 'rescue', convoy_interdict: 'clear', route_recon: 'recon', outpost_defence: 'defend'
});
const INITIAL_SIDE = ['rescue_patrol', 'convoy_interdict', 'route_recon', 'outpost_defence'];
const DEFAULT_STORAGE = path.resolve(__dirname, '../runtime/campaign-saves');
const MAX_SAVE_BYTES = 8_000_000;
const MAX_REQUEST_LEDGER = 32;
const MAX_REQUEST_LEDGER_BYTES = 3 * 1024 * 1024;
const MAX_RESPONSE_BYTES = 2 * 1024 * 1024;
const MAX_CATALOG_ENTRIES = 2048;
const MAX_PURCHASE_ENTRIES = 512;

function reject(code, message, status = 400) { throw new ProtocolError(message, status, code); }
function plain(value, fields, label) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some(key => !fields.includes(key))) reject('INVALID_CAMPAIGN_REQUEST', `Invalid ${label}`);
}
function string(value, label, limit = 80) {
  if (value === undefined) return '';
  if (typeof value !== 'string' || value.length > limit || /[\u0000-\u001f\u007f]/u.test(value)) reject('INVALID_CAMPAIGN_REQUEST', `Invalid ${label}`);
  return value.trim();
}
function requiredId(value, label) {
  if (!ID.test(value)) reject('INVALID_CAMPAIGN_REQUEST', `Invalid ${label}`);
  return value;
}
function prefab(value) {
  const result = string(value, 'prefab', 384);
  if (!PREFAB.test(result) || result.includes('..') || result.includes('//')) reject('INVALID_PREFAB', 'Expected an exact Enfusion prefab resource');
  return result;
}
function catalogEntry(entry, trustedProvider = false, coalitionFactionIds = campaign.definition.coalitionFactionIds) {
  if (!trustedProvider) plain(entry, ['id', 'name', 'factionId', 'category', 'prefab'], 'catalog entry');
  const item = {
    id: requiredId(string(entry.id, 'entry id'), 'entry id'),
    title: string(trustedProvider ? entry.title ?? entry.name : entry.name, 'entry name', 120),
    factionId: requiredId(string(entry.factionId, 'catalog faction'), 'catalog faction'),
    category: string(entry.category, 'category'), prefab: prefab(entry.prefab)
  };
  if (!item.title || !coalitionFactionIds.includes(item.factionId) || !Object.hasOwn(PRICES, item.category)) reject('INVALID_CATALOG_ENTRY', 'Unknown coalition faction or category');
  item.price = trustedProvider && entry.price !== undefined ? entry.price : PRICES[item.category];
  if (!Number.isSafeInteger(item.price) || item.price < 1 || item.price > 10_000_000) reject('INVALID_CATALOG_ENTRY', 'Invalid configured catalog price');
  return { ...item, available: true, serverVerified: true };
}

function validateCampaignRequest(raw, coalitionFactionIds = campaign.definition.coalitionFactionIds) {
  plain(raw, FIELDS, 'campaign request');
  const result = {};
  for (const key of FIELDS.filter(key => !['spawned', 'quantity', 'catalog'].includes(key))) result[key] = string(raw[key], key, key === 'prefab' ? 384 : 80);
  for (const key of ['requestId', 'sessionId']) requiredId(result[key], key);
  if (!Object.hasOwn(campaign.definition.maps, result.mapId)) reject('INVALID_MAP', 'Unknown campaign map');
  if (!ACTIONS.has(result.action)) reject('INVALID_CAMPAIGN_ACTION', 'Unknown campaign action');
  // Enfusion JsonApiStruct serializes bool as the JSON numbers 0/1.
  // Accept only that exact native encoding, not arbitrary truthy values.
  result.spawned = raw.spawned === undefined || raw.spawned === 0 ? false : raw.spawned === 1 ? true : raw.spawned;
  result.quantity = raw.quantity === undefined ? 0 : raw.quantity;
  if (typeof result.spawned !== 'boolean' || !Number.isSafeInteger(result.quantity) || result.quantity < 0 || result.quantity > 20) reject('INVALID_CAMPAIGN_REQUEST', 'Invalid numeric or boolean field');
  if (raw.catalog !== undefined && !Array.isArray(raw.catalog)) reject('INVALID_CATALOG_ENTRY', 'catalog must be an array');
  if ((raw.catalog || []).length > 32) reject('CATALOG_BATCH_LIMIT', 'At most 32 native resource entries per registration');
  result.catalog = (raw.catalog || []).map(entry => catalogEntry(entry, false, coalitionFactionIds));
  if (new Set(result.catalog.map(entry => entry.id)).size !== result.catalog.length) reject('DUPLICATE_CATALOG_ID', 'Duplicate catalog id');
  if (result.catalog.length && result.action !== 'REGISTER_CATALOG') reject('INVALID_CAMPAIGN_REQUEST', 'Catalog registration requires REGISTER_CATALOG');
  if (result.action === 'INIT' && result.factionId && !Object.hasOwn(campaign.definition.factions, result.factionId)) reject('INVALID_FACTION', 'Unknown player faction');
  if (['SELECT_OPERATION', 'WORLD_EVENT'].includes(result.action)) requiredId(result.operationId, 'operationId');
  if (result.action === 'WORLD_EVENT') {
    requiredId(result.eventId, 'eventId');
    if (!['OBJECTIVE_COMPLETED', 'OBJECTIVE_FAILED'].includes(result.eventType)) reject('INVALID_WORLD_EVENT', 'Unsupported native objective event');
  }
  if (['RESERVE_PURCHASE', 'SETTLE_PURCHASE'].includes(result.action)) {
    requiredId(result.entryId, 'entryId');
    if (result.quantity < 1) reject('INVALID_QUANTITY', 'Purchase quantity must be 1 to 20');
  }
  if (result.action === 'SETTLE_PURCHASE') {
    requiredId(result.reservationId, 'reservationId');
    requiredId(result.receiptId, 'receiptId');
    result.prefab = prefab(result.prefab);
  }
  if (result.action === 'REGISTER_CATALOG' && result.catalog.length === 0) reject('EMPTY_CATALOG_BATCH', 'No resource entries supplied');
  return result;
}

function emptyReservation() { return { id: '', entryId: '', prefab: '', quantity: 0, cost: 0, status: '' }; }
function emptyState() { return { sessionId: '', mapId: '', factionId: '', phase: '', supplies: 0, awareness: 0, activeOperationId: '', completedCount: 0, pendingPurchaseCount: 0, revision: 0, rank: '', service: '', mapTitle: '', lore: '', towns: [] }; }
function campaignErrorReply(requestId = '', code = 'INTERNAL_ERROR') {
  return { requestId, ok: false, errorCode: code, message: 'Действие кампании не выполнено.', state: emptyState(), operations: [], catalog: [], purchases: [], reservation: emptyReservation() };
}
function purchasesFor(state) {
  const purchases = Object.values(state.purchases);
  if (purchases.length > MAX_PURCHASE_ENTRIES) reject('PURCHASE_HISTORY_LIMIT', 'Existing purchase history exceeds the supported native recovery limit; no records were truncated', 409);
  return purchases.map(purchase => ({ id: purchase.id, entryId: purchase.assetId, prefab: purchase.prefab, category: purchase.category,
    quantity: purchase.quantity, cost: purchase.totalCost, status: purchase.status }));
}
function boundedResponse(response) {
  if (Buffer.byteLength(JSON.stringify(response)) > MAX_RESPONSE_BYTES) reject('CAMPAIGN_RESPONSE_LIMIT', 'Campaign snapshot exceeds the native response limit; no entries were truncated', 409);
  return response;
}
function townsFor(state) { return Object.entries(state.towns).map(([id, town]) => ({ id, reputation: town.reputation })); }
function makeResponse(request, record, reservationId = '') {
  const state = record.campaign;
  const selectedReservation = state.purchases[reservationId];
  return boundedResponse({
    requestId: request.requestId, ok: true, errorCode: '', message: '',
    state: {
      sessionId: request.sessionId, mapId: state.mapId, factionId: state.factionId, phase: state.phase,
      supplies: state.supplies, awareness: state.awareness, activeOperationId: state.activeOperationId || '',
      completedCount: Object.values(state.operations).filter(op => op.status === 'completed').length,
      pendingPurchaseCount: Object.values(state.purchases).filter(purchase => purchase.status === 'reserved').length,
      revision: record.revision, rank: state.player.rank, service: state.player.service,
      mapTitle: campaign.definition.maps[state.mapId].title,
      lore: `${campaign.definition.factions[state.factionId].lore}\n\n${campaign.definition.maps[state.mapId].story}`,
      towns: townsFor(state)
    },
    operations: campaign.listOperations(state).filter(op => op.kind === 'main' || op.status !== 'completed').map(op => ({
      id: op.id, title: op.title, kind: op.kind, description: op.objective,
      objectiveType: OBJECTIVES[op.templateId] || '', targetId: op.id,
      reward: op.rewards.supplies, available: op.availability === 'available', selected: op.status === 'active',
      status: op.status, availability: op.availability
    })),
    catalog: campaign.buildPurchaseCatalog(state, record.registry).map(entry => ({
      id: entry.id, name: entry.title, category: entry.category, factionId: entry.factionId, prefab: entry.prefab,
      cost: entry.price, available: entry.unlocked && entry.affordable, unlocked: entry.unlocked, affordable: entry.affordable
    })),
    purchases: purchasesFor(state),
    reservation: selectedReservation ? { id: selectedReservation.id, entryId: selectedReservation.assetId,
      prefab: selectedReservation.prefab, quantity: selectedReservation.quantity,
      cost: selectedReservation.totalCost, status: selectedReservation.status } : emptyReservation()
  });
}

function createCampaignService({ storageDir = DEFAULT_STORAGE, catalogProvider = () => [], maxQueued = 32, coalitionFactionIds = campaign.definition.coalitionFactionIds, catalogTimeoutMs = 5000, maxCatalogEntries = MAX_CATALOG_ENTRIES, maxPurchaseEntries = MAX_PURCHASE_ENTRIES } = {}) {
  if (typeof storageDir !== 'string' || !storageDir || typeof catalogProvider !== 'function') throw new TypeError('Invalid campaign service configuration');
  const root = path.resolve(storageDir);
  if (!Number.isSafeInteger(maxCatalogEntries) || maxCatalogEntries < 1 || maxCatalogEntries > MAX_CATALOG_ENTRIES || !Number.isSafeInteger(maxPurchaseEntries) || maxPurchaseEntries < 1 || maxPurchaseEntries > MAX_PURCHASE_ENTRIES) throw new TypeError('Invalid configured campaign catalog or purchase limit');
  if (!Array.isArray(coalitionFactionIds) || !coalitionFactionIds.length || coalitionFactionIds.length > 32 || coalitionFactionIds.some(id => typeof id !== 'string' || !ID.test(id)) || new Set(coalitionFactionIds).size !== coalitionFactionIds.length) throw new TypeError('Invalid configured coalition factions');
  coalitionFactionIds = [...coalitionFactionIds];
  const queues = new Map();
  let queued = 0;
  const digest = value => createHash('sha256').update(value).digest('hex');
  const savePath = key => path.join(root, `${key}.json`);

  async function load(key, request) {
    try {
      const file = savePath(key);
      if ((await fs.stat(file)).size > MAX_SAVE_BYTES) reject('SAVE_INVALID', 'Campaign save exceeds the supported size', 500);
      const record = JSON.parse(await fs.readFile(file, 'utf8'));
      if (record.schema !== 'reforger-campaign-service' || record.version !== 1 || record.sessionId !== request.sessionId || record.mapId !== request.mapId || !Number.isSafeInteger(record.revision) || record.revision < 0 || !Array.isArray(record.requests) || record.requests.length > MAX_REQUEST_LEDGER || !Array.isArray(record.registry) || record.registry.length > MAX_CATALOG_ENTRIES) throw new Error('Invalid saved envelope');
      record.campaign = campaign.restoreCampaign(JSON.stringify(record.campaign), { expectedMapId: request.mapId, expectedCampaignId: `bridge:${key}` });
      record.registry = record.registry.map(entry => catalogEntry(entry, true, record.campaign.coalitionFactionIds));
      if (new Set(record.registry.map(entry => entry.id)).size !== record.registry.length) throw new Error('Duplicate saved catalog');
      for (const item of record.requests) if (!item || !ID.test(item.id) || !/^[a-f0-9]{64}$/.test(item.hash) || item.response?.requestId !== item.id || item.response?.ok !== true) throw new Error('Invalid saved ledger');
      return record;
    } catch (error) {
      if (error.code === 'ENOENT') return null;
      throw new ProtocolError('Campaign save could not be validated; it was not overwritten', 500, 'SAVE_INVALID');
    }
  }

  async function persist(key, record) {
    const body = `${JSON.stringify(record)}\n`;
    if (Buffer.byteLength(body) > MAX_SAVE_BYTES) reject('SAVE_LIMIT', 'Campaign save limit reached', 409);
    await fs.mkdir(root, { recursive: true });
    const temporary = path.join(root, `${key}.${randomUUID()}.tmp`);
    let file;
    try {
      file = await fs.open(temporary, 'wx', 0o600);
      await file.writeFile(body, 'utf8');
      await file.sync();
      await file.close(); file = null;
      // Same-directory rename atomically replaces the last complete snapshot.
      await fs.rename(temporary, savePath(key));
    } finally {
      await file?.close().catch(() => {});
      await fs.unlink(temporary).catch(error => { if (error.code !== 'ENOENT') throw error; });
    }
  }

  async function initialize(key, request) {
    let timer;
    let supplied;
    try {
      supplied = await Promise.race([
        Promise.resolve().then(() => catalogProvider({ mapId: request.mapId, sessionId: request.sessionId })),
        new Promise((_, rejectTimeout) => { timer = setTimeout(() => rejectTimeout(new ProtocolError('Native catalog provider timed out', 504, 'CATALOG_TIMEOUT')), catalogTimeoutMs); })
      ]);
    } finally { clearTimeout(timer); }
    if (!Array.isArray(supplied) || supplied.length > maxCatalogEntries) reject('CATALOG_PROVIDER_INVALID', 'Configured native catalog is invalid', 500);
    const registry = supplied.filter(entry => entry?.available === true && entry?.serverVerified === true).map(entry => catalogEntry(entry, true, coalitionFactionIds));
    if (new Set(registry.map(entry => entry.id)).size !== registry.length) reject('CATALOG_PROVIDER_INVALID', 'Configured native catalog has duplicate ids', 500);
    let state = campaign.createCampaign({ mapId: request.mapId, factionId: request.factionId || 'US', campaignId: `bridge:${key}`, coalitionFactionIds });
    for (const template of INITIAL_SIDE) state = campaign.createSideOperation(state, template).state;
    return { schema: 'reforger-campaign-service', version: 1, mapId: request.mapId, sessionId: request.sessionId, revision: 0, campaign: state, registry, requests: [] };
  }

  async function execute(key, request) {
    let record = await load(key, request);
    if (!record) {
      if (request.action !== 'INIT') reject('SESSION_NOT_INITIALIZED', 'Initialize this map/session before using campaign actions', 409);
      record = await initialize(key, request);
    }
    const hash = digest(JSON.stringify(request));
    const previous = record.requests.find(item => item.id === request.requestId);
    if (previous) {
      if (previous.hash !== hash) reject('REQUEST_ID_CONFLICT', 'Request id was already used for different content', 409);
      // Older saves predate purchases[]; supply the recovery field without resetting the campaign.
      return boundedResponse({ ...previous.response,
        state: { ...previous.response.state, towns: previous.response.state.towns ?? townsFor(record.campaign) },
        purchases: previous.response.purchases ?? purchasesFor(record.campaign) });
    }
    if (READ_ACTIONS.has(request.action)) return makeResponse(request, record);
    if (Object.keys(record.campaign.events).length >= 4096 || Object.keys(record.campaign.operations).length >= 4096) reject('SESSION_LIMIT', 'Campaign history limit reached', 409);
    let reservationId = '';
    const state = record.campaign;
    try {
      switch (request.action) {
        case 'INIT':
          if (request.factionId && request.factionId !== state.factionId) reject('FACTION_CONFLICT', 'Existing campaign faction cannot be changed by initialization', 409);
          break;
        case 'SELECT_OPERATION':
          if (!OBJECTIVES[state.operations[request.operationId]?.templateId]) reject('UNSUPPORTED_OBJECTIVE', 'This operation has no native objective binding', 409);
          record.campaign = campaign.selectOperation(state, request.operationId);
          break;
        case 'WORLD_EVENT': {
          const operation = state.operations[request.operationId];
          if (!operation) reject('INVALID_OPERATION', 'Unknown operation', 409);
          if (request.targetId && request.targetId !== operation.id) reject('TARGET_MISMATCH', 'Objective target does not match the selected operation', 409);
          const outcome = request.eventType === 'OBJECTIVE_COMPLETED' ? 'success' : 'failure';
          const oldEvent = Object.hasOwn(state.events, request.eventId) ? state.events[request.eventId] : null;
          if (oldEvent && operation.status === 'active') reject('STALE_EVENT', 'An event from an earlier attempt cannot resolve the new attempt', 409);
          if (!oldEvent && state.activeOperationId !== request.operationId) reject('OPERATION_NOT_ACTIVE', 'Only the active native objective can resolve an operation', 409);
          record.campaign = campaign.resolveOperation(state, request.operationId, { outcome, eventId: request.eventId });
          if (!oldEvent && outcome === 'success' && operation.kind === 'side') record.campaign = campaign.createSideOperation(record.campaign, operation.templateId).state;
          break;
        }
        case 'REGISTER_CATALOG': {
          const byId = new Map(record.registry.map(item => [item.id, item]));
          for (const entry of request.catalog) {
            const old = byId.get(entry.id);
            if (old && (old.prefab !== entry.prefab || old.category !== entry.category || old.factionId !== entry.factionId)) reject('CATALOG_ID_CONFLICT', 'A catalog id cannot be rebound to another resource/category/faction', 409);
            byId.set(entry.id, entry);
          }
          if (byId.size > maxCatalogEntries) reject('CATALOG_LIMIT', `At most ${maxCatalogEntries} verified entries per session`, 409);
          record.registry = [...byId.values()];
          break;
        }
        case 'RESERVE_PURCHASE':
          reservationId = `purchase-${digest(`${key}/${request.requestId}`).slice(0, 32)}`;
          if (!Object.hasOwn(state.purchases, reservationId) && Object.keys(state.purchases).length >= maxPurchaseEntries) reject('PURCHASE_HISTORY_LIMIT', 'Purchase recovery history is full; existing reservations can still settle', 409);
          record.campaign = campaign.reservePurchase(state, record.registry, request.entryId, { orderId: reservationId, quantity: request.quantity });
          break;
        case 'SETTLE_PURCHASE': {
          reservationId = request.reservationId;
          const purchase = state.purchases[reservationId];
          if (!purchase) reject('UNKNOWN_RESERVATION', 'Unknown purchase reservation', 409);
          if (purchase.assetId !== request.entryId || purchase.prefab !== request.prefab || purchase.quantity !== request.quantity) reject('SPAWN_RECEIPT_MISMATCH', 'Spawn receipt does not match the exact reserved resource and count', 409);
          record.campaign = campaign.settlePurchase(state, reservationId, { success: request.spawned, receiptId: request.receiptId });
          break;
        }
        default: reject('INVALID_CAMPAIGN_ACTION', 'Unsupported action');
      }
    } catch (error) {
      if (error instanceof ProtocolError) throw error;
      if (error.message?.startsWith('Campaign:')) reject('CAMPAIGN_RULE_REJECTED', 'Campaign prerequisites, supply balance or event identity rejected this action', 409);
      throw error;
    }
    record.revision++;
    const response = makeResponse(request, record, reservationId);
    record.requests.push({ id: request.requestId, hash, response });
    if (record.requests.length > MAX_REQUEST_LEDGER) record.requests.shift();
    // Large catalogs must not duplicate their whole snapshot 32 times beyond the save bound.
    // Monetary/order/event idempotency remains in campaign state after a response is evicted.
    while (record.requests.length > 1 && Buffer.byteLength(JSON.stringify(record.requests)) > MAX_REQUEST_LEDGER_BYTES) record.requests.shift();
    await persist(key, record);
    return response;
  }

  async function handle(raw) {
    const request = validateCampaignRequest(raw, coalitionFactionIds);
    if (queued >= maxQueued) reject('CAMPAIGN_BUSY', 'Campaign queue is full', 429);
    const key = digest(JSON.stringify([request.mapId, request.sessionId]));
    queued++;
    const previous = queues.get(key) || Promise.resolve();
    const task = previous.catch(() => {}).then(() => execute(key, request));
    queues.set(key, task);
    try { return await task; }
    finally {
      queued--;
      if (queues.get(key) === task) queues.delete(key);
    }
  }
  return { handle, storageDir: root };
}

module.exports = { createCampaignService, validateCampaignRequest, campaignErrorReply, DEFAULT_STORAGE, PRICES, OBJECTIVES, MAX_CATALOG_ENTRIES, MAX_PURCHASE_ENTRIES, MAX_RESPONSE_BYTES };
