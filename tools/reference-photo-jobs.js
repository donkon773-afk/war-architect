'use strict';
const fs = require('node:fs');
const path = require('node:path');
const articles = require('./photo-articles');
const TITLES = { aircraft: articles.AIRCRAFT, missiles: articles.MISSILES, air_defense: articles.AIR_DEFENSE };
const GROUPS = { aircraft: ['aircraft.json', 'records', 'military aircraft'], missiles: ['missiles.json', 'records', 'missile'], air_defense: ['air_defense.json', 'systems', 'air defence system'] };
// Англоязычные обозначения для русских подписей: это поисковые подсказки,
// не подтверждение, что Commons располагает фотографией данной модификации.
const ENGLISH = {};
for (const [ids, name] of [
  ['su24m', 'Sukhoi Su-24M'], ['su25', 'Sukhoi Su-25SM3'], ['su27', 'Sukhoi Su-27'],
  ['su30', 'Sukhoi Su-30SM'], ['su34', 'Sukhoi Su-34'], ['su35s', 'Sukhoi Su-35S'], ['su57', 'Sukhoi Su-57'],
  ['mig29', 'Mikoyan MiG-29'], ['mig31', 'Mikoyan MiG-31BM'], ['mig31k', 'Mikoyan MiG-31K'],
  ['tu22m3', 'Tupolev Tu-22M3'], ['tu95ms', 'Tupolev Tu-95MS'], ['tu160', 'Tupolev Tu-160'],
  ['mi8', 'Mil Mi-8AMTSh'], ['mi24', 'Mil Mi-24'], ['mi28n', 'Mil Mi-28NM'], ['ka52', 'Kamov Ka-52'],
  ['orion_inokhodets', 'Kronshtadt Orion UAV'], ['a50 a_50', 'Beriev A-50'],
  ['orlan', 'Orlan-10 UAV'], ['pchela', 'Yakovlev Pchela'], ['fpv', 'FPV drone'],
  ['r73', 'R-73'], ['r74m', 'R-74M'], ['r27r', 'R-27ER'], ['r27t', 'R-27T'], ['r77', 'R-77-1'],
  ['r37m', 'R-37M'], ['r60', 'R-60M'], ['r33', 'R-33'],
  ['kh29', 'Kh-29L'], ['kh29t', 'Kh-29T'], ['kh25ml', 'Kh-25ML'], ['kh31p', 'Kh-31P'], ['kh31a', 'Kh-31A'],
  ['kh58', 'Kh-58UShKE'], ['kh101', 'Kh-101'], ['kh555', 'Kh-555'], ['kh22', 'Kh-22'], ['kh32', 'Kh-32'],
  ['kh59mk2', 'Kh-59MK2'], ['kh38', 'Kh-38M'], ['kh25mp', 'Kh-25MP'], ['kh35', 'Kh-35'], ['kh15', 'Kh-15'],
  ['vikhr', '9K121 Vikhr'], ['ataka', '9M120 Ataka'], ['lmur_305', 'Izdeliye 305 LMUR'],
  ['kalibr', '3M14 Kalibr'], ['kalibr_3m54', '3M54 Kalibr'], ['oniks', 'P-800 Oniks'],
  ['neptune_r360', 'R-360 Neptune'], ['neptune_long', 'Long Neptune'],
  ['iskander_k', '9M728 Iskander-K'], ['iskander_m_9m723', '9M723 Iskander-M'], ['tochka_u', 'OTR-21 Tochka-U'],
  ['atacms', 'MGM-140 ATACMS M57'], ['kinzhal', 'Kh-47M2 Kinzhal'], ['zircon', '3M22 Zircon'],
  ['geran2', 'Shahed-136'], ['geran3', 'Shahed-238'], ['lancet3', 'ZALA Lancet'], ['zala_kub', 'ZALA KUB-BLA'],
  ['flamingo', 'FP-5 Flamingo'], ['granit', 'P-700 Granit'], ['moskit', 'P-270 Moskit'], ['scud_b', 'R-17 Scud-B'],
  ['igla', '9K38 Igla'], ['ref_igla', 'Igla-S'], ['verba_9k333', '9K333 Verba'], ['strela2', '9K32 Strela-2'],
  ['strela10', '9K35 Strela-10'], ['shilka', 'ZSU-23-4 Shilka'], ['tunguska', '2K22 Tunguska'], ['osa', '9K33 Osa'],
  ['tor_m2', 'Tor-M2'], ['tor_m1', 'Tor-M1'], ['pantsir_s1', 'Pantsir-S1'], ['pantsir_sm', 'Pantsir-SM'],
  ['buk_m1', 'Buk-M1'], ['buk_m2', 'Buk-M2'], ['buk_m3', 'Buk-M3'], ['s125', 'S-125 Pechora-2M'],
  ['s200ve', 'S-200VE Vega'], ['s300ps', 'S-300PS'], ['s300v4', 'S-300V4'], ['s300pmu2', 'S-300PMU-2'],
  ['s350_vityaz s_350', 'S-350 Vityaz'], ['s400', 'S-400 Triumf'], ['s500', 'S-500 Prometey'],
  ['s75', 'S-75 Dvina'], ['zu23', 'ZU-23-2']
]) for (const id of ids.split(' ')) ENGLISH[id] = name;
function realworldJobs(directory = path.join(__dirname, '..', 'data', 'realworld')) {
  const jobs = [];
  for (const [group, [file, key, hint]] of Object.entries(GROUPS)) {
    const data = JSON.parse(fs.readFileSync(path.join(directory, file), 'utf8').replace(/^\uFEFF/, ''));
    for (const row of data[key] || []) {
      if (!/^[A-Za-z0-9_-]{1,128}$/.test(row.id)) throw Error('Некорректный id справочника: ' + file);
      const name = row.name || row.id;
      const title = TITLES[group][row.id] || null;
      jobs.push({ id: group + '|' + row.id, group, recordId: row.id, name, title, query: (ENGLISH[row.id] || title || name) + ' ' + hint });
    }
  }
  return jobs;
}
module.exports = { GROUPS, realworldJobs };
