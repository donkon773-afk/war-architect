'use strict';
const common = require('./photo-common');

function normalize(value) {
  return String(value || '').normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-zа-яё0-9]/g, '');
}
const ALIASES = {
  '9K33 Osa': ['Osa', '9K33'], '2K12 Kub': ['Kub', '2K12'],
  'Buk missile system': ['Buk', '9K37'], 'Tor missile system': ['Tor', '9K330', '9K331', '9K332'],
  'Pantsir missile system': ['Pantsir', '96K6'], '2K22 Tunguska': ['Tunguska', '2K22'],
  'MIM-104 Patriot': ['Patriot', 'MIM104'], 'MIM-23 Hawk': ['Hawk', 'MIM23'],
  'Iron Dome': ['IronDome'], "David's Sling": ['DavidsSling'], 'Arrow 3': ['Arrow3'],
  'Arrow (missile)': ['Arrow2'], 'IRIS-T SLM': ['IRISTSLM', 'IRISTSL'],
  'SAMP/T': ['SAMPT', 'Aster30'], 'Terminal High Altitude Area Defense': ['THAAD'],
  'Flakpanzer Gepard': ['Gepard'], 'M1 Abrams': ['M1', 'Abrams'],
  'M1161 Growler': ['M1161', 'Growler'], 'Willys MB': ['WillysMB'],
  'AN/TWQ-1 Avenger': ['Avenger', 'ANTWQ1'],
  'Land Rover Defender': ['LandRoverDefender', 'WMIK'],
  'Combat Vehicle 90': ['CV90', 'CombatVehicle90'], 'Type 99 tank': ['Type99', 'ZTZ99'],
  'Type 96 tank': ['Type96', 'ZTZ96'], 'Type 15 tank': ['Type15', 'ZTQ15'],
  'Type 08 armoured fighting vehicle': ['Type08', 'ZBL08'],
  'Heavy Expanded Mobility Tactical Truck': ['HEMTT'], 'Medium Tactical Vehicle Replacement': ['MTVR'],
  'Family of Medium Tactical Vehicles': ['FMTV'], 'First-person view (radio control)': ['FPV', 'FirstPersonView'],
  'MBDA MICA': ['MICA'], 'Meteor (missile)': ['Meteor'],
  'R-74 (missile)': ['R74', 'K74'], 'Kh-55': ['Kh55', 'Kh555'],
  'R-360 Neptune': ['R360', 'Neptune'], '3M-54 Kalibr': ['Kalibr', '3M14', '3M54'],
  '9K720 Iskander': ['Iskander', '9K720', '9M728', '9M723'],
  'AeroVironment Switchblade': ['Switchblade'], 'ZALA Lancet': ['Lancet'],
  'Sukhoi Su-17': ['Su17', 'Su22'],
  'Boeing F/A-18E/F Super Hornet': ['FA18', 'SuperHornet'],
  'Saab JAS 39 Gripen': ['JAS39', 'Gripen'], 'Eurofighter Typhoon': ['Eurofighter', 'Typhoon', 'EF2000'],
  'Dassault Rafale': ['Rafale'], 'Panavia Tornado': ['Tornado'], 'Eurocopter Tiger': ['EurocopterTiger', 'TigerHAD'],
  'Bayraktar Akıncı': ['Akinci'], 'Kronshtadt Orion': ['KronshtadtOrion', 'Inokhodets'],
  'CAIG Wing Loong II': ['WingLoongII', 'WingLoong2'], 'Yakovlev Pchela': ['Pchela'],
  'Taurus KEPD 350': ['Taurus', 'KEPD350'], 'Storm Shadow': ['StormShadow', 'SCALPEG'],
  'Precision Strike Missile': ['PrSM', 'PrecisionStrikeMissile'], 'Scud missile': ['Scud', 'R17'],
  'Tomahawk (missile)': ['Tomahawk', 'BGM109'], 'Harpoon (missile)': ['Harpoon', 'AGM84', 'RGM84'],
  'Naval Strike Missile': ['NavalStrikeMissile', 'NSM'], 'Sky Sabre': ['SkySabre', 'CAMM'],
  'S-300VM missile system': ['S300V'], 'Alvis Stormer': ['Stormer'],
  // Длинные названия статей без номера: подтверждаем по короткому имени.
  'M6 Linebacker': ['Linebacker'], 'Warrior tracked armoured vehicle': ['Warrior', 'FV510', 'FV512'],
  'Wiesel AWC': ['Wiesel'], 'GAZ Vodnik': ['Vodnik', 'GAZ3937'], 'Jackal (vehicle)': ['Jackal', 'MWMIK'],
  'Ocelot (vehicle)': ['Foxhound', 'Ocelot'], 'Black Hornet Nano': ['BlackHornet', 'PD100'],
  'AN/MPQ-64 Sentinel': ['Sentinel', 'MPQ64'], 'AgustaWestland AW159 Wildcat': ['Wildcat', 'AW159'],
  'Land Rover Wolf': ['WMIK', 'LandRoverWolf'], 'Snatch Land Rover': ['Snatch'], 'MAN HX range of tactical trucks': ['MANHX', 'HX58', 'HX60', 'HX77'],
  'CASC Rainbow': ['CH3', 'CH4', 'CH5', 'Rainbow'], 'CAIG Wing Loong II': ['WingLoong', 'GJ2'], 'NESCOM Burraq': ['Burraq'],
  'Roussen-class fast attack craft': ['Roussen'], 'Soviet aircraft carrier Ulyanovsk': ['Ulyanovsk'],
  'Offshore raiding craft': ['OffshoreRaidingCraft', 'ORC'], 'Landing Craft Utility': ['LCU'], 'PUAZO': ['PUAZO'],
  'Black Eagle (tank)': ['BlackEagle', 'Object640'], 'Namer': ['Namer'], 'KamAZ Typhoon': ['Typhoon', 'Taifun'],
  'Bell Boeing Quad TiltRotor': ['QuadTiltRotor', 'QTR'], 'Kurganets-25': ['Kurganets'], 'Polaris DAGOR': ['DAGOR'],
  'THeMIS': ['THeMIS'], 'Nebo radar': ['Nebo'], 'Type 09 self-propelled anti-aircraft gun': ['PGZ09', 'PGZ07', 'Type09'],
  'Sukhoi S-70 Okhotnik-B': ['Okhotnik', 'S70'], 'BAIC BJ2022': ['BJ2022', 'BJ40'], 'Desert Patrol Vehicle': ['DesertPatrolVehicle', 'DPV', 'LSV'],
  'Kawasaki KLR650': ['KLR650', 'M1030'], 'International MXT-MV': ['MXT', 'Husky'], 'KrAZ Shrek One': ['Shrek'], 'Nurol Ejder': ['Ejder'],
  'P-18 radar': ['P18', 'Terek'], 'Dongfeng Mengshi': ['Mengshi', 'CSK181', 'EQ2050']
};
function subjectTokens(job) {
  if (job.tokens?.length) return job.tokens.map(normalize).filter(Boolean);
  const title = job.title || job.designation || job.name || '';
  if (ALIASES[title]) return ALIASES[title].map(normalize);
  const bare = title.replace(/\([^)]*\)/g, '').trim();
  const codes = bare.match(/\b(?:[a-z]{1,5}(?:[/-][a-z]{1,5})?[- ]?\d+[a-z]?(?:[-/.]\d+[a-z]?)?|\d+[a-z]{1,3}[- ]?\d+[a-z]?)\b/gi);
  // Для названий без номера используем всё название: отдельное слово
  // производителя или «missile» не подтверждает соответствие образцу.
  return [...new Set((codes || [bare]).map(normalize).filter(Boolean))];
}
function containsToken(value, token) {
  const parts = String(value || '').normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().match(/[a-zа-яё0-9]+/g) || [];
  const text = parts.join('');
  const ends = new Set();
  let offset = 0;
  for (const part of parts) { offset += part.length; ends.add(offset); }
  let start = 0;
  for (const part of parts) {
    if (text.startsWith(token, start)) {
      const next = text[start + token.length] || '';
      // F-16C допустим для семейства F-16; S-4000 и Torpedo — нет.
      if (ends.has(start + token.length) || (/\d$/.test(token) && !/\d/.test(next))) return true;
    }
    start += part.length;
  }
  return false;
}
function matchesSubject(job, article, fileName) {
  // Статья ru.wikipedia подтверждается русским названием («Хризантема», «Рубеж»).
  return subjectTokens(job).some(token => [article, fileName].some(value => containsToken(value, token)))
    || (job.ruTokens || []).some(token => containsToken(article, token));
}
function commonsName(row) {
  try {
    const url = common.safeUrl(row?.commonsUrl, 'commons.wikimedia.org');
    return url ? decodeURIComponent(new URL(url).pathname).split('/wiki/')[1] || '' : '';
  } catch { return ''; }
}
function subjectKey(job) { return normalize(job.title || job.designation || job.name) + (job.commonsFirst ? 'mounted' : '') + (job.variant ? ':' + job.variant.id : ''); }
// Снимок Commons, в имени которого названа именно эта модификация (см. VARIANTS в fetch-vehicle-photos.js).
async function findVariantPhoto(client, job) {
  const re = new RegExp(job.variant.re, 'i');
  const values = common.commonsCandidates(await client.request(common.commonsSearchUrl(job.variant.query, null, 20)), false, true)
    .filter(c => re.test(c.name.replace(/^File:/i, '').replace(/_/g, ' ')))
    .map(c => ({ ...c, article: null, articleUrl: null, matchedBy: 'variant' }));
  return values.find(c => c.quality !== 'low') || values[0] || null;
}
function wikipediaUrl(job, search = false, lang = 'en') {
  const params = { action: 'query', format: 'json', prop: 'pageimages|info', piprop: 'thumbnail|name', pithumbsize: '1024', inprop: 'url', redirects: '1' };
  Object.assign(params, search || !job.title ? { generator: 'search', gsrsearch: job.query, gsrlimit: '5', gsrnamespace: '0' } : { titles: job.title });
  return 'https://' + (lang === 'ru' ? 'ru' : 'en') + '.wikipedia.org/w/api.php?' + new URLSearchParams(params);
}
async function findSubjectPhoto(client, job, rejected = () => {}) {
  const low = [];
  let exactArticle = false;
  const evaluate = (json, articles, matchedBy) => {
    rejected(common.pages(json).filter(p => p.imageinfo?.[0] && !common.parseCommons({ query: { pages: { p } } })).length);
    const values = common.commonsCandidates(json, false, true).map(credit => {
      const page = articles.find(p => normalize(p.name) === normalize(credit.name.replace(/^File:/i, '')));
      return { ...credit, article: page?.article || null, articleUrl: page?.articleUrl || null, matchedBy };
    }).filter(credit => matchesSubject(job, credit.article, credit.name));
    low.push(...values.filter(c => c.quality === 'low'));
    return values.find(c => c.quality !== 'low');
  };
  const fromWikipedia = async (search, lang = 'en') => {
    const json = await client.request(lang === 'ru' ? wikipediaUrl({ query: job.ruQuery }, true, 'ru') : wikipediaUrl(job, search));
    const articles = common.pages(json).map(p => common.parseWikipedia({ query: { pages: { p } } })).filter(Boolean)
      .filter(p => matchesSubject(job, p.article, p.name));
    if (!search) exactArticle = articles.length > 0;
    if (!articles.length) return null;
    return evaluate(await client.request(common.commonsSearchUrl('', articles.map(p => p.name))), articles, search ? 'search' : 'title');
  };
  if (job.variant) { const credit = await findVariantPhoto(client, job); if (credit) return credit; }
  if (!job.commonsFirst) {
    if (job.title) { const credit = await fromWikipedia(false); if (credit) return credit; }
    if (!exactArticle) { const credit = await fromWikipedia(true); if (credit) return credit; }
    // Русская Википедия: советская и российская техника часто описана только там.
    if (job.ruQuery) { const credit = await fromWikipedia(true, 'ru'); if (credit) return credit; }
  }
  const credit = evaluate(await client.request(common.commonsSearchUrl(job.query)), [], 'search');
  return credit || low.sort((a, b) => b.score - a.score)[0] || null;
}

// Только чтение, без сети. Локальное имя a3_rhea.jpg не является доказательством:
// проверяем исходное имя Commons и статью из атрибуции.
function inspectIndex(index, jobs, directory) {
  const byId = new Map(jobs.map(j => [j.id, j])), reasons = new Map(), files = new Map();
  const flag = (id, reason) => reasons.set(id, [...(reasons.get(id) || []), reason]);
  for (const [id, row] of Object.entries(index)) {
    const job = byId.get(id);
    // Снимок, выбранный вручную после просмотра (tools/photo-hunt.js), не проверяется по имени файла.
    const manual = row?.matchedBy === 'manual' && row.subject === 'manual:' + id && row.photoOwner === id;
    if (!job || (!manual && !matchesSubject(job, row?.article, commonsName(row)))) flag(id, 'статья/Commons не содержат обозначение образца');
    if (!common.indexedPhoto(index, id, directory)) flag(id, 'файл или атрибуция недействительны');
    if (job && !manual && row?.subject && row.subject !== subjectKey(job)) flag(id, 'чужой образец-аналог');
    if (row?.file) files.set(row.file, [...(files.get(row.file) || []), id]);
  }
  for (const ids of files.values()) {
    if (ids.length < 2) continue;
    const first = index[ids[0]], subject = byId.get(ids[0]) && subjectKey(byId.get(ids[0]));
    if (!first.article || ids.some(id => index[id].article !== first.article || !byId.get(id) || subjectKey(byId.get(id)) !== subject)) {
      for (const id of ids) flag(id, 'общий файл без совпадающих статьи и образца-аналога');
    }
  }
  for (const [id, row] of Object.entries(index)) {
    if (!row?.photoOwner) continue; // старый индекс ещё не содержит владельца
    const owner = index[row.photoOwner];
    if (!owner || owner.file !== row.file || (id !== row.photoOwner && (!row.article || owner.article !== row.article || !byId.get(id) || !byId.get(row.photoOwner) || subjectKey(byId.get(id)) !== subjectKey(byId.get(row.photoOwner))))) flag(id, 'неверный владелец общего файла');
  }
  return { checked: Object.keys(index).length, suspicious: [...reasons].map(([id, reasons]) => ({ id, file: index[id]?.file || null, reasons })) };
}
function verify(directory, jobs, log = console.log, only = null) {
  const fs = require('node:fs'), path = require('node:path');
  let index = {};
  try { index = JSON.parse(fs.readFileSync(path.join(directory, 'index.json'), 'utf8')); }
  catch (error) { if (error.code !== 'ENOENT') throw Error('Не удалось прочитать index.json: ' + error.message); }
  if (!index || Array.isArray(index) || typeof index !== 'object') throw Error('Некорректный index.json');
  const report = inspectIndex(index, jobs, directory);
  if (only) report.suspicious = report.suspicious.filter(r => only.has(r.id));
  for (const row of report.suspicious) log(row.id + ': подозрительно (' + row.file + '): ' + row.reasons.join('; '));
  log('Проверено: ' + report.checked + '; подозрительных: ' + report.suspicious.length);
  return report;
}
module.exports = { normalize, subjectTokens, matchesSubject, commonsName, subjectKey, wikipediaUrl, findSubjectPhoto, inspectIndex, verify };
