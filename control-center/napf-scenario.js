'use strict';
/* Конструктор «Фронт (движок Напфа)»: сценарий → миссия на движке «Напф: линия фронта» + слой «Южного креста».
 *
 * Движок берётся целиком из шаблона templates/southern-cross-front/SouthernCross_Front.australia (одна копия кода
 * на все миссии). Конструктор только копирует его в missions/<папка>.<карта> и дописывает данные сценария:
 *   aw_scenario.sqf   — карта, базы, города и их владельцы, ресурсы сторон, армии (init.sqf грузит его сразу после nf\world.sqf);
 *   aw_layout.json    — то же для ядра генералов (Arma3_MCP, war_maps.py): секторы, базы, стороны;
 *   mission.sqm       — стартовая группа игрока переносится к базе его стороны;
 *   description.ext   — название, стартовое окно выбора сторон и флот по умолчанию.
 *
 * Сценарий (JSON, хранится в data/napf-scenarios):
 *   {version:1, id, title, folder, world, sides: 2|3, startDialog, naval,
 *    supplyMode:'auto'|'air'|'ground', warOnly:bool, frontN, frontCells:[[индекс клетки, 'WEST'|'EAST'|'GUER'], ...],
 *    sides: [{role:'WEST'|'EAST'|'GUER', armaSide:'west'|'east'|'resistance', name, faction, armyId|null,
 *             base:[x,y]|null, income:0.25..4, start:{pool:очки}}],
 *    towns: [{name, position:[x,y], owner:'WEST'|'EAST'|'GUER', sector:bool}]}
 * WEST — всегда лагерь игроков, EAST — их противник, GUER — третья сторона (только при sideCount = 3).
 * При трёх сторонах GUER — полноценный участник фронта (nf\front.sqf, AW_frontSides): свои клетки, секторы, база, захват и выбывание. */
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const ENGINE_DIR = path.join(ROOT, 'templates', 'southern-cross-front', 'SouthernCross_Front.australia');
const ENGINE_WORLD = 'australia';
const ENGINE_PLAYER_START = [6860, 18240];   // где стоит группа игрока в mission.sqm шаблона

const ROLES = ['WEST', 'EAST', 'GUER'];
const ROLE_LABEL = {WEST: 'Игроки', EAST: 'Противник', GUER: 'Третья сила'};
const ARMA_SIDES = {west: 1, east: 0, resistance: 2};
const ARMY_SIDE = {west: 'west', east: 'east', resistance: 'green'};
// пулы экономики движка (nf\config.sqf, NF_econ) и их стартовые очки по умолчанию
const POOLS = [
  ['man', 'Живая сила', 900], ['light', 'Лёгкая бронетехника', 1800], ['heavy', 'Тяжёлая бронетехника', 2400],
  ['arty', 'Артиллерия', 2000], ['mlrs', 'РСЗО и ракеты', 2000], ['eng', 'Инженерные машины', 800],
  ['air', 'Авиация', 3000], ['static', 'Стационарные ПВО и орудия', 2200],
  ['a_ground', 'БК наземной техники', 500], ['a_ad', 'БК ПВО', 500], ['a_arty', 'БК артиллерии', 700], ['a_air', 'БК авиации', 700]
];
const POOL_KEYS = POOLS.map(p => p[0]);
const MAX_TOWNS = 400, MAX_SECTORS = 40;
const LOC_RANK = {NameCityCapital: 0, NameCity: 1, Airport: 2, NameVillage: 3, NameLocal: 4, Hill: 5, NameMarine: 9};

const sqfString = s => '"' + String(s).replace(/[\r\n]+/g, ' ').replace(/"/g, '""') + '"';
const sqf = v => Array.isArray(v) ? '[' + v.map(sqf).join(', ') + ']' : typeof v === 'string' ? sqfString(v) : typeof v === 'boolean' ? String(v) : String(Math.round(v * 1000) / 1000);
const hashmap = obj => 'createHashMapFromArray [' + Object.entries(obj).map(([k, v]) => `[${sqfString(k)}, ${v}]`).join(', ') + ']';
const round = n => Math.round(n);
const isClass = id => typeof id === 'string' && /^[A-Za-z0-9_]{1,128}$/.test(id);

function text(value, name, max) {
  if (typeof value !== 'string' || /[\u0000-\u001f\u007f]/.test(value)) throw Error(name + ': некорректный текст.');
  const s = value.trim();
  if (!s || s.length > max) throw Error(`${name}: от 1 до ${max} знаков.`);
  return s;
}
function point(p, size, name) {
  if (!Array.isArray(p) || p.length !== 2 || p.some(n => !Number.isFinite(n) || n < 0 || n > size)) throw Error(name + ': точка за пределами карты.');
  return [round(p[0]), round(p[1])];
}
function worldOf(worlds, id) {
  const w = worlds.find(x => x.id === id) || worlds.find(x => typeof id === 'string' && x.id.toLowerCase() === id.toLowerCase());
  if (!w) throw Error('Карта не найдена среди установленных: ' + id);
  return w;
}
const armaWorld = w => w.world || w.id;
const SUPPLY_MODES = ['auto', 'air', 'ground'];
/* Параметры WarKit (лобби миссии, class Params в description.ext движка): их значения по умолчанию задаёт сценарий.
 * Те, что уже настраиваются отдельными полями конструктора, сюда не входят. */
const OWN_PARAMS = new Set(['SX_setup', 'SX_naval', 'SX_jobs', 'SX_supply']);
/* Режимы конструктора на одном движке: «Фронт» и «Антистасис». В Антистасисе роль WEST (лагерь игроков) — повстанцы,
 * EAST — оккупанты, GUER — захватчики; настройки Антистасиса — параметры лобби AS_* того же description.ext. */
const MODES = ['front', 'antistasi'];
const AS_PREFIX = 'AS_';
const AS_FIELDS = {aggro: 'AS_aggro', warLevel: 'AS_warLevel', hr: 'AS_hr', undercover: 'AS_undercover', recruit: 'AS_recruit', qrf: 'AS_qrf'};
const AS_FLAGS = new Set(['undercover', 'recruit', 'qrf']);
const MODE_ROLE_LABEL = {front: ROLE_LABEL, antistasi: {WEST: 'Повстанцы', EAST: 'Оккупанты', GUER: 'Захватчики'}};
let paramsCache = null, asCache = null;
function engineParams(engineDir = ENGINE_DIR) {
  return allParams(engineDir).filter(p => !OWN_PARAMS.has(p.name) && !p.name.startsWith(AS_PREFIX));
}
/* Параметры лобби режима «Антистасис» (AS_*): ключ поля сценария → параметр. */
function antistasiParams(engineDir = ENGINE_DIR) {
  if (asCache && engineDir === ENGINE_DIR) return asCache;
  const all = allParams(engineDir);
  const out = Object.entries(AS_FIELDS).map(([key, name]) => { const p = all.find(x => x.name === name); return p && {...p, key, flag: AS_FLAGS.has(key)}; }).filter(Boolean);
  if (engineDir === ENGINE_DIR) asCache = out;
  return out;
}
function antistasiDefaults(engineDir = ENGINE_DIR) {
  return Object.fromEntries(antistasiParams(engineDir).map(p => [p.key, p.flag ? p.default === 1 : p.default]));
}
function allParams(engineDir = ENGINE_DIR) {
  if (paramsCache && engineDir === ENGINE_DIR) return paramsCache;
  const ext = fs.readFileSync(path.join(engineDir, 'description.ext'), 'utf8').replace(/\r/g, '');
  const start = ext.search(/class Params\s*\{/);
  const out = [];
  if (start >= 0) {
    const re = /class (\w+)\s*\{([\s\S]*?)\n\s*\};/g;
    re.lastIndex = ext.indexOf('{', start) + 1;
    let m;
    while ((m = re.exec(ext))) {
      const body = m[2];
      const title = (body.match(/title\s*=\s*"((?:[^"]|"")*)"/) || [])[1];
      const values = (body.match(/values\[\]\s*=\s*\{([^}]*)\}/) || [])[1];
      const texts = (body.match(/texts\[\]\s*=\s*\{([^}]*)\}/) || [])[1];
      const def = (body.match(/default\s*=\s*(-?\d+)/) || [])[1];
      if (!title || values === undefined || def === undefined) break;   // вышли за class Params
      out.push({name: m[1], title: title.replace(/""/g, '"'), values: values.split(',').map(x => Number(x.trim())),
        texts: texts ? [...texts.matchAll(/"((?:[^"]|"")*)"/g)].map(x => x[1].replace(/""/g, '"')) : [], default: Number(def)});
    }
  }
  if (engineDir === ENGINE_DIR) paramsCache = out;
  return out;
}

/* Сетка фронта движка для карты: размер клетки (как NF_mcfg "cell" в aw_scenario.sqf) и клеток по стороне (NF_gN). */
function frontGrid(size) {
  const cell = Math.max(200, Math.ceil(size / 32));
  return {cell, n: Math.ceil(size / cell)};
}

/* Черновик для карты: две стороны, базы у краёв, города карты поделены по ближайшей базе. */
function blank(world, sideCount = 2, mode = 'front') {
  const size = world.size, mid = size / 2, as = mode === 'antistasi';
  const bases = {WEST: [round(size * 0.2), round(mid)], EAST: [round(size * 0.8), round(mid)], GUER: [round(mid), round(size * 0.8)]};
  const roles = sideCount === 3 ? ROLES : ROLES.slice(0, 2);
  // Антистасис: повстанцы — независимые с малым запасом (укрытие вместо базы), оккупанты — запад, захватчики — восток
  const arma = as ? {WEST: 'resistance', EAST: 'west', GUER: 'east'} : {WEST: 'west', EAST: 'east', GUER: 'resistance'};
  const names = as ? {WEST: 'Повстанцы', EAST: 'Оккупанты', GUER: 'Захватчики'} : {WEST: 'Синие', EAST: 'Красные', GUER: 'Зелёные'};
  const sides = roles.map(role => ({
    role, armaSide: arma[role], name: names[role], faction: '', armyId: null,
    base: bases[role], income: as && role === 'WEST' ? 0.5 : 1,
    start: Object.fromEntries(POOLS.map(([k, , v]) => [k, as && role === 'WEST' ? round(v * 0.25) : v]))
  }));
  // у повстанцев на старте нет городов: карта поделена между оккупантами (и захватчиками)
  const towns = autoTowns(world, as ? sides.filter(s => s.role !== 'WEST') : sides);
  const out = {version: 1, mode, title: (as ? 'Антистасис · ' : 'Фронт · ') + (world.label || world.id),
    folder: (as ? 'AW_Antistasi_' : 'AW_Front_') + String(world.id).replace(/[^A-Za-z0-9_]/g, ''),
    world: world.id, sideCount, startDialog: false, naval: !as && String(world.id).toLowerCase() === ENGINE_WORLD,
    supplyMode: 'auto', warOnly: false, frontN: frontGrid(world.size).n, frontCells: [], sides, towns};
  if (as) out.antistasi = antistasiDefaults();
  return out;
}

/* Города карты (dist/worlds.json → locations) → территории: владелец — сторона ближайшей базы, секторы — крупнейшие. */
function autoTowns(world, sides, {sectorsPerSide = 8} = {}) {
  const locs = (world.locations || []).filter(l => l && typeof l.name === 'string' && l.name.trim() && Array.isArray(l.position) && (LOC_RANK[l.type] ?? 9) <= 4);
  const seen = new Set(), rows = [];
  for (const l of locs.sort((a, b) => (LOC_RANK[a.type] ?? 9) - (LOC_RANK[b.type] ?? 9))) {
    const name = l.name.trim().slice(0, 60), key = name.toLowerCase();
    if (seen.has(key) || rows.length >= MAX_TOWNS) continue;
    seen.add(key);
    const position = [round(l.position[0]), round(l.position[1])];
    rows.push({name, position, owner: nearestSide(position, sides), sector: false, rank: LOC_RANK[l.type] ?? 9});
  }
  markSectors(rows, sides, sectorsPerSide);
  return rows.map(({rank, ...t}) => t);
}
function nearestSide(p, sides) {
  let best = sides[0].role, d = Infinity;
  for (const s of sides) if (s.base) { const dd = Math.hypot(p[0] - s.base[0], p[1] - s.base[1]); if (dd < d) { d = dd; best = s.role; } }
  return best;
}
/* Секторы ядра — поровну у сторон фронта (WEST, EAST): самые крупные города, ближе к линии соприкосновения. */
function markSectors(towns, sides, perSide) {
  for (const t of towns) t.sector = false;
  for (const role of sides.map(s => s.role)) {
    const own = towns.filter(t => t.owner === role).sort((a, b) => (a.rank ?? 0) - (b.rank ?? 0));
    for (const t of own.slice(0, perSide)) t.sector = true;
  }
}

/* Проверка и приведение сценария. armies — {get(id)} из armies-store (может быть null: тогда armyId не проверяется). */
function validate(input, {worlds = [], armies = null} = {}) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw Error('Некорректный сценарий.');
  const w = worldOf(worlds, input.world), size = w.size;
  const v = {version: 1, world: w.id};
  if (input.id !== undefined) v.id = input.id;
  if (input.revision !== undefined) v.revision = input.revision;
  v.title = text(input.title, 'Название', 80);
  v.folder = String(input.folder || '').trim();
  if (!/^[A-Za-z0-9_]{3,60}$/.test(v.folder)) throw Error('Папка миссии: латиница, цифры и _, от 3 до 60 знаков.');
  v.sideCount = input.sideCount === 3 ? 3 : input.sideCount === 2 ? 2 : (() => { throw Error('Сторон может быть 2 или 3.'); })();
  v.startDialog = input.startDialog === true;
  v.naval = input.naval === true;
  v.supplyMode = SUPPLY_MODES.includes(input.supplyMode) ? input.supplyMode : 'auto';
  v.warOnly = input.warOnly === true;
  v.mode = input.mode === undefined ? 'front' : MODES.includes(input.mode) ? input.mode : (() => { throw Error('Режим: front или antistasi.'); })();
  const asMode = v.mode === 'antistasi';
  if (asMode) {
    v.antistasi = {};
    const a = input.antistasi && typeof input.antistasi === 'object' && !Array.isArray(input.antistasi) ? input.antistasi : {};
    for (const p of antistasiParams()) {
      const raw = a[p.key];
      if (p.flag) { v.antistasi[p.key] = raw === undefined ? p.default === 1 : raw === true || raw === 1; continue; }
      const n = raw === undefined || raw === null || raw === '' ? p.default : Number(raw);
      if (!p.values.includes(n)) throw Error(`Антистасис, «${p.title}»: недопустимое значение ${raw}.`);
      v.antistasi[p.key] = n;
    }
  }
  const LABEL = MODE_ROLE_LABEL[v.mode];
  // параметры WarKit: только известные имена и допустимые значения
  v.params = {};
  if (input.params && typeof input.params === 'object' && !Array.isArray(input.params)) {
    for (const p of engineParams()) {
      const x = input.params[p.name];
      if (x === undefined || x === null || x === '') continue;
      if (!p.values.includes(Number(x))) throw Error(`Параметр «${p.title}»: недопустимое значение ${x}.`);
      v.params[p.name] = Number(x);
    }
  }
  if (!Array.isArray(input.sides)) throw Error('Нет списка сторон.');
  const roles = ROLES.slice(0, v.sideCount);
  v.sides = roles.map(role => {
    const s = input.sides.find(x => x && x.role === role);
    if (!s) throw Error(`Не задана сторона «${LABEL[role]}».`);
    if (!(s.armaSide in ARMA_SIDES)) throw Error(`${LABEL[role]}: неизвестная сторона Arma.`);
    const out = {role, armaSide: s.armaSide, name: text(s.name, LABEL[role] + ': название', 40)};
    out.faction = s.faction ? String(s.faction).trim() : '';
    if (out.faction && !isClass(out.faction)) throw Error(`${ROLE_LABEL[role]}: некорректный класс фракции.`);
    out.armyId = s.armyId || null;
    if (out.armyId && armies) {
      const army = armies.get(out.armyId);
      if (army.side !== ARMY_SIDE[out.armaSide]) throw Error(`${ROLE_LABEL[role]}: армия «${army.name}» собрана для другой стороны.`);
    }
    out.base = point(s.base, size, ROLE_LABEL[role] + ': база');
    const income = Number(s.income ?? 1);
    if (!Number.isFinite(income) || income < 0.25 || income > 4) throw Error(`${ROLE_LABEL[role]}: доход — от 0,25 до 4.`);
    out.income = Math.round(income * 100) / 100;
    out.start = {};
    for (const [k, , def] of POOLS) {
      const n = s.start?.[k] ?? def;
      if (!Number.isInteger(n) || n < 0 || n > 50000) throw Error(`${ROLE_LABEL[role]}: ресурс «${k}» — целое от 0 до 50000.`);
      out.start[k] = n;
    }
    return out;
  });
  const used = v.sides.map(s => s.armaSide);
  if (new Set(used).size !== used.length) throw Error('У сторон сценария должны быть разные стороны Arma.');
  if (Math.hypot(v.sides[0].base[0] - v.sides[1].base[0], v.sides[0].base[1] - v.sides[1].base[1]) < 3000) throw Error('Базы игроков и противника ближе 3 км друг к другу.');
  if (!Array.isArray(input.towns) || input.towns.length > MAX_TOWNS) throw Error(`Территории: до ${MAX_TOWNS} точек.`);
  const names = new Set();
  v.towns = input.towns.map((t, i) => {
    const name = text(t?.name, `Точка ${i + 1}`, 60);
    if (names.has(name.toLowerCase())) throw Error('Повтор имени точки: ' + name);
    names.add(name.toLowerCase());
    if (!roles.includes(t.owner)) throw Error(`${name}: владелец — одна из сторон сценария.`);
    const sector = t.sector === true;
    return {name, position: point(t.position, size, name), owner: t.owner, sector};
  });
  for (const role of roles) {
    if (asMode && role === 'WEST') continue;   // повстанцы начинают без городов — только укрытие (база)
    if (!v.towns.some(t => t.owner === role)) throw Error(`У стороны «${v.sides.find(s => s.role === role).name}» нет ни одной территории.`);
    if (!v.towns.some(t => t.owner === role && t.sector)) throw Error(`У стороны «${v.sides.find(s => s.role === role).name}» нет сектора фронта.`);
  }
  if (v.towns.filter(t => t.sector).length > MAX_SECTORS) throw Error(`Секторов фронта не больше ${MAX_SECTORS}.`);
  // нарисованный стартовый фронт: клетки сетки движка и их хозяева; остальные клетки — по ближайшей территории
  const grid = frontGrid(size);
  v.frontN = grid.n;
  const cells = new Map();
  if (input.frontCells !== undefined) {
    if (!Array.isArray(input.frontCells)) throw Error('Фронт: некорректный список клеток.');
    if (input.frontN !== undefined && input.frontN !== grid.n) throw Error(`Фронт нарисован для сетки ${input.frontN}×${input.frontN}, а у карты ${grid.n}×${grid.n}.`);
    for (const x of input.frontCells) {
      if (!Array.isArray(x) || x.length !== 2 || !Number.isInteger(x[0]) || x[0] < 0 || x[0] >= grid.n * grid.n) throw Error('Фронт: клетка за пределами сетки.');
      if (!roles.includes(x[1])) throw Error('Фронт: хозяин клетки — одна из сторон сценария.');
      cells.set(x[0], x[1]);
    }
  }
  v.frontCells = [...cells].sort((a, b) => a[0] - b[0]);
  return v;
}

/* Классы армии стороны (пехота + техника + стационарное) для состава миссии. */
function armyClasses(side, armies) {
  if (!side.armyId || !armies) return [];
  const a = armies.get(side.armyId);
  return [...(a.infantry || []), ...(a.vehicles || []), ...(a.statics || [])].filter(isClass);
}
function armyFaction(side, armies) {
  if (side.faction) return side.faction;
  if (!side.armyId || !armies) return '';
  const f = armies.get(side.armyId).faction;
  return isClass(f) ? f : '';
}

/* Текст aw_scenario.sqf. Грузится на сервере и клиентах после nf\config.sqf и nf\world.sqf и заменяет их данные. */
function scenarioSqf(v, world, {armies = null} = {}) {
  const size = world.size, scale = size / 40960;
  const by = Object.fromEntries(v.sides.map(s => [s.role, s]));
  const towns = [...v.towns].sort((a, b) => (b.sector - a.sector));   // движок: секторы ядра — первыми
  const lines = [
    `// Сценарий конструктора Architect War: «${v.title.replace(/[\r\n]/g, ' ')}». Создано автоматически — правьте сценарий в панели, а не этот файл.`,
    `// Карта ${armaWorld(world)} (${size} м), сторон ${v.sideCount}. Грузится init.sqf сразу после nf\\config.sqf и nf\\world.sqf.`,
    `AW_scenarioTitle = ${sqfString(v.title)};`,
    `AW_mode = ${sqfString(v.mode || 'front')};          // front — фронт сторон; antistasi — повстанцы (роль WEST) против оккупантов (nf\\wk_antistasi.sqf)`,
    `if (toLower worldName != ${sqfString(String(armaWorld(world)).toLowerCase())}) then { diag_log text format ["AW|SCENARIO|миссия собрана для карты %1, а запущена на %2", ${sqfString(armaWorld(world))}, worldName] };`,
    '',
    '// ---- карта и базы ----',
    `NF_mcfg set ["sides", ["WEST", "EAST"]];`,
    `NF_mcfg set ["base", ${hashmap(Object.fromEntries(v.sides.map(s => [s.role, sqf(s.base)])))}];`,
    `NF_mcfg set ["playerStart", ${sqf([by.WEST.base[0] - 36, by.WEST.base[1] + 60])}];`,
    `NF_mcfg set ["cell", ${Math.max(200, Math.ceil(size / 32))}];          // сетка фронта 32×32, как на Напфе`,
    `NF_mcfg set ["townPush", ${Math.max(1200, round(5000 * scale))}];`,
    `NF_mcfg set ["baseRadius", ${Math.max(400, round(900 * Math.sqrt(scale)))}];`,
    `AW_bases = ${hashmap(Object.fromEntries(v.sides.map(s => [s.role, sqf(s.base)])))};`,
    '',
    '// ---- территории: [имя, [x, y], владелец на старте, сектор ядра]; секторы — первыми ----',
    'NF_towns = [',
    towns.map(t => `    [${sqfString(t.name)}, ${sqf(t.position)}, ${sqfString(t.owner)}, ${t.sector}]`).join(',\n'),
    '];'
  ];
  if (String(world.id).toLowerCase() !== ENGINE_WORLD) {
    lines.push('', '// другая карта: точки «Южного креста» (аэродромы, моря, ВМБ, места событий) не годятся — аэродромы движок читает из конфига карты',
      'SX_airports = [];', 'SX_seas = [];', 'SX_navalBases = [];', 'SX_poi = [];');
  }
  lines.push('', '// ---- стороны ----',
    `AW_sideCount = ${v.sideCount};`,
    `AW_thirdForce = ${v.sideCount === 3};          // ячейки и налёты третьей стороны в её городах`,
    `AW_frontSides = ${sqf(v.sides.map(s => s.role))};   // участники линии фронта (nf\\front.sqf)`,
    `AW_sideNames = ${hashmap(Object.fromEntries(v.sides.map(s => [s.role, sqfString(s.name)])))};`);
  const code = {WEST: 1, EAST: 2, GUER: 3};
  const cells = v.frontCells || [];
  lines.push('', '// ---- режим и снабжение ----',
    `AW_warOnly = ${v.warOnly === true};          // true — «только война»: без побочных заданий и операций`,
    `AW_supplyMode = ${sqfString(v.supplyMode || 'auto')};   // auto — грузовик от края карты, если карта меньше 12 км или у базы нет аэродрома`,
    '', `// ---- стартовая линия фронта, нарисованная в конструкторе: [индекс клетки, код стороны 1 WEST / 2 EAST / 3 GUER] (${cells.length} клеток) ----`,
    `AW_frontN = ${v.frontN || frontGrid(size).n};`,
    `AW_frontCells = [${cells.map(([i, r]) => `[${i},${code[r]}]`).join(',')}];`);
  const def = [['sideW', ARMA_SIDES[by.WEST.armaSide]], ['sideE', ARMA_SIDES[by.EAST.armaSide]], ['mode', 'army'], ['origin', '']];
  const fac = {WEST: 'facP', EAST: 'facE', GUER: 'facG'};
  for (const s of v.sides) { const f = armyFaction(s, armies); if (f) def.push([fac[s.role], f]); }
  lines.push(`AW_setupDefault = ${sqf(def)};`);
  if (v.mode === 'antistasi') {
    const a = v.antistasi || {};
    lines.push('', '// ---- Антистасис: значения по умолчанию (в лобби — параметры AS_*) ----',
      `AW_antistasi = ${hashmap(Object.fromEntries(Object.entries(a).map(([k, x]) => [k, typeof x === 'boolean' ? String(x) : sqf(x)])))};`);
  }
  const arm = Object.fromEntries(v.sides.map(s => [s.role, armyClasses(s, armies)]).filter(([, c]) => c.length));
  lines.push(`AW_armies = ${hashmap(Object.fromEntries(Object.entries(arm).map(([k, c]) => [k, sqf(c)])))};`);
  lines.push('', '// ---- ресурсы сторон: стартовые очки пулов и множитель рейсов снабжения ----',
    `NF_econSide = ${hashmap(Object.fromEntries(v.sides.filter(s => s.role !== 'GUER').map(s => [s.role, hashmap(Object.fromEntries(POOL_KEYS.map(k => [k, s.start[k]])))])))};`,
    `NF_econIncome = ${hashmap(Object.fromEntries(v.sides.filter(s => s.role !== 'GUER').map(s => [s.role, sqf(s.income)])))};`);
  lines.push('', 'diag_log text format ["AW|SCENARIO|%1: карта %2, сторон %3, территорий %4 (секторов %5)", AW_scenarioTitle, worldName, AW_sideCount, count NF_towns, {_x select 3} count NF_towns];', '');
  return lines.join('\n');
}

/* aw_layout.json — раскладка для ядра генералов (Arma3_MCP). Формат war_maps.py здесь не известен: файл — данные для переноса. */
function layout(v, world) {
  return {
    format: 'war-architect-napf-layout/1', title: v.title, world: armaWorld(world), worldSize: world.size, sideCount: v.sideCount,
    sides: v.sides.map(s => ({role: s.role, armaSide: s.armaSide, name: s.name, base: s.base, income: s.income})),
    sectors: v.towns.filter(t => t.sector).map(t => ({name: t.name, position: t.position, owner: t.owner})),
    frontSides: v.sides.map(s => s.role), playerRole: 'WEST', mode: v.mode || 'front', ...(v.mode === 'antistasi' ? {antistasi: v.antistasi} : {}),
    warOnly: v.warOnly === true, supplyMode: v.supplyMode || 'auto',
    front: {n: v.frontN || frontGrid(world.size).n, cell: frontGrid(world.size).cell, cells: v.frontCells || []},
    bases: Object.fromEntries(v.sides.map(s => [s.role, s.base]))
  };
}

function copyDir(from, to) {
  fs.mkdirSync(to, {recursive: true});
  for (const e of fs.readdirSync(from, {withFileTypes: true})) {
    const a = path.join(from, e.name), b = path.join(to, e.name);
    if (e.isDirectory()) copyDir(a, b); else fs.copyFileSync(a, b, fs.constants.COPYFILE_EXCL);
  }
}

/* mission.sqm: всё, что стоит в шаблоне у Перта, переносится к базе игроков (сдвиг x и y, высота как есть). */
function moveSqm(textSqm, to) {
  const dx = to[0] - ENGINE_PLAYER_START[0], dy = to[1] - ENGINE_PLAYER_START[1];
  return textSqm.replace(/position\[\]=\{([-\d.]+),([-\d.]+),([-\d.]+)\};/g, (m, x, z, y) =>
    `position[]={${Math.round((Number(x) + dx) * 1000) / 1000},${z},${Math.round((Number(y) + dy) * 1000) / 1000}};`);
}

function setParamDefault(ext, cls, value) {
  const re = new RegExp(`(class ${cls}\\s*\\{[\\s\\S]*?default\\s*=\\s*)-?\\d+(\\s*;)`);
  if (!re.test(ext)) throw Error('В description.ext шаблона нет параметра ' + cls);
  return ext.replace(re, `$1${value}$2`);
}

/* Собрать миссию. Существующую папку не перезаписывает. */
function build(input, {worlds, armies = null, missionsDir = path.join(ROOT, 'missions'), engineDir = ENGINE_DIR} = {}) {
  const v = validate(input, {worlds, armies}), world = worldOf(worlds, v.world);
  if (!fs.existsSync(path.join(engineDir, 'init.sqf'))) throw Error('Нет движка Напфа: ' + engineDir);
  const target = path.join(path.resolve(missionsDir), v.folder + '.' + armaWorld(world));
  if (path.dirname(target) !== path.resolve(missionsDir)) throw Error('Недопустимое имя папки.');
  if (fs.existsSync(target)) throw Error('Папка уже есть: ' + target + '. Выберите другое имя.');
  copyDir(engineDir, target);
  const by = Object.fromEntries(v.sides.map(s => [s.role, s]));
  fs.writeFileSync(path.join(target, 'aw_scenario.sqf'), '﻿' + scenarioSqf(v, world, {armies}));
  fs.writeFileSync(path.join(target, 'aw_layout.json'), JSON.stringify(layout(v, world), null, 2) + '\n');
  const sqmFile = path.join(target, 'mission.sqm');
  fs.writeFileSync(sqmFile, moveSqm(fs.readFileSync(sqmFile, 'utf8'), [by.WEST.base[0] - 36, by.WEST.base[1] + 60]));
  const descFile = path.join(target, 'description.ext');
  const name = sqfString(v.title);
  let ext = fs.readFileSync(descFile, 'utf8')
    .replace(/^(\s*onLoadName\s*=\s*)"(?:[^"]|"")*"/m, `$1${name}`)
    .replace(/^(\s*briefingName\s*=\s*)"(?:[^"]|"")*"/m, `$1${name}`)
    .replace(/^(\s*onLoadMission\s*=\s*)"(?:[^"]|"")*"/m, `$1${sqfString(v.sides.map(s => s.name).join(' · ') + (v.mode === 'antistasi' ? '. Антистасис на движке WarKit, сценарий Architect War.' : '. Фронт на движке Напфа, сценарий Architect War.'))}`);
  ext = setParamDefault(ext, 'SX_setup', v.startDialog ? 1 : 0);
  ext = setParamDefault(ext, 'SX_naval', v.naval ? 1 : 0);
  ext = setParamDefault(ext, 'SX_jobs', v.warOnly ? 0 : 1);
  ext = setParamDefault(ext, 'SX_supply', SUPPLY_MODES.indexOf(v.supplyMode || 'auto'));
  for (const [name, value] of Object.entries(v.params || {})) ext = setParamDefault(ext, name, value);
  if (v.mode === 'antistasi') for (const p of antistasiParams(engineDir)) {
    const x = v.antistasi[p.key];
    ext = setParamDefault(ext, p.name, p.flag ? (x ? 1 : 0) : x);
  }
  fs.writeFileSync(descFile, ext);
  return {path: target, folder: path.basename(target), world: armaWorld(world), mode: v.mode || 'front', towns: v.towns.length, sectors: v.towns.filter(t => t.sector).length, sideCount: v.sideCount};
}

module.exports = {ROLES, ROLE_LABEL, MODE_ROLE_LABEL, MODES, ARMA_SIDES, POOLS, ENGINE_DIR, SUPPLY_MODES, frontGrid, engineParams, antistasiParams, antistasiDefaults, blank, autoTowns, validate, scenarioSqf, layout, moveSqm, build};
