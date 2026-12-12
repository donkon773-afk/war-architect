'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const napf = require('../control-center/napf-scenario');
const {createStore, handle} = require('../control-center/napf-api');

const altis = {id: 'Altis', world: 'Altis', label: 'Алтис', size: 30720, locations: [
  {name: 'Пиргос', position: [16780, 12600], type: 'NameCity'}, {name: 'Кавала', position: [3560, 13030], type: 'NameCityCapital'},
  {name: 'Атира', position: [14000, 18800], type: 'NameCity'}, {name: 'Агиос', position: [9300, 15900], type: 'NameVillage'},
  {name: 'София', position: [25700, 21300], type: 'NameCity'}, {name: 'Залив', position: [9000, 9000], type: 'NameMarine'},
  {name: 'Неохори', position: [12500, 14600], type: 'NameVillage'}, {name: 'Парос', position: [20900, 16900], type: 'NameVillage'}]};
const worlds = [altis];
const army = {id: '11111111-1111-4111-8111-111111111111', name: 'НАТО', side: 'west', faction: 'BLU_F', infantry: ['B_Soldier_F', 'B_medic_F'], vehicles: ['B_MRAP_01_F'], statics: []};
const armies = {get: id => { if (id !== army.id) throw Error('Армия не найдена.'); return army; }, list: () => [army]};
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'napf-'));

test('черновик: 2 стороны, города поделены, секторы у обеих сторон', () => {
  const b = napf.blank(altis, 2);
  assert.deepStrictEqual(b.sides.map(s => s.role), ['WEST', 'EAST']);
  assert.ok(!b.towns.some(t => t.name === 'Залив'), 'морские названия не территории');
  for (const r of ['WEST', 'EAST']) assert.ok(b.towns.some(t => t.owner === r && t.sector));
  const v = napf.validate({...b, folder: 'AW_Test'}, {worlds});
  assert.strictEqual(v.sideCount, 2);
});

test('3 стороны: третья — участник фронта со своими секторами и базой', () => {
  const b = napf.blank(altis, 3);
  for (const t of b.towns) if (t.owner === 'GUER') { t.owner = 'EAST'; t.sector = false; }
  assert.throws(() => napf.validate(b, {worlds}), /нет ни одной территории/);
  Object.assign(b.towns.find(t => t.name === 'София'), {owner: 'GUER', sector: true});
  const v = napf.validate(b, {worlds});
  const sqf = napf.scenarioSqf(v, altis);
  assert.match(sqf, /AW_frontSides = \["WEST", "EAST", "GUER"\];/);
  assert.match(sqf, /NF_mcfg set \["base", createHashMapFromArray \[\["WEST", .*\["GUER", \[15360, 24576\]\]\]\];/);
  assert.match(sqf, /\["София", \[25700, 21300\], "GUER", true\]/);
  assert.match(sqf, /SX_airports = \[\];/);
  assert.deepStrictEqual(napf.layout(v, altis).frontSides, ['WEST', 'EAST', 'GUER']);
  b.towns.find(t => t.name === 'София').sector = false;
  assert.throws(() => napf.validate(b, {worlds}), /нет сектора фронта/);
});

test('проверки: одинаковые стороны Arma, базы рядом, армия чужой стороны', () => {
  const b = napf.blank(altis, 2);
  assert.throws(() => napf.validate({...b, sides: b.sides.map(s => ({...s, armaSide: 'west'}))}, {worlds}), /разные стороны Arma/);
  assert.throws(() => napf.validate({...b, sides: [b.sides[0], {...b.sides[1], base: [b.sides[0].base[0] + 100, b.sides[0].base[1]]}]}, {worlds}), /ближе 3 км/);
  assert.throws(() => napf.validate({...b, sides: [b.sides[0], {...b.sides[1], armyId: army.id}]}, {worlds, armies}), /другой стороны/);
});

test('ресурсы и армии попадают в aw_scenario.sqf', () => {
  const b = napf.blank(altis, 2);
  b.sides[0].armyId = army.id; b.sides[0].income = 1.5; b.sides[1].start.air = 9000; b.sides[1].faction = 'OPF_F';
  const v = napf.validate(b, {worlds, armies});
  const sqf = napf.scenarioSqf(v, altis, {armies});
  assert.match(sqf, /\["facP", "BLU_F"\]/);
  assert.match(sqf, /\["facE", "OPF_F"\]/);
  assert.match(sqf, /AW_armies = createHashMapFromArray \[\["WEST", \["B_Soldier_F", "B_medic_F", "B_MRAP_01_F"\]\]\]/);
  assert.match(sqf, /NF_econIncome = createHashMapFromArray \[\["WEST", 1\.5\], \["EAST", 1\]\]/);
  assert.match(sqf, /\["air", 9000\]/);
  assert.match(sqf, /NF_mcfg set \["cell", 960\]/);
});

test('сборка миссии: движок скопирован, данные сценария, группа у базы, параметры лобби', () => {
  const missionsDir = tmp();
  const b = napf.blank(altis, 2);
  b.folder = 'AW_Front_Test'; b.title = 'Тест "Алтис"'; b.startDialog = false; b.naval = false;
  const r = napf.build(b, {worlds, armies, missionsDir});
  const dir = path.join(missionsDir, 'AW_Front_Test.Altis');
  assert.strictEqual(r.path, dir);
  for (const f of ['init.sqf', 'nf/front.sqf', 'sx/setup.sqf', 'aw_scenario.sqf', 'aw_layout.json']) assert.ok(fs.existsSync(path.join(dir, f)), f);
  assert.match(fs.readFileSync(path.join(dir, 'init.sqf'), 'utf8'), /"aw_scenario\.sqf"/);
  const sqm = fs.readFileSync(path.join(dir, 'mission.sqm'), 'utf8');
  const base = b.sides[0].base;
  assert.ok(sqm.includes(`position[]={${base[0] - 36},`), 'группа игрока перенесена к базе');
  assert.ok(!sqm.includes('position[]={6860,'), 'координат Перта не осталось');
  const ext = fs.readFileSync(path.join(dir, 'description.ext'), 'utf8');
  assert.match(ext, /onLoadName = "Тест ""Алтис""";/);
  assert.match(ext, /class SX_setup\s*\{[\s\S]*?default = 0;/);
  assert.match(ext, /class SX_naval\s*\{[\s\S]*?default = 0;/);
  // режим и снабжение можно сменить в лобби; по умолчанию — как в сценарии (0)
  assert.match(ext, /class SX_jobs\s*\{[\s\S]*?default = 0;/);
  assert.match(ext, /class SX_supply\s*\{[\s\S]*?default = 0;/);
  const core = fs.readFileSync(path.join(dir, 'sx', 'core.sqf'), 'utf8');
  assert.match(core, /\["SX_jobs", 0\] call SX_fnc_param/);
  assert.match(core, /AW_supplyMode = \["auto", "air", "ground"\] select/);
  for (const f of ['strongpoints', 'keytargets'])
    assert.match(fs.readFileSync(path.join(dir, 'sx', f + '.sqf'), 'utf8'), /AW_warOnly/, f + ': «только война» выключает');
  const layout = JSON.parse(fs.readFileSync(path.join(dir, 'aw_layout.json'), 'utf8'));
  assert.strictEqual(layout.world, 'Altis');
  assert.ok(layout.sectors.length >= 2);
  assert.throws(() => napf.build(b, {worlds, armies, missionsDir}), /Папка уже есть/);
});

test('API: черновик, сохранение с ревизией, сборка, удаление', async () => {
  const store = createStore(tmp()), missionsDir = tmp(), ctx = {worlds, armies};
  const call = (m, p, d) => handle(m, new URL('http://x' + p), d, {store, ctx, missionsDir});
  const meta = await call('GET', '/api/napf/meta');
  assert.strictEqual(meta.pools.length, 12);
  const draft = await call('GET', '/api/napf/blank?world=Altis&sides=3');
  assert.strictEqual(draft.sides.length, 3);
  Object.assign(draft.towns.find(t => t.name === 'София'), {owner: 'GUER', sector: true});
  const saved = await call('POST', '/api/napf/scenario', {scenario: draft});
  assert.strictEqual(saved.revision, 1);
  const again = await call('POST', '/api/napf/scenario', {scenario: {...saved, title: 'Второй'}});
  assert.strictEqual(again.revision, 2);
  await assert.rejects(call('POST', '/api/napf/scenario', {scenario: saved}), /изменён в другом окне/);
  assert.strictEqual((await call('GET', '/api/napf/scenarios')).scenarios.length, 1);
  const built = await call('POST', '/api/napf/build', {id: saved.id});
  assert.strictEqual(built.sideCount, 3);
  await call('POST', '/api/napf/scenario-delete', {id: saved.id, revision: 2});
  assert.strictEqual((await call('GET', '/api/napf/scenarios')).scenarios.length, 0);
});

test('режим «только война», снабжение и нарисованный фронт попадают в aw_scenario.sqf', () => {
  const b = napf.blank(altis, 2);
  assert.strictEqual(b.supplyMode, 'auto');
  assert.strictEqual(b.warOnly, false);
  assert.deepStrictEqual(napf.frontGrid(altis.size), {cell: 960, n: 32});
  assert.deepStrictEqual(napf.frontGrid(6400), {cell: 200, n: 32});
  const v = napf.validate({...b, warOnly: true, supplyMode: 'ground', frontCells: [[40, 'EAST'], [5, 'WEST'], [40, 'EAST']]}, {worlds});
  assert.deepStrictEqual(v.frontCells, [[5, 'WEST'], [40, 'EAST']]);
  const sqf = napf.scenarioSqf(v, altis);
  assert.match(sqf, /AW_warOnly = true;/);
  assert.match(sqf, /AW_supplyMode = "ground";/);
  assert.match(sqf, /AW_frontN = 32;/);
  assert.match(sqf, /AW_frontCells = \[\[5,1\],\[40,2\]\];/);
  assert.deepStrictEqual(napf.layout(v, altis).front.cells, [[5, 'WEST'], [40, 'EAST']]);
  assert.strictEqual(napf.validate({...b, supplyMode: 'x'}, {worlds}).supplyMode, 'auto');
  assert.throws(() => napf.validate({...b, frontCells: [[32 * 32, 'WEST']]}, {worlds}), /за пределами сетки/);
  assert.throws(() => napf.validate({...b, frontCells: [[1, 'GUER']]}, {worlds}), /одна из сторон/);
  assert.throws(() => napf.validate({...b, frontN: 16, frontCells: []}, {worlds}), /сетки 16×16/);
});
