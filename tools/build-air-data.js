'use strict';
// Справочники data/realworld/*.json → таблица для игры templates/modules/aw_airdata.sqf.
//   node tools/build-air-data.js                 собрать таблицу и сверить шаблоны классов с индексом модов
//   node tools/build-air-data.js --no-index      только таблица
//   node tools/build-air-data.js --merge --no-index  объединить локальные справочники и собрать таблицу
//   node tools/build-air-data.js --index <файл>  другой индекс (по умолчанию Arma3_MCP\state\arma_index.sqlite или AW_ARMA_INDEX)
// Таблица — производный файл: руками не править. Реальные данные в неё идут как есть (км, м², М); в игровые метры их
// переводит уже модуль aw_airdefense.sqf через коэффициент баланса из настроек (AW_cfg "adBalance").
const fs = require('node:fs');
const path = require('node:path');
const model = require('../control-center/air-combat-model');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'templates', 'modules', 'aw_airdata.sqf');
const COVERAGE = path.join(model.DATA_DIR, 'arma-coverage.json');
const DEFAULT_INDEX = process.env.AW_ARMA_INDEX || 'G:\\Desktop\\ИИ\\Arma3_MCP\\state\\arma_index.sqlite';
const MODES = {exact: 0, prefix: 1, suffix: 2, contains: 3};

// значение JS → литерал SQF
function sqf(value) {
  if (value === null || value === undefined) return '0';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') { if (!Number.isFinite(value)) throw Error('Нечисловое значение в таблице'); return String(value); }
  if (typeof value === 'string') return '"' + value.replace(/"/g, '""').replace(/[\r\n]+/g, ' ') + '"';
  if (Array.isArray(value)) return '[' + value.map(sqf).join(', ') + ']';
  return 'createHashMapFromArray [' + Object.entries(value).map(([k, v]) => '[' + sqf(k) + ', ' + sqf(v) + ']').join(', ') + ']';
}
const pkRow = pk => model.TARGET_CLASSES.map(c => pk[c] ?? 0);

function tables(data) {
  const D = model.DEFAULTS;
  const vehicleMunitions = data.missiles.filter(m => m.armaKind === 'vehicle');
  const aircraft = [
    ...data.aircraft.map(a => ({id: a.id, name: a.name, ad: model.targetClassOfAircraft(a), kind: a.kind, rcs: model.rcsOf(a),
      exp: a.expendablesTotal ?? 0, decoys: a.towedDecoys ?? (model.cmTypes(a).includes('towed_decoy') ? D.towedDecoyFallback : 0), cm: model.cmTypes(a).filter(t => D.cmEffect[t]), src: a})),
    ...vehicleMunitions.map(m => ({id: m.id, name: m.name, ad: 'drone', kind: 'loitering', rcs: model.rcsOf(m), exp: 0, decoys: 0, cm: [], src: m}))
  ];
  const missiles = data.missiles.filter(m => m.armaKind !== 'vehicle').map(m => ({
    id: m.id, name: m.name, cls: m.class, ad: model.targetClassOfMissile(m) || '', seeker: m.seeker, fam: D.seekerFamily[m.seeker] || 'none',
    rangeKm: m.rangeKm ?? 0, seekKm: m.seekerRangeKm ?? 0, lobl: D.lockBeforeLaunch.includes(m.seeker), mach: m.speedMach ?? 0,
    man: D.maneuverFactor[m.terminalManeuver] ?? 1, pen: !!m.penaids, rcs: model.rcsOf(m), src: m}));
  const systems = data.systems.map(s => ({
    id: s.id, name: s.name, tier: s.tier, rangeKm: s.rangeKm, rangeM: 0, altMin: s.altitudeMinM ?? 0, altMax: s.altitudeMaxM ?? 0,
    radar: s.radar.type, radarKm: s.radar.detectionRangeKm ?? (s.radar.type === 'none' ? 0 : s.rangeKm * D.radarFallbackFactor), radarM: 0,
    optKm: s.opticalRangeKm ?? D.opticalFallbackKm, optM: 0,
    ch: model.channelsOf(s), ready: s.missilesReady ?? 0, vmax: s.targetMaxSpeedMs ?? 0, guid: s.guidance ?? D.guidanceFallback, gun: s.guidance === 'gun',
    pk: pkRow(s.pkSingleShot), src: s}));
  const generic = data.generic.systems.map(s => ({
    id: s.id, name: s.name, tier: s.tier, rangeKm: 0, rangeM: s.gameRangeM, altMin: s.altitudeMinM ?? 0, altMax: s.altitudeMaxM ?? 0,
    radar: s.radarType, radarKm: 0, radarM: s.gameRadarM, optKm: 0, optM: s.gameOpticalM, ch: s.channels, ready: s.missilesReady ?? 0, vmax: 0,
    guid: s.guidance, gun: s.guidance === 'gun', pk: pkRow(s.pkSingleShot)}));
  const radars = data.radars.map(r => ({id: r.id, name: r.name, km: r.detectionRangeKm ?? 0, src: r}));
  return {aircraft, missiles, systems, radars, generic};
}

// [[режим, текст, номер строки], ...] — самые длинные (точные) шаблоны первыми
function matchers(rows) {
  const out = [];
  rows.forEach((row, index) => { for (const p of model.armaPatterns(row.src)) { const parsed = model.parsePattern(p); out.push([MODES[parsed.mode], parsed.text, index]); } });
  return out.map((m, i) => [m, i]).sort((a, b) => b[0][1].length - a[0][1].length || a[1] - b[1]).map(x => x[0]);
}
const strip = rows => rows.map(({src, ...row}) => row);
const block = (name, rows) => '    [' + sqf(name) + ', [\n' + rows.map(r => '        ' + sqf(r)).join(',\n') + '\n    ]]';

function render(data) {
  const errors = model.validate(data);
  if (errors.length) throw Error('Справочники не прошли проверку:\n' + errors.join('\n'));
  const t = tables(data), D = model.DEFAULTS, B = model.BALANCE_DEFAULT;
  const coef = {
    noRadar: pkRow(D.noRadarPk), refMach: pkRow(D.classRefMach), hard: D.hardClasses.map(c => model.TARGET_CLASSES.indexOf(c)),
    rcsRef: D.rcsReferenceM2, rcsMax: D.rcsFactorMax, antenna: D.antennaHeightM, opticalKm: D.opticalFallbackKm, opticalSector: D.opticalSectorDeg,
    speedPenalty: D.speedPenalty, speedMin: D.speedFactorMin, speedMax: D.speedFactorMax, penaids: D.penaidsFactor, saturation: D.saturationPenalty,
    edgeStart: D.edgeStart, edgeFactor: D.edgeFactor, pkMax: D.pkMax, salvoHard: D.salvoHard,
    rcsAir: D.rcsByKind.fighter, rcsHeli: D.rcsByKind.helicopter_transport, rcsDrone: D.rcsByKind.uav_small, rcsMissile: D.rcsByClass.cruise_subsonic,
    cmEffect: D.cmEffect
  };
  return [
    '// War Architect · таблица единой модели воздушного боя. СГЕНЕРИРОВАНО: node tools\\build-air-data.js — руками не править.',
    '// Источник: data\\realworld\\aircraft.json, missiles.json, air_defense.json и коэффициенты из control-center\\air-combat-model.js.',
    '// Дальности — РЕАЛЬНЫЕ, в километрах (поля ...Km); в игровые метры их переводит aw_airdefense.sqf (AW_fnc_adGameM) через коэффициент',
    '// баланса из настроек модуля. Поля ...M у запасных профилей — уже игровые метры. Вероятности pk и множители coef — экспертные оценки.',
    '// Порядок чисел в pk, noRadar и refMach — как в "classes". Шаблоны ...Match: [режим, текст, номер строки]; режим 0 — точное имя,',
    '// 1 — начало, 2 — конец, 3 — вхождение; текст в нижнем регистре; самые длинные шаблоны идут первыми.',
    '// 0 в числовых полях без опубликованного значения — служебный признак неизвестности SQF, не реальный ТТХ; JSON сохраняет null.',
    '// При неизвестном запасе буксируемых целей используется игровой запас DEFAULTS.towedDecoyFallback; неизвестное наведение ПВО — command.',
    `// Записей: ЛА ${data.aircraft.length}, ракет и барражирующих боеприпасов ${data.missiles.length}, комплексов ПВО/ПРО ${data.systems.length}, РЛС ${data.radars.length}.`,
    '',
    'AW_airData = createHashMapFromArray [',
    [
      '    ["version", 1]',
      '    ["classes", ' + sqf(model.TARGET_CLASSES) + ']',
      '    ["balance", ' + sqf([B.scale, B.kneeKm, B.maxKm]) + ']',
      '    ["coef", ' + sqf(coef) + ']',
      block('aircraft', strip(t.aircraft)), '    ["aircraftMatch", ' + sqf(matchers(t.aircraft)) + ']',
      block('missiles', strip(t.missiles)), '    ["missilesMatch", ' + sqf(matchers(t.missiles)) + ']',
      block('systems', strip(t.systems)), '    ["systemsMatch", ' + sqf(matchers(t.systems)) + ']',
      block('radars', strip(t.radars)), '    ["radarsMatch", ' + sqf(matchers(t.radars)) + ']',
      block('generic', t.generic),
      '    ["genericRadarM", ' + sqf(data.generic.gameRadarM) + ']'
    ].join(',\n'),
    '];',
    ''
  ].join('\n');
}

// Сколько классов установленных модов попадает под шаблоны каждой записи (по индексу Arma3_MCP). null — индекса нет.
function coverage(data, indexFile = DEFAULT_INDEX) {
  if (!indexFile || !fs.existsSync(indexFile)) return null;
  let DatabaseSync;
  try { ({DatabaseSync} = require('node:sqlite')); } catch { return null; }
  const db = new DatabaseSync(indexFile, {readOnly: true});
  const vehicles = db.prepare("select distinct id, cat from browse where source = 'vehicles'").all();
  const ammo = db.prepare("select distinct name from classes where lower(root) = 'cfgammo'").all().map(r => r.name);
  db.close();
  const air = vehicles.filter(v => ['planes', 'heli', 'drones'].includes(v.cat)).map(v => v.id);
  const ground = vehicles.filter(v => ['static', 'armor', 'cars', 'naval', 'drones', 'other'].includes(v.cat)).map(v => v.id);
  const count = (records, pool) => Object.fromEntries(records.map(r => {
    const real = (r.arma || []).map(model.parsePattern), analog = (r.armaAnalogs || []).map(model.parsePattern);
    const hit = list => pool.filter(c => list.some(p => model.matchesPattern(c, p)));
    const classes = hit(real);
    return [r.id, {classes: classes.length, analogs: hit(analog).length, sample: classes.slice(0, 3)}];
  }));
  const groups = {
    aircraft: count(data.aircraft, air),
    missiles: {...count(data.missiles.filter(m => m.armaKind !== 'vehicle'), ammo), ...count(data.missiles.filter(m => m.armaKind === 'vehicle'), air)},
    systems: count(data.systems, ground), radars: count(data.radars, ground)
  };
  const summary = Object.fromEntries(Object.entries(groups).map(([name, rows]) => {
    const all = Object.values(rows);
    return [name, {records: all.length, withClasses: all.filter(r => r.classes > 0).length, analogOnly: all.filter(r => !r.classes && r.analogs > 0).length,
      none: Object.entries(rows).filter(([, r]) => !r.classes && !r.analogs).map(([id]) => id)}];
  }));
  return {index: indexFile, vehicleClasses: vehicles.length, ammoClasses: ammo.length, summary, records: groups};
}

// Явные соответствия нужны: источники используют разные id и иногда описывают разные варианты семейства.
// Такие пары служат только для сверки; поля Claude (включая null) остаются неизменными.
const pairs = text => Object.fromEntries(text.trim().split(/\s+/).filter(Boolean).map(p => p.split('=')));
const GEMINI_IDS = {
  aircraft: pairs(`f_16c=f16c_blk50 av_8b=av8b_plus su_25=su25sm3 su_27=su27s mig_29=mig29_9_12
    typhoon=typhoon_t3 rafale=rafale_f3r gripen=gripen_e tornado=tornado_ids j_10=j10c
    ah_64d=ah64d uh_60=uh60m ch_47=ch47f mi_8=mi8amtsh mi_24=mi24p mi_28n=mi28nm
    mq_9=mq9a orion=orion_inokhodets`),
  missiles: pairs(`aim_120c=aim120c7 mica=mica_em iris_t_aam=iris_t agm_65=agm65d agm_114=agm114k
    agm_88=agm88b kh_29=kh29t kh_58=kh58ushke vikhr=vikhr_m ataka=ataka_9m120 brimstone=brimstone2
    tomahawk=tomahawk_blk4 taurus=taurus_kepd350 kalibr=kalibr_3m14 kh_59=kh59mk2 neptune=neptune_r360
    harpoon=harpoon_blk2 iskander_m=iskander_m_9m723 atacms=atacms_m57 prsm=prsm_inc1
    kinzhal=kinzhal_kh47m2 zircon=zircon_3m22 geran_2=geran2 lancet=lancet3 agm_158c_lrasm=lrasm`),
  air_defense: pairs(`stinger=fim92_stinger verba=verba_9k333 tunguska=tunguska_m1 patriot_pac2=patriot_pac2_gemt
    patriot_pac3=patriot_pac3_mse s_125=s125_pechora2m s_200=s200ve hq_9=hq9`)
};
const LEGACY_IDS = {
  aircraft: pairs(`f16c_blk50=f16c f35b=f35 su25sm3=su25 su27s=su27 su30sm=su30 mig29_9_12=mig29 mig31bm=mig31
    typhoon_t3=ef2000 mirage2000_5=mirage2000c j10c=j10 ah64d=ah64 mi8amtsh=mi8 mi24p=mi24 mi28nm=mi28n
    uh60m=uh60 z10=wz10 bayraktar_tb2=tb2 mq9a=mq9`),
  missiles: pairs(`aim120c7=aim120c r27er=r27r r77_1=r77 agm65d=agm65 agm114k=agm114 agm88b=agm88
    kh29l=kh29 kh58ushke=kh58 vikhr_m=vikhr ataka_9m120=ataka tomahawk_blk4=tomahawk storm_shadow=scalp
    kalibr_3m14=kalibr oniks_p800=oniks harpoon_blk2=harpoon exocet_am39=exocet iskander_k_9m728=iskander_k
    atacms_m57=atacms prsm_inc1=prsm kinzhal_kh47m2=kinzhal zircon_3m22=zircon`),
  air_defense: pairs(`fim92_stinger=stinger igla_9k38=igla strela10m3=strela10 tunguska_m1=tunguska osa_akm=osa
    mim23_hawk=hawk s125_pechora2m=s125 patriot_pac2_gemt=patriot_pac2`)
};
const compact = id => id.replace(/_/g, '').toLowerCase();

// Сравнение всех числовых листьев, в том числе вложенной таблицы intercept.
function compareNumbers(base, check, prefix = '') {
  const out = [];
  for (const [key, a] of Object.entries(base)) {
    if (key === 'id') continue;
    const b = check?.[key], field = prefix + key;
    if (typeof a === 'number' && typeof b === 'number') {
      const ratio = a === 0 ? (b === 0 ? 0 : Infinity) : Math.abs(b - a) / Math.abs(a);
      if (ratio > 0.3 + Number.EPSILON) out.push({field, claude: a, gemini: b, percent: Number.isFinite(ratio) ? Math.round(ratio * 100) : null});
    } else if (a && b && !Array.isArray(a) && typeof a === 'object') out.push(...compareNumbers(a, b, field + '.'));
  }
  return out;
}

function mergeReferences(claude, gemini) {
  const groups = {}, discrepancies = [], matches = [];
  for (const group of ['aircraft', 'missiles', 'air_defense']) {
    const used = new Set();
    groups[group] = claude[group].map(a => {
      const b = gemini[group].find(b => (GEMINI_IDS[group][b.id] || b.id) === a.id || compact(GEMINI_IDS[group][b.id] || b.id) === compact(a.id));
      if (b) {
        if (used.has(b.id)) throw Error('Повторное соответствие ' + group + '/' + b.id);
        used.add(b.id);
        matches.push({group, claude: a.id, gemini: b.id});
        discrepancies.push(...compareNumbers(a, b).map(d => ({group, id: a.id, checkId: b.id, ...d})));
      }
      return {...a, sources: ['data/realworld/sources/ttx-claude.json'], crossCheckId: b?.id || null};
    });
    groups[group].push(...gemini[group].filter(b => !used.has(b.id)).map(b => ({...b, sources: ['data/realworld/sources/ttx-gemini.json'], crossCheckId: null})));
  }
  return {groups, discrepancies, matches};
}

function countermeasures(names) {
  const rules = {
    flares: /flare|ловушк/i, chaff: /chaff|хафф/i,
    ecm_jammer: /jammer|РЭБ|станция помех|EW suite|EW pods|AN\/ALQ-|Barracuda EW/i,
    towed_decoy: /towed decoy/i, dircm: /DIRCM|Витебск|Президент-С/i,
    ir_jammer: /IR jammer|ИК-станция/i, rwr: /RWR|(?:^|[\s(])СПО(?:[-\s]|$)|ESM/i,
    maws: /MAW|MWS|missile warning/i, lws: /LWR|LWS/i
  };
  return Object.entries(rules).flatMap(([type, re]) => names.filter(n => re.test(n) && !(type === 'ecm_jammer' && /IR jammer|ИК-станция/i.test(n))).map(name => ({type, name, fit: /на Ми-35М/i.test(name) ? 'partial' : 'standard'})));
}

function normalizeReference(r, group, old = {}) {
  const common = {...old, id: old.id || r.id, name: r.name_ru, sourceId: r.id, sources: r.sources, crossCheckId: r.crossCheckId,
    reference: r, // полная исходная запись: вооружение, варианты наведения и прочие поля не теряются при нормализации
    confidence: 'approximate', arma: old.arma || [], armaAnalogs: old.armaAnalogs || []};
  if (group === 'aircraft') return {...common,
    kind: r.role.includes('helicopter') ? (r.role.startsWith('attack') ? 'helicopter_attack' : 'helicopter_transport')
      : r.role.includes('uav') || r.role === 'ucav' || r.role === 'recon' ? 'uav_male'
      : r.role === 'awacs' ? 'aew' : r.role.includes('bomber') ? 'bomber'
      : /attack|close_air_support/.test(r.role) ? 'attack' : old.kind || 'fighter',
    maxSpeedKmh: r.max_speed_kmh, combatRadiusKm: r.combat_radius_km, serviceCeilingM: r.ceiling_m,
    rcsM2: r.rcs_m2, radar: {name: r.radar, detectionRangeKm: r.radar_range_km, referenceRcsM2: null},
    countermeasures: countermeasures(r.countermeasures), expendablesTotal: old.expendablesTotal ?? null, towedDecoys: old.towedDecoys ?? null};
  if (group === 'missiles') {
    const seekers = {iir: 'ir_imaging', active_radar: 'radar_active', semi_active_radar: 'radar_semi_active', anti_radiation: 'radar_passive', passive_rf: 'radar_passive', radio_command: 'command', ir: 'ir',
      radar_active: 'radar_active', radar_semi_active: 'radar_semi_active', passive_radar: 'radar_passive', laser: 'laser', tv: 'tv', inertial: 'inertial'};
    return {...common, class: r.class, rangeKm: r.range_km, speedMach: r.speed_mach, flightAltitudeM: r.cruise_alt_m,
      warheadKg: r.warhead_kg, seekerRangeKm: r.seeker_range_km, rcsM2: r.rcs_m2,
      seeker: r.guidance.map(g => seekers[g]).find(s => s && s !== 'inertial') || old.seeker || 'inertial',
      terminalManeuver: r.terminal_maneuver ? 'high' : 'none', penaids: old.penaids ?? false};
  }
  return {...common, tier: r.tier, rangeKm: r.range_km, minRangeKm: r.min_range_km,
    altitudeMaxM: r.alt_max_m, altitudeMinM: old.altitudeMinM ?? null, opticalRangeKm: r.optical_only_range_km,
    radar: {name: r.radar, type: r.radar === null ? 'none' : old.radar?.type === 'own' ? 'own' : 'external', detectionRangeKm: r.radar_range_km},
    channels: r.channels, missilesReady: old.missilesReady ?? null, targetMaxSpeedMs: old.targetMaxSpeedMs ?? null,
    guidance: old.guidance || null, pkSingleShot: r.intercept};
}

function buildMergedData(root = ROOT) {
  const read = file => JSON.parse(fs.readFileSync(path.join(root, file), 'utf8').replace(/^\uFEFF/, ''));
  const {groups, discrepancies, matches} = mergeReferences(read('data/realworld/sources/ttx-claude.json'), read('data/realworld/sources/ttx-gemini.json'));
  const files = {};
  for (const [group, file, key] of [['aircraft', 'aircraft.json', 'records'], ['missiles', 'missiles.json', 'records'], ['air_defense', 'air-defense.json', 'systems']]) {
    const legacy = read('control-center/data/realworld/' + file), consumed = new Set();
    const records = groups[group].map(r => {
      const id = LEGACY_IDS[group][r.id] || r.id;
      const old = legacy[key].find(o => o.id === id && !consumed.has(o.id));
      if (old) consumed.add(old.id);
      const normalized = normalizeReference(r, group, old);
      // Отдельный вариант Gemini не должен занять id привязанного к Claude варианта (например AM39 / MM40).
      if (!old && legacy[key].some(o => o.id === normalized.id)) normalized.id = 'ref_' + normalized.id;
      return normalized;
    });
    records.push(...legacy[key].filter(o => !consumed.has(o.id)));
    if (new Set(records.map(r => r.id)).size !== records.length) throw Error('Повтор id в ' + group);
    files[group === 'air_defense' ? 'air_defense.json' : file] = {...legacy, meta: {...legacy.meta, updated: '2026-12-10',
      notes: ['Основной источник — локальный ttx-claude.json; ttx-gemini.json — сверка и дополнительные записи.',
        'Расхождения >30% относительно Claude перечислены в DISCREPANCIES.md; null в основном источнике сохранён.',
        'Прежние записи без соответствия и привязки Arma сохранены; pkSingleShot и коэффициенты — игровые оценки, не измеренные ТТХ.']}, [key]: records};
  }
  const report = ['# Расхождения справочников авиации и ПВО', '',
    'Сборка: `node tools/build-air-data.js --merge --no-index`. Интернет не использовался.',
    'База — Claude. Gemini используется для сверки и дополнительных записей. Поля Claude, включая null, сохраняются; усреднения нет.',
    'Порог: |Gemini − Claude| / |Claude| > 30%; при Claude = 0 ненулевое значение Gemini всегда отмечено.',
    'Сверка вариантов одного семейства не означает их эквивалентность. Вероятности intercept — игровые оценки.', '',
    '| Раздел | Claude id | Gemini id | Поле | Claude (выбрано) | Gemini | Разница |', '|---|---|---|---|---:|---:|---:|',
    ...discrepancies.map(d => `| ${d.group} | ${d.id} | ${d.checkId} | ${d.field} | ${d.claude} | ${d.gemini} | ${d.percent === null ? 'база 0' : d.percent + '%'} |`),
    '', '## Соответствия для сверки', '', ...matches.map(m => `- ${m.group}: \`${m.claude}\` ↔ \`${m.gemini}\``),
    '', 'Отдельно сохранены варианты без пары (например, Igla-С и Exocet MM40 Block 3). Новым записям без проверенных классов Arma привязки не выдумываются.', ''];
  return {files, report: report.join('\n'), discrepancies};
}

function main(argv = process.argv.slice(2)) {
  if (argv.includes('--merge')) {
    const merged = buildMergedData();
    for (const [file, data] of Object.entries(merged.files)) fs.writeFileSync(path.join(model.DATA_DIR, file), JSON.stringify(data, null, 2) + '\n');
    fs.writeFileSync(path.join(model.DATA_DIR, 'DISCREPANCIES.md'), merged.report);
    console.log(`Справочники объединены; расхождений >30%: ${merged.discrepancies.length}`);
  }
  const data = model.loadData();
  const text = render(data);
  fs.writeFileSync(OUT, text);
  console.log(`Таблица: ${path.relative(ROOT, OUT)} (${text.length} знаков)`);
  if (argv.includes('--no-index')) return;
  const at = argv.indexOf('--index');
  const report = coverage(data, at >= 0 ? argv[at + 1] : DEFAULT_INDEX);
  if (!report) { console.log('Индекс классов не найден — сверка шаблонов с модами пропущена.'); return; }
  fs.writeFileSync(COVERAGE, JSON.stringify({generated: new Date().toISOString(), ...report}, null, 1) + '\n');
  for (const [name, s] of Object.entries(report.summary)) {
    console.log(`${name}: записей ${s.records}, с классами модов ${s.withClasses}, только вымышленный аналог ${s.analogOnly}, без классов ${s.none.length}${s.none.length ? ' (' + s.none.join(', ') + ')' : ''}`);
  }
  console.log(`Сверка: ${path.relative(ROOT, COVERAGE)}`);
}

if (require.main === module) main();
module.exports = {render, tables, coverage, sqf, OUT, mergeReferences, compareNumbers, buildMergedData};
