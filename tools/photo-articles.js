'use strict';
// Заголовки-кандидаты en.wikipedia, включая редиректы. Они задают семейство,
// но не утверждают, что фото показывает конкретную модификацию.
const AIRCRAFT = {}, MISSILES = {}, AIR_DEFENSE = {};
function add(table, rows) { for (const [ids, title] of rows) for (const id of ids.split(' ')) table[id] = title; }
add(AIRCRAFT, [
  ['f16c f16_blk70', 'General Dynamics F-16 Fighting Falcon'], ['f15c', 'McDonnell Douglas F-15 Eagle'],
  ['f15e', 'McDonnell Douglas F-15E Strike Eagle'], ['fa18e', 'Boeing F/A-18E/F Super Hornet'],
  ['f22a', 'Lockheed Martin F-22 Raptor'], ['f35a f35', 'Lockheed Martin F-35 Lightning II'],
  ['a10c', 'Fairchild Republic A-10 Thunderbolt II'], ['av8b_plus', 'McDonnell Douglas AV-8B Harrier II'],
  ['b52h', 'Boeing B-52 Stratofortress'], ['b1b', 'Rockwell B-1 Lancer'], ['b2a', 'Northrop B-2 Spirit'],
  ['su24m', 'Sukhoi Su-24'], ['su25', 'Sukhoi Su-25'], ['su27', 'Sukhoi Su-27'], ['su30', 'Sukhoi Su-30'],
  ['su34', 'Sukhoi Su-34'], ['su35s', 'Sukhoi Su-35'], ['su57', 'Sukhoi Su-57'],
  ['mig29', 'Mikoyan MiG-29'], ['mig31 mig31k', 'Mikoyan MiG-31'],
  ['tu22m3', 'Tupolev Tu-22M'], ['tu95ms', 'Tupolev Tu-95'], ['tu160', 'Tupolev Tu-160'],
  ['ef2000', 'Eurofighter Typhoon'], ['rafale_f3r', 'Dassault Rafale'],
  ['gripen_c gripen_e', 'Saab JAS 39 Gripen'], ['tornado_ids', 'Panavia Tornado'], ['mirage2000c', 'Dassault Mirage 2000'],
  ['j10', 'Chengdu J-10'], ['j16', 'Shenyang J-16'], ['j20', 'Chengdu J-20'], ['h6k', 'Xian H-6'],
  ['ah64 ah64e', 'Boeing AH-64 Apache'], ['ah1z', 'Bell AH-1Z Viper'], ['tiger_had', 'Eurocopter Tiger'],
  ['uh60', 'Sikorsky UH-60 Black Hawk'], ['ch47f', 'Boeing CH-47 Chinook'], ['mi8', 'Mil Mi-8'],
  ['mi24', 'Mil Mi-24'], ['mi28n', 'Mil Mi-28'], ['ka52', 'Kamov Ka-52'], ['wz10', 'CAIC Z-10'],
  ['tb2', 'Bayraktar TB2'], ['bayraktar_akinci', 'Bayraktar Akıncı'], ['mq9', 'General Atomics MQ-9 Reaper'],
  ['orion_inokhodets', 'Kronshtadt Orion'], ['wing_loong_2', 'CAIG Wing Loong II'],
  ['rq_4', 'Northrop Grumman RQ-4 Global Hawk'], ['a_50 a50', 'Beriev A-50'], ['e_3', 'Boeing E-3 Sentry'],
  ['f_117a', 'Lockheed F-117 Nighthawk'], ['jf17', 'CAC/PAC JF-17 Thunder'], ['c130j', 'Lockheed Martin C-130J Super Hercules'],
  ['shahed129', 'Shahed 129'], ['orlan', 'Orlan-10'], ['pchela', 'Yakovlev Pchela'],
  ['fpv', 'First-person view (radio control)'], ['aw159', 'AgustaWestland AW159 Wildcat']
]);
add(MISSILES, [
  ['aim9x aim9m', 'AIM-9 Sidewinder'], ['aim120c aim120d', 'AIM-120 AMRAAM'], ['aim7m', 'AIM-7 Sparrow'],
  ['meteor', 'Meteor (missile)'], ['mica_em', 'MBDA MICA'], ['iris_t', 'IRIS-T'], ['asraam', 'ASRAAM'],
  ['r73', 'R-73 (missile)'], ['r74m', 'R-74 (missile)'], ['r27r r27t', 'R-27 (air-to-air missile)'],
  ['r77', 'R-77'], ['r37m', 'R-37 (missile)'], ['pl10', 'PL-10 (ASR)'], ['pl12', 'PL-12'], ['pl15', 'PL-15'],
  ['agm65', 'AGM-65 Maverick'], ['agm114 agm114l', 'AGM-114 Hellfire'], ['agm179_jagm', 'AGM-179 JAGM'],
  ['brimstone2', 'Brimstone (missile)'], ['agm88', 'AGM-88 HARM'], ['agm88e', 'AGM-88E AARGM'],
  ['kh29 kh29t', 'Kh-29'], ['kh25ml kh25mp', 'Kh-25'], ['kh31p kh31a', 'Kh-31'], ['kh58', 'Kh-58'],
  ['vikhr', '9K121 Vikhr'], ['ataka', '9M120 Ataka'], ['lmur_305', 'Izdeliye 305'],
  ['tomahawk', 'Tomahawk (missile)'], ['jassm jassm_er', 'AGM-158 JASSM'], ['lrasm', 'AGM-158C LRASM'],
  ['scalp', 'Storm Shadow'], ['taurus_kepd350', 'Taurus KEPD 350'], ['kalibr kalibr_3m54', '3M-54 Kalibr'],
  ['kh101', 'Kh-101'], ['kh555', 'Kh-55'], ['kh22', 'Kh-22'], ['kh32', 'Kh-32'], ['kh59mk2', 'Kh-59'], ['oniks', 'P-800 Oniks'],
  ['neptune_r360 neptune_long', 'R-360 Neptune'], ['harpoon', 'Harpoon (missile)'], ['nsm', 'Naval Strike Missile'],
  ['exocet ref_exocet', 'Exocet'], ['iskander_k iskander_m_9m723', '9K720 Iskander'], ['tochka_u', 'OTR-21 Tochka'],
  ['atacms', 'MGM-140 ATACMS'], ['prsm', 'Precision Strike Missile'], ['kinzhal', 'Kh-47M2 Kinzhal'], ['zircon', '3M22 Zircon'],
  ['geran2', 'Shahed 136'], ['geran3', 'Shahed 238'], ['lancet3', 'ZALA Lancet'],
  ['switchblade600 switchblade_300 switchblade300', 'AeroVironment Switchblade'], ['aim_54', 'AIM-54 Phoenix'],
  ['shahed_131', 'Shahed 131'], ['r60', 'R-60 (missile)'], ['r33', 'R-33 (missile)'], ['kh38', 'Kh-38'],
  ['yj91', 'YJ-91'], ['agm86', 'AGM-86 ALCM'], ['kh35', 'Kh-35'], ['flamingo', 'FP-5 Flamingo'],
  ['granit', 'P-700 Granit'], ['moskit', 'P-270 Moskit'], ['scud_b', 'Scud missile'], ['df15', 'DF-15'],
  ['kh15', 'Kh-15'], ['zala_kub', 'ZALA Kub-BLA']
]);
add(AIR_DEFENSE, [
  ['osa', '9K33 Osa'], ['kub', '2K12 Kub'], ['buk buk_m1 buk_m2', 'Buk missile system'], ['buk_m3', 'Buk-M3'],
  ['s300 s300ps s300pmu2', 'S-300 missile system'], ['s300v4', 'S-300VM missile system'],
  ['s400', 'S-400 missile system'], ['s200 s200ve', 'S-200 missile system'], ['s125', 'S-125 Neva/Pechora'], ['s75', 'S-75 Dvina'],
  ['patriot patriot_pac2 patriot_pac3_mse', 'MIM-104 Patriot'], ['hawk', 'MIM-23 Hawk'], ['nasams', 'NASAMS'],
  ['iris_t_slm', 'IRIS-T SLM'], ['samp_t', 'SAMP/T'], ['pantsir pantsir_s1 pantsir_sm', 'Pantsir missile system'],
  ['tunguska', '2K22 Tunguska'], ['tor tor_m1 tor_m2', 'Tor missile system'], ['strela10', '9K35 Strela-10'],
  ['gepard', 'Flakpanzer Gepard'], ['thaad', 'Terminal High Altitude Area Defense'], ['hq9', 'HQ-9'],
  ['iron_dome irondome', 'Iron Dome'], ['davids_sling', "David's Sling"], ['arrow3', 'Arrow 3'], ['arrow2', 'Arrow (missile)'],
  ['stinger', 'FIM-92 Stinger'], ['igla ref_igla', '9K38 Igla'], ['verba_9k333', '9K333 Verba'], ['starstreak', 'Starstreak'],
  ['avenger', 'AN/TWQ-1 Avenger'], ['shilka', 'ZSU-23-4 Shilka'], ['skynex', 'Skynex'], ['camm_sky_sabre', 'Sky Sabre'],
  ['s350_vityaz s_350', 'S-350 missile system'], ['s500', 'S-500 missile system'],
  ['aegis_sm2_blk3b', 'RIM-66 Standard'], ['aegis_sm3_blk2a', 'RIM-161 Standard Missile 3'], ['aegis_sm6', 'RIM-174 Standard ERAM'],
  ['mistral', 'Mistral (missile)'], ['strela2', '9K32 Strela-2'], ['rbs70', 'RBS 70'], ['hq7', 'HQ-7'],
  ['zu23 zu23_chassis', 'ZU-23-2'], ['cram', 'Phalanx CIWS'], ['rim116', 'RIM-116 Rolling Airframe Missile'], ['essm', 'RIM-162 ESSM'],
  ['hq16', 'HQ-16'], ['hq17', 'HQ-17'], ['hq6', 'HQ-6'], ['fb6', 'FB-6A'], ['pgz', 'Type 09 self-propelled anti-aircraft gun'],
  ['stormer_hvm', 'Alvis Stormer']
]);
module.exports = { AIRCRAFT, MISSILES, AIR_DEFENSE };
