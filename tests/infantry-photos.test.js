'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { Writable } = require('node:stream');
const { finished } = require('node:stream/promises');
const infantry = require('../control-center/infantry-photos');
const common = require('../tools/photo-common');
const fetcher = require('../tools/fetch-vehicle-photos');
const library = require('../control-center/photo-library');
const { runReference } = require('../tools/fetch-reference-photos');
const { realworldJobs } = require('../tools/reference-photo-jobs');
const catalog = require('../control-center/armies-catalog');
const real = require('../control-center/real-vehicles');
const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
function temp(t) {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-infantry-photos-'));
  t.after(() => fs.rmSync(directory, { recursive: true, force: true })); return directory;
}
function candidate(name = 'Soldier.jpg', extra = {}, license = 'CC BY-SA 4.0') {
  return { title: 'File:' + name, imageinfo: [{ width: 2400, height: 1600,
    thumburl: 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Soldier.jpg/1024px-Soldier.jpg',
    descriptionurl: 'https://commons.wikimedia.org/wiki/File:' + name,
    extmetadata: { LicenseShortName: { value: license }, Artist: { value: '<b>Author</b>' } }, ...extra }] };
}
const response = (...pages) => ({ query: { pages: Object.fromEntries(pages.map((p, i) => [i + 1, p])) } });
const json = value => new Response(JSON.stringify(value), { headers: { 'content-type': 'application/json' } });
function fixture(t, jobs, replies, options = {}) {
  const calls = [], directory = options.outDir || temp(t); let clock = 0;
  return { calls, directory, options: { mode: 'infantry', jobs, outDir: directory, log() {},
    now: () => clock, sleep: async ms => { clock += ms; }, ...options,
    fetchImpl: async url => { calls.push(new URL(url)); assert(replies.length, 'неожиданный запрос: ' + url); const value = replies.shift(); return value instanceof Response ? value : json(value); } } };
}
const job = (country, role) => ({ id: country + '|' + role, country, role, query: infantry.infantryQuery(country, role) });

test('infantry roles cover specialist names, Russian labels, weapon hints and a rifleman fallback', () => {
  for (const [unit, expected] of [
    [{ class: 'B_Soldier_AR_F' }, 'machine_gunner'], [{ classname: 'rhs_msv_emr_machinegunner' }, 'machine_gunner'],
    [{ class: 'B_soldier_M_F' }, 'marksman'], [{ class: 'B_sniper_F' }, 'sniper'], [{ class: 'B_Fighter_Pilot_F' }, 'jet_pilot'], [{ displayName: 'Марксман' }, 'marksman'], [{ displayName: 'Снайпер' }, 'sniper'],
    [{ class: 'CUP_B_US_Soldier_LAT' }, 'antitank'], [{ label: 'Гранатомётчик' }, 'antitank'],
    [{ class: 'B_medic_F', weapons: ['M4', 'M136'] }, 'medic'], [{ label: 'Сапёр' }, 'engineer'],
    [{ class: 'B_soldier_SL_F' }, 'commander'], [{ label: 'Офицер' }, 'commander'],
    [{ class: 'B_helipilot_F' }, 'pilot'], [{ class: 'B_crew_F' }, 'crew'],
    [{ class: 'B_recon_F' }, 'recon'], [{ label: 'Спецназ' }, 'recon'],
    [{ class: 'Flex_CUP_IAF_antiair' }, 'air_defense'], [{ weapons: ['launch_B_Titan_F'] }, 'rifleman'],
    [{ weapons: ['rhs_weap_igla'] }, 'air_defense'], [{ weapons: ['rhs_weap_rpg7'] }, 'antitank'],
    [{ weapons: ['rhs_weap_m110'] }, 'marksman'], [{ weapons: ['rhs_weap_m24'] }, 'sniper'], [{ weapons: ['rhs_weap_pkm'] }, 'machine_gunner'],
    [{ role: 'machine_gunner', class: 'Unknown' }, 'machine_gunner'], [{ role: 'air_defense' }, 'air_defense'],
    [{ class: 'Unknown' }, 'rifleman'], [{}, 'rifleman']
  ]) assert.equal(infantry.infantryRole(unit), expected, JSON.stringify(unit));
});

test('faction prefixes identify real armies, distinguish USMC and do not guess from side or UK3CB alone', () => {
  for (const [prefix, id] of [
    ['CUP_B_US_Army', 'us'], ['rhsusf_army', 'us'], ['rhs_faction_usmc_wd', 'usmc'],
    ['CUP_O_RU', 'russia'], ['rhs_msv', 'russia'], ['rhs_faction_vdv', 'russia'],
    ['UK3CB_BAF_Faction_Army_MTP', 'uk'], ['CUP_B_GB', 'uk'], ['BWA3_Faction_Fleck', 'germany'],
    ['CUP_B_GER', 'germany'], ['France', 'france'], ['O_ChinaD', 'china'], ['PLA_Faction', 'china'],
    ['CUP_B_AFU', 'ukraine'], ['b_afougf', 'ukraine'], ['CFP_B_ILIDF', 'israel'],
    ['CUP_B_PL', 'poland'], ['CUP_B_CZ', 'czechia'], ['TFC_CAF_A3_ARMY', 'canada'],
    ['ADFRC_F_MD', 'australia'], ['rhssaf_faction_army', 'serbia'], ['O_SAF', 'serbia'],
    ['CFP_B_CAF', 'chad'], ['UK3CB_CW_SOV_O_EARLY', 'ussr'], ['CFP_O_IQARMY', 'iraq'], ['OPF_R_F', 'russia']
  ]) { const found = infantry.factionCountry(prefix); assert.equal(found?.id, id, prefix); assert.equal(found.analog, false); }
  for (const prefix of ['unknown', 'UK3CB', 'west', 'CFP_I_IS', 'CFP_O_TBAN', 'UK3CB_TKP_O', 'UK3CB_CHC_B']) assert.equal(infantry.factionCountry(prefix), null);
  // Выбор владельца: вымышленные армии модов — фото ближайшей реальной армии с пометкой «аналог».
  for (const [prefix, id] of [['CUP_B_CDF', 'czechia'], ['CUP_I_PMC_ION', 'us'], ['UK3CB_TKA_O', 'afghanistan'], ['CUP_O_SLA', 'serbia'], ['CUP_I_RACS', 'greece'], ['UK3CB_LSM_I', 'lithuania']]) {
    const found = infantry.factionCountry(prefix); assert.equal(found?.id, id, prefix); assert.equal(found.analog, true); assert.equal(found.analogOf, id);
  }
  assert.equal(infantry.describeInfantry({ class: 'CUP_B_US_Soldier', faction: 'Unknown' }).photoKey, null);
});

test('fictional factions carry an explicit analog flag and caption', () => {
  for (const [faction, id] of [['BLU_F', 'us'], ['NATO', 'us'], ['OPF_F', 'iran'], ['CSAT', 'iran'], ['IND_F', 'greece'], ['IND_E_F', 'lithuania'], ['BLU_G_F', 'greece'], ['OPF_T_F', 'china']]) {
    const found = infantry.factionCountry(faction); assert.equal(found?.id, id, faction); assert.equal(found.analog, true);
    assert.match(infantry.describeInfantry({ faction }).photoCaption, /^аналог: /);
  }
});

test('infantry plan contains only encountered country/role pairs and English Commons File searches', () => {
  const jobs = infantry.infantryJobs([
    { kind: 'INFANTRY', class: 'B_Soldier_AR_F', faction: 'CUP_O_RU' },
    { kind: 'INFANTRY', class: 'B_Soldier_AR_F', faction: 'rhs_msv' },
    { section: 'infantry', class: 'B_sniper_F', faction: 'CUP_B_US_Army' },
    { section: 'infantry', class: 'B_soldier_F', faction: 'Unknown' },
    { kind: 'CAR', class: 'car', faction: 'CUP_B_US_Army' }
  ]);
  assert.deepEqual(jobs.map(j => j.id), ['russia|machine_gunner', 'us|sniper']);
  assert.equal(jobs[0].query, 'Russian Ground Forces soldier machine gunner PKM');
  assert.equal(infantry.infantryQuery('us', 'sniper'), 'US Army soldier sniper M110');
  assert.equal(infantry.infantryQuery('germany', 'rifleman'), 'Bundeswehr soldier rifleman G36');
  const url = new URL(common.commonsSearchUrl(jobs[0].query));
  for (const [key, expected] of Object.entries({ generator: 'search', gsrnamespace: '6', gsrlimit: '5', iiurlwidth: '1024', iiprop: 'extmetadata|url|size' })) assert.equal(url.searchParams.get(key), expected);
  assert.throws(() => infantry.infantryQuery('__proto__', 'rifleman'));
});

test('quality filters reject small originals, unfree images, untrusted hosts and infantry ceremony photos', () => {
  for (const name of ['parade.jpg', 'ceremony.jpg', 'museum.jpg', 'reenactment.jpg', 'airsoft.jpg', 'cosplay.jpg', 'WWII.jpg', 'Soldier_1944.jpg', '1940s.jpg', 'diagram.jpg']) assert.equal(common.allowedInfantryFile(name), false, name);
  const values = [candidate('Small.jpg', { width: 799 }), candidate('Unknown.jpg', { width: undefined }), candidate('Bad.jpg', {}, 'CC BY-NC 4.0'), candidate('Host.jpg', { thumburl: 'https://evil.test/a.jpg' }), candidate('parade.jpg')];
  assert.equal(common.commonsCandidates(response(...values), true).length, 0);
  const ranked = common.commonsCandidates(response(candidate('Portrait.jpg', { width: 4000, height: 5000 }), candidate('Tank_model.jpg', { width: 6000 }), candidate('Landscape.jpg', { width: 2000, height: 1200 }), candidate('Wide.jpg', { width: 3000, height: 1800 })));
  assert.deepEqual(ranked.map(c => c.name), ['File:Wide.jpg', 'File:Landscape.jpg', 'File:Portrait.jpg', 'File:Tank_model.jpg']);
  assert.equal(common.commonsCandidates(response(candidate('Minimum.jpg', { width: 800, height: 600 }))).length, 1);
});

test('dry-run infantry, realworld and force vehicle plans never fetch or write and estimate files/volume', async t => {
  for (const options of [{ mode: 'infantry', jobs: [job('us', 'medic'), job('us', 'sniper')] }, { mode: 'realworld', jobs: [{ id: 'aircraft|f16c', query: 'F-16 aircraft' }] }, { samples: [real.BY_ID.get('t72b3')], force: true }]) {
    const lines = [], directory = path.join(temp(t), 'absent');
    await fetcher.run({ ...options, dryRun: true, outDir: directory, log: line => lines.push(line), fetchImpl() { throw Error('Сеть запрещена'); } });
    assert.equal(fs.existsSync(directory), false);
    assert(lines.some(line => /Оценка: до \d+ файлов.*150 КБ/.test(line)));
    if (options.mode === 'infantry') assert(lines.some(line => line.includes('общий при отсутствии роли')));
  }
  assert.equal(fetcher.parseArgs(['--dry-run', '--infantry', '--limit', '0']).mode, 'infantry');
  assert.equal(fetcher.parseArgs(['--realworld', '--dry-run']).mode, 'realworld');
  assert.throws(() => fetcher.parseArgs(['--realworld', '--infantry']));
  assert.throws(() => fetcher.parseArgs(['--infantry', '--only', '../x|medic']));
});

test('infantry downloader saves attribution, resumes, forces refresh and shares a general fallback per army', async t => {
  const jobs = [job('us', 'medic'), job('us', 'sniper')];
  const f = fixture(t, jobs, [response(), response(), response(), response(candidate('US_Army_soldier.jpg')), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } }), response(), response()]);
  const stats = await runReference(f.options);
  assert.equal(stats.saved, 2); assert.equal(stats.errors, 0); assert.equal(stats.reused, 2); assert.equal(f.calls.length, 7);
  const index = JSON.parse(fs.readFileSync(path.join(f.directory, 'index.json')));
  assert.equal(index['us|medic'].file, 'us/general.jpg'); assert.equal(index['us|sniper'].role, 'general');
  assert.equal(index['us|general'].artist, 'Author');
  assert.equal((await runReference(f.options)).skipped, 2);
  const forced = fixture(t, [job('us', 'medic')], [response(), response(candidate('US_Army_medic.jpg')), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })], { outDir: f.directory, force: true });
  assert.equal((await runReference(forced.options)).saved, 1); assert.equal(forced.calls.length, 3);
  assert.equal(JSON.parse(fs.readFileSync(path.join(f.directory, 'index.json')))['us|medic'].file, 'us/medic.jpg');
});

test('no acceptable infantry candidate leaves a null photo, not another army or a fabricated image', async t => {
  const f = fixture(t, [job('us', 'medic')], [response(), response(candidate('parade.jpg')), response(), response(candidate('small.jpg', { width: 639 })), response()]);
  assert.equal((await runReference(f.options)).notFound, 1);
  assert.equal(library.infantryPhotos(f.directory).get('us|medic'), null);
  assert.deepEqual(fs.readdirSync(f.directory), []);
});

test('realworld plans cover every record in three source files and downloader uses a separate store', async t => {
  const jobs = realworldJobs();
  for (const group of ['aircraft', 'missiles', 'air_defense']) assert(jobs.some(j => j.group === group));
  assert.equal(new Set(jobs.map(j => j.id)).size, jobs.length);
  const f = fixture(t, jobs.slice(0, 1), [response(), response(), response(candidate('F-16C.jpg')), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })], { mode: 'realworld' });
  assert.equal((await runReference(f.options)).saved, 1);
  assert(library.library(f.directory, 'realworld').get(jobs[0].id));
  assert.equal(library.infantryPhotos(f.directory).get(jobs[0].id), null);
  assert.equal(jobs.find(j => j.id === 'air_defense|igla').query, '9K38 Igla air defence system');
  assert.equal(jobs.find(j => j.id === 'missiles|r73').query, 'R-73 missile');
});

test('photo API validates country, role, URL encoding, indexed paths and realpath containment', async t => {
  const directory = temp(t); fs.mkdirSync(path.join(directory, 'us'));
  fs.writeFileSync(path.join(directory, 'us', 'medic.jpg'), jpeg);
  const row = { file: 'us/medic.jpg', license: 'CC BY 4.0', artist: 'Author', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Medic.jpg' };
  const index = { 'us|medic': row, 'us|sniper': { ...row, file: '../outside.jpg' }, 'us|crew': { ...row, file: 'us\\medic.jpg' }, 'us|engineer': { ...row, file: 'us/../../outside.jpg' }, 'russia|medic': row, 'us|commander': { ...row, commonsUrl: 'javascript:alert(1)' } };
  fs.writeFileSync(path.join(directory, 'index.json'), JSON.stringify(index));
  const chunks = [], res = new Writable({ write(chunk, _, done) { chunks.push(chunk); done(); } });
  res.writeHead = (status, headers) => { res.status = status; res.headers = headers; };
  assert(library.referencePhoto({ method: 'GET' }, res, new URL('http://localhost/api/armies/infantry-photo/us/medic'), { infantry: directory }));
  await finished(res); assert.equal(res.status, 200); assert.deepEqual(Buffer.concat(chunks), jpeg);
  assert.equal(res.headers['X-Content-Type-Options'], 'nosniff');
  for (const suffix of ['us/sniper', 'us/crew', 'us/engineer', 'russia/medic', 'us/commander', 'us/unknown', 'unknown/medic', 'us/%2e%2e%2foutside', 'us%5c..%5crussia/medic', 'us/%00', '%E0%A4%A/medic', 'us/medic/extra', '__proto__/medic']) {
    const out = { writeHead(status) { this.status = status; }, end() {} };
    assert(library.referencePhoto({ method: 'GET' }, out, new URL('http://localhost/api/armies/infantry-photo/' + suffix), { infantry: directory })); assert.equal(out.status, 404, suffix);
  }
  assert.equal(library.referencePhoto({ method: 'POST' }, {}, new URL('http://localhost/api/armies/infantry-photo/us/medic')), false);
  const original = fs.realpathSync;
  t.mock.method(fs, 'realpathSync', (file, ...args) => file === path.join(directory, 'us', 'medic.jpg') ? path.join(directory, '..', 'escape.jpg') : original(file, ...args));
  assert.equal(library.infantryPhotos(directory).get('us|medic'), null);
});

test('realworld photo API serves indexed references and new routes are wired into armies raw after authentication', async t => {
  const directory = temp(t); fs.mkdirSync(path.join(directory, 'aircraft'));
  fs.writeFileSync(path.join(directory, 'aircraft', 'f16c.jpg'), jpeg);
  fs.writeFileSync(path.join(directory, 'index.json'), JSON.stringify({ 'aircraft|f16c': { file: 'aircraft/f16c.jpg', license: 'Public domain', artist: null, commonsUrl: 'https://commons.wikimedia.org/wiki/File:F16.jpg' } }));
  const res = new Writable({ write(_, __, done) { done(); } }); res.writeHead = status => { res.status = status; };
  assert(library.referencePhoto({ method: 'GET' }, res, new URL('http://localhost/api/armies/realworld-photo/aircraft/f16c'), { realworld: directory }));
  await finished(res); assert.equal(res.status, 200);
  const api = require('../control-center/armies-api');
  for (const route of ['infantry-photo/us/%2fescape', 'realworld-photo/aircraft/%2fescape']) {
    const out = { writeHead(status) { this.status = status; }, end() {} };
    assert(api.raw({ method: 'GET' }, out, new URL('http://localhost/api/armies/' + route))); assert.equal(out.status, 404);
  }
});

test('a small or nonfree Wikipedia illustration falls back to the best quality Commons candidate for vehicles', async t => {
  const wikipedia = { query: { pages: { 1: { title: 'T-72', fullurl: 'https://en.wikipedia.org/wiki/T-72', pageimage: 'Small.jpg', thumbnail: { source: 'https://upload.wikimedia.org/wikipedia/commons/Small.jpg' } } } } };
  const replies = [wikipedia, response(candidate('Small.jpg', { width: 640 })), { query: { pages: {} } }, response(candidate('T-72_drawing.jpg'), candidate('T-72_landscape.jpg', { width: 3000, height: 2000 })), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })];
  const f = fixture(t, [], replies, { mode: undefined, samples: [real.BY_ID.get('t72')] });
  const stats = await fetcher.run(f.options); assert.equal(stats.errors, 0); assert.equal(stats.search, 1);
  assert.equal(f.calls[1].searchParams.get('iiurlwidth'), '1024'); assert.equal(f.calls[2].hostname, 'ru.wikipedia.org'); assert.equal(f.calls[3].searchParams.get('gsrlimit'), '5');
  const index = JSON.parse(fs.readFileSync(path.join(f.directory, 'index.json')));
  assert.equal(index.t72.commonsUrl, 'https://commons.wikimedia.org/wiki/File:T-72_landscape.jpg');
  assert.equal(index.t72.width, 3000); assert.equal(index.t72.article, null);
});

test('catalog exposes role, country/role photo key and analog caption without inventing unknown numbers', () => {
  const unit = catalog.describe({ class: 'B_medic_F', kind: 'INFANTRY', faction: 'BLU_F', label: 'Медик', side: 1 });
  assert.equal(unit.role, 'medic'); assert.equal(unit.photoKey, 'us|medic'); assert.match(unit.photoCaption, /^аналог:/); assert.equal(unit.cargo, null);
});

test('known static weapons and radar domains have exact article plans and are available in the static catalog', () => {
  for (const id of ['kord', 'dshkm', 'm2hb', 'ags17', 'ags30', 'mk19', 'kornet', 'konkurs', 'tow', 'javelin', 'podnos', 'm252', 'd30', 'm119', 'zu23', 'igla_pod', 'stinger_pod', 'sentinel_radar']) {
    const sample = real.BY_ID.get(id); assert(sample, id); assert(sample.dom.includes('T'), id); assert(fetcher.plan(sample).title, id);
  }
  for (const id of ['igla_pod', 'stinger_pod']) {
    const plan = fetcher.plan(real.BY_ID.get(id)); assert.equal(plan.commonsFirst, true); assert.match(plan.query, /mounted launcher/);
  }
  assert.equal(fetcher.plan(real.BY_ID.get('a3_spartan')).title, 'RIM-116 Rolling Airframe Missile');
  assert.equal(fetcher.plan(real.BY_ID.get('a3_centurion')).title, 'RIM-162 ESSM');
});

test('infantry search keeps only photos of the right army and era (11.12.2026 review)', () => {
  const { fitsArmy } = require('../tools/photo-infantry');
  const ok = (country, name, year) => fitsArmy({ name: 'File:' + name, ...(year ? { year } : {}) }, country);
  assert.equal(ok('greece', 'Circassian_or_Turkish_volunteers_in_the_Greek_Army_during_the_Greco-Turkish_War_(1919-1922).jpg'), false);
  assert.equal(ok('uk', 'The_British_Army_in_the_United_Kingdom_1939-45_H20818.jpg'), false);
  assert.equal(ok('usmc', 'An_Australian_soldier_with_a_F89_light_machine_gun_in_2010.jpg'), false);
  assert.equal(ok('uganda', "Uganda_People's_Defence_Force_Air_Wing_Sukhoi_Su-30MK2.jpg"), false);
  assert.equal(ok('iraq', 'Iraqi_Army_soldiers_patrol.jpg', 1985), false);
  assert.equal(ok('china', 'Republic_of_China_Army_soldiers.jpg'), false);
  assert.equal(ok('sudan', 'South_Sudan_soldiers.jpg'), false);
  assert.equal(ok('ussr', 'Soviet_Army_soldiers_1989.jpg'), true);
  assert.equal(ok('australia', 'Australian_Army_soldiers_observe_North_Korea_(9408421).jpg'), true);
  assert.equal(ok('ukraine', 'Day_of_the_Armed_Forces_of_Ukraine_2023.jpg'), true);
});

test('blocklisted Commons files are refused by every photo path', () => {
  const { blockedFile } = require('../tools/photo-blocklist');
  for (const name of ['Stamp_of_Belarus_-_2000_-_Colnect_862059_-_Su_25_Attack_Aircraft.jpg', 'Arleigh_Burke-class_destroyer_Mess.jpg', 'Lockheed_Martin_F-35A_Lightning_II_3-view_drawing.png', 'Levasseur_PL.12_Annuaire_de_L%27A%C3%A9ronautique_1931.jpg'.replace('%27',"'"), 'Circassian_or_Turkish_volunteers_in_the_Greek_Army.jpg']) {
    assert.equal(blockedFile(name), true, name); assert.equal(common.allowedFile(name), false, name);
  }
  assert.equal(blockedFile('T-90M.jpg'), false);
});

test('catalog jobs search role-specific queries first; Ukraine takes only modern photos', () => {
  const { infantrySteps, fitsArmy } = require('../tools/photo-infantry');
  const queries = infantrySteps({ ...job('uk', 'medic'), extended: true }).map(s => s.query);
  assert.deepEqual(queries.slice(0, 2), ['British Army combat medic', 'British Army medic']);
  assert(infantrySteps({ ...job('ukraine', 'air_defense'), extended: true }).some(s => s.query === 'Ukrainian soldier Stinger'));
  assert.equal(infantrySteps(job('uk', 'medic')).length, 4);
  assert.deepEqual(infantrySteps(job('ukraine', 'air_defense')).find(s => s.thematic), { query: 'Igla MANPADS soldier', role: 'air_defense', thematic: true });
  assert(!fitsArmy({ name: 'Ukrainian soldiers 2008.jpg' }, 'ukraine'));
  assert(fitsArmy({ name: 'Ukrainian soldiers 2023.jpg' }, 'ukraine'));
});
