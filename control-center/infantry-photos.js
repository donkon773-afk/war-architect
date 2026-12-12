'use strict';
// Ключи ASCII стабильны для URL и файлов; подписи — для интерфейса.
const ROLES = {
  rifleman: ['Стрелок', 'rifleman'], machine_gunner: ['Пулемётчик', 'machine gunner'],
  sniper: ['Снайпер', 'sniper'], marksman: ['Марксман', 'designated marksman'], antitank: ['Гранатомётчик / ПТ', 'anti tank gunner'],
  medic: ['Медик', 'combat medic'], engineer: ['Сапёр / инженер', 'combat engineer'],
  commander: ['Командир / офицер', 'officer'], pilot: ['Пилот вертолёта', 'helicopter pilot'],
  jet_pilot: ['Лётчик (реактивный)', 'fighter pilot'],
  crew: ['Экипаж', 'tank crew'], recon: ['Разведчик / спецназ', 'reconnaissance special forces'],
  air_defense: ['ПВО-оператор', 'MANPADS operator'], general: ['Общий', '']
};
const ARMIES = {};
for (const [id, country, army, english, rifle, mg, sniper] of [
  ['russia', 'Россия', 'Сухопутные войска России', 'Russian Ground Forces', 'AK-74', 'PKM', 'SVD'],
  ['us', 'США', 'Армия США', 'US Army', 'M4', 'M240', 'M110'],
  ['usmc', 'США', 'Морская пехота США', 'United States Marine Corps', 'M16', 'M240', 'M40'],
  ['uk', 'Великобритания', 'Британская армия', 'British Army', 'L85', 'L7', 'L115'],
  ['germany', 'Германия', 'Бундесвер', 'Bundeswehr', 'G36', 'MG3', 'G22'],
  ['france', 'Франция', 'Армия Франции', 'French Army', 'FAMAS', 'Minimi', 'FR F2'],
  ['china', 'Китай', 'НОАК', 'People\'s Liberation Army', 'QBZ-95', 'QJY-88', 'QBU-88'],
  ['ukraine', 'Украина', 'Вооружённые силы Украины', 'Ukrainian Armed Forces', 'AK-74', 'PKM', 'SVD'],
  ['israel', 'Израиль', 'Армия обороны Израиля', 'Israel Defense Forces', 'Tavor', 'Negev', 'M24'],
  ['poland', 'Польша', 'Войско Польское', 'Polish Land Forces', 'Beryl', 'UKM-2000', 'Sako TRG'],
  ['czechia', 'Чехия', 'Армия Чехии', 'Czech Army', 'CZ BREN', 'UK vz. 59', 'Sako TRG'],
  ['canada', 'Канада', 'Канадская армия', 'Canadian Army', 'C7', 'C6', 'C14'],
  ['australia', 'Австралия', 'Австралийская армия', 'Australian Army', 'F88', 'Minimi', 'SR-98'],
  ['iran', 'Иран', 'Армия Ирана', 'Islamic Republic of Iran Army', 'G3', 'MG3', 'SVD'],
  ['greece', 'Греция', 'Греческая армия', 'Hellenic Army', 'G3', 'MG3', ''],
  ['lithuania', 'Литва', 'Литовская армия', 'Lithuanian Land Forces', 'G36', 'FN MAG', ''],
  ['serbia', 'Сербия', 'Армия Сербии', 'Serbian Army', 'M70', 'M84', 'M76'],
  ['turkey', 'Турция', 'Армия Турции', 'Turkish Land Forces', 'G3', 'MG3', ''],
  ['croatia', 'Хорватия', 'Армия Хорватии', 'Croatian Army', 'VHS', 'PKM', ''],
  ['afghanistan', 'Афганистан', 'Афганская национальная армия', 'Afghan National Army', 'M16', 'PKM', ''],
  ['taiwan', 'Тайвань', 'Армия Китайской Республики', 'Republic of China Army', 'T91', 'T75', ''],
  ['ussr', 'СССР', 'Советская армия', 'Soviet Army Cold War', 'AKM', 'PKM', 'SVD'],
  ['iraq', 'Ирак', 'Армия Ирака', 'Iraqi Army', '', '', ''],
  ['syria', 'Сирия', 'Сирийская арабская армия', 'Syrian Arab Army', '', '', ''],
  ['sudan', 'Судан', 'Вооружённые силы Судана', 'Sudanese Armed Forces', '', '', ''],
  ['south_sudan', 'Южный Судан', 'Силы обороны Южного Судана', 'South Sudan People\'s Defence Forces', '', '', ''],
  ['north_korea', 'КНДР', 'Корейская народная армия', 'Korean People\'s Army', '', '', ''],
  ['kenya', 'Кения', 'Силы обороны Кении', 'Kenya Defence Forces', '', '', ''],
  ['uganda', 'Уганда', 'Силы обороны Уганды', 'Uganda People\'s Defence Force', '', '', ''],
  ['nigeria', 'Нигерия', 'Армия Нигерии', 'Nigerian Army', '', '', ''],
  ['mali', 'Мали', 'Вооружённые силы Мали', 'Malian Armed Forces', '', '', ''],
  ['chad', 'Чад', 'Вооружённые силы Чада', 'Chadian Armed Forces', '', '', '']
]) ARMIES[id] = { id, country, army, english, weapons: { rifleman: rifle, machine_gunner: mg, sniper } };

// Приближённые визуальные аналоги, НЕ национальность вымышленных фракций:
// NATO → США: западное снаряжение; CSAT → Иран: иранское ядро CSAT;
// AAF → Греция: средиземноморская армия; LDF → Литва: балтийская армия
// (Польша — допустимая альтернатива, но выбран один стабильный ключ).
// FIA → Греция: повстанцы того же вымышленного средиземноморского региона.
// CSAT Pacific → Китай: китайская ветвь CSAT; всегда с отметкой «аналог».
// CTRG → Великобритания: британский отряд в составе группы НАТО.
const ANALOGS = [
  [/^(?:BLU_(?:F|T_F|W_F|W_EMP_F)|NATO)$/i, 'us'],
  [/^BLU_CTRG_F$/i, 'uk'],
  [/^(?:OPF_T_F|UK3CB_CSAT_[GN]_)/i, 'china'],
  [/^(?:OPF_F|CSAT|UK3CB_CSAT_)/i, 'iran'],
  [/^(?:IND_F|AAF|UK3CB_AAF_)/i, 'greece'],
  [/^(?:IND_E_(?:F|EMP_F)|LDF|UK3CB_LDF_)/i, 'lithuania'],
  [/^(?:[BIO](?:LU|PF|ND)_G_F|FIA|UK3CB_FIA_)/i, 'greece'],
  /* 12.12.2026, выбор владельца «сначала аналоги»: вымышленные армии и ополчения модов — фото ближайшей
   * реальной армии с подписью «аналог». Регион и снаряжение фракции, НЕ её «национальность».
   * Реальные негосударственные группы (ИГ, «Хезболла», талибы, пешмерга…), полиция, гражданские,
   * банды и фантастика аналога не получают: подпись «аналог: армия X» для них была бы неправдой. */
  // Такистан (вымышленная горная страна Ср. Азии), Ардистан → Афганская нац. армия
  [/^(?:UK3CB_TKA_|UK3CB_TKM_B$|UK3CB_ARD_|CUP_O_TK$)/i, 'afghanistan'],
  // Чернарусь (вымышленная постсоветская страна, карта — Чехия): CDF, NAPA, ополчения, Ноговa, Колгуев → Чехия
  [/^(?:CUP_B_CDF|CFP_B_CDF_SNW|rhsgref_faction_cdf_|rhsgref_faction_nationalist$|CUP_I_NAPA|UK3CB_NAP_|UK3CB_CCM_|UK3CB_NFA_|UK3CB_KDF_)/i, 'czechia'],
  // ChDKZ/ChDSZ/ChDZZ и SLA Сахрани — нерегулярные силы с советским вооружением → Сербия (АК/М70, восточноевроп. снаряжение)
  [/^(?:CUP_O_ChDKZ|CFP_O_CHDKZ_SNW|rhsgref_faction_chdkz|UK3CB_CHD_|CUP_O_SLA$)/i, 'serbia'],
  // Королевская армия Сахрани (RACS), Силы обороны Малдена — средиземноморские армии (как AAF) → Греция
  [/^(?:CUP_I_RACS|UK3CB_MDF_)/i, 'greece'],
  // Ливония (вымышленная Прибалтика, как LDF) → Литва
  [/^(?:UK3CB_LFR_|UK3CB_LNM_|UK3CB_LSM_)/i, 'lithuania'],
  // Грозовия (вымышленная закавказская постсоветская армия) → ВСУ как постсоветская армия западного перевооружения
  [/^UK3CB_GAF_/i, 'ukraine'],
  // Карзегистан — вымышленная ближневосточная монархия → Ирак
  [/^UK3CB_KRG_/i, 'iraq'],
  // «Африканская пустынная армия» 3CB (Сахель) → Мали
  [/^UK3CB_AD[ARMG]_/i, 'mali'],
  // ION — вымышленная западная ЧВК → снаряжение армии США
  [/^(?:UK3CB_ION_|CUP_I_PMC_ION)/i, 'us']
];
// Вымышленные фракции из ANALOGS: какой реальной армией их фото подменено (поле analogOf, как в ключах nato/csat).
const ANALOG_OF = 'analogOf';
const PREFIXES = [
  [/^(?:CUP_B_USMC|rhs_faction_usmc|CFP_B_USMC)/i, 'usmc'],
  [/^(?:CUP_B_US|rhsusf|rhs_faction_(?:us|socom)|CFP_B_US|UK3CB_CW_US_)/i, 'us'],
  [/^(?:CUP_O_RU|rhs_(?:faction_)?(?:msv|vdv|vmf|vv|rva)|CFP_O_RU|CFP_[IO]_WAGNER|OPF_R_F$)/i, 'russia'],
  [/^(?:CUP_B_GB|UK3CB_BAF|CFP_B_GB|B_MBAF|B_UK(?:RN|Gurkhas|UNforces))/i, 'uk'],
  [/^(?:BWA3|CUP_B_GER|CFP_B_DEARMY)/i, 'germany'],
  [/^(?:France|French|R3F|CUP_B_FR)/i, 'france'],
  [/^(?:O_China|PLA|LZBPLA|CUP_O_CN)/i, 'china'],
  [/^(?:CUP_B_AFU|b_afou|b_ngu|b_uapolice|UAF|AFU|UKR)/i, 'ukraine'],
  [/^(?:IDF|CUP_B_IL|CFP_B_ILIDF)/i, 'israel'],
  [/^(?:LWP|WP_|CUP_B_PL|POL_|PL_F)/i, 'poland'],
  [/^(?:CUP_B_CZ|CFP_B_CZ|ACR)/i, 'czechia'],
  [/^(?:CAF_|TFC_|CANSOFCOM|CUP_B_CA)/i, 'canada'],
  [/^(?:ADF|CUP_B_AUS|FGN_fraction_CAG$)/i, 'australia'], // FGN_fraction_CAG — мод «Australian Special Forces - SASR»
  [/^(?:Flex_CUP_IAF|CFP_O_IRARMY)/i, 'iran'],
  [/^(?:Hellas|HAF|Hellenic)/i, 'greece'],
  [/^(?:rhssaf_|[IO]_SAF(?:_|$))/i, 'serbia'], [/^TMT_TR_/i, 'turkey'],
  [/^(?:CRO_|CUP_B_HIL)/i, 'croatia'],
  [/^(?:UK3CB_ANA_|CFP_B_AFARMY)/i, 'afghanistan'], [/^pook_ROC/i, 'taiwan'],
  // Эти расшифровки проверены по factionNames в локальном mod-assets.json.
  // CFP_B_CAF — Chadian Armed Forces, это НЕ канадский CAF.
  [/^UK3CB_CW_SOV_/i, 'ussr'], [/^CFP_[BO]_IQARMY/i, 'iraq'],
  [/^CFP_O_SYARMY/i, 'syria'], [/^CFP_O_SDARMY/i, 'sudan'],
  [/^CFP_I_SSARMY/i, 'south_sudan'], [/^CFP_O_NKARMY/i, 'north_korea'],
  [/^CFP_B_KEARMY/i, 'kenya'], [/^CFP_B_UGARMY/i, 'uganda'],
  [/^CFP_B_NAARMY/i, 'nigeria'], [/^CFP_B_MLARMY/i, 'mali'], [/^CFP_B_CAF$/i, 'chad']
];
function factionCountry(faction) {
  const id = String(faction || '');
  for (const [pattern, key] of ANALOGS) if (pattern.test(id)) return { ...ARMIES[key], analog: true, [ANALOG_OF]: key };
  for (const [pattern, key] of PREFIXES) if (pattern.test(id)) return { ...ARMIES[key], analog: false };
  // Side и название мода не определяют страну: UK3CB содержит десятки разных армий.
  return null;
}
function infantryRole(unit = {}) {
  // Каталог уже мог определить роль по оружию, которого нет в публичной карточке.
  if (Object.hasOwn(ROLES, unit.role) && unit.role !== 'general') return unit.role;
  const text = [unit.class, unit.classname, unit.displayName, unit.label, unit.role].filter(Boolean).join(' ').toLowerCase();
  const word = '(?:^|[^a-z0-9])', end = '(?:$|[^a-z0-9])';
  const has = value => new RegExp(word + '(?:' + value + ')' + end, 'i').test(text);
  if (has('medic|corpsman') || /медик|санитар/.test(text)) return 'medic';
  if (has('engineer|sapper|explosive|exp|repair|eod|demo') || /сап[её]р|инженер/.test(text)) return 'engineer';
  if (has('fighter_?pilot|jet_?pilot|pilot_?jet|airpilot') || /л[её]тчик/.test(text)) return 'jet_pilot';
  if (has('pilot|helipilot|helicrew') || /пилот/.test(text)) return 'pilot';
  if (has('crew|crewman|tankcrew') || /экипаж/.test(text)) return 'crew';
  if (has('officer|commander|leader|squadleader|teamleader|sl|tl|sql|ftl|nco|sergeant') || /командир|офицер/.test(text)) return 'commander';
  if (has('aa|aaa|antiair|manpads|igla|stinger') || /пво|зенит/.test(text)) return 'air_defense';
  if (has('at|aat|lat|hat|antitank|rpg|grenadier|gl') || /гранатом[её]т|противотанк/.test(text)) return 'antitank';
  if (has('sniper|ghillie|spotter') || /снайпер/.test(text)) return 'sniper';
  if (has('marksman|sharpshooter|dmr|m') || /марксман|меткий/.test(text)) return 'marksman';
  if (has('ar|aar|mg|mmg|hmg|machinegunner|machinegun|autorifleman|lmg') || /machine gunner|пулем[её]т/.test(text)) return 'machine_gunner';
  if (has('recon|scout|sf|sof|spetsnaz|diver|seal') || /развед|спецназ/.test(text)) return 'recon';
  const weapons = JSON.stringify(unit.weapons || unit.weapon || unit.primaryWeapon || '').toLowerCase();
  if (/igla|stinger|strela|titan_aa/.test(weapons)) return 'air_defense';
  if (/rpg|javelin|maaws|nlaw|titan_at|m136|m203|m320|gp25/.test(weapons)) return 'antitank';
  if (/m107|m24\b|m40\b|l115|g22|m2010|ksvk|asvk|orsis|t5000|barrett/.test(weapons)) return 'sniper';
  if (/svd|m110|m14\b|mk11|mk12|m21\b|sr25|g28|l129|dmr|vss/.test(weapons)) return 'marksman';
  if (/pkm|pecheneg|m240|m249|mg3\b|negev|minimi/.test(weapons)) return 'machine_gunner';
  return 'rifleman';
}
function describeInfantry(unit) {
  // Явная неизвестная фракция не заменяется догадкой по чужому классу.
  const country = factionCountry(unit.faction || unit.class || unit.classname);
  const role = infantryRole(unit);
  return { role, roleLabel: ROLES[role][0], photoKey: country ? country.id + '|' + role : null,
    photoCountry: country?.id || null, photoArmy: country?.army || null,
    photoCaption: country ? (country.analog ? 'аналог: ' : '') + country.army : null,
    photoAnalog: country?.analog || false, analogOf: country?.analogOf || null };
}
// Армии с советским/российским вооружением: ПЗРК «Игла», РПГ; остальные — Stinger, Javelin.
const EASTERN = new Set(['russia', 'ussr', 'ukraine', 'serbia', 'iran', 'iraq', 'syria', 'sudan', 'south_sudan', 'north_korea', 'afghanistan', 'china', 'mali', 'chad', 'uganda', 'kenya', 'nigeria', 'croatia']);
// Тематический поиск без страны: если у армии нет фото роли, лучше показать
// бойца той же специальности (с отметкой «по тематике»), чем общее фото армии.
function thematicQuery(country, role) {
  const east = EASTERN.has(typeof country === 'string' ? country : country?.id);
  return {
    rifleman: 'infantry soldier with assault rifle', machine_gunner: 'soldier machine gunner firing',
    sniper: 'military sniper rifle', marksman: east ? 'SVD Dragunov marksman soldier' : 'designated marksman rifle soldier',
    antitank: east ? 'soldier RPG-7 firing' : 'soldier Javelin anti-tank missile',
    medic: 'combat medic soldier', engineer: 'combat engineer soldier', commander: 'army officer field',
    pilot: 'military helicopter pilot', jet_pilot: 'fighter pilot cockpit', crew: 'tank crew soldiers',
    recon: 'special forces reconnaissance soldier',
    air_defense: east ? 'Igla MANPADS soldier' : 'Stinger MANPADS soldier'
  }[role] || null;
}
function infantryQuery(country, role) {
  const army = typeof country === 'string' ? ARMIES[country] : country;
  if (!army?.english || !army.weapons || !Object.hasOwn(ROLES, role)) throw Error('Неизвестная страна или роль');
  return [army.english, 'soldier', ROLES[role][1], army.weapons[role] || ''].filter(Boolean).join(' ');
}
function infantryJobs(units) {
  const jobs = new Map();
  for (const unit of units) {
    if (unit.section !== 'infantry' && unit.kind !== 'INFANTRY') continue;
    const info = describeInfantry(unit);
    if (!info.photoKey) continue;
    jobs.set(info.photoKey, { id: info.photoKey, country: info.photoCountry, role: info.role, query: infantryQuery(info.photoCountry, info.role), extended: true });
  }
  return [...jobs.values()].sort((a, b) => a.id.localeCompare(b.id));
}
module.exports = { EASTERN, thematicQuery, ARMIES, ROLES, factionCountry, infantryRole, describeInfantry, infantryQuery, infantryJobs };
