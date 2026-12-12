'use strict';
/* 11.12.2026: снимки Commons, которые поиск принял, а человек отбраковал при проверке карточек:
 * не та страна, не та эпоха (1861, 1917, 1939-45, 1950-е), не тот предмет (марка, музейная модель,
 * интерьер, обломки, чертёж, самолёт вместо пехотинца). Сравнение по подстроке имени файла
 * без учёта регистра; подчёркивания считаются пробелами. Файл из списка не берётся ни поиском,
 * ни статьёй Википедии, а уже скачанный удаляется tools/photo-purge.js. */
const BLOCKED = [
  // пехота
  'Lt. Col Reynold Arredondo', 'Soldier introducing Afghan General to AH-64', 'Company B, 2RAR M60 machine gunner',
  'Royal Canadian Army Medical Corps soldiers unload gear', '2023 European Best Sniper Team Competition (8056768)',
  'Заключительная стадия этапа «Стрельба»', 'Pomník vojákům Rudé armády', 'Ambassador Nekvasil departs Embassy',
  'Leon Young de Blankenheim', 'Bundeswehr Feldessgeschirr', 'German pilot with F-84F', 'Circassian or Turkish volunteers',
  'IRIA soldiers marching in formation (3)', 'Iraqi UH-1', 'British soldier during Operation Granby',
  "Tank unit of the Korean People's Army enters the streets of Seoul", 'M7-priest-korea', 'NH 97043',
  'SerbianArmyArchOfTriumphFrance', 'Syrian Arab Army soldiers at a joint demonstration following military exercises, 1980s',
  'Syrian officer Jamal al-Faisal', 'Stamp china 1952', 'Qing New army officers', 'Zhang Taofang in 1953',
  "Uganda People's Defence Force Air Wing Sukhoi", 'The British Army in the United Kingdom 1939-45',
  'British and Indian machine gunners', 'Cpl Gordon C Powell', 'Panoplia Rakowicki Cemetery', 'Colonel Henry Atkinson',
  'Combat Engineer Vehicle, M728', 'M60 machine gunner with rice bundle', 'Marine Barracks at Washington (September 1861)',
  'An Australian soldier with a F89',
  // 12.12.2026, проверка карточек пехоты глазами: не та армия, не тот класс, церемония или нечитаемо
  'Red Bull Soldiers train with ANA, ANP', 'give out pencils, crayons and coloring books', 'Australian Army soldiers observe North Korea',
  'New York City Guard Soldiers Learn Winter Survival Skills', 'Colonel Danielle Ngo, USACE', "People's Liberation Army, Nepal", "People%27s Liberation Army, Nepal",
  'Czech soldiers train 36 ANP cadets', 'TAG DER BUNDESWEHR (7872786)', 'Bundeswehr and U S Army Soldiers During Cobra Strike',
  'Islamic Republic of Iran Army Day 2013', 'IRIA soldiers marching in formation', 'Israel Defense Forces - Receiving Uniforms',
  'US Special Forces Soldiers discuss radio communication techniques with members of the Malian army',
  'US, Nigeria strengthen partnership', 'North Korean soldiers.jpg', 'Female Guard Soldier (Serbian Army, 2011)',
  'Sudanese Armed Forces soldier in the town of Habila', 'Day of the Armed Forces of Ukraine 2023 Mykola Oleshchuk',
  'Russell burnham us army soldier of year2005', 'US Army 52787 Soldiers drop into local town',
  'United States Marine Corps Color Guard', 'Soviet inspectors at RAA',
  // техника, авиация, ракеты
  'Curatorial Collection Image', '2A33) for 2S3 Akatsiya desc table', 'Rocket from BM-27 Uragan in Babai', 'Inside of a Buk-SAM',
  'Puma 6x6 armored vehicle', 'Mil Mi-8P, Baltic Airlines', 'Colnect 862059 - Su 25', 'Tupolev Tu-16 stamp',
  'Arleigh Burke-class destroyer Mess', "Let's roll decal on an A-10", 'F-35A Lightning II 3-view drawing', 'Levasseur PL.12',
  'Convair F-106 next to Tomahawk', 'Kalibr missile strike in Kharkiv', 'Fragments of the ATACMS missile'
].map(s => s.toLowerCase());
// Явный мусор для любого набора: марки, модели в коллекции, чертежи, интерьеры, обломки.
const JUNK = /\bstamps?\b|colnect|curatorial|3-view|\bdesc table|\bdecal\b|\bmess\b|inside of|fragments? of|negative image|missile strike|cemetery|\bmonument|\bmemorial\b|pomník|terracotta|replica\b|\bexhibit\b/i;
function plainName(name) { return String(name || '').replace(/^File:/i, '').replace(/_/g, ' '); }
function blockedFile(name) {
  const n = plainName(name), low = n.toLowerCase();
  return JUNK.test(n) || BLOCKED.some(b => low.includes(b));
}
module.exports = { BLOCKED, JUNK, plainName, blockedFile };
