'use strict';

const fs = require('node:fs');
const path = require('node:path');
const durable = require('./durable');

const dir = path.join(__dirname, 'data', 'antistasi', 'air-defense-profiles');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const postures = ['disabled', 'surveillance', 'standard', 'layered'];
const networks = ['local', 'sector', 'regional'];

function validate(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) || input.version !== 1) throw Error('Неподдерживаемая версия профиля ПВО.');
  if (typeof input.planId !== 'string' || !uuid.test(input.planId)) throw Error('Сохраните план карты перед сохранением профиля ПВО.');
  if (!Number.isInteger(input.revision) || input.revision < 0) throw Error('Некорректная ревизия профиля ПВО.');
  if (!input.sides || typeof input.sides !== 'object' || Array.isArray(input.sides)) throw Error('Не заданы стороны профиля ПВО.');
  const sides = {};
  for (const side of ['occupants', 'invaders']) {
    const value = input.sides[side];
    if (!value || typeof value !== 'object' || Array.isArray(value)) throw Error(`Не заданы параметры ПВО стороны ${side}.`);
    if (!postures.includes(value.posture)) throw Error(`Некорректная готовность ПВО стороны ${side}.`);
    if (!networks.includes(value.radarNetwork)) throw Error(`Некорректный режим сети радаров стороны ${side}.`);
    if (typeof value.trackAircraft !== 'boolean' || typeof value.trackCruiseMissiles !== 'boolean' || typeof value.trackBallisticMissiles !== 'boolean') throw Error(`Некорректные типы целей стороны ${side}.`);
    sides[side] = {
      posture: value.posture,
      radarNetwork: value.radarNetwork,
      trackAircraft: value.trackAircraft,
      trackCruiseMissiles: value.trackCruiseMissiles,
      trackBallisticMissiles: value.trackBallisticMissiles
    };
  }
  return {
    version: 1,
    planId: input.planId.toLowerCase(),
    revision: input.revision,
    status: 'draft-only',
    source: { workshopId: '3020755032', sourceVersion: '12.0.3', sourceCommit: 'ac1d1a2', installedFingerprint: null },
    sides
  };
}

function fileFor(planId) {
  if (typeof planId !== 'string' || !uuid.test(planId)) throw Error('Некорректный ID плана.');
  return path.join(dir, planId.toLowerCase() + '.json');
}

function blank(planId) {
  return validate({
    version: 1, planId, revision: 0,
    sides: {
      occupants: { posture: 'layered', radarNetwork: 'sector', trackAircraft: true, trackCruiseMissiles: true, trackBallisticMissiles: false },
      invaders: { posture: 'layered', radarNetwork: 'sector', trackAircraft: true, trackCruiseMissiles: true, trackBallisticMissiles: false }
    }
  });
}

function get(planId) {
  require('./antistasi-plan-store').get(planId);
  const file = fileFor(planId);
  if (!fs.existsSync(file)) return blank(planId);
  return validate(JSON.parse(fs.readFileSync(file, 'utf8')));
}

function save(input) {
  const profile = validate(input);
  const old = get(profile.planId);
  if (profile.revision !== old.revision) throw Error('Профиль ПВО изменён в другом окне. Перезагрузите его перед сохранением.');
  profile.revision++;
  profile.updatedAt = new Date().toISOString();
  fs.mkdirSync(dir, { recursive: true });
  durable.write(fileFor(profile.planId), profile);
  return profile;
}

module.exports = { validate, blank, get, save };
