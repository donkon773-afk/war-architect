'use strict';
// Единая модель воздушного боя War Architect: реальные ТТХ (data/realworld/*.json) → игровые величины.
// Чистые функции без состояния; справочники читаются только loadData() и никогда не изменяются.
//
// КОЭФФИЦИЕНТ БАЛАНСА. Карты Arma — 10–40 км, реальные дальности — сотни км. Реальные цифры хранятся как есть,
// в игру идут через toGameMeters(км, balance):
//     до kneeKm (4 км)      — как в жизни (ПЗРК, пушки, ближний бой не трогаем);
//     дальше                — kneeKm + (реальная − kneeKm) × scale   (scale = 0.1: всё, что дальше 4 км, в 10 раз короче);
//     потолок               — maxKm (40 км: дальше в Arma ничего не видно и не летает).
// Порядок сохраняется: то, что дальнобойнее в жизни, дальнобойнее и в игре. scale = 1 и maxKm = Infinity — реальные дальности.
// Скорости, высоты и вероятности балансом НЕ меняются.
//
// ВЕРОЯТНОСТИ. pkSingleShot в air_defense.json и все множители в DEFAULTS — игровые оценки, а не измеренные ТТХ.
const fs = require('node:fs');
const path = require('node:path');

const DATA_DIR = path.join(__dirname, '..', 'data', 'realworld');
const TARGET_CLASSES = ['aircraft', 'helicopter', 'drone', 'cruise_subsonic', 'cruise_supersonic', 'ballistic_short', 'aeroballistic', 'hypersonic'];
const MISSILE_CLASSES = ['aam_short', 'aam_medium', 'aam_long', 'agm', 'arm', 'cruise_subsonic', 'cruise_supersonic', 'ballistic_short', 'aeroballistic', 'hypersonic', 'loitering'];
const TIERS = ['manpads', 'shorad', 'medium', 'long', 'abm'];
const SEEKERS = ['ir', 'ir_imaging', 'radar_semi_active', 'radar_active', 'radar_passive', 'command', 'laser', 'tv', 'inertial', 'gun'];
const CM_TYPES = ['flares', 'chaff', 'ecm_jammer', 'towed_decoy', 'dircm', 'ir_jammer', 'rwr', 'maws', 'lws'];

const BALANCE_DEFAULT = Object.freeze({scale: 0.1, kneeKm: 4, maxKm: 40});

// Экспертные коэффициенты модели (НЕ реальные данные). Генератор tools/build-air-data.js переносит их в aw_airdata.sqf,
// чтобы игра и панель считали одинаково.
const DEFAULTS = Object.freeze({
  // множитель вероятности, когда у комплекса с РЛС её нет (уничтожена, выключена, вне радиуса связи): стрельба по оптике
  noRadarPk: Object.freeze({aircraft: 0.5, helicopter: 0.7, drone: 0.5, cruise_subsonic: 0.35, cruise_supersonic: 0.1, ballistic_short: 0, aeroballistic: 0, hypersonic: 0}),
  opticalFallbackKm: 6,          // дальность по оптике, если у комплекса она не указана
  opticalSectorDeg: 60,          // сектор обзора без РЛС (с РЛС — 360)
  radarFallbackFactor: 1.5,      // дальность РЛС не указана: дальность поражения × это число
  rcsReferenceM2: 3,             // дальность обнаружения РЛС задана для цели с такой ЭПР, если не сказано иначе
  rcsFactorMax: 1.5,             // крупная цель видна дальше, но не более чем в полтора раза
  antennaHeightM: 12,            // высота антенны РЛС для расчёта радиогоризонта
  // ЭПР по умолчанию, м² (порядок величины)
  rcsByKind: Object.freeze({fighter: 5, attack: 10, bomber: 50, aew: 100, transport: 80, helicopter_attack: 8, helicopter_transport: 15, uav_male: 1, uav_small: 0.05, uav_fpv: 0.01, stealth: 0.01}),
  rcsByClass: Object.freeze({aam_short: 0.05, aam_medium: 0.05, aam_long: 0.1, agm: 0.05, arm: 0.1, cruise_subsonic: 0.3, cruise_supersonic: 0.5, ballistic_short: 0.5, aeroballistic: 0.3, hypersonic: 0.2, loitering: 0.03, stealth: 0.02}),
  // типовая скорость класса цели, М: быстрее типовой — сбить труднее, медленнее — легче
  classRefMach: Object.freeze({aircraft: 0.9, helicopter: 0.25, drone: 0.15, cruise_subsonic: 0.8, cruise_supersonic: 2.8, ballistic_short: 4, aeroballistic: 8, hypersonic: 8}),
  speedPenalty: 0.25, speedFactorMin: 0.6, speedFactorMax: 1.1,
  maneuverFactor: Object.freeze({none: 1, low: 0.95, medium: 0.85, high: 0.7}),
  penaidsFactor: 0.85,           // ракета несёт ложные цели или ставит помехи
  saturationPenalty: 0.2,        // все каналы заняты — стрелять нечем; частично заняты — вероятность ниже на эту долю
  edgeStart: 0.75, edgeFactor: 0.6, // дальше 75 % дальности вероятность линейно падает до 60 % на границе зоны
  pkMax: 0.97,                   // стопроцентного перехвата не бывает
  salvoHard: 2,                  // по баллистике, аэробаллистике и гиперзвуку — две ракеты на цель
  hardClasses: Object.freeze(['ballistic_short', 'aeroballistic', 'hypersonic']),
  // срыв захвата ракеты средством противодействия цели: тип средства → тип головки → вероятность (ловушки и диполи
  // отрабатывает сам движок Arma и ACW Guidance, поэтому здесь их нет)
  cmEffect: Object.freeze({
    ecm_jammer: Object.freeze({radar_semi_active: 0.3, radar_active: 0.2, command: 0.15}),
    towed_decoy: Object.freeze({radar_semi_active: 0.35, radar_active: 0.4}),
    dircm: Object.freeze({ir: 0.5, ir_imaging: 0.3}),
    ir_jammer: Object.freeze({ir: 0.2})
  }),
  cmPartialFit: true,            // средства «на части парка» считаются установленными
  towedDecoyFallback: 1,         // игровой запас при известной установке, но неизвестном реальном количестве
  guidanceFallback: 'command',  // игровой профиль при неизвестном способе наведения комплекса
  // семейство головки для игры
  seekerFamily: Object.freeze({ir: 'ir', ir_imaging: 'ir', radar_semi_active: 'radar', radar_active: 'radar', command: 'radar', radar_passive: 'arm', laser: 'none', tv: 'none', inertial: 'none', gun: 'none'}),
  // головки, которым нужен захват цели до пуска (дальность пуска ограничена дальностью захвата головки)
  lockBeforeLaunch: Object.freeze(['ir', 'ir_imaging', 'radar_semi_active', 'laser', 'tv'])
});

const readJson = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, ''));
const deepFreeze = o => { if (o && typeof o === 'object' && !Object.isFrozen(o)) { Object.freeze(o); for (const v of Object.values(o)) deepFreeze(v); } return o; };
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const num = v => typeof v === 'number' && Number.isFinite(v);

// Справочники + скорости из tools/flight-real-speeds.js + профили из realistic-missiles.json. Результат заморожен.
function loadData(dir = DATA_DIR) {
  const aircraft = readJson(path.join(dir, 'aircraft.json'));
  const missiles = readJson(path.join(dir, 'missiles.json'));
  const airDefense = readJson(path.join(dir, 'air_defense.json'));
  const {speeds} = require('../tools/flight-real-speeds');
  const profilesFile = path.join(__dirname, 'data', 'realistic-missiles.json');
  const profiles = fs.existsSync(profilesFile) ? readJson(profilesFile).profiles : [];
  return deepFreeze({
    aircraft: aircraft.records.map(r => ({...r, speed: aircraftSpeed(r, speeds)})),
    missiles: missiles.records.map(r => ({...r, profile: profiles.find(p => p.id === r.profileId) || null})),
    systems: airDefense.systems, radars: airDefense.radars, generic: airDefense.generic,
    meta: {aircraft: aircraft.meta, missiles: missiles.meta, airDefense: airDefense.meta}
  });
}

// {cruiseKmh, dryKmh, maxKmh, seaLevelMaxKmh, source}; для самолётов — строка flight-real-speeds, иначе поля записи
function aircraftSpeed(record, speeds) {
  const row = record.flightSpeedsId ? speeds[record.flightSpeedsId] : null;
  if (row) return {cruiseKmh: row[0], dryKmh: row[1], maxKmh: record.sourceId ? record.maxSpeedKmh : row[2], seaLevelMaxKmh: row[3] || null, source: record.sourceId ? 'data/realworld/aircraft.json' : 'tools/flight-real-speeds.js:' + record.flightSpeedsId};
  return {cruiseKmh: record.cruiseSpeedKmh ?? null, dryKmh: record.maxSpeedKmh ?? null, maxKmh: record.maxSpeedKmh ?? null, seaLevelMaxKmh: null, source: 'aircraft.json'};
}

// ---------- баланс ----------
function normalizeBalance(balance) {
  const b = typeof balance === 'number' ? {scale: balance} : balance || {};
  const out = {scale: b.scale ?? BALANCE_DEFAULT.scale, kneeKm: b.kneeKm ?? BALANCE_DEFAULT.kneeKm, maxKm: b.maxKm ?? BALANCE_DEFAULT.maxKm};
  if (!(out.scale > 0 && out.scale <= 1)) throw Error('Коэффициент баланса должен быть в пределах (0; 1], получено: ' + out.scale);
  if (!(out.kneeKm >= 0) || !(out.maxKm > 0)) throw Error('Неверные пределы баланса');
  return out;
}

// реальные километры → игровые метры (null для неизвестной дальности)
function toGameMeters(realKm, balance) {
  if (!num(realKm)) return null;
  if (realKm <= 0) return 0;
  const b = normalizeBalance(balance);
  const km = realKm <= b.kneeKm ? realKm : b.kneeKm + (realKm - b.kneeKm) * b.scale;
  return Math.round(Math.min(km, b.maxKm) * 1000);
}

// ---------- шаблоны классов Arma ----------
// "pook_SU27_*" → {mode:'prefix'}, "*Su25*" → contains, "*_F" → suffix, "Tomahawk" → exact; звёздочка в середине запрещена
function parsePattern(pattern) {
  const text = String(pattern);
  const head = text.startsWith('*'), tail = text.endsWith('*') && text.length > 1;
  const body = text.slice(head ? 1 : 0, tail ? -1 : undefined).toLowerCase();
  if (!body || body.includes('*')) throw Error('Шаблон класса: звёздочка допустима только в начале и в конце — ' + pattern);
  return {mode: head && tail ? 'contains' : head ? 'suffix' : tail ? 'prefix' : 'exact', text: body};
}
function matchesPattern(className, pattern) {
  const p = typeof pattern === 'string' ? parsePattern(pattern) : pattern, c = String(className).toLowerCase();
  return p.mode === 'exact' ? c === p.text : p.mode === 'prefix' ? c.startsWith(p.text) : p.mode === 'suffix' ? c.endsWith(p.text) : c.includes(p.text);
}
const armaPatterns = record => [...(record.arma || []), ...(record.armaAnalogs || [])];
// запись по имени класса: побеждает самый длинный (самый точный) шаблон — так же, как в игре
function findByArma(records, className) {
  let best = null, bestLength = -1;
  for (const r of records) for (const p of armaPatterns(r)) {
    const parsed = parsePattern(p);
    if (parsed.text.length > bestLength && matchesPattern(className, parsed)) { best = r; bestLength = parsed.text.length; }
  }
  return best;
}

// ---------- классы целей ----------
// класс цели для ПВО по записи ракеты; null — ПВО по такой ракете не работает (ракеты «воздух — воздух»)
function targetClassOfMissile(missile) {
  switch (missile.class) {
    case 'aam_short': case 'aam_medium': case 'aam_long': return null;
    case 'loitering': return 'drone';
    case 'agm': case 'arm': return num(missile.speedMach) && missile.speedMach < 1.2 ? 'cruise_subsonic' : 'cruise_supersonic';
    default: return TARGET_CLASSES.includes(missile.class) ? missile.class : null;
  }
}
// для ракеты, которой нет в справочнике: по траектории и скорости
function classifyMissile({trajectory = '', speedMach = null, airLaunched = false} = {}) {
  const t = String(trajectory).toLowerCase();
  if (t.includes('aeroballistic')) return 'aeroballistic';
  if (t.includes('ballistic')) return airLaunched ? 'aeroballistic' : 'ballistic_short';
  if (num(speedMach) && speedMach >= 5) return 'hypersonic';
  return num(speedMach) && speedMach >= 1.2 ? 'cruise_supersonic' : 'cruise_subsonic';
}
function targetClassOfAircraft(aircraft) {
  const k = aircraft.kind || '';
  return k.startsWith('helicopter') ? 'helicopter' : k.startsWith('uav') ? 'drone' : 'aircraft';
}
function rcsOf(record) {
  if (num(record.rcsM2)) return record.rcsM2;
  if (record.stealth) return record.kind ? DEFAULTS.rcsByKind.stealth : DEFAULTS.rcsByClass.stealth;
  return record.kind ? DEFAULTS.rcsByKind[record.kind] ?? DEFAULTS.rcsByKind.fighter : DEFAULTS.rcsByClass[record.class] ?? 0.3;
}

// ---------- средства противодействия ----------
const cmTypes = aircraft => [...new Set((aircraft.countermeasures || []).filter(c => DEFAULTS.cmPartialFit || c.fit !== 'partial').map(c => c.type))];
// вероятность того, что средства противодействия ЛА сорвут захват ракеты с головкой данного типа (без ловушек и диполей)
function countermeasureBreakLock(aircraft, seeker, {towedDecoysLeft} = {}) {
  let miss = 1;
  for (const type of cmTypes(aircraft)) {
    if (type === 'towed_decoy' && (towedDecoysLeft ?? aircraft.towedDecoys ?? DEFAULTS.towedDecoyFallback) <= 0) continue;
    miss *= 1 - (DEFAULTS.cmEffect[type]?.[seeker] ?? 0);
  }
  return 1 - miss;
}

// ---------- обнаружение ----------
// радиогоризонт, км: 4.12 × (√высота антенны + √высота цели)
const radarHorizonKm = (antennaM, targetM) => 4.12 * (Math.sqrt(Math.max(0, antennaM)) + Math.sqrt(Math.max(0, targetM)));

// Дальность и сектор обнаружения комплекса. radarAlive = false — РЛС уничтожена, выключена или вне радиуса связи.
// → {mode: 'radar' | 'optical', realKm, gameM, sectorDeg}
function detection(system, {radarAlive = true, radar = null, rcsM2 = null, targetAltitudeM = null, balance} = {}) {
  const type = system.radar?.type || 'none';
  if (type === 'none' || !radarAlive) {
    const realKm = system.opticalRangeKm ?? DEFAULTS.opticalFallbackKm;
    return {mode: 'optical', realKm, gameM: toGameMeters(realKm, balance), sectorDeg: type === 'none' ? 360 : DEFAULTS.opticalSectorDeg};
  }
  let realKm = Math.max(radar?.detectionRangeKm ?? 0, system.radar.detectionRangeKm ?? 0) || system.rangeKm * DEFAULTS.radarFallbackFactor;
  if (num(rcsM2) && rcsM2 > 0) realKm *= Math.min(DEFAULTS.rcsFactorMax, Math.pow(rcsM2 / DEFAULTS.rcsReferenceM2, 0.25));
  if (num(targetAltitudeM)) realKm = Math.min(realKm, radarHorizonKm(DEFAULTS.antennaHeightM, targetAltitudeM));
  return {mode: 'radar', realKm, gameM: toGameMeters(realKm, balance), sectorDeg: 360};
}

// ---------- перехват ----------
const basePk = (system, targetClass) => system.pkSingleShot?.[targetClass] ?? 0;
// число каналов не опубликовано: у ракет с активной головкой — по числу ракет на пусковой (не больше 6), иначе один
const channelsOf = system => num(system.channels) ? system.channels : system.guidance === 'radar_active' ? Math.min(system.missilesReady || 4, 6) : 1;

// Вероятность перехвата. target: {speedMach, terminalManeuver, penaids, countermeasures (типы средств ЛА), towedDecoysLeft,
// altitudeM}; distanceKm — реальная дальность до цели (null — середина зоны); engaged — занято каналов; salvo — ракет по цели.
// → {pk, single, factors}
function interceptProbability(system, targetClass, {radarAlive = true, target = {}, distanceKm = null, engaged = 0, salvo = null} = {}) {
  const factors = {};
  const out = (pk, single = pk) => ({pk, single, factors});
  const base = basePk(system, targetClass);
  factors.base = base;
  if (!(base > 0)) return out(0);
  const hasRadar = (system.radar?.type || 'none') !== 'none';
  if ((!hasRadar || !radarAlive) && DEFAULTS.hardClasses.includes(targetClass)) { factors.radar = 0; return out(0); }
  factors.radar = hasRadar && !radarAlive ? DEFAULTS.noRadarPk[targetClass] ?? 0 : 1;
  if (factors.radar <= 0) return out(0);
  if (num(distanceKm) && (!hasRadar || !radarAlive) && distanceKm > detection(system, {radarAlive}).realKm) {
    factors.detection = 0;
    return out(0);
  }
  const channels = hasRadar && !radarAlive ? 1 : channelsOf(system);
  factors.saturation = engaged >= channels ? 0 : 1 - DEFAULTS.saturationPenalty * (engaged / channels);
  if (factors.saturation <= 0) return out(0);
  if (num(target.altitudeM) && ((num(system.altitudeMaxM) && target.altitudeM > system.altitudeMaxM) || (num(system.altitudeMinM) && target.altitudeM < system.altitudeMinM))) { factors.envelope = 0; return out(0); }
  if (num(distanceKm) && num(system.rangeKm)) {
    const share = distanceKm / system.rangeKm;
    factors.envelope = share > 1 ? 0 : share <= DEFAULTS.edgeStart ? 1 : 1 - (1 - DEFAULTS.edgeFactor) * (share - DEFAULTS.edgeStart) / (1 - DEFAULTS.edgeStart);
    if (factors.envelope <= 0) return out(0);
  } else factors.envelope = 1;
  if (num(target.speedMach)) {
    if (num(system.targetMaxSpeedMs) && target.speedMach * 340 > system.targetMaxSpeedMs) { factors.speed = 0; return out(0); }
    const ref = DEFAULTS.classRefMach[targetClass] || 1;
    factors.speed = clamp(1 - DEFAULTS.speedPenalty * (target.speedMach / ref - 1), DEFAULTS.speedFactorMin, DEFAULTS.speedFactorMax);
  } else factors.speed = 1;
  factors.maneuver = DEFAULTS.maneuverFactor[target.terminalManeuver] ?? 1;
  factors.penaids = target.penaids ? DEFAULTS.penaidsFactor : 1;
  factors.countermeasures = Array.isArray(target.countermeasures)
    ? 1 - countermeasureBreakLock({countermeasures: target.countermeasures.map(type => ({type})), towedDecoys: target.towedDecoysLeft ?? 1}, system.guidance ?? DEFAULTS.guidanceFallback)
    : 1;
  const single = clamp(base * factors.radar * factors.saturation * factors.envelope * factors.speed * factors.maneuver * factors.penaids * factors.countermeasures, 0, DEFAULTS.pkMax);
  const n = Math.max(1, Math.round(salvo ?? (DEFAULTS.hardClasses.includes(targetClass) ? DEFAULTS.salvoHard : 1)));
  factors.salvo = n;
  return out(n === 1 ? single : 1 - Math.pow(1 - single, n), single);
}

// ---------- игровые величины ракеты ----------
// → {launchRangeM, seekerRangeM, lockBeforeLaunch, seekerFamily}; null — дальность неизвестна, ограничение не применяется
function missileGame(missile, balance) {
  const lobl = DEFAULTS.lockBeforeLaunch.includes(missile.seeker);
  return {
    launchRangeM: toGameMeters(missile.rangeKm, balance),
    seekerRangeM: toGameMeters(missile.seekerRangeKm, balance),
    lockBeforeLaunch: lobl,
    seekerFamily: DEFAULTS.seekerFamily[missile.seeker] || 'none'
  };
}
function systemGame(system, balance) {
  return {
    rangeM: toGameMeters(system.rangeKm, balance),
    radarM: detection(system, {radarAlive: true, balance}).gameM,
    opticalM: detection(system, {radarAlive: false, balance}).gameM,
    channels: channelsOf(system)
  };
}

// ---------- проверка справочников ----------
function validate(data) {
  const errors = [], ids = new Set();
  const bad = (id, text) => errors.push(id + ': ' + text);
  const common = (r, group) => {
    const id = group + '/' + r.id;
    if (!/^[a-z0-9_]+$/.test(r.id || '')) bad(id, 'id — строчная латиница, цифры и _');
    if (ids.has(id)) bad(id, 'повтор id'); ids.add(id);
    if (!Array.isArray(r.sources) || !r.sources.length || r.sources.some(s => typeof s !== 'string' || !s.trim())) bad(id, 'нет sources');
    for (const p of armaPatterns(r)) try { parsePattern(p); } catch (e) { bad(id, e.message); }
    return id;
  };
  const numberOrNull = (id, r, keys) => { for (const k of keys) if (r[k] !== null && r[k] !== undefined && !(num(r[k]) && r[k] >= 0)) bad(id, k + ' — число или null'); };
  for (const r of data.aircraft) {
    const id = common(r, 'aircraft');
    numberOrNull(id, r, ['combatRadiusKm', 'serviceCeilingM', 'rcsM2', 'expendablesTotal', 'towedDecoys', 'maxSpeedKmh', 'cruiseSpeedKmh']);
    if (r.flightSpeedsId && !r.speed?.maxKmh) bad(id, 'flightSpeedsId нет в tools/flight-real-speeds.js: ' + r.flightSpeedsId);
    for (const c of r.countermeasures || []) if (!CM_TYPES.includes(c.type)) bad(id, 'неизвестное средство противодействия: ' + c.type);
    if ((r.countermeasures || []).some(c => c.type === 'towed_decoy') && r.towedDecoys !== null && !(r.towedDecoys > 0)) bad(id, 'есть буксируемая ловушка, но towedDecoys = 0');
  }
  for (const r of data.missiles) {
    const id = common(r, 'missiles');
    if (!MISSILE_CLASSES.includes(r.class)) bad(id, 'неизвестный класс: ' + r.class);
    if (!SEEKERS.includes(r.seeker)) bad(id, 'неизвестная головка: ' + r.seeker);
    if (!(r.terminalManeuver in DEFAULTS.maneuverFactor)) bad(id, 'terminalManeuver: none | low | medium | high');
    numberOrNull(id, r, ['rangeKm', 'speedMach', 'flightAltitudeM', 'seekerRangeKm', 'rcsM2']);
    if (r.profileId && !r.profile) bad(id, 'profileId нет в realistic-missiles.json: ' + r.profileId);
  }
  for (const r of data.systems) {
    const id = common(r, 'systems');
    if (!TIERS.includes(r.tier)) bad(id, 'неизвестный эшелон: ' + r.tier);
    if (r.guidance !== null && !SEEKERS.includes(r.guidance)) bad(id, 'неизвестное наведение: ' + r.guidance);
    if (!['own', 'external', 'none'].includes(r.radar?.type)) bad(id, 'radar.type: own | external | none');
    numberOrNull(id, r, ['rangeKm', 'altitudeMinM', 'altitudeMaxM', 'opticalRangeKm', 'channels', 'missilesReady', 'targetMaxSpeedMs']);
    if (!num(r.rangeKm)) bad(id, 'нет rangeKm');
    for (const c of TARGET_CLASSES) if (!(num(r.pkSingleShot?.[c]) && r.pkSingleShot[c] >= 0 && r.pkSingleShot[c] < 1)) bad(id, 'pkSingleShot.' + c + ' — число от 0 до 1 (не включая 1)');
  }
  for (const r of data.radars) { const id = common(r, 'radars'); numberOrNull(id, r, ['detectionRangeKm']); }
  return errors;
}

module.exports = {
  DATA_DIR, TARGET_CLASSES, MISSILE_CLASSES, TIERS, SEEKERS, CM_TYPES, BALANCE_DEFAULT, DEFAULTS,
  loadData, aircraftSpeed, normalizeBalance, toGameMeters, parsePattern, matchesPattern, armaPatterns, findByArma,
  targetClassOfMissile, classifyMissile, targetClassOfAircraft, rcsOf, cmTypes, countermeasureBreakLock,
  radarHorizonKm, detection, basePk, channelsOf, interceptProbability, missileGame, systemGame, validate
};
