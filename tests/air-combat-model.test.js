'use strict';
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const model = require('../control-center/air-combat-model');
const data = model.loadData();
const system = id => data.systems.find(s => s.id === id) || assert.fail('нет комплекса ' + id);
const missile = id => data.missiles.find(m => m.id === id) || assert.fail('нет ракеты ' + id);
const aircraft = id => data.aircraft.find(a => a.id === id) || assert.fail('нет ЛА ' + id);

test('справочники: объём, источники, единицы, ссылки на прежние данные', () => {
  assert.deepEqual(model.validate(data), []);
  for (const [name, list] of [['aircraft', data.aircraft], ['missiles', data.missiles], ['systems', data.systems]]) {
    assert.ok(list.length >= 25, name + ': записей ' + list.length);
    assert.ok(list.filter(r => model.armaPatterns(r).length).length >= 25, name + ': записей с классами Arma меньше 25');
  }
  // Максимальная скорость — из нового справочника; дополнительные режимы сохранены из прежней таблицы.
  const {speeds} = require('../tools/flight-real-speeds');
  assert.equal(aircraft('su35s').speed.maxKmh, 2400);
  assert.equal(aircraft('f22a').speed.dryKmh, speeds.F22[1]);
  assert.equal(aircraft('ka52').speed.maxKmh, 300);
  // каждая запись realistic-missiles.json осталась на месте и достижима
  const profiles = JSON.parse(fs.readFileSync(path.join(__dirname, '../control-center/data/realistic-missiles.json'), 'utf8')).profiles;
  assert.equal(profiles.length, 14);
  assert.equal(missile('kinzhal').profile.maximum, 2800);
  assert.equal(missile('tomahawk').profile.rangeKm, missile('tomahawk').rangeKm);
  for (const ammo of profiles.flatMap(p => p.ammo)) assert.ok(model.findByArma(data.missiles, ammo), 'класс из realistic-missiles.json не покрыт справочником: ' + ammo);
  // вероятности помечены как экспертные оценки
  assert.equal(data.meta.airDefense.pkBasis, 'expert_estimate');
});

test('класс цели по ракете', () => {
  assert.equal(model.targetClassOfMissile(missile('kinzhal')), 'aeroballistic');
  assert.equal(model.targetClassOfMissile(missile('tochka_u')), 'ballistic_short');
  assert.equal(model.targetClassOfMissile(missile('kalibr')), 'cruise_subsonic');
  assert.equal(model.targetClassOfMissile(missile('oniks')), 'cruise_supersonic');
  assert.equal(model.targetClassOfMissile(missile('zircon')), 'hypersonic');
  assert.equal(model.targetClassOfMissile(missile('agm88')), 'cruise_supersonic');
  assert.equal(model.targetClassOfMissile(missile('agm65')), 'cruise_subsonic');
  assert.equal(model.targetClassOfMissile(missile('switchblade600')), 'drone');
  assert.equal(model.targetClassOfMissile(missile('aim120c')), null);
  assert.equal(model.classifyMissile({trajectory: 'aeroballistic'}), 'aeroballistic');
  assert.equal(model.classifyMissile({trajectory: 'nativeBallistic'}), 'ballistic_short');
  assert.equal(model.classifyMissile({trajectory: 'nativeCruise', speedMach: 0.7}), 'cruise_subsonic');
  assert.equal(model.classifyMissile({speedMach: 2.5}), 'cruise_supersonic');
  assert.equal(model.classifyMissile({speedMach: 8}), 'hypersonic');
  assert.equal(model.targetClassOfAircraft(aircraft('ka52')), 'helicopter');
  assert.equal(model.targetClassOfAircraft(aircraft('tb2')), 'drone');
  assert.equal(model.targetClassOfAircraft(aircraft('su34')), 'aircraft');
});

test('класс Arma → запись: побеждает самый точный шаблон', () => {
  assert.equal(model.findByArma(data.systems, 'pook_9K37M2_RU').id, 'buk_m2');
  assert.equal(model.findByArma(data.systems, 'pook_9K37_RU').id, 'buk_m1');
  assert.equal(model.findByArma(data.systems, 'pook_MIM104_PAC3_US').id, 'patriot_pac3_mse');
  assert.equal(model.findByArma(data.systems, 'B_SAM_System_03_F').id, 'patriot_pac2');
  assert.equal(model.findByArma(data.aircraft, 'JS_JC_SU35_rhs').id, 'su35s');
  assert.equal(model.findByArma(data.aircraft, 'RHS_Su25SM_vvsc').id, 'su25');
  assert.equal(model.findByArma(data.missiles, 'TT_kh47m2').id, 'kinzhal');
  assert.equal(model.findByArma(data.missiles, 'pook_ammo_KH31P').id, 'kh31p');
  assert.equal(model.findByArma(data.missiles, 'pook_ammo_KH31').id, 'kh31a');
  assert.equal(model.findByArma(data.radars, 'pook_91N6E_base').id, '91n6e');
  assert.equal(model.findByArma(data.systems, 'B_MRAP_01_F'), null);
  assert.throws(() => model.parsePattern('pook_*_RU'), /звёздочка/);
});

test('современная ПРО перехватывает баллистику с вероятностью больше 0 и меньше 1, ПЗРК — никогда', () => {
  for (const id of ['patriot_pac3_mse', 's400', 'thaad']) {
    for (const cls of ['ballistic_short', 'aeroballistic']) {
      const r = model.interceptProbability(system(id), cls);
      assert.ok(r.pk > 0 && r.pk < 1, id + ' / ' + cls + ': ' + r.pk);
      assert.ok(r.single > 0 && r.single <= model.DEFAULTS.pkMax);
    }
    // даже залп из десяти ракет не даёт единицы
    assert.ok(model.interceptProbability(system(id), 'ballistic_short', {salvo: 10}).pk < 1);
  }
  for (const s of data.systems.filter(s => s.tier === 'manpads')) {
    for (const cls of ['ballistic_short', 'aeroballistic', 'hypersonic', 'cruise_supersonic']) assert.equal(model.interceptProbability(s, cls).pk, 0, s.id + ' / ' + cls);
    assert.ok(model.interceptProbability(s, 'helicopter').pk > 0, s.id);
  }
  // THAAD работает только на больших высотах: по самолётам и крылатым ракетам — ноль
  assert.equal(model.interceptProbability(system('thaad'), 'aircraft').pk, 0);
  assert.equal(model.interceptProbability(system('thaad'), 'ballistic_short', {target: {altitudeM: 5000}}).pk, 0);
});

test('аэробаллистика труднее баллистики, гиперзвук не легче аэробаллистики', () => {
  for (const s of data.systems) {
    const b = s.pkSingleShot.ballistic_short, a = s.pkSingleShot.aeroballistic, h = s.pkSingleShot.hypersonic;
    if (b > 0) assert.ok(a < b, s.id + ': аэробаллистика ' + a + ' против баллистики ' + b);
    assert.ok(h <= a, s.id + ': гиперзвук ' + h + ' против аэробаллистики ' + a);
  }
  // и с учётом реальных скорости и манёвра «Кинжала» против «Точки-У»
  const kinzhal = missile('kinzhal'), tochka = missile('tochka_u');
  for (const id of ['patriot_pac3_mse', 's400']) {
    const hard = model.interceptProbability(system(id), model.targetClassOfMissile(kinzhal), {target: kinzhal}).pk;
    const easy = model.interceptProbability(system(id), model.targetClassOfMissile(tochka), {target: tochka}).pk;
    assert.ok(hard > 0 && hard < easy, id + ': ' + hard + ' против ' + easy);
  }
});

test('без РЛС обзор падает во много раз, сектор сужается, сложные цели не перехватываются', () => {
  for (const id of ['s400', 's300pmu2', 'patriot_pac3_mse', 'patriot_pac2', 'buk_m2', 'nasams', 'tor_m2']) {
    const s = system(id), on = model.detection(s, {radarAlive: true}), off = model.detection(s, {radarAlive: false});
    assert.equal(on.mode, 'radar'); assert.equal(off.mode, 'optical');
    assert.equal(on.sectorDeg, 360); assert.ok(off.sectorDeg <= 90, id + ': сектор без РЛС ' + off.sectorDeg);
    assert.ok(on.realKm >= off.realKm * 4, id + ': реальная дальность ' + on.realKm + ' против ' + off.realKm);
    assert.ok(on.gameM >= off.gameM * 1.5, id + ': игровая дальность ' + on.gameM + ' против ' + off.gameM);
    for (const cls of ['ballistic_short', 'aeroballistic', 'hypersonic']) assert.equal(model.interceptProbability(s, cls, {radarAlive: false}).pk, 0, id + ' / ' + cls);
    const withRadar = model.interceptProbability(s, 'aircraft').pk, blind = model.interceptProbability(s, 'aircraft', {radarAlive: false}).pk;
    assert.ok(blind > 0 && blind < withRadar, id);
  }
  assert.ok(model.detection(system('s400'), {radarAlive: true}).realKm >= model.detection(system('s400'), {radarAlive: false}).realKm * 50);
  // комплексу без РЛС (ПЗРК) её потеря не страшна
  const igla = system('igla');
  assert.deepEqual(model.detection(igla, {radarAlive: false}), model.detection(igla, {radarAlive: true}));
  assert.equal(model.interceptProbability(igla, 'helicopter', {radarAlive: false}).pk, model.interceptProbability(igla, 'helicopter').pk);
  // малозаметная и низколетящая цель видна позже
  const s400 = system('s400');
  assert.ok(model.detection(s400, {rcsM2: 0.0001}).realKm < model.detection(s400, {rcsM2: 3}).realKm / 5);
  assert.ok(model.detection(s400, {targetAltitudeM: 30}).realKm < 40);
});

test('коэффициент баланса сжимает игровые расстояния и не трогает реальные данные', () => {
  const before = JSON.stringify(data);
  const s400 = system('s400'), r37 = missile('r37m'), igla = system('igla');
  const a = model.systemGame(s400), b = model.systemGame(s400, {scale: 0.2}), real = model.systemGame(s400, {scale: 1, maxKm: Infinity});
  assert.equal(a.rangeM, 40000);                       // 400 км из Claude → потолок 40 км
  assert.equal(b.rangeM, 40000);
  assert.equal(real.rangeM, 400000);                   // scale = 1 без потолка — реальная дальность
  assert.equal(model.toGameMeters(250), 28600);        // 4 км + (250 − 4) × 0.1
  assert.equal(model.toGameMeters(3.7), 3700);         // ближе «колена» — как в жизни
  assert.equal(model.systemGame(igla).rangeM, 4120);
  assert.equal(model.toGameMeters(null), null);
  assert.equal(model.missileGame(r37).launchRangeM, 33600);
  assert.equal(model.missileGame(missile('r77')).seekerRangeM, null); // неизвестно в основном источнике
  assert.equal(model.missileGame(missile('aim9x')).lockBeforeLaunch, true);
  assert.equal(model.missileGame(missile('aim120c')).lockBeforeLaunch, false);
  // порядок сохраняется при любом коэффициенте
  for (const scale of [0.05, 0.1, 0.3, 1]) {
    const game = data.systems.map(s => [s.rangeKm, model.toGameMeters(s.rangeKm, {scale, maxKm: Infinity})]).sort((x, y) => x[0] - y[0]);
    for (let i = 1; i < game.length; i++) assert.ok(game[i][1] >= game[i - 1][1]);
  }
  assert.throws(() => model.toGameMeters(100, {scale: 0}), /баланса/);
  assert.throws(() => model.toGameMeters(100, 2), /баланса/);
  assert.equal(JSON.stringify(data), before);
  assert.equal(s400.rangeKm, 400); assert.equal(r37.rangeKm, 300);
  assert.ok(Object.isFrozen(s400) && Object.isFrozen(s400.pkSingleShot) && Object.isFrozen(data.aircraft));
  assert.throws(() => { s400.rangeKm = 1; }, TypeError);
  // вероятности от баланса не зависят
  assert.equal(model.interceptProbability(s400, 'aircraft').pk, 0.9);
});

test('множители: помехи цели, манёвр, скорость, насыщение каналов, граница зоны', () => {
  const buk = system('buk_m2'), pk = (cls, opts) => model.interceptProbability(buk, cls, opts).pk;
  const clean = pk('aircraft');
  assert.ok(pk('aircraft', {target: {countermeasures: ['ecm_jammer', 'towed_decoy']}}) < clean);
  assert.equal(pk('aircraft', {target: {countermeasures: ['dircm', 'flares']}}), clean);       // ИК-средства против радиолокационной ракеты бесполезны
  assert.ok(pk('aircraft', {target: {terminalManeuver: 'high'}}) < pk('aircraft', {target: {terminalManeuver: 'low'}}));
  assert.ok(pk('cruise_supersonic', {target: {speedMach: 4.6}}) < pk('cruise_supersonic', {target: {speedMach: 2.5}}));
  assert.equal(pk('aircraft', {target: {speedMach: 5}}), 0);                                   // быстрее предельной скорости цели комплекса
  assert.ok(pk('aircraft', {target: {penaids: true}}) < clean);
  assert.ok(pk('aircraft', {engaged: 2}) < clean);
  assert.equal(pk('aircraft', {engaged: 4}), 0);                                               // все четыре канала заняты
  assert.equal(pk('aircraft', {engaged: 1, radarAlive: false}), 0);                            // без РЛС канал один
  assert.ok(pk('aircraft', {distanceKm: 44}) < pk('aircraft', {distanceKm: 20}));
  assert.equal(pk('aircraft', {distanceKm: 46}), 0);
  assert.equal(pk('aircraft', {target: {altitudeM: 30000}}), 0);
  assert.ok(pk('ballistic_short') > buk.pkSingleShot.ballistic_short);                         // по баллистике — залп из двух ракет
  assert.equal(model.interceptProbability(buk, 'ballistic_short', {salvo: 1}).pk, buk.pkSingleShot.ballistic_short);
});

test('средства противодействия авиации: по типу головки ракеты', () => {
  const ka52 = aircraft('ka52'), f18 = aircraft('fa18e'), su25 = aircraft('su25'), mq9 = aircraft('mq9');
  assert.ok(model.cmTypes(ka52).includes('dircm'));
  assert.ok(model.countermeasureBreakLock(ka52, 'ir') > 0.3);                                  // «Витебск» против ПЗРК
  assert.equal(model.countermeasureBreakLock(ka52, 'radar_active'), 0);
  assert.ok(model.countermeasureBreakLock(f18, 'radar_active') > model.countermeasureBreakLock(f18, 'radar_active', {towedDecoysLeft: 0}));
  assert.equal(model.countermeasureBreakLock(f18, 'ir'), 0);                                   // от ИК-ракет — только ловушки (движок)
  assert.equal(model.countermeasureBreakLock(mq9, 'ir'), 0);
  assert.equal(model.countermeasureBreakLock(su25, 'laser'), 0);                               // лазерный луч помехами не сорвать
  for (const a of data.aircraft) for (const seeker of model.SEEKERS) { const p = model.countermeasureBreakLock(a, seeker); assert.ok(p >= 0 && p < 0.8, a.id + ' / ' + seeker + ': ' + p); }
  // Набор берётся из аналога: нельзя придумывать ловушки или предупреждение там, где их нет в источнике.
  assert.ok(model.cmTypes(aircraft('f16c')).includes('ecm_jammer'));
  assert.ok(model.cmTypes(aircraft('f22a')).includes('rwr'));
  assert.ok(!model.cmTypes(aircraft('f22a')).includes('ecm_jammer'));
  assert.ok(!model.cmTypes(aircraft('b2a')).includes('flares'));
  assert.deepEqual(model.cmTypes(aircraft('tb2')), []);
  assert.ok(!model.cmTypes(aircraft('ah64')).includes('ecm_jammer')); // ИК-прожектор не радиопомеха
  assert.ok(model.countermeasureBreakLock(aircraft('b1b'), 'radar_active') > 0);
  assert.equal(aircraft('b1b').towedDecoys, null); // игровой запас не становится реальным ТТХ
});

test('без РЛС обнаружение и перехват ограничены оптикой даже при дальнобойной ракете', () => {
  for (const s of data.systems) {
    const off = model.detection(s, {radarAlive: false, radar: {detectionRangeKm: 1000}});
    assert.ok(off.realKm <= (s.opticalRangeKm ?? model.DEFAULTS.opticalFallbackKm), s.id);
    for (const cls of model.DEFAULTS.hardClasses) assert.equal(model.interceptProbability(s, cls, {radarAlive: false}).pk, 0, s.id + '/' + cls);
  }
  const blind = {...system('s400'), opticalRangeKm: null, radar: {type: 'none'}};
  assert.equal(model.detection(blind).realKm, model.DEFAULTS.opticalFallbackKm);
  assert.equal(model.interceptProbability(blind, 'aircraft', {distanceKm: 20}).pk, 0);
  assert.equal(model.interceptProbability(system('s400'), 'aircraft', {radarAlive: false, distanceKm: 20}).pk, 0);
  assert.ok(model.interceptProbability(system('s400'), 'aircraft', {radarAlive: false, distanceKm: 3}).pk > 0);
  for (const id of ['s75', 's125', 'hawk', 'buk_m1', 'shilka']) {
    for (const cls of ['ballistic_short', 'aeroballistic']) assert.equal(model.interceptProbability(system(id), cls).pk, 0, id + '/' + cls);
  }
  for (const id of ['s500', 's300v4', 'samp_t']) {
    for (const cls of ['ballistic_short', 'aeroballistic']) assert.ok(model.interceptProbability(system(id), cls).pk > 0, id + '/' + cls);
  }
});

test('локальная сверка воспроизводима, Claude сохраняет числа и null, отчёт покрывает расхождения', () => {
  const build = require('../tools/build-air-data');
  const merged = build.buildMergedData();
  for (const [file, expected] of Object.entries(merged.files)) assert.deepEqual(JSON.parse(fs.readFileSync(path.join(model.DATA_DIR, file), 'utf8')), expected);
  assert.equal(fs.readFileSync(path.join(model.DATA_DIR, 'DISCREPANCIES.md'), 'utf8'), merged.report);
  const claude = JSON.parse(fs.readFileSync(path.join(model.DATA_DIR, 'sources/ttx-claude.json'), 'utf8'));
  for (const [group, list, fields] of [
    ['aircraft', data.aircraft, {max_speed_kmh: 'maxSpeedKmh', combat_radius_km: 'combatRadiusKm', ceiling_m: 'serviceCeilingM', rcs_m2: 'rcsM2'}],
    ['missiles', data.missiles, {range_km: 'rangeKm', speed_mach: 'speedMach', seeker_range_km: 'seekerRangeKm', warhead_kg: 'warheadKg'}],
    ['air_defense', data.systems, {range_km: 'rangeKm', optical_only_range_km: 'opticalRangeKm', alt_max_m: 'altitudeMaxM', channels: 'channels'}]
  ]) for (const r of claude[group]) {
    const actual = list.find(a => a.sourceId === r.id && a.sources.includes('data/realworld/sources/ttx-claude.json'));
    assert.ok(actual, group + '/' + r.id);
    for (const [from, to] of Object.entries(fields)) assert.equal(actual[to], r[from], r.id + '/' + from);
    if (group === 'air_defense') assert.deepEqual(actual.pkSingleShot, r.intercept);
  }
  assert.ok(data.aircraft.some(a => a.sourceId === 'rq_4'));
  assert.ok(data.missiles.some(a => a.sourceId === 'aim_54'));
  assert.equal(build.compareNumbers({a: 100, b: 0, c: null, d: {v: 10}}, {a: 130, b: 1, c: 99, d: {v: 14}}).length, 2);
  const base = {aircraft: [{id: 'f16c_blk50', value: 100, unknown: null}], missiles: [], air_defense: []};
  const check = {aircraft: [{id: 'f_16c', value: 140, unknown: 42}, {id: 'extra', value: 5}], missiles: [], air_defense: []};
  const before = JSON.stringify([base, check]), result = build.mergeReferences(base, check);
  assert.equal(result.groups.aircraft[0].value, 100);
  assert.equal(result.groups.aircraft[0].unknown, null);
  assert.equal(result.groups.aircraft[1].id, 'extra');
  assert.equal(result.discrepancies.length, 1);
  assert.equal(result.discrepancies[0].percent, 40);
  assert.equal(JSON.stringify([base, check]), before);
});

test('сгенерированная таблица для игры соответствует справочникам', () => {
  const file = path.join(__dirname, '../templates/modules/aw_airdata.sqf');
  assert.ok(fs.existsSync(file), 'запустите node tools/build-air-data.js');
  const build = require('../tools/build-air-data');
  assert.equal(fs.readFileSync(file, 'utf8'), build.render(data), 'aw_airdata.sqf устарел: запустите node tools/build-air-data.js');
});
