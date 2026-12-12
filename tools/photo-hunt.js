'use strict';
/* Ручной добор фото для образцов, которые не нашёл автоматический загрузчик.
 * node tools/photo-hunt.js --collect            скачать до 6 свободных кандидатов на образец
 *                                                в data/photo-candidates/<id>/<n>.jpg + candidates.json
 * node tools/photo-hunt.js --apply picks.json   picks.json: { "<id>": <n>, ... } — выбранный человеком
 *                                                (или Claude после просмотра) кандидат идёт в data/vehicle-photos.
 * Запросы ниже подобраны вручную; лицензия проверяется тем же freeLicense, что и в основном загрузчике.
 */
const fs = require('node:fs');
const path = require('node:path');
const common = require('./photo-common');
const real = require('../control-center/real-vehicles');
const ROOT = path.resolve(__dirname, '..', 'data');
const CANDIDATES = path.join(ROOT, 'photo-candidates');
const VEHICLES = path.join(ROOT, 'vehicle-photos');
const ID = /^[A-Za-z0-9_-]{1,128}$/;

const QUERIES = {
  radar_p: ['P-18 radar', 'P-18 Terek radar'], radar_prv: ['PRV-16 radar', 'PRV-13 height finder'], radar_son: ['SON-9 radar', 'Fire Can radar'],
  radar_us: ['AN/TPS-75 radar', 'AN/TPS-59 radar'], sentinel_radar: ['AN/MPQ-64 Sentinel', 'Sentinel radar US Army'], puazo: ['PUAZO', 'ПУАЗО'],
  pu12: ['PU-12 command vehicle', 'ПУ-12'], krug_1s12: ['1S12 radar', 'Krug 1S12'], krug_1s32: ['1S32 radar', 'Pat Hand radar'],
  linebacker: ['M6 Linebacker', 'Bradley Linebacker Stinger'], lav_ad: ['LAV-AD', 'LAV-AD air defense USMC'], stormer_hvm: ['Stormer HVM', 'Starstreak Stormer'],
  fb6: ['FB-6A', 'FB-6A air defense'], lr_snatch: ['Snatch Land Rover', 'Snatch Land Rover patrol'], dpv: ['Desert Patrol Vehicle', 'Chenowth DPV'],
  jackal: ['Jackal MWMIK', 'Jackal 2 vehicle British Army'], m1030: ['M1030 motorcycle', 'Kawasaki KLR650 military'], csk181: ['Dongfeng Mengshi', 'CSK-181'],
  bj2022: ['BAIC BJ2022', 'BJ2022 PLA'], m1134: ['M1134 Stryker ATGM', 'Stryker ATGM TOW'], m1129: ['M1129 Stryker mortar carrier', 'Stryker mortar 120mm'],
  warrior: ['FV510 Warrior', 'Warrior IFV British Army'], husky_tsv: ['Husky TSV', 'Husky tactical support vehicle'], kraz_shrek: ['KrAZ Shrek', 'KrAZ Shrek One'],
  ejder: ['Ejder Yalçın', 'Nurol Ejder'], aft10: ['AFT-10', 'AFT-10 anti-tank'], ztl11: ['ZTL-11', 'Type 11 assault gun'], pll09: ['PLL-09', 'PLL-09 howitzer'],
  pcl181: ['PCL-181', 'PCL-181 howitzer'], l118: ['L118 light gun', 'L118 105mm Royal Artillery'], l134: ['L134A1', 'Heckler Koch GMG'],
  m6mortar: ['Hirtenberger M6 mortar', '60mm commando mortar'], igla_pod: ['Igla Dzhigit', 'Dzhigit launcher'], stinger_pod: ['Stinger pedestal launcher', 'Stinger dual mount'],
  rbs70: ['RBS 70', 'RBS 70 launcher'], ka137: ['Ka-137', 'Kamov Ka-137'], s70: ['Sukhoi Okhotnik', 'S-70 Okhotnik'], burraq: ['Burraq UAV', 'NESCOM Burraq'],
  drone40: ['Drone40', 'DefendTex Drone40'], blackhornet: ['Black Hornet nano', 'PD-100 Black Hornet'], orc: ['Offshore Raiding Craft', 'Offshore raiding craft Royal Marines'],
  a3_greyhawk: ['United 40 UAV', 'Yabhon United 40'], a3_mpq105: ['AN/MPQ-65 radar', 'Patriot radar AN/MPQ-53']
};

async function collect(options = {}) {
  const client = common.createClient(options), log = options.log || console.log;
  const only = options.only ? new Set(options.only) : null;
  const report = {};
  for (const [id, queries] of Object.entries(QUERIES)) {
    if (only && !only.has(id)) continue;
    if (!real.BY_ID.has(id)) continue;
    const seen = new Set(), list = [];
    for (const query of queries) {
      try {
        const json = await client.request(common.commonsSearchUrl('filetype:bitmap ' + query, null, 12));
        for (const c of common.commonsCandidates(json, false, true)) if (!seen.has(c.commonsUrl)) { seen.add(c.commonsUrl); list.push({ ...c, query }); }
      } catch (error) { log(id + ': ' + error.message); }
      if (list.length >= 6) break;
    }
    const dir = path.join(CANDIDATES, id);
    fs.mkdirSync(dir, { recursive: true });
    report[id] = [];
    for (const [n, c] of list.slice(0, 6).entries()) {
      try {
        const photo = await client.request(c.thumbnail, true);
        if (photo.ext !== 'jpg') continue;
        common.savePhoto(CANDIDATES, id + '/' + (n + 1) + '.jpg', photo.bytes);
        report[id].push({ n: n + 1, name: c.name, license: c.license, artist: c.artist, commonsUrl: c.commonsUrl, width: c.width, height: c.height, query: c.query });
      } catch (error) { log(id + ' #' + (n + 1) + ': ' + error.message); }
    }
    log(id + ': кандидатов ' + report[id].length);
  }
  fs.writeFileSync(path.join(CANDIDATES, 'candidates.json'), JSON.stringify(report, null, 1));
  return report;
}

function apply(picksFile, options = {}) {
  const log = options.log || console.log;
  const picks = JSON.parse(fs.readFileSync(picksFile, 'utf8'));
  const report = JSON.parse(fs.readFileSync(path.join(CANDIDATES, 'candidates.json'), 'utf8'));
  const index = common.readPhotoIndex(VEHICLES);
  let applied = 0;
  for (const [id, n] of Object.entries(picks)) {
    if (!ID.test(id) || !real.BY_ID.has(id)) { log(id + ': неизвестный образец'); continue; }
    const c = (report[id] || []).find(r => r.n === n);
    if (!c || !common.freeLicense(c.license)) { log(id + ': нет кандидата ' + n); continue; }
    const bytes = fs.readFileSync(path.join(CANDIDATES, id, n + '.jpg'));
    common.savePhoto(VEHICLES, id + '.jpg', bytes);
    index[id] = { file: id + '.jpg', article: null, articleUrl: null, license: c.license, artist: c.artist, commonsUrl: c.commonsUrl,
      width: c.width, height: c.height, query: c.query, matchedBy: 'manual', photoOwner: id, subject: 'manual:' + id };
    applied++; log(id + ' ← ' + c.name);
  }
  common.savePhotoIndex(VEHICLES, index);
  log('Применено: ' + applied);
  return applied;
}

if (require.main === module) {
  const args = process.argv.slice(2);
  const run = args[0] === '--apply' ? Promise.resolve(apply(args[1])) : args[0] === '--collect' ? collect({ only: args[1] === '--only' ? args[2].split(',') : null }) : Promise.reject(Error('Ключ: --collect [--only id1,id2] | --apply picks.json'));
  run.catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = { QUERIES, collect, apply, CANDIDATES };
