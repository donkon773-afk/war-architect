'use strict';

const fs = require('node:fs/promises');
const path = require('node:path');
const { createHash, randomUUID } = require('node:crypto');
const { ProtocolError } = require('./protocol');

const DEFAULT_WORLD_STORAGE = path.resolve(__dirname, '../runtime/world-saves');
const WORLD_BODY_BYTES = 1024 * 1024;
const MAX_SAVE_BYTES = 2 * 1024 * 1024;
const MAX_REVISION = 2147483647;
const LEDGER_SIZE = 128;
const ID = /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/;
const MAPS = new Set(['everon', 'arland', 'kolguyev', 'takistan']);
const KINDS = new Set(['squad', 'purchase', 'building', 'camp', 'enemy', 'captive', 'civilian']);
const ORDERS = new Set(['NONE', 'MOVE', 'FOLLOW', 'HOLD']);
const OBJECTIVES = new Set(['', 'recon', 'clear', 'defend', 'rescue']);
const SNAPSHOT_FIELDS = ['schemaVersion', 'playerPosition', 'playerAngles', 'playerHealth', 'entities', 'operationId', 'operationKind', 'operationPosition', 'operationSeconds', 'holdSeconds', 'rescueFollowing', 'basePosition', 'worldTime', 'buildSerial', 'towns', 'airNextSeconds', 'campaignRevision', 'stocks', 'operationResult', 'playerEquipment', 'playerPrefab'];
const ENTITY_FIELDS = ['id', 'prefab', 'kind', 'name', 'position', 'angles', 'health', 'alive', 'teamId', 'orderAction', 'orderPosition', 'reservationId', 'equipment'];
const EQUIPMENT_FIELDS = ['captured', 'items', 'weapons', 'fuelCaptured', 'tanks', 'activeWeaponId', 'customArmamentsCaptured', 'customArmaments'];
const MAX_EQUIPMENT_ITEMS = 4096;

function invalid(code, message, status = 400) { throw new ProtocolError(message, status, code); }
function object(value, fields, label) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some(key => !fields.includes(key))) invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
  return value;
}
function text(value, label, max = 80, optional = false) {
  if (optional && value === undefined) return '';
  if (typeof value !== 'string' || value.length > max || /[\u0000-\u001f\u007f]/u.test(value) || (!optional && !value.trim())) invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
  return value.trim();
}
function identifier(value, label, optional = false) {
  const result = text(value, label, 80, optional);
  if (optional && result === '') return '';
  if (!ID.test(result)) invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
  return result;
}
function number(value, label, min, max, defaultValue) {
  if (value === undefined && defaultValue !== undefined) return defaultValue;
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
  return value;
}
function integer(value, label, min, max, defaultValue) {
  const result = number(value, label, min, max, defaultValue);
  if (!Number.isSafeInteger(result)) invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
  return result;
}
function boolean(value, label, defaultValue = false) {
  if (value === undefined) return defaultValue;
  if (value === true || value === 1) return true;
  if (value === false || value === 0) return false;
  invalid('INVALID_WORLD_REQUEST', `Invalid ${label}`);
}
function vector(value, label, angle = false, optional = false) {
  if (value === undefined && optional) return [0, 0, 0];
  if (!Array.isArray(value) || value.length !== 3) invalid('INVALID_WORLD_REQUEST', `${label} needs exactly three numbers`);
  return value.map(item => number(item, label, angle ? -3600 : -1000000, angle ? 3600 : 1000000));
}
function resource(value, label) {
  const result = text(value, label, 384);
  if (!/^\{[A-Fa-f0-9]{16}\}[A-Za-z0-9_ .\-/]+\.et$/.test(result) || result.includes('..') || result.includes('//')) invalid('INVALID_WORLD_PREFAB', `Expected an exact GUID prefab for ${label}`);
  return result;
}
function array(value, label, max, convert) {
  if (value === undefined) return [];
  if (!Array.isArray(value) || value.length > max) invalid('WORLD_ARRAY_LIMIT', `Invalid ${label} or too many entries`);
  return value.map(convert);
}
function unique(value, field, label) {
  if (new Set(value.map(item => item[field])).size !== value.length) invalid('DUPLICATE_WORLD_ID', `Duplicate ${label}`);
}

function emptyEquipment() {
  return { captured: false, items: [], weapons: [], fuelCaptured: false, tanks: [], activeWeaponId: '', customArmamentsCaptured: false, customArmaments: [] };
}

function validateEquipment(raw, budget) {
  if (raw === undefined) return emptyEquipment();
  object(raw, EQUIPMENT_FIELDS, 'equipment');
  const captured = boolean(raw.captured, 'equipment captured');
  const fuelCaptured = boolean(raw.fuelCaptured, 'fuel captured');
  const customArmamentsCaptured = boolean(raw.customArmamentsCaptured, 'custom armaments captured');
  const activeWeaponId = identifier(raw.activeWeaponId, 'active weapon id', true);
  const items = array(raw.items, 'equipment items', 256, item => {
    object(item, ['id', 'parentId', 'storageIndex', 'slotId', 'prefab', 'ammoCount'], 'equipment item');
    return {
      id: identifier(item.id, 'equipment item id'), parentId: identifier(item.parentId, 'equipment parent id'),
      storageIndex: integer(item.storageIndex, 'storage index', 0, 255), slotId: integer(item.slotId, 'slot id', -1, 65535),
      prefab: resource(item.prefab, 'equipment prefab'), ammoCount: integer(item.ammoCount, 'magazine ammo count', -1, 1000000)
    };
  });
  budget.items += items.length;
  if (budget.items > MAX_EQUIPMENT_ITEMS) invalid('WORLD_ARRAY_LIMIT', 'Too many equipment items in world snapshot');
  unique(items, 'id', 'equipment item id');
  // Native restoration inserts parents before children. Enforcing the same ordering
  // also rejects cycles, self-parenting and references outside this saved owner.
  const depths = new Map([['ROOT', 0]]);
  const occupiedSlots = new Set();
  for (const item of items) {
    if (item.id === 'ROOT' || !depths.has(item.parentId)) invalid('INVALID_EQUIPMENT_HIERARCHY', 'Equipment requires a known preceding parent');
    const depth = depths.get(item.parentId) + 1;
    if (depth > 16) invalid('INVALID_EQUIPMENT_HIERARCHY', 'Equipment nesting exceeds 16 levels');
    depths.set(item.id, depth);
    if (item.slotId >= 0) {
      const slot = JSON.stringify([item.parentId, item.storageIndex, item.slotId]);
      if (occupiedSlots.has(slot)) invalid('INVALID_EQUIPMENT_HIERARCHY', 'Two equipment items occupy the same slot');
      occupiedSlots.add(slot);
    }
  }
  if (activeWeaponId && (activeWeaponId === 'ROOT' || !depths.has(activeWeaponId))) invalid('INVALID_EQUIPMENT_OWNER', 'Active weapon is absent from saved inventory');
  const weapons = array(raw.weapons, 'equipment weapons', 64, weapon => {
    object(weapon, ['ownerId', 'prefab', 'ordinal', 'muzzles'], 'saved weapon');
    const ownerId = identifier(weapon.ownerId, 'weapon owner id');
    if (!depths.has(ownerId)) invalid('INVALID_EQUIPMENT_OWNER', 'Weapon owner is absent from saved inventory');
    const muzzles = array(weapon.muzzles, 'weapon muzzles', 32, muzzle => {
      object(muzzle, ['index', 'ammoCount', 'magazinePrefab', 'chambered', 'fireMode', 'barrelProjectiles', 'currentBarrel'], 'weapon muzzle');
      const magazinePrefab = text(muzzle.magazinePrefab, 'magazine prefab', 384, true);
      const chambered = array(muzzle.chambered, 'chambers', 128, chamber => boolean(chamber, 'chamber state'));
      const barrelProjectiles = array(muzzle.barrelProjectiles, 'barrel projectiles', 128, prefab => prefab === '' ? '' : resource(prefab, 'barrel projectile'));
      const currentBarrel = integer(muzzle.currentBarrel, 'current barrel', -1, 127, -1);
      if (barrelProjectiles.length ? chambered.length !== barrelProjectiles.length || currentBarrel >= barrelProjectiles.length : currentBarrel !== -1) {
        invalid('INVALID_EQUIPMENT_BARRELS', 'Explicit barrel projectiles need matching chambers and a valid current barrel');
      }
      return {
        index: integer(muzzle.index, 'muzzle index', 0, 31), ammoCount: integer(muzzle.ammoCount, 'muzzle ammo count', 0, 1000000),
        magazinePrefab: magazinePrefab ? resource(magazinePrefab, 'magazine prefab') : '',
        chambered, fireMode: integer(muzzle.fireMode, 'fire mode', 0, 255), barrelProjectiles, currentBarrel
      };
    });
    unique(muzzles, 'index', 'muzzle index');
    return { ownerId, prefab: resource(weapon.prefab, 'weapon prefab'), ordinal: integer(weapon.ordinal, 'weapon ordinal', 0, 255), muzzles };
  });
  const weaponKeys = weapons.map(weapon => JSON.stringify([weapon.ownerId, weapon.prefab, weapon.ordinal]));
  if (new Set(weaponKeys).size !== weaponKeys.length) invalid('DUPLICATE_WORLD_ID', 'Duplicate saved weapon');
  const customArmaments = array(raw.customArmaments, 'custom armaments', 64, armament => {
    object(armament, ['type', 'ownerId', 'prefab', 'ordinal', 'projectiles'], 'custom armament');
    const type = text(armament.type, 'custom armament type', 40);
    if (!['WCS_PROJECTILE_QUEUE', 'WCS_DISPENSER'].includes(type)) invalid('INVALID_EQUIPMENT_ARMAMENT', 'Unsupported custom armament type');
    const ownerId = identifier(armament.ownerId, 'custom armament owner id');
    if (!depths.has(ownerId)) invalid('INVALID_EQUIPMENT_OWNER', 'Custom armament owner is absent from saved inventory');
    const projectiles = array(armament.projectiles, 'custom projectile slots', 128, prefab => prefab === '' ? '' : resource(prefab, 'custom projectile'));
    // Dispensers have a fixed projectile and a remaining charge count, not
    // independently occupied slots. An explicit record with [] means empty.
    if (type === 'WCS_DISPENSER' && (projectiles.some(prefab => !prefab) || new Set(projectiles).size > 1)) {
      invalid('INVALID_EQUIPMENT_ARMAMENT', 'Dispenser charges require one identical nonempty projectile prefab');
    }
    return {
      type, ownerId, prefab: resource(armament.prefab, 'custom armament prefab'), ordinal: integer(armament.ordinal, 'custom armament ordinal', 0, 255),
      projectiles
    };
  });
  const armamentKeys = customArmaments.map(armament => JSON.stringify([armament.type, armament.ownerId, armament.prefab, armament.ordinal]));
  if (new Set(armamentKeys).size !== armamentKeys.length) invalid('DUPLICATE_WORLD_ID', 'Duplicate saved custom armament');
  const tanks = array(raw.tanks, 'fuel tanks', 32, tank => {
    object(tank, ['ownerId', 'managerIndex', 'index', 'tankId', 'litres'], 'fuel tank');
    const ownerId = identifier(tank.ownerId, 'fuel tank owner id', true);
    if (ownerId && !depths.has(ownerId)) invalid('INVALID_EQUIPMENT_OWNER', 'Fuel tank owner is absent from saved inventory');
    return {
      managerIndex: integer(tank.managerIndex, 'fuel manager index', 0, 255), index: integer(tank.index, 'tank index', 0, 31),
      tankId: integer(tank.tankId, 'tank id', -1, 65535), litres: number(tank.litres, 'fuel litres', 0, 1000000), ownerId
    };
  });
  const tankSlots = new Set();
  const tankIds = new Set();
  for (const tank of tanks) {
    const slot = JSON.stringify([tank.ownerId, tank.managerIndex, tank.index]);
    const id = JSON.stringify([tank.ownerId, tank.managerIndex, tank.tankId]);
    if (tankSlots.has(slot) || (tank.tankId >= 0 && tankIds.has(id))) invalid('DUPLICATE_WORLD_ID', 'Duplicate fuel tank');
    tankSlots.add(slot);
    if (tank.tankId >= 0) tankIds.add(id);
  }
  if ((!captured && (items.length || weapons.length || activeWeaponId || fuelCaptured || tanks.length || customArmamentsCaptured || customArmaments.length)) || (!fuelCaptured && tanks.length) || (!customArmamentsCaptured && customArmaments.length)) {
    invalid('INVALID_EQUIPMENT_CAPTURE', 'Uncaptured equipment or fuel cannot contain saved state');
  }
  return { captured, items, weapons, fuelCaptured, tanks, activeWeaponId, customArmamentsCaptured, customArmaments };
}

function emptySnapshot() {
  return {
    schemaVersion: 1, playerPosition: [0, 0, 0], playerAngles: [0, 0, 0], playerHealth: 1,
    entities: [], operationId: '', operationKind: '', operationResult: '', operationPosition: [0, 0, 0], operationSeconds: 0,
    holdSeconds: 0, rescueFollowing: false, basePosition: [0, 0, 0], worldTime: 0, buildSerial: 0,
    towns: [], airNextSeconds: 0, campaignRevision: 0, stocks: [], playerEquipment: emptyEquipment(), playerPrefab: ''
  };
}

function validateSnapshot(raw) {
  object(raw, SNAPSHOT_FIELDS, 'world snapshot');
  if (raw.schemaVersion !== 1) invalid('WORLD_SCHEMA_VERSION', 'Unsupported world snapshot schema');
  const equipmentBudget = { items: 0 };
  const playerEquipment = validateEquipment(raw.playerEquipment, equipmentBudget);
  const entities = array(raw.entities, 'entities', 512, entry => {
    object(entry, ENTITY_FIELDS, 'entity');
    const kind = text(entry.kind, 'entity kind', 16);
    if (!KINDS.has(kind)) invalid('INVALID_WORLD_KIND', 'Unknown world entity kind');
    const orderAction = text(entry.orderAction, 'order action', 12, true) || 'NONE';
    if (!ORDERS.has(orderAction)) invalid('INVALID_WORLD_ORDER', 'Unknown saved order');
    return {
      id: identifier(entry.id, 'entity id'), prefab: resource(entry.prefab, 'entity prefab'), kind,
      name: text(entry.name, 'entity name', 120, true), position: vector(entry.position, 'entity position'),
      angles: vector(entry.angles, 'entity angles', true), health: number(entry.health, 'entity health', 0, 1),
      alive: boolean(entry.alive, 'entity alive'), teamId: integer(entry.teamId, 'team id', -1, 65535, 0),
      orderAction, orderPosition: vector(entry.orderPosition, 'order position', false, true),
      reservationId: identifier(entry.reservationId, 'reservation id', true), equipment: validateEquipment(entry.equipment, equipmentBudget)
    };
  });
  unique(entities, 'id', 'entity id');
  const towns = array(raw.towns, 'towns', 256, town => {
    object(town, ['id', 'reputation', 'reportedCooldown'], 'town');
    return { id: identifier(town.id, 'town id'), reputation: number(town.reputation, 'reputation', -100, 100), reportedCooldown: number(town.reportedCooldown, 'reported cooldown', 0, 100000000, 0) };
  });
  unique(towns, 'id', 'town id');
  const entityIds = new Set(entities.map(entity => entity.id));
  const stocks = array(raw.stocks, 'stocks', 1024, stock => {
    object(stock, ['entityId', 'itemPrefab', 'quantity'], 'stock');
    const entityId = identifier(stock.entityId, 'stock entity id');
    if (entityId !== 'PLAYER' && !entityIds.has(entityId)) invalid('UNKNOWN_STOCK_OWNER', 'Stock owner is absent from snapshot');
    return { entityId, itemPrefab: resource(stock.itemPrefab, 'stock prefab'), quantity: integer(stock.quantity, 'stock quantity', 0, 1000000) };
  });
  if (new Set(stocks.map(stock => JSON.stringify([stock.entityId, stock.itemPrefab]))).size !== stocks.length) invalid('DUPLICATE_WORLD_ID', 'Duplicate stock owner/prefab');
  const operationKind = text(raw.operationKind, 'operation kind', 16, true);
  if (!OBJECTIVES.has(operationKind)) invalid('INVALID_WORLD_OBJECTIVE', 'Unsupported saved objective mechanic');
  const operationResult = text(raw.operationResult, 'operation result', 16, true);
  if (!['', 'COMPLETED', 'FAILED'].includes(operationResult)) invalid('INVALID_WORLD_OBJECTIVE', 'Unsupported saved objective result');
  if (operationResult && !raw.operationId) invalid('INVALID_WORLD_OBJECTIVE', 'Saved objective result needs its operation id');
  return {
    schemaVersion: 1, playerPosition: vector(raw.playerPosition, 'player position'), playerAngles: vector(raw.playerAngles, 'player angles', true),
    playerHealth: number(raw.playerHealth, 'player health', 0, 1), entities,
    operationId: identifier(raw.operationId, 'operation id', true), operationKind, operationResult,
    operationPosition: vector(raw.operationPosition, 'operation position', false, true),
    operationSeconds: number(raw.operationSeconds, 'operation seconds', 0, 100000000, 0),
    holdSeconds: number(raw.holdSeconds, 'hold seconds', 0, 100000000, 0), rescueFollowing: boolean(raw.rescueFollowing, 'rescue following'),
    basePosition: vector(raw.basePosition, 'base position', false, true), worldTime: number(raw.worldTime, 'world time', 0, 1000000000000, 0),
    buildSerial: integer(raw.buildSerial, 'build serial', 0, MAX_REVISION, 0), towns,
    airNextSeconds: number(raw.airNextSeconds, 'air next seconds', 0, 100000000, 0),
    campaignRevision: integer(raw.campaignRevision, 'campaign revision', 0, MAX_REVISION, 0), stocks, playerEquipment,
    // Optional since 0.4.2: saves written earlier keep the legacy sergeant body.
    playerPrefab: raw.playerPrefab === undefined || raw.playerPrefab === '' ? '' : resource(raw.playerPrefab, 'player prefab')
  };
}

function validateWorldRequest(raw) {
  object(raw, ['requestId', 'sessionId', 'mapId', 'action', 'expectedRevision', 'snapshot'], 'world request');
  const action = text(raw.action, 'world action', 8);
  if (!['LOAD', 'SAVE'].includes(action)) invalid('INVALID_WORLD_ACTION', 'Expected LOAD or SAVE');
  const mapId = text(raw.mapId, 'map id');
  if (!MAPS.has(mapId)) invalid('INVALID_MAP', 'Unknown world map');
  if (raw.snapshot !== undefined) object(raw.snapshot, SNAPSHOT_FIELDS, 'world snapshot');
  return {
    requestId: identifier(raw.requestId, 'request id'), sessionId: identifier(raw.sessionId, 'session id'), mapId, action,
    expectedRevision: integer(raw.expectedRevision, 'expected revision', 0, MAX_REVISION, action === 'LOAD' ? 0 : undefined),
    snapshot: action === 'SAVE' ? validateSnapshot(raw.snapshot) : emptySnapshot()
  };
}

function worldReply(requestId, { worldExists = false, revision = 0, snapshot = emptySnapshot(), code = '' } = {}) {
  return { requestId, ok: code === '', errorCode: code, message: code ? 'Снимок мира не сохранён или не загружен.' : '', worldExists, revision, snapshot };
}
function worldErrorReply(requestId = '', code = 'INTERNAL_ERROR') { return worldReply(requestId, { code }); }

function legacyEquipmentRequest(request) {
  // A pre-equipment request ledger hashed the same DTO without these optional
  // fields. Preserve its retry identity only when no equipment was captured.
  if (request.snapshot.playerEquipment.captured || request.snapshot.entities.some(entity => entity.equipment.captured)) return null;
  const { playerEquipment, ...snapshot } = request.snapshot;
  snapshot.entities = snapshot.entities.map(({ equipment, ...entity }) => entity);
  return { ...request, snapshot };
}

function legacyBarrelRequest(request) {
  // Version 0.3 knew equipment but not per-barrel projectile identities. Only
  // absent/default new data can share that older request's identity.
  const owners = [request.snapshot.playerEquipment, ...request.snapshot.entities.map(entity => entity.equipment)];
  if (owners.some(owner => owner.weapons.some(weapon => weapon.muzzles.some(muzzle => muzzle.barrelProjectiles.length || muzzle.currentBarrel !== -1)))) return null;
  const strip = equipment => ({ ...equipment, weapons: equipment.weapons.map(weapon => ({
    ...weapon, muzzles: weapon.muzzles.map(({ barrelProjectiles, currentBarrel, ...muzzle }) => muzzle)
  })) });
  return { ...request, snapshot: { ...request.snapshot, playerEquipment: strip(request.snapshot.playerEquipment),
    entities: request.snapshot.entities.map(entity => ({ ...entity, equipment: strip(entity.equipment) })) } };
}

function legacyCustomArmamentsRequest(request) {
  const owners = [request.snapshot.playerEquipment, ...request.snapshot.entities.map(entity => entity.equipment)];
  if (owners.some(owner => owner.customArmamentsCaptured || owner.customArmaments.length)) return null;
  const strip = ({ customArmamentsCaptured, customArmaments, ...equipment }) => equipment;
  return { ...request, snapshot: { ...request.snapshot, playerEquipment: strip(request.snapshot.playerEquipment),
    entities: request.snapshot.entities.map(entity => ({ ...entity, equipment: strip(entity.equipment) })) } };
}

function legacyFuelOwnerRequest(request) {
  const owners = [request.snapshot.playerEquipment, ...request.snapshot.entities.map(entity => entity.equipment)];
  if (owners.some(owner => owner.tanks.some(tank => tank.ownerId))) return null;
  const strip = equipment => ({ ...equipment, tanks: equipment.tanks.map(({ ownerId, ...tank }) => tank) });
  return { ...request, snapshot: { ...request.snapshot, playerEquipment: strip(request.snapshot.playerEquipment),
    entities: request.snapshot.entities.map(entity => ({ ...entity, equipment: strip(entity.equipment) })) } };
}

function legacyRequests(request) {
  // Walk the actual format history backwards. Each step refuses to erase real
  // state; once a newer feature is present, older formats cannot be equivalent.
  const candidates = [];
  let candidate = request;
  for (const migrate of [legacyFuelOwnerRequest, legacyCustomArmamentsRequest, legacyBarrelRequest, legacyEquipmentRequest]) {
    candidate = migrate(candidate);
    if (!candidate) break;
    candidates.push(candidate);
  }
  return candidates;
}

function createWorldService({ storageDir = DEFAULT_WORLD_STORAGE, maxQueued = 16 } = {}) {
  if (typeof storageDir !== 'string' || !storageDir || !Number.isSafeInteger(maxQueued) || maxQueued < 1 || maxQueued > 128) throw new TypeError('Invalid world service configuration');
  const root = path.resolve(storageDir);
  const queues = new Map();
  let queued = 0;
  const hash = value => createHash('sha256').update(value).digest('hex');
  const filePath = key => path.join(root, `${key}.json`);

  async function load(key, request) {
    let body;
    try {
      const file = filePath(key);
      if ((await fs.stat(file)).size > MAX_SAVE_BYTES) invalid('WORLD_SAVE_INVALID', 'World save exceeds the supported size', 500);
      body = await fs.readFile(file, 'utf8');
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
      // Do not silently initialize over a lost primary if a recovery copy exists.
      try { await fs.stat(`${filePath(key)}.bak`); }
      catch (backupError) { if (backupError.code === 'ENOENT') return null; throw backupError; }
      invalid('WORLD_PRIMARY_MISSING', 'World primary is missing but a backup exists; preserve it for recovery', 500);
    }
    try {
      const record = JSON.parse(body);
      object(record, ['schema', 'version', 'mapId', 'sessionId', 'revision', 'snapshot', 'requests'], 'saved world envelope');
      if (record.schema !== 'reforger-world-service' || record.version !== 1 || record.mapId !== request.mapId || record.sessionId !== request.sessionId) throw new Error('Wrong save identity');
      integer(record.revision, 'saved revision', 1, MAX_REVISION);
      record.snapshot = validateSnapshot(record.snapshot);
      if (!Array.isArray(record.requests) || record.requests.length > LEDGER_SIZE) throw new Error('Invalid saved request ledger');
      const requestIds = new Set();
      for (const item of record.requests) {
        object(item, ['id', 'hash', 'revision'], 'saved request');
        identifier(item.id, 'saved request id');
        if (!/^[a-f0-9]{64}$/.test(item.hash) || requestIds.has(item.id)) throw new Error('Invalid saved request fingerprint');
        integer(item.revision, 'request revision', 1, record.revision);
        requestIds.add(item.id);
      }
      return { record, body };
    } catch { invalid('WORLD_SAVE_INVALID', 'World save is invalid; the primary and backup were not changed', 500); }
  }

  async function atomicWrite(destination, body) {
    const temporary = `${destination}.${randomUUID()}.tmp`;
    let handle;
    try {
      handle = await fs.open(temporary, 'wx', 0o600);
      await handle.writeFile(body, 'utf8');
      await handle.sync();
      await handle.close(); handle = null;
      await fs.rename(temporary, destination);
    } finally {
      await handle?.close().catch(() => {});
      await fs.unlink(temporary).catch(error => { if (error.code !== 'ENOENT') throw error; });
    }
  }

  async function execute(key, request) {
    const loaded = await load(key, request);
    if (request.action === 'LOAD') return worldReply(request.requestId, loaded ? { worldExists: true, revision: loaded.record.revision, snapshot: loaded.record.snapshot } : {});
    const fingerprint = hash(JSON.stringify(request));
    const prior = loaded?.record.requests.find(item => item.id === request.requestId);
    if (prior) {
      if (prior.hash !== fingerprint) {
        const legacy = legacyRequests(request);
        if (!legacy.some(candidate => prior.hash === hash(JSON.stringify(candidate)))) invalid('REQUEST_ID_CONFLICT', 'World request id was already used with different data', 409);
      }
      return worldReply(request.requestId, { worldExists: true, revision: prior.revision });
    }
    const currentRevision = loaded?.record.revision || 0;
    if (request.expectedRevision !== currentRevision) invalid('WORLD_REVISION_CONFLICT', 'World changed since the supplied revision; load before saving', 409);
    if (currentRevision >= MAX_REVISION) invalid('WORLD_REVISION_LIMIT', 'World revision limit reached', 409);
    const revision = currentRevision + 1;
    const requests = [...(loaded?.record.requests || []), { id: request.requestId, hash: fingerprint, revision }].slice(-LEDGER_SIZE);
    const record = { schema: 'reforger-world-service', version: 1, mapId: request.mapId, sessionId: request.sessionId, revision, snapshot: request.snapshot, requests };
    const body = `${JSON.stringify(record)}\n`;
    if (Buffer.byteLength(body) > MAX_SAVE_BYTES) invalid('WORLD_SAVE_LIMIT', 'World save exceeds the supported size', 413);
    await fs.mkdir(root, { recursive: true });
    // Validate primary before touching either file; then preserve exactly the previous good snapshot.
    if (loaded) await atomicWrite(`${filePath(key)}.bak`, loaded.body);
    await atomicWrite(filePath(key), body);
    return worldReply(request.requestId, { worldExists: true, revision });
  }

  async function handle(raw) {
    const request = validateWorldRequest(raw);
    if (queued >= maxQueued) invalid('WORLD_BUSY', 'World persistence queue is full', 429);
    const key = hash(JSON.stringify([request.mapId, request.sessionId]));
    queued++;
    const task = (queues.get(key) || Promise.resolve()).catch(() => {}).then(() => execute(key, request));
    queues.set(key, task);
    try { return await task; }
    finally { queued--; if (queues.get(key) === task) queues.delete(key); }
  }

  return { handle, storageDir: root };
}

module.exports = { createWorldService, validateWorldRequest, validateSnapshot, emptySnapshot, emptyEquipment, worldErrorReply, DEFAULT_WORLD_STORAGE, WORLD_BODY_BYTES };
