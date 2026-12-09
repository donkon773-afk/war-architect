'use strict';
// Antistasi Architect (AWX) scenario: model, defaults from the installed A3U
// template and validation. The generator turns a validated scenario into
// `class CfgWarArchitectAWX` (docs/ANTISTASI_ARCHITECT_AWX_RU.md §5).
const path = require('node:path');
const crypto = require('node:crypto');
const tpl = require('./awx-template');

const SIDES = ['occupants', 'invaders', 'rebels'];
const PLAYER_SIDES = ['rebels', 'occupants', 'invaders'];
const FACTION_SLOTS = ['occ', 'inv', 'reb', 'civ', 'riv'];
const SLOT_SIDE = { occ: 'Occ', inv: 'Inv', reb: 'Reb', civ: 'Civ', riv: 'Riv' };
const GARRISON = ['auto', 'scale', 'none'];
const TIER_MODES = ['computed', 'min', 'fixed'];
const RULES = {
  controlZones: { side: SIDES },
  rebelsEliminated: {},
  townSupport: { side: ['rebels', 'government'] },
  warTier: {},
  money: {},
  timeElapsed: {},
};
// Doctrine fields: [min, max] — an absent field means the A3U value.
const DOCTRINE = {
  attackCost: [50, 2000], convoyCost: [50, 2000],
  maxWaves: [1, 6], cullRatio: [0, 1], rebelBiasMul: [0, 3], airRange: [1000, 30000], landRange: [500, 15000],
  captureRatio: [1, 6],
  ...Object.fromEntries(['AIRSTRIKE', 'ARTILLERY', 'MORTAR', 'CAS', 'GUNSHIP', 'QRFLAND', 'QRFAIR', 'CRUISEMISSILE'].map(t => ['supportWeights_' + t, [0, 5]])),
};
const TARGET_TYPES = tpl.ZONE_TYPES;

// Strategic weapons and neural air defence (doc §5b): per-side fields [min, max, default].
// Defaults: air defence ON for both enemy sides, every strike type and physical artillery OFF.
const STRATEGIC_NUMBERS = {
  radarLink: [500, 10000, 3000], visualRange: [500, 10000, 4000], radarRange: [2000, 60000, 16000], missileRangeCap: [0, 200000, 0],
  strikeMinTier: [1, 10, 3],
  tu95Cooldown: [120, 14400, 1200], tu95PerHour: [1, 10, 2], tu95Cost: [0, 10000, 600], tu95Salvo: [1, 12, 2], tu95LaunchDistance: [3000, 200000, 25000],
  missileCooldown: [60, 14400, 900], missilesPerHour: [1, 20, 3], missileCost: [0, 10000, 300], missileSalvo: [1, 8, 1], missileRange: [5000, 300000, 60000],
  ballisticCooldown: [60, 14400, 1200], ballisticPerHour: [1, 20, 2], ballisticCost: [0, 10000, 400], ballisticSalvo: [1, 8, 1], ballisticRange: [5000, 500000, 120000],
  artilleryCooldown: [30, 1800, 120], artilleryRounds: [1, 12, 3], artilleryRoundsPerHour: [1, 600, 60], artilleryMaxAge: [5, 300, 45], artilleryTick: [5, 120, 20],
};
const STRATEGIC_INTS = new Set(['strikeMinTier', 'tu95PerHour', 'tu95Salvo', 'missilesPerHour', 'missileSalvo', 'ballisticPerHour', 'ballisticSalvo', 'artilleryRounds', 'artilleryRoundsPerHour']);
const STRATEGIC_FLAGS = { airDefense: true, tu95: false, missiles: false, ballistic: false, artillery: false, artilleryReplaceSupport: true, replaceCruiseSupport: false };
const STRIKE_TARGETS = ['hq', 'airport', 'milbase', 'factory', 'outpost', 'seaport', 'resource', 'artillery'];
// Campaign equivalents: West — FP-5 Flamingo (@FP-5 -Flamingo-), East — Tu-95MS with Kh-555/Kh-55SM (RHS AFRF);
// B_Ship_MRLS_01_F is the vanilla VLS that A3U's own CRUISEMISSILE support uses.
const STRATEGIC_CLASSES = {
  occupants: { tu95Classes: ['pook_tu95_BLUFOR'], missileLaunchers: ['B_FP5_Launcher_F', 'B_Ship_MRLS_01_F'], ballisticLaunchers: ['b_afougf_9k79_1', 'pook_9K720_BLUFOR'] },
  invaders: { tu95Classes: ['RHS_TU95MS_vvs_dubna', 'RHS_TU95MS_vvs_tambov', 'pook_tu95_OPFOR'], missileLaunchers: ['NeroOP_FP5_Launcher_E', 'B_Ship_MRLS_01_F'], ballisticLaunchers: ['rhs_9k79', 'pook_9K720_OPFOR'] },
};
const STRATEGIC_LISTS = ['tu95Classes', 'missileLaunchers', 'ballisticLaunchers'];
// Radar classes always known to AWX in addition to the campaign catalogue (category RADAR).
const BASE_RADARS = ['B_Radar_System_01_F', 'O_Radar_System_02_F', 'I_E_Radar_System_01_F', 'rhs_p37_turret_vpvo', 'rhs_prv13_turret_vpvo', 'b_afougf_p37_turret_vpvo', 'b_afougf_yt_p37_turret_vpvo', 'b_afougf_old_p37_turret_vpvo'];
let radarCache = null;
function radarClasses() {
  if (radarCache) return radarCache;
  let campaign = [];
  try { campaign = require('./campaign-equipment').catalog().filter(a => a.category === 'RADAR' && a.kind === 'GROUND').map(a => a.class); } catch { campaign = []; }
  radarCache = [...new Set([...BASE_RADARS, ...campaign])];
  return radarCache;
}

function strategicDefaults() {
  const side = s => ({ ...STRATEGIC_FLAGS, ...Object.fromEntries(Object.entries(STRATEGIC_NUMBERS).map(([k, [, , d]]) => [k, d])), targets: ['hq', 'airport', 'milbase', 'factory', 'artillery'], ...structuredClone(STRATEGIC_CLASSES[s]) });
  return { playerStrikes: false, playerStrikeRadius: 300, interceptNative: true, strikeTick: 120, strikeDelay: 600, extraRadarClasses: [], occupants: side('occupants'), invaders: side('invaders') };
}

// Base building of the player-as-faction variant (doc §5c). Types mirror AWX_fnc_buildTypes:
// [label, rule, cost, build time s, limit]. Costs come from the side's A3U pools.
const BUILD_TYPES = {
  fob: ['Передовая база (ПБ)', 'fob', 400, 60, 3],
  barracks: ['Казармы', 'area', 150, 40, 3],
  lightDepot: ['Лёгкая техника', 'area', 200, 45, 2],
  heavyDepot: ['Тяжёлая техника', 'area', 400, 60, 2],
  hangar: ['Авиация (ангар)', 'airport', 500, 60, 2],
  helipad: ['Вертолётная площадка', 'field', 200, 30, 4],
  radar: ['РЛС', 'field', 300, 45, 3],
  airDefense: ['ПВО', 'field', 350, 45, 6],
  observation: ['Пункт наблюдения', 'field', 80, 20, 6],
  checkpoint: ['Блокпост', 'road', 150, 30, 6],
};
const BUILD_NUMBERS = {
  costMul: [0, 10, 1], timeMul: [0.1, 10, 1], areaRadius: [50, 600, 150],
  fobMinEnemyDistance: [0, 5000, 800], fieldMinEnemyDistance: [0, 3000, 400], heavyMinTier: [1, 10, 3], airMinTier: [1, 10, 4],
  unitCost: [0, 500, 10], vehicleCostMul: [0, 10, 1], produceCooldown: [0, 900, 20], infantryCap: [1, 200, 24], vehicleCap: [1, 100, 12],
  observeRadius: [200, 4000, 1000], siteTimeout: [120, 7200, 1800], captureTime: [3, 60, 8],
  dropCost: [0, 5000, 60], dropMax: [1, 10, 2], dropLifetime: [120, 7200, 1800], dropUses: [1, 50, 8], dropMinEnemyDistance: [0, 3000, 300], dropAltitude: [150, 3000, 350],
};
const BUILD_INTS = new Set(['areaRadius', 'fobMinEnemyDistance', 'fieldMinEnemyDistance', 'heavyMinTier', 'airMinTier', 'produceCooldown', 'infantryCap', 'vehicleCap', 'observeRadius', 'siteTimeout', 'captureTime', 'dropMax', 'dropLifetime', 'dropUses', 'dropMinEnemyDistance', 'dropAltitude']);
const BUILD_FLAGS = { enabled: true, zoneBuild: true, capture: true, drops: true, persist: true };
const BUILD_POOLS = ['defence', 'attack'];
function buildDefaults() {
  return {
    ...BUILD_FLAGS, pool: 'defence',
    ...Object.fromEntries(Object.entries(BUILD_NUMBERS).map(([k, [, , d]]) => [k, d])),
    types: Object.fromEntries(Object.entries(BUILD_TYPES).map(([k, [, , cost, time, limit]]) => [k, { enabled: true, cost, time, limit }])),
  };
}
function validateBuild(v) {
  if (v != null && (typeof v !== 'object' || Array.isArray(v))) fail('Строительство: объект.');
  const b = v || {};
  const out = {};
  for (const [k, def] of Object.entries(BUILD_FLAGS)) out[k] = b[k] === undefined ? def : b[k] === true || b[k] === 1;
  out.pool = oneOf(b.pool || 'defence', BUILD_POOLS, 'Строительство: пул ресурсов');
  for (const [k, [min, max, def]] of Object.entries(BUILD_NUMBERS)) out[k] = num(b[k] ?? def, min, max, `Строительство: ${k}`, BUILD_INTS.has(k));
  if (b.types != null && (typeof b.types !== 'object' || Array.isArray(b.types))) fail('Строительство: types — объект.');
  out.types = {};
  for (const [k, [label, , cost, time, limit]] of Object.entries(BUILD_TYPES)) {
    const t = (b.types || {})[k] || {};
    out.types[k] = {
      enabled: t.enabled === undefined ? true : t.enabled === true || t.enabled === 1,
      cost: num(t.cost ?? cost, 0, 10000, `${label}: стоимость`),
      time: num(t.time ?? time, 3, 900, `${label}: время стройки`, true),
      limit: num(t.limit ?? limit, 0, 30, `${label}: лимит`, true),
    };
  }
  for (const k of Object.keys(b.types || {})) if (!BUILD_TYPES[k]) fail(`Строительство: неизвестная постройка ${k}.`);
  return out;
}

// Officer NPC with missions (doc §5g): kinds [label, default reward]; numbers [min, max, default].
const MISSION_TYPES = {
  capture: ['Захват зоны', 400],
  recon: ['Разведка зоны', 150],
  hunt: ['Зачистка района', 250],
  delivery: ['Доставка груза', 200],
};
const MISSION_NUMBERS = {
  offers: [1, 8, 4], maxActive: [1, 8, 3], offerRefresh: [30, 3600, 300], timeLimit: [300, 7200, 1800], rewardMul: [0, 10, 1],
  huntKills: [3, 40, 8], reconSeconds: [10, 300, 30], reconRadius: [100, 800, 250], deliveryRadius: [10, 200, 40],
};
const MISSION_INTS = new Set(['offers', 'maxActive', 'offerRefresh', 'timeLimit', 'huntKills', 'reconSeconds', 'reconRadius', 'deliveryRadius']);
const MISSION_POOLS = ['both', 'defence', 'attack'];
function missionDefaults() {
  return {
    enabled: true, pool: 'both',
    ...Object.fromEntries(Object.entries(MISSION_NUMBERS).map(([k, [, , d]]) => [k, d])),
    types: Object.fromEntries(Object.entries(MISSION_TYPES).map(([k, [, reward]]) => [k, { enabled: true, reward }])),
  };
}
function validateMissions(v) {
  if (v != null && (typeof v !== 'object' || Array.isArray(v))) fail('Задания: объект.');
  const m = v || {};
  const out = { enabled: m.enabled === undefined ? true : m.enabled === true || m.enabled === 1, pool: oneOf(m.pool || 'both', MISSION_POOLS, 'Задания: пул наград') };
  for (const [k, [min, max, def]] of Object.entries(MISSION_NUMBERS)) out[k] = num(m[k] ?? def, min, max, `Задания: ${k}`, MISSION_INTS.has(k));
  if (m.types != null && (typeof m.types !== 'object' || Array.isArray(m.types))) fail('Задания: types — объект.');
  for (const k of Object.keys(m.types || {})) if (!MISSION_TYPES[k]) fail(`Задания: неизвестный вид ${k}.`);
  out.types = {};
  for (const [k, [label, reward]] of Object.entries(MISSION_TYPES)) {
    const t = (m.types || {})[k] || {};
    out.types[k] = { enabled: t.enabled === undefined ? true : t.enabled === true || t.enabled === 1, reward: num(t.reward ?? reward, 0, 5000, `${label}: награда`) };
  }
  return out;
}

// Three-tier command of the rebel AI through Jev-Luna: Overlord (Claude) -> Luna -> Jev (doc §5g).
const COMMAND_NUMBERS = {
  strategySeconds: [30, 900, 90], tacticSeconds: [5, 120, 20], overlordSeconds: [120, 3600, 600], overlordFirstDelay: [0, 1800, 90], maxObjectives: [4, 40, 18],
};
const COMMAND_MODES = ['SIDES', 'DIRECTOR'];
function commandDefaults() {
  return { enabled: false, overlord: true, overlordMode: 'SIDES', announce: true, ...Object.fromEntries(Object.entries(COMMAND_NUMBERS).map(([k, [, , d]]) => [k, d])) };
}
function validateCommand(v) {
  if (v != null && (typeof v !== 'object' || Array.isArray(v))) fail('Трёхуровневое командование: объект.');
  const c = v || {};
  const flag = (x, def) => (x === undefined ? def : x === true || x === 1);
  const out = { enabled: flag(c.enabled, false), overlord: flag(c.overlord, true), overlordMode: oneOf(c.overlordMode || 'SIDES', COMMAND_MODES, 'Верховный стратег: режим'), announce: flag(c.announce, true) };
  for (const [k, [min, max, def]] of Object.entries(COMMAND_NUMBERS)) out[k] = num(c[k] ?? def, min, max, `Командование: ${k}`, true);
  return out;
}
let catalogCache = null;
function catalog() {
  if (catalogCache) return catalogCache;
  const raw = require(path.join(__dirname, '..', 'a3ue-extender', 'addons', 'maps', 'catalog', 'antistasi-ultimate-v12.0.3-campaign.json'));
  const factions = { Occ: [], Inv: [], Reb: [], Civ: [], Riv: [] };
  for (const f of raw.factionTemplates) if (factions[f.factionSide]) factions[f.factionSide].push({ key: f.key, name: String(f.fields?.name?.value || f.key) });
  for (const list of Object.values(factions)) list.sort((a, b) => a.name.localeCompare(b.name));
  const params = raw.campaignParams.filter(p => p.kind === 'selectable-param' && p.selectorStatus !== 'blocked-ambiguous').map(p => ({
    key: p.key, group: String(p.fields.type?.value || ''), title: String(p.fields.title?.value || p.key),
    values: p.fields.values?.value || [], texts: p.fields.texts?.value || [], default: p.fields.default?.value,
  }));
  catalogCache = { factions, params };
  return catalogCache;
}

const fail = m => { const e = Error(m); e.statusCode = 400; throw e; };
const num = (v, min, max, label, int = false) => {
  const n = Number(v);
  if (!Number.isFinite(n) || n < min || n > max || (int && !Number.isInteger(n))) {
    const shown = v === '' || v === null || v === undefined ? 'пусто' : String(v);
    fail(`${label}: ${int ? 'целое ' : ''}от ${min} до ${max} (сейчас: ${shown}).`);
  }
  return n;
};
const oneOf = (v, list, label) => { if (!list.includes(v)) fail(`${label}: ${list.join(' | ')}.`); return v; };
const text = (v, max, label) => { if (typeof v !== 'string' || v.length > max || /["\r\n\\]/.test(v)) fail(`${label}: строка до ${max} символов без кавычек и переводов строк.`); return v.trim(); };
const point = (v, label) => { if (!Array.isArray(v) || v.length !== 2) fail(`${label}: [x, y].`); return v.map((n, i) => Math.round(num(n, -20000, 80000,`${label}[${i}]`) * 10) / 10); };
const MARKER = /^(airport|milbase|outpost|resource|factory|seaport|control)_[A-Za-z0-9_]{1,40}$/;

function defaultFaction(side, preferred) {
  const list = catalog().factions[side];
  return (list.find(f => preferred.includes(f.key)) || list.find(f => f.key.startsWith('Vanilla')) || list[0])?.key;
}

function defaults(worldId = 'Altis') {
  const t = tpl.template(worldId);
  return validate({
    version: 1, id: crypto.randomBytes(4).toString('hex'), title: `AWX — ${t.worldId}`, worldId: t.worldId, playerSide: 'rebels',
    start: {
      mode: 'new',
      factions: {
        occ: defaultFaction('Occ', ['Vanilla_NATO_Arid']), inv: defaultFaction('Inv', ['Vanilla_CSAT_Arid']),
        reb: defaultFaction('Reb', ['Vanilla_FIA']), civ: defaultFaction('Civ', ['Vanilla_Civ']), riv: defaultFaction('Riv', ['Vanilla_Rivals']),
      },
      params: {}, hr: -1, money: -1, aggressionOcc: -1, aggressionInv: -1, tierMode: 'computed', tierValue: 1, hq: t.hq,
    },
    zones: t.zones.map(z => ({ ...z, enabled: true, garrison: 'auto', garrisonScale: 1, value: z.type === 'airport' || z.type === 'milbase' ? 3 : z.type === 'control' ? 1 : 2 })),
    doctrine: { occupants: {}, invaders: {} },
    conditions: { nativeVictory: true, nativeDefeat: true, timeLimit: 0, timeLimitResult: 'lose', outcomes: [] },
    rebelAI: { tick: 120, maxSquads: 6, squadSize: 8, attackShare: 0.6, aggression: 0.5 },
    strategic: strategicDefaults(),
    build: buildDefaults(),
    missions: missionDefaults(),
    threeTier: commandDefaults(),
    playerFaction: { slots: 6, baseMarker: (['airport', 'milbase', 'outpost'].map(type => t.zones.find(z => z.type === type && z.owner === 'occupants')).find(Boolean) || t.zones.find(z => z.owner === 'occupants') || t.zones[0]).marker },
  });
}

function validateZones(list, t) {
  if (!Array.isArray(list) || list.length > 600) fail('Зоны: список до 600 записей.');
  const native = new Map(t.zones.map(z => [z.marker, z]));
  const seen = new Set();
  return list.map((z, i) => {
    const label = `Зона ${z?.marker || i + 1}`;
    if (!z || typeof z.marker !== 'string' || !(native.has(z.marker) || MARKER.test(z.marker))) fail(`${label}: имя новой зоны по правилам A3U (тип_имя, латиница, цифры, _).`);
    if (seen.has(z.marker)) fail(`${label}: имя повторяется.`);
    seen.add(z.marker);
    const type = z.marker.split('_')[0].toLowerCase();
    if (z.type !== undefined && z.type !== type) fail(`${label}: тип задаётся первым словом имени (${type}).`);
    return {
      marker: z.marker, type, position: point(z.position, `${label}: позиция`),
      size: [num(z.size?.[0] ?? 50, 0.5, 3000, `${label}: размер`), num(z.size?.[1] ?? 50, 0.5, 3000, `${label}: размер`)],
      angle: num(z.angle ?? 0, -360, 360, `${label}: угол`), shape: oneOf(z.shape || 'RECTANGLE', ['RECTANGLE', 'ELLIPSE'], `${label}: форма`),
      owner: oneOf(z.owner, SIDES, `${label}: владелец`), enabled: z.enabled !== false,
      garrison: oneOf(z.garrison || 'auto', GARRISON, `${label}: гарнизон`), garrisonScale: num(z.garrisonScale ?? 1, 0.1, 5, `${label}: масштаб гарнизона`),
      value: num(z.value ?? 1, 1, 3, `${label}: ценность`, true), created: !native.has(z.marker),
    };
  });
}

function validateDoctrine(d, label) {
  const out = {};
  if (d == null) return out;
  if (typeof d !== 'object' || Array.isArray(d)) fail(`${label}: объект.`);
  for (const [k, v] of Object.entries(d)) {
    if (v === null || v === '' || v === undefined) continue;
    if (k === 'allowedTargets') { if (!Array.isArray(v) || v.some(x => !TARGET_TYPES.includes(x))) fail(`${label}: цели — ${TARGET_TYPES.join(', ')}.`); out.allowedTargets = [...new Set(v)]; continue; }
    if (k.startsWith('targetValue_')) { if (!TARGET_TYPES.includes(k.slice(12))) fail(`${label}: неизвестный тип цели ${k}.`); out[k] = num(v, 0, 10000, `${label}: ${k}`); continue; }
    if (!DOCTRINE[k]) fail(`${label}: неизвестное поле ${k}.`);
    out[k] = num(v, DOCTRINE[k][0], DOCTRINE[k][1], `${label}: ${k}`, ['maxWaves', 'attackCost', 'convoyCost'].includes(k));
  }
  return out;
}

const CLASS = /^[A-Za-z0-9_]{1,80}$/;
const classList = (v, label) => {
  if (!Array.isArray(v) || v.length > 20 || v.some(x => typeof x !== 'string' || !CLASS.test(x))) fail(`${label}: список до 20 имён классов (латиница, цифры, _).`);
  return [...new Set(v)];
};

function validateStrategicSide(d, side, label) {
  const base = strategicDefaults()[side];
  if (d != null && (typeof d !== 'object' || Array.isArray(d))) fail(`${label}: объект.`);
  const v = d || {};
  const out = {};
  for (const [k, def] of Object.entries(STRATEGIC_FLAGS)) out[k] = v[k] === undefined ? def : v[k] === true || v[k] === 1;
  for (const [k, [min, max, def]] of Object.entries(STRATEGIC_NUMBERS)) out[k] = num(v[k] ?? def, min, max, `${label}: ${k}`, STRATEGIC_INTS.has(k));
  out.targets = v.targets === undefined ? base.targets : (() => {
    if (!Array.isArray(v.targets) || v.targets.some(x => !STRIKE_TARGETS.includes(x))) fail(`${label}: цели ударов — ${STRIKE_TARGETS.join(', ')}.`);
    return [...new Set(v.targets)];
  })();
  for (const k of STRATEGIC_LISTS) out[k] = v[k] === undefined ? base[k] : classList(v[k], `${label}: ${k}`);
  for (const [flag, list, name] of [['tu95', 'tu95Classes', 'Ту-95'], ['missiles', 'missileLaunchers', 'крылатые ракеты'], ['ballistic', 'ballisticLaunchers', 'баллистические ракеты']]) {
    if (out[flag] && !out[list].length) fail(`${label}: ${name} включены, но список классов ${list} пуст.`);
  }
  if ((out.tu95 || out.missiles || out.ballistic) && !out.targets.length) fail(`${label}: удары включены, но не выбрана ни одна цель.`);
  return out;
}

function validateStrategic(v, playerSide) {
  if (v != null && (typeof v !== 'object' || Array.isArray(v))) fail('Стратегическое оружие: объект.');
  const s = v || {};
  const playerStrikes = s.playerStrikes === true || s.playerStrikes === 1;
  // the radius matters only for player strikes; while they are off a bad value falls back to 300 m
  const radius = Number(s.playerStrikeRadius ?? 300);
  const out = {
    playerStrikes,
    playerStrikeRadius: playerStrikes ? num(s.playerStrikeRadius ?? 300, 50, 3000, 'Удары игрока: радиус базы, м', true)
      : (Number.isInteger(radius) && radius >= 50 && radius <= 3000 ? radius : 300),
    interceptNative: s.interceptNative === undefined ? true : s.interceptNative === true || s.interceptNative === 1,
    strikeTick: num(s.strikeTick ?? 120, 30, 3600, 'Стратегические удары: период ИИ', true),
    strikeDelay: num(s.strikeDelay ?? 600, 0, 7200, 'Стратегические удары: задержка первого удара', true),
    extraRadarClasses: s.extraRadarClasses === undefined ? [] : classList(s.extraRadarClasses, 'Дополнительные классы радаров'),
    occupants: validateStrategicSide(s.occupants, 'occupants', 'Стратегическое оружие оккупантов'),
    invaders: validateStrategicSide(s.invaders, 'invaders', 'Стратегическое оружие захватчиков'),
  };
  if (out.playerStrikes) {
    if (playerSide === 'rebels') fail('Удары игрока: доступны только в варианте «игрок за сторону» (оккупанты или захватчики).');
    const own = out[playerSide];
    if (!own.tu95 && !own.missiles && !own.ballistic) fail('Удары игрока: включите для стороны игрока хотя бы один вид удара (Ту-95, крылатые или баллистические ракеты).');
  }
  return out;
}

function validateOutcome(o, i, zoneNames) {
  const label = `Условие ${i + 1}`;
  if (!o || !RULES[o.type]) fail(`${label}: тип — ${Object.keys(RULES).join(', ')}.`);
  const r = { id: o.id ? text(o.id, 20, `${label}: id`) : `o${i}`, type: o.type, result: oneOf(o.result, ['win', 'lose'], `${label}: исход`), message: o.message ? text(o.message, 200, `${label}: сообщение`) : '' };
  if (o.type === 'controlZones') {
    r.side = oneOf(o.side, SIDES, `${label}: сторона`);
    r.zoneTypes = (o.zoneTypes || []).map(x => oneOf(x, TARGET_TYPES, `${label}: тип зон`));
    r.markers = (o.markers || []).map(m => { if (!zoneNames.has(m)) fail(`${label}: нет зоны ${m}.`); return m; });
    if (!r.zoneTypes.length && !r.markers.length) fail(`${label}: укажите типы зон или конкретные зоны.`);
    r.fraction = num(o.fraction ?? 1, 0.05, 1, `${label}: доля`);
  }
  if (o.type === 'rebelsEliminated') r.maxHr = num(o.maxHr ?? 0, 0, 1000, `${label}: HR`, true);
  if (o.type === 'townSupport') { r.side = oneOf(o.side, RULES.townSupport.side, `${label}: сторона`); r.percent = num(o.percent, 1, 100, `${label}: процент`); }
  if (o.type === 'warTier') r.atLeast = num(o.atLeast, 1, 10, `${label}: уровень`, true);
  if (o.type === 'money') r.atLeast = num(o.atLeast, 1, 10000000, `${label}: деньги`, true);
  if (o.type === 'timeElapsed') r.minutes = num(o.minutes, 1, 100000, `${label}: минуты`, true);
  return r;
}

function validate(value) {
  if (!value || value.version !== 1) fail('Сценарий AWX: версия 1.');
  const t = tpl.template(value.worldId);
  if (typeof value.id !== 'string' || !/^[a-z0-9]{4,24}$/.test(value.id)) fail('Идентификатор сценария: 4–24 латинских строчных букв и цифр.');
  const s = value.start || {};
  const cat = catalog();
  const factions = {};
  for (const slot of FACTION_SLOTS) { const key = s.factions?.[slot]; if (!cat.factions[SLOT_SIDE[slot]].some(f => f.key === key)) fail(`Фракция (${slot}): выберите шаблон стороны ${SLOT_SIDE[slot]}.`); factions[slot] = key; }
  const params = {};
  for (const [k, v] of Object.entries(s.params || {})) { const p = cat.params.find(x => x.key === k); if (!p) fail(`Неизвестный параметр A3U: ${k}.`); if (!p.values.some(x => x === v)) fail(`Параметр ${k}: значения ${p.values.join(', ')}.`); params[k] = v; }
  const zones = validateZones(value.zones, t);
  const enabled = zones.filter(z => z.enabled);
  if (!enabled.length) fail('Нужна хотя бы одна зона.');
  const zoneNames = new Set(enabled.map(z => z.marker));
  const playerSide = oneOf(value.playerSide || 'rebels', PLAYER_SIDES, 'Сторона игрока');
  const c = value.conditions || {};
  const pf = value.playerFaction || {};
  const result = {
    version: 1, id: value.id, revision: Number.isInteger(value.revision) ? value.revision : 0,
    title: text(value.title || `AWX — ${t.worldId}`, 80, 'Название'), worldId: t.worldId, missionClass: t.missionClass, a3uVersion: t.a3uVersion, playerSide,
    start: {
      mode: oneOf(s.mode || 'new', ['new', 'continue'], 'Старт'), factions, params,
      hr: num(s.hr ?? -1, -1, 1000, 'HR', true), money: num(s.money ?? -1, -1, 10000000, 'Деньги', true),
      aggressionOcc: num(s.aggressionOcc ?? -1, -1, 100, 'Агрессия оккупантов'), aggressionInv: num(s.aggressionInv ?? -1, -1, 100, 'Агрессия захватчиков'),
      tierMode: oneOf(s.tierMode || 'computed', TIER_MODES, 'Уровень войны'), tierValue: num(s.tierValue ?? 1, 1, 10, 'Уровень войны', true),
      hq: s.hq ? point(s.hq, 'Штаб повстанцев') : null,
    },
    zones,
    doctrine: { occupants: validateDoctrine(value.doctrine?.occupants, 'Доктрина оккупантов'), invaders: validateDoctrine(value.doctrine?.invaders, 'Доктрина захватчиков') },
    conditions: {
      nativeVictory: c.nativeVictory !== false, nativeDefeat: c.nativeDefeat !== false,
      timeLimit: num(c.timeLimit ?? 0, 0, 100000, 'Лимит времени', true), timeLimitResult: oneOf(c.timeLimitResult || 'lose', ['win', 'lose'], 'Исход по времени'),
      outcomes: (Array.isArray(c.outcomes) ? c.outcomes : []).slice(0, 40).map((o, i) => validateOutcome(o, i, zoneNames)),
    },
    rebelAI: {
      tick: num(value.rebelAI?.tick ?? 120, 30, 1800, 'ИИ повстанцев: период', true), maxSquads: num(value.rebelAI?.maxSquads ?? 6, 1, 20, 'ИИ повстанцев: отрядов', true),
      squadSize: num(value.rebelAI?.squadSize ?? 8, 2, 16, 'ИИ повстанцев: бойцов в отряде', true), attackShare: num(value.rebelAI?.attackShare ?? 0.6, 0, 1, 'ИИ повстанцев: доля атаки'),
      aggression: num(value.rebelAI?.aggression ?? 0.5, 0, 1, 'ИИ повстанцев: агрессивность'),
    },
    playerFaction: { slots: num(pf.slots ?? 6, 1, 16, 'Слотов игрока', true), baseMarker: pf.baseMarker || '' },
    strategic: validateStrategic(value.strategic, playerSide),
    build: validateBuild(value.build),
    missions: validateMissions(value.missions),
    threeTier: validateCommand(value.threeTier),
  };
  if (playerSide !== 'rebels') {
    const own = playerSide;
    const base = enabled.find(z => z.marker === result.playerFaction.baseMarker);
    if (!base || base.owner !== own) fail('База игрока: выберите включённую зону, принадлежащую стороне игрока.');
  }
  return result;
}

module.exports = {
  SIDES, PLAYER_SIDES, FACTION_SLOTS, DOCTRINE, RULES, TARGET_TYPES, catalog, defaults, validate,
  STRATEGIC_NUMBERS, STRATEGIC_FLAGS, STRATEGIC_LISTS, STRIKE_TARGETS, STRATEGIC_CLASSES, strategicDefaults, radarClasses,
  BUILD_TYPES, BUILD_NUMBERS, BUILD_FLAGS, BUILD_POOLS, buildDefaults,
  MISSION_TYPES, MISSION_NUMBERS, MISSION_POOLS, missionDefaults, COMMAND_NUMBERS, COMMAND_MODES, commandDefaults,
};
