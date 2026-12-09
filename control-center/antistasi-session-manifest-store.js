'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');

const defaultDir = path.join(__dirname, 'data', 'antistasi', 'session-manifests');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const sha256 = /^[a-f0-9]{64}$/i;
const roles = ['server', 'client', 'headlessClient'];

function fail(message) { throw Error(message); }
function textOrNull(value, field, max) {
  if (value === null) return null;
  if (typeof value !== 'string' || value.length > max || /[\u0000-\u001f]/.test(value)) fail(`${field}: ожидается строка или null.`);
  const result = value.trim();
  return result || null;
}
function fingerprint(value, field) {
  if (value === null) return null;
  if (typeof value !== 'string' || !sha256.test(value)) fail(`${field}: ожидается SHA-256 или null.`);
  return value.toLowerCase();
}
function timestamp(value, field, nullable = false) {
  if (nullable && value === null) return null;
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/.test(value) || !Number.isFinite(Date.parse(value))) fail(`${field}: ожидается UTC timestamp ISO 8601${nullable ? ' или null' : ''}.`);
  const canonical = new Date(value).toISOString();
  if ((value.includes('.') && canonical !== value) || (!value.includes('.') && canonical.replace('.000Z', 'Z') !== value)) fail(`${field}: дата некорректна.`);
  return canonical;
}
function revisionRef(value, field) {
  if (value === null) return null;
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some(k => !['id', 'revision'].includes(k))) fail(`${field}: некорректная ссылка.`);
  if (typeof value.id !== 'string' || !uuid.test(value.id) || !Number.isInteger(value.revision) || value.revision < 1) fail(`${field}: нужны UUID и положительная ревизия.`);
  return { id: value.id.toLowerCase(), revision: value.revision };
}
function validate(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) || input.version !== 1) fail('Неподдерживаемая версия манифеста Antistasi.');
  const allowed = ['version', 'id', 'revision', 'createdAt', 'updatedAt', 'readiness', 'readinessBasis', 'source', 'extender', 'references', 'modProfile', 'roles'];
  if (Object.keys(input).some(k => !allowed.includes(k))) fail('Манифест содержит неизвестные поля.');
  if (typeof input.id !== 'string' || !uuid.test(input.id)) fail('Манифест: некорректный UUID.');
  if (!Number.isInteger(input.revision) || input.revision < 0) fail('Манифест: некорректная ревизия.');
  const requireObject = (value, name, keys) => {
    if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some(k => !keys.includes(k)) || keys.some(k => !Object.hasOwn(value, k))) fail(`${name}: отсутствуют обязательные поля или есть неизвестные.`);
  };
  requireObject(input.source, 'Источник A3U', ['workshopId', 'version', 'sourceCompatibilityRef', 'installedFingerprint']);
  if (input.source.workshopId !== '3020755032') fail('Источник должен ссылаться на Antistasi Ultimate Workshop 3020755032.');
  requireObject(input.extender, 'Extender', ['buildId', 'version', 'sha256']);
  requireObject(input.references, 'Ссылки', ['mapPlan', 'missionDraft', 'airDefenseDraft']);
  requireObject(input.modProfile, 'Профиль модов', ['id', 'label', 'fingerprint', 'entries']);
  if (!Array.isArray(input.modProfile.entries) || input.modProfile.entries.length > 512) fail('Mod profile entries: допустимо 0–512 записей.');
  requireObject(input.roles, 'Роли процесса', roles);
  const normalized = {
    version: 1, id: input.id.toLowerCase(), revision: input.revision,
    createdAt: timestamp(input.createdAt, 'createdAt'), updatedAt: timestamp(input.updatedAt, 'updatedAt'),
    readiness: input.readiness, readinessBasis: input.readinessBasis,
    source: {
      workshopId: '3020755032',
      version: textOrNull(input.source.version, 'A3U version', 80),
      sourceCompatibilityRef: textOrNull(input.source.sourceCompatibilityRef, 'Source compatibility ref', 240),
      installedFingerprint: fingerprint(input.source.installedFingerprint, 'Installed AU fingerprint')
    },
    extender: {
      buildId: textOrNull(input.extender.buildId, 'Extender buildId', 120),
      version: textOrNull(input.extender.version, 'Extender version', 80),
      sha256: fingerprint(input.extender.sha256, 'Extender SHA-256')
    },
    references: {
      mapPlan: revisionRef(input.references.mapPlan, 'Map plan'),
      missionDraft: revisionRef(input.references.missionDraft, 'Mission draft'),
      airDefenseDraft: revisionRef(input.references.airDefenseDraft, 'Air-defense draft')
    },
    modProfile: {
      id: textOrNull(input.modProfile.id, 'Mod profile ID', 120),
      label: textOrNull(input.modProfile.label, 'Mod profile label', 160),
      fingerprint: fingerprint(input.modProfile.fingerprint, 'Mod profile fingerprint'),
      entries: input.modProfile.entries.map((entry, index) => {
        requireObject(entry, `Mod profile entry ${index + 1}`, ['workshopId', 'name', 'version', 'sha256']);
        const workshopId = entry.workshopId === null ? null : textOrNull(entry.workshopId, `Mod profile entry ${index + 1} Workshop ID`, 20);
        if (workshopId !== null && !/^\d+$/.test(workshopId)) fail(`Mod profile entry ${index + 1}: Workshop ID должен содержать только цифры или быть null.`);
        return {
          workshopId,
          name: textOrNull(entry.name, `Mod profile entry ${index + 1} name`, 160),
          version: textOrNull(entry.version, `Mod profile entry ${index + 1} version`, 80),
          sha256: fingerprint(entry.sha256, `Mod profile entry ${index + 1} SHA-256`)
        };
      })
    },
    roles: {}
  };
  if (!['unknown', 'incomplete', 'metadata-complete'].includes(input.readiness) || input.readinessBasis !== 'metadata-only') fail('Readiness должен быть unknown, incomplete или metadata-complete с базой metadata-only.');
  for (const role of roles) {
    const value = input.roles[role];
    requireObject(value, `Роль ${role}`, ['pid', 'executablePath', 'startedAt', 'logPath', 'observedAt']);
    if (value.pid !== null && (!Number.isSafeInteger(value.pid) || value.pid < 1)) fail(`${role}.pid: ожидается положительный PID или null.`);
    normalized.roles[role] = {
      pid: value.pid,
      executablePath: textOrNull(value.executablePath, `${role}.executablePath`, 1024),
      startedAt: timestamp(value.startedAt, `${role}.startedAt`, true),
      logPath: textOrNull(value.logPath, `${role}.logPath`, 1024),
      observedAt: timestamp(value.observedAt, `${role}.observedAt`, true)
    };
  }
  const hasAnyEvidence = Boolean(
    normalized.source.version || normalized.source.sourceCompatibilityRef || normalized.source.installedFingerprint ||
    normalized.extender.buildId || normalized.extender.version || normalized.extender.sha256 ||
    normalized.references.mapPlan || normalized.references.missionDraft || normalized.references.airDefenseDraft ||
    normalized.modProfile.id || normalized.modProfile.label || normalized.modProfile.fingerprint || normalized.modProfile.entries.length ||
    roles.some(role => Object.values(normalized.roles[role]).some(value => value !== null))
  );
  const completeEvidence = Boolean(normalized.source.installedFingerprint && normalized.source.sourceCompatibilityRef && normalized.extender.version && normalized.extender.sha256 && normalized.references.mapPlan && normalized.references.missionDraft && normalized.modProfile.fingerprint);
  const derivedReadiness = completeEvidence ? 'metadata-complete' : hasAnyEvidence ? 'incomplete' : 'unknown';
  if (normalized.readiness !== derivedReadiness) fail(`Readiness вычисляется по полям манифеста: ожидается «${derivedReadiness}».`);
  return normalized;
}

function blank() {
  const now = new Date().toISOString();
  return {
    version: 1, id: crypto.randomUUID(), revision: 0, createdAt: now, updatedAt: now,
    readiness: 'unknown', readinessBasis: 'metadata-only',
    source: { workshopId: '3020755032', version: null, sourceCompatibilityRef: null, installedFingerprint: null },
    extender: { buildId: null, version: null, sha256: null },
    references: { mapPlan: null, missionDraft: null, airDefenseDraft: null },
    modProfile: { id: null, label: null, fingerprint: null, entries: [] },
    roles: Object.fromEntries(roles.map(role => [role, { pid: null, executablePath: null, startedAt: null, logPath: null, observedAt: null }]))
  };
}

function createStore(directory = defaultDir) {
  const dir = path.resolve(directory);
  function fileFor(id) {
    if (typeof id !== 'string' || !uuid.test(id)) fail('Манифест: некорректный UUID.');
    return path.join(dir, id.toLowerCase() + '.json');
  }
  function get(id) {
    const file = fileFor(id);
    if (!fs.existsSync(file)) fail('Манифест Antistasi не найден.');
    return validate(JSON.parse(fs.readFileSync(file, 'utf8')));
  }
  function list() {
    if (!fs.existsSync(dir)) return [];
    return fs.readdirSync(dir).filter(name => /^[0-9a-f-]{36}\.json$/i.test(name)).map(name => {
      const record = get(name.slice(0, -5));
      return { id: record.id, revision: record.revision, readiness: record.readiness, updatedAt: record.updatedAt, workshopId: record.source.workshopId, mapPlan: record.references.mapPlan };
    }).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
  }
  function save(input) {
    const record = validate(input);
    const file = fileFor(record.id), old = fs.existsSync(file) ? get(record.id) : null;
    if (old && old.revision !== record.revision) fail('Манифест изменён в другом окне; перечитайте его перед сохранением.');
    if (!old && record.revision !== 0) fail('Новый манифест должен начинаться с ревизии 0.');
    const now = new Date().toISOString();
    record.revision = (old?.revision || 0) + 1;
    record.createdAt = old?.createdAt || now;
    record.updatedAt = now;
    fs.mkdirSync(dir, { recursive: true });
    durable.write(file, record);
    return record;
  }
  return { blank, get, list, save };
}

const defaultStore = createStore();
module.exports = { blank, validate, createStore, get: defaultStore.get, list: defaultStore.list, save: defaultStore.save };
