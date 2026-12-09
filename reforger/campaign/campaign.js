'use strict';

const definition = require('./campaign.json');
const SCHEMA = 'fractured-frontier-campaign';
const VERSION = 1;
const MAX_SUPPLIES = 1_000_000_000;
const has = (object, key) => Object.hasOwn(object, key);
const copy = value => structuredClone(value);
const clamp = (value, min, max) => Math.max(min, Math.min(max, value));

function fail(message) { throw new Error(`Campaign: ${message}`); }
function id(value, label = 'id') {
  if (typeof value !== 'string' || !/^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$/.test(value)) fail(`invalid ${label}`);
  return value;
}
function integer(value, min, max, label) {
  if (!Number.isSafeInteger(value) || value < min || value > max) fail(`invalid ${label}`);
  return value;
}
function phaseIndex(phase) {
  const index = definition.phases.indexOf(phase);
  if (index < 0) fail('unknown phase');
  return index;
}
function mapDefinition(mapId) {
  if (!has(definition.maps, mapId)) fail('unknown map');
  return definition.maps[mapId];
}
function templateFor(operation) {
  const collection = operation.kind === 'main' ? definition.mainOperations : definition.sideOperations;
  const template = collection.find(item => item.id === operation.templateId);
  if (!template) fail('unknown operation template');
  return template;
}
function freezeDeep(value) {
  Object.freeze(value);
  for (const child of Object.values(value)) if (child && typeof child === 'object' && !Object.isFrozen(child)) freezeDeep(child);
  return value;
}
freezeDeep(definition);

/** Pure campaign state only. This does not create any Enfusion entities. */
function createCampaign({mapId, factionId = 'US', campaignId = `${mapId}:default`, capabilities = ['infantry'], coalitionFactionIds = definition.coalitionFactionIds} = {}) {
  const map = mapDefinition(mapId);
  if (!has(definition.factions, factionId)) fail('unknown player faction');
  id(campaignId, 'campaign id');
  if (!Array.isArray(capabilities)) fail('capabilities must be an array');
  capabilities.forEach(value => id(value, 'capability'));
  if (!Array.isArray(coalitionFactionIds) || coalitionFactionIds.length === 0) fail('coalition factions must be a nonempty array');
  coalitionFactionIds.forEach(value => id(value, 'coalition faction'));
  return {
    schema: SCHEMA, version: VERSION, campaignId, mapId, factionId,
    revision: 0, phase: 'hold', supplies: definition.initialSupplies,
    awareness: definition.initialAwareness, capabilities: [...new Set(capabilities)],
    coalitionFactionIds: [...new Set(coalitionFactionIds)],
    player: {rank: 'SERGEANT', service: 'SOF'},
    squad: definition.squad.map(member => ({...copy(member), bindingStatus: 'pending-entity-spawn'})),
    towns: Object.fromEntries(map.towns.map(town => [town.id, {reputation: town.reputation}])),
    operations: Object.fromEntries(definition.mainOperations.map(operation => [operation.id, {
      id: operation.id, templateId: operation.id, kind: 'main', status: 'available', attempts: 0, townId: null
    }])),
    activeOperationId: null, nextSideOperation: 1, purchases: {}, events: {},
    worldBindingStatus: map.bindingStatus
  };
}

function validateState(state, {expectedMapId, expectedCampaignId} = {}) {
  if (!state || typeof state !== 'object' || Array.isArray(state)) fail('state must be an object');
  if (state.schema !== SCHEMA || state.version !== VERSION) fail('unsupported save schema/version');
  const map = mapDefinition(state.mapId);
  if (expectedMapId && state.mapId !== expectedMapId) fail('save belongs to another map');
  if (expectedCampaignId && state.campaignId !== expectedCampaignId) fail('save belongs to another campaign');
  id(state.campaignId, 'campaign id');
  if (!has(definition.factions, state.factionId)) fail('unknown player faction');
  integer(state.revision, 0, Number.MAX_SAFE_INTEGER, 'revision');
  integer(state.supplies, 0, MAX_SUPPLIES, 'supplies');
  integer(state.awareness, 0, 100, 'awareness');
  integer(state.nextSideOperation, 1, Number.MAX_SAFE_INTEGER, 'side operation counter');
  phaseIndex(state.phase);
  if (!Array.isArray(state.capabilities)) fail('invalid capabilities');
  state.capabilities.forEach(value => id(value, 'capability'));
  if (!Array.isArray(state.coalitionFactionIds) || state.coalitionFactionIds.length === 0) fail('invalid coalition factions');
  state.coalitionFactionIds.forEach(value => id(value, 'coalition faction'));
  if (state.player?.rank !== 'SERGEANT' || state.player?.service !== 'SOF') fail('invalid player profile');
  if (!Array.isArray(state.squad) || state.squad.length !== 9) fail('invalid initial squad roster');
  for (const [index, member] of state.squad.entries()) {
    if (member.slot !== definition.squad[index].slot || member.role !== definition.squad[index].role) fail('invalid squad slot');
  }
  for (const name of ['towns', 'operations', 'purchases', 'events']) {
    if (!state[name] || typeof state[name] !== 'object' || Array.isArray(state[name])) fail(`invalid ${name}`);
  }
  if (Object.keys(state.towns).length !== map.towns.length) fail('invalid town set for map');
  for (const town of map.towns) {
    if (!has(state.towns, town.id)) fail('missing town');
    integer(state.towns[town.id]?.reputation, -100, 100, 'town reputation');
  }
  let activeCount = 0;
  for (const [operationId, operation] of Object.entries(state.operations)) {
    id(operationId, 'operation id');
    if (operation.id !== operationId || !['main', 'side'].includes(operation.kind)) fail('invalid operation');
    const template = templateFor(operation);
    if (operation.kind === 'main' && operationId !== template.id) fail('invalid main operation id');
    if (operation.kind === 'side') {
      if (!/^side-[1-9][0-9]*$/.test(operationId)) fail('invalid side operation id');
      const sequence = Number(operationId.slice(5));
      integer(sequence, 1, Number.MAX_SAFE_INTEGER, 'side operation sequence');
      if (sequence >= state.nextSideOperation) fail('side operation counter would overwrite an existing operation');
    }
    if (!['available', 'active', 'completed', 'failed', 'abandoned'].includes(operation.status)) fail('invalid operation status');
    integer(operation.attempts, 0, Number.MAX_SAFE_INTEGER, 'attempt count');
    if (operation.townId !== null && !has(state.towns, operation.townId)) fail('operation town belongs to another map');
    if (operation.status === 'active') {
      activeCount++;
      if (state.activeOperationId !== operationId) fail('active operation mismatch');
      if (operation.kind === 'main' && template.phase !== state.phase) fail('active main operation is in another phase');
    }
    if (operation.kind === 'main' && ['active', 'completed'].includes(operation.status)) {
      for (const prerequisite of template.requires) {
        if (state.operations[prerequisite]?.status !== 'completed') fail('main operation lacks prerequisites');
      }
    }
  }
  if (activeCount > 1 || (activeCount === 0 && state.activeOperationId !== null)) fail('invalid active operation');
  for (const template of definition.mainOperations) {
    if (!has(state.operations, template.id) || state.operations[template.id].kind !== 'main') fail('missing main operation');
  }
  let derivedPhase = 'hold';
  for (const template of definition.mainOperations) {
    if (state.operations[template.id].status === 'completed' && template.nextPhase) derivedPhase = template.nextPhase;
  }
  if (state.phase !== derivedPhase) fail('phase does not match completed story milestones');
  for (const [orderId, purchase] of Object.entries(state.purchases)) {
    id(orderId, 'purchase id');
    if (purchase.id !== orderId || !['reserved', 'fulfilled', 'refunded'].includes(purchase.status)) fail('invalid purchase');
    integer(purchase.quantity, 1, 20, 'purchase quantity');
    integer(purchase.totalCost, 1, MAX_SUPPLIES, 'purchase cost');
    if (typeof purchase.prefab !== 'string' || !purchase.prefab) fail('missing purchase prefab');
  }
  for (const [eventId, fingerprint] of Object.entries(state.events)) {
    id(eventId, 'event id');
    if (typeof fingerprint !== 'string' || fingerprint.length > 2048) fail('invalid event fingerprint');
  }
  return state;
}

function changed(state) {
  validateState(state);
  const next = copy(state);
  next.revision = integer(state.revision + 1, 0, Number.MAX_SAFE_INTEGER, 'revision');
  return next;
}

function operationAvailability(state, operation) {
  const template = templateFor(operation);
  if (operation.status === 'completed') return 'completed';
  if (operation.status === 'active') return 'active';
  if (operation.kind === 'main') {
    if (template.phase !== state.phase) return 'phase-locked';
    if (template.requires.some(prerequisite => state.operations[prerequisite]?.status !== 'completed')) return 'prerequisite-locked';
  }
  if ((template.requiredCapabilities || []).some(capability => !state.capabilities.includes(capability))) return 'capability-missing';
  return 'available';
}

function listOperations(state) {
  validateState(state);
  return Object.values(state.operations).map(operation => ({
    ...copy(templateFor(operation)), ...copy(operation), availability: operationAvailability(state, operation)
  }));
}

function createSideOperation(state, templateId, {townId = null} = {}) {
  const next = changed(state);
  if (townId !== null && !has(state.towns, townId)) fail('unknown town');
  const template = definition.sideOperations.find(item => item.id === templateId);
  if (!template) fail('unknown side operation template');
  if (template.requiredCapabilities.some(capability => !state.capabilities.includes(capability))) fail('side operation requires unavailable capability');
  const operationId = `side-${next.nextSideOperation}`;
  next.nextSideOperation = integer(next.nextSideOperation + 1, 1, Number.MAX_SAFE_INTEGER, 'side operation counter');
  next.operations[operationId] = {id: operationId, templateId, kind: 'side', status: 'available', attempts: 0, townId};
  return {state: next, operationId};
}

function selectOperation(state, operationId, {townId} = {}) {
  const next = changed(state);
  if (!has(state.operations, operationId)) fail('unknown operation');
  if (state.activeOperationId) fail('another operation is active; abandon it before selecting another');
  if (operationAvailability(state, state.operations[operationId]) !== 'available') fail('operation is unavailable');
  if (townId !== undefined && townId !== null && !has(state.towns, townId)) fail('unknown town');
  const operation = next.operations[operationId];
  if (townId !== undefined) operation.townId = townId;
  operation.status = 'active';
  operation.attempts++;
  next.activeOperationId = operationId;
  return next;
}

function abandonOperation(state, operationId) {
  const next = changed(state);
  if (state.activeOperationId !== operationId) fail('operation is not active');
  next.operations[operationId].status = 'abandoned';
  next.activeOperationId = null;
  return next;
}

function eventAlreadyApplied(state, eventId, fingerprint) {
  id(eventId, 'event id');
  if (!has(state.events, eventId)) return false;
  if (state.events[eventId] !== fingerprint) fail('event id reused for different result');
  return true;
}

/** Invoke only from a trusted, server-confirmed objective evaluator, never an LLM or raw client message. */
function resolveOperation(state, operationId, {outcome, eventId} = {}) {
  validateState(state);
  if (!['success', 'failure'].includes(outcome)) fail('invalid operation outcome');
  const fingerprint = JSON.stringify(['operation', operationId, outcome]);
  if (eventAlreadyApplied(state, eventId, fingerprint)) return copy(state);
  if (!has(state.operations, operationId)) fail('unknown operation');
  if (state.activeOperationId !== operationId || state.operations[operationId].status !== 'active') fail('operation is not active');
  const next = changed(state);
  const operation = next.operations[operationId];
  const template = templateFor(operation);
  operation.status = outcome === 'success' ? 'completed' : 'failed';
  operation.resultEventId = eventId;
  next.activeOperationId = null;
  next.events[eventId] = fingerprint;
  if (outcome === 'success') {
    if (next.supplies + template.rewards.supplies > MAX_SUPPLIES) fail('supply balance overflow');
    next.supplies += template.rewards.supplies;
    next.awareness = clamp(next.awareness + template.rewards.awareness, 0, 100);
    if (operation.townId) {
      const town = next.towns[operation.townId];
      town.reputation = clamp(town.reputation + template.rewards.reputation, -100, 100);
    }
    if (template.nextPhase) next.phase = template.nextPhase;
  }
  return next;
}

function adjustReputation(state, townId, delta, {eventId} = {}) {
  validateState(state);
  if (!has(state.towns, townId)) fail('unknown town');
  integer(delta, -200, 200, 'reputation delta');
  const fingerprint = JSON.stringify(['reputation', townId, delta]);
  if (eventAlreadyApplied(state, eventId, fingerprint)) return copy(state);
  const next = changed(state);
  next.towns[townId].reputation = clamp(next.towns[townId].reputation + delta, -100, 100);
  next.events[eventId] = fingerprint;
  return next;
}

function adjustAwareness(state, delta, {eventId, source = 'server-observation'} = {}) {
  validateState(state);
  integer(delta, -100, 100, 'awareness delta');
  id(source, 'awareness source');
  const fingerprint = JSON.stringify(['awareness', delta, source]);
  if (eventAlreadyApplied(state, eventId, fingerprint)) return copy(state);
  const next = changed(state);
  next.awareness = clamp(next.awareness + delta, 0, 100);
  next.events[eventId] = fingerprint;
  return next;
}

/** Values are game balance rules; world adapter must still confirm observers, weapons and a valid target. */
function assessExposure(state, {townId = null, dwellSeconds = 0, visibleToCivilians = false} = {}) {
  validateState(state);
  integer(dwellSeconds, 0, 86400, 'dwell time');
  if (typeof visibleToCivilians !== 'boolean') fail('visibility must be boolean');
  if (townId !== null && !has(state.towns, townId)) fail('unknown town');
  const reputation = townId === null ? 0 : state.towns[townId].reputation;
  const hostility = Math.max(0, -reputation) / 100;
  const reportProbability = visibleToCivilians ? Math.min(0.8, hostility * (dwellSeconds / 900) * (0.25 + state.awareness / 100)) : 0;
  return {
    awareness: state.awareness,
    tier: state.awareness >= 80 ? 'critical' : state.awareness >= 55 ? 'high' : state.awareness >= 25 ? 'searching' : 'low',
    positionUncertaintyM: Math.round(1200 - 11 * state.awareness),
    civilianReportProbability: Number(reportProbability.toFixed(4)),
    bombardmentEligible: state.awareness >= 65 && state.capabilities.includes('enemy_artillery'),
    airStrikeEligible: state.awareness >= 75 && state.capabilities.includes('enemy_air_support'),
    cruiseStrikeEligible: state.awareness >= 90 && state.capabilities.includes('enemy_cruise_missiles')
  };
}

/** Registry is supplied by the server after actual installed-prefab discovery. No fabricated asset entries. */
function buildPurchaseCatalog(state, installedRegistry) {
  validateState(state);
  if (!Array.isArray(installedRegistry)) fail('installed registry must be an array');
  const seen = new Set();
  const catalog = [];
  for (const asset of installedRegistry) {
    if (!asset || asset.available !== true || asset.serverVerified !== true) continue;
    if (!state.coalitionFactionIds.includes(asset.factionId)) continue;
    id(asset.id, 'asset id');
    if (seen.has(asset.id)) fail('duplicate asset id');
    seen.add(asset.id);
    if (!has(definition.purchaseCategories, asset.category)) fail('unknown purchase category');
    if (typeof asset.prefab !== 'string' || !/^\{[A-Fa-f0-9]{16}\}.+\.et$/.test(asset.prefab)) fail('invalid verified prefab resource');
    if (typeof asset.title !== 'string' || !asset.title.trim()) fail('missing asset title');
    integer(asset.price, 1, 10_000_000, 'asset price');
    const minimumPhase = asset.minimumPhase || definition.purchaseCategories[asset.category].minimumPhase;
    const unlocked = phaseIndex(state.phase) >= phaseIndex(minimumPhase);
    catalog.push({
      id: asset.id, title: asset.title, factionId: asset.factionId, category: asset.category,
      prefab: asset.prefab, price: asset.price, minimumPhase, unlocked,
      affordable: state.supplies >= asset.price, bindingStatus: 'registry-verified; spawn-not-confirmed'
    });
  }
  return catalog.sort((a, b) => a.category.localeCompare(b.category) || a.title.localeCompare(b.title, 'ru'));
}

/** Reserves funds only. A game-server spawn receipt must fulfil or refund the reservation. */
function reservePurchase(state, installedRegistry, assetId, {orderId, quantity = 1} = {}) {
  validateState(state);
  id(orderId, 'purchase id');
  integer(quantity, 1, 20, 'purchase quantity');
  const asset = buildPurchaseCatalog(state, installedRegistry).find(entry => entry.id === assetId);
  if (!asset) fail('asset is not in the installed coalition catalog');
  if (has(state.purchases, orderId)) {
    const previous = state.purchases[orderId];
    if (previous.assetId !== assetId || previous.quantity !== quantity || previous.prefab !== asset.prefab) fail('purchase id reused for different order');
    return copy(state);
  }
  if (!asset.unlocked) fail('asset is locked until a later campaign phase');
  const totalCost = asset.price * quantity;
  if (!Number.isSafeInteger(totalCost) || totalCost > state.supplies) fail('insufficient supplies');
  const next = changed(state);
  next.supplies -= totalCost;
  next.purchases[orderId] = {
    id: orderId, assetId, prefab: asset.prefab, factionId: asset.factionId, category: asset.category,
    quantity, totalCost, status: 'reserved', spawnReceipt: null
  };
  return next;
}

function settlePurchase(state, orderId, {success, receiptId} = {}) {
  validateState(state);
  id(receiptId, 'receipt id');
  if (typeof success !== 'boolean') fail('purchase success must be boolean');
  if (!has(state.purchases, orderId)) fail('unknown purchase');
  const fingerprint = JSON.stringify(['purchase', orderId, success]);
  if (eventAlreadyApplied(state, receiptId, fingerprint)) return copy(state);
  if (state.purchases[orderId].status !== 'reserved') fail('purchase already settled');
  const next = changed(state);
  const purchase = next.purchases[orderId];
  purchase.status = success ? 'fulfilled' : 'refunded';
  purchase.spawnReceipt = receiptId;
  if (!success) {
    if (next.supplies + purchase.totalCost > MAX_SUPPLIES) fail('supply refund overflow');
    next.supplies += purchase.totalCost;
  }
  next.events[receiptId] = fingerprint;
  return next;
}

function serializeCampaign(state) {
  validateState(state);
  return `${JSON.stringify(state, null, 2)}\n`;
}

function restoreCampaign(text, expected = {}) {
  if (typeof text !== 'string' || Buffer.byteLength(text, 'utf8') > 8_000_000) fail('invalid save payload');
  let state;
  try { state = JSON.parse(text); } catch { fail('malformed save JSON'); }
  validateState(state, expected);
  return copy(state);
}

module.exports = {
  definition, SCHEMA, VERSION, createCampaign, validateState, listOperations,
  createSideOperation, selectOperation, abandonOperation, resolveOperation,
  adjustReputation, adjustAwareness, assessExposure, buildPurchaseCatalog,
  reservePurchase, settlePurchase, serializeCampaign, restoreCampaign
};
