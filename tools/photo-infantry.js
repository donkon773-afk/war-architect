'use strict';
const infantry = require('../control-center/infantry-photos');
const common = require('./photo-common');
const CATEGORIES = {
  russia: 'Category:Soldiers of the Russian Ground Forces',
  us: 'Category:United States Army soldiers in Afghanistan'
};
/* 11.12.2026: свободный поиск Commons отдавал первое подходящее по лицензии фото: греков 1919 года,
 * британцев 1917-го, морпехов 1861-го, австралийца вместо морпеха США, Су-30 вместо пехоты Уганды.
 * Теперь снимок должен назвать свою армию в имени файла, быть не старше 1990 года (СССР холодной войны — не старше 1945-го)
 * и не изображать технику вместо людей. */
const NATION = {
  russia: /russia/i, us: /\bU\.?\s?S\.?\b|United States|American/i, usmc: /marine|\bUSMC\b/i,
  uk: /british|\bUK\b|United Kingdom|gurkha|coldstream|grenadier guards|scots guards|royal (?:marines|anglian|welsh|irish|engineers|artillery|logistic|signals|regiment)|parachute regiment/i,
  germany: /german|bundeswehr|deutsch/i, france: /french|france|fran[cç]ais|arm[ée]e de terre|l[ée]gion/i,
  china: /^(?!.*(?:republic of china|\bROC\b|taiwan)).*(?:chinese|china|\bPLA\b|people.s liberation)/i,
  ukraine: /ukrain|україн|\bЗСУ\b/i, israel: /israel|\bIDF\b/i, poland: /poland|polish|polsk|wojsk/i, czechia: /czech|česk|armáda/i,
  canada: /canad/i, australia: /australia|\bRAR\b|\bADF\b/i, iran: /iran|\bIRIA\b/i, greece: /greek|greece|hellenic|ελλην/i,
  lithuania: /lithuan|lietuv/i, serbia: /serbia|srb|српск|војск/i, turkey: /turk|türk/i, croatia: /croat|hrvat/i,
  afghanistan: /afghan|\bANA\b/i, taiwan: /taiwan|(?<!people's )republic of china|\bROCA?\b|R\.O\.C/i, ussr: /soviet|ussr|\bсоветск|red army|russian/i,
  iraq: /iraq/i, syria: /syria/i, sudan: /^(?!.*south sudan).*sudan/i, south_sudan: /south sudan|\bSPLA\b|\bSSPDF\b/i,
  north_korea: /north korea|\bKPA\b|\bDPRK\b|korean people.s army/i, kenya: /kenya|\bKDF\b/i, uganda: /uganda|\bUPDF\b/i,
  nigeria: /nigeria/i, mali: /\bmali(?:an)?\b/i, chad: /\bchad(?:ian)?\b/i
};
const MACHINE = /\bSu-\d|\bMiG\b|helicopter|\bUH-1|\bAH-64|apache|\bMi-\d|aircraft|\bjet\b|tank unit|howitzer|priest|vehicle|ambassador|embassy|magazine|portrait|jetranger|\bBell \d|air wing|boxing|waste-recycle/i;
/* 12.12.2026: для ВСУ — только современные снимки (с 2014 года), по роли отдельный запрос. */
/* «Актуальное под фракцию»: современные армии — снимки не старше 2000 года (ВСУ и Россия — с 2014-го). */
const MODERN = { ukraine: 2014, russia: 2014, us: 2000, usmc: 2000, uk: 2000, germany: 2000, france: 2000, china: 2005, israel: 2000, poland: 2000, czechia: 2000,
  canada: 2000, australia: 2000, greece: 2000, lithuania: 2004, serbia: 2006, turkey: 2000, croatia: 2000 };
// Прилагательное армии в именах файлов Commons: «British sniper», «Polish combat medic».
const ADJECTIVE = { russia: 'Russian', us: 'U.S. Army', usmc: 'U.S. Marine', uk: 'British Army', germany: 'Bundeswehr', france: 'French Army', china: 'PLA', ukraine: 'Ukrainian',
  israel: 'IDF', poland: 'Polish', czechia: 'Czech Army', canada: 'Canadian Army', australia: 'Australian Army', iran: 'Iranian', greece: 'Hellenic Army', lithuania: 'Lithuanian',
  serbia: 'Serbian Army', turkey: 'Turkish Army', croatia: 'Croatian Army', afghanistan: 'Afghan National Army', taiwan: 'ROC Army', iraq: 'Iraqi Army', syria: 'Syrian Army',
  north_korea: 'North Korean', kenya: 'Kenya Defence Forces', uganda: 'UPDF', nigeria: 'Nigerian Army', mali: 'Malian', chad: 'Chadian', sudan: 'Sudanese', south_sudan: 'South Sudanese' };
const ROLE_WORDS = { rifleman: ['soldier rifle', 'infantryman'], machine_gunner: ['machine gunner'], sniper: ['sniper', 'marksman'], antitank: ['anti-tank', 'rocket launcher'],
  medic: ['combat medic', 'medic'], engineer: ['combat engineer', 'sapper'], commander: ['officer', 'platoon leader'], pilot: ['pilot', 'fighter pilot'], crew: ['tank crew', 'crewman'],
  recon: ['special forces', 'reconnaissance'], air_defense: ['Stinger', 'MANPADS', 'Igla'] };
const yearLimit = country => country === 'ussr' ? 1945 : MODERN[country] || 1990;
const ROLE_QUERIES = {
  ukraine: {
    rifleman: ['Ukrainian soldier assault rifle', 'Armed Forces of Ukraine soldier'], machine_gunner: ['Ukrainian machine gunner'],
    sniper: ['Ukrainian sniper', 'Ukrainian marksman'], antitank: ['Ukrainian soldier Javelin', 'Ukrainian soldier NLAW', 'Ukrainian soldier RPG-7'],
    medic: ['Ukrainian combat medic', 'Ukrainian military medic'], engineer: ['Ukrainian sapper', 'Ukrainian deminer'],
    commander: ['Ukrainian officer commander'], pilot: ['Ukrainian Air Force pilot'], crew: ['Ukrainian tank crew', 'Ukrainian tankman'],
    recon: ['Ukrainian Special Operations Forces', 'Ukrainian special forces', 'Ukrainian reconnaissance'],
    air_defense: ['Ukrainian soldier Stinger', 'Ukrainian MANPADS', 'Ukrainian soldier Igla', 'Ukrainian air defense soldier']
  }
};
function oldYear(name, country) {
  const limit = yearLimit(country);
  return [...String(name).replace(/_/g, ' ').matchAll(/(?:^|[^0-9])(1[6-9]\d\d|20\d\d)(?=[^0-9]|$)/g)].some(m => Number(m[1]) < limit);
}
function fitsArmy(candidate, country) {
  const name = String(candidate.name || '').replace(/_/g, ' '), limit = yearLimit(country);
  // 12.12.2026: снимки армии США с «партнёрами» (DVIDS, совместные учения) показывают американцев, а не эту армию.
  if (!['us', 'usmc'].includes(country) && FOREIGN_US.test(name)) return false;
  return !!NATION[country]?.test(name) && !oldYear(name, country) && !MACHINE.test(name) && !(candidate.year && candidate.year < limit);
}
const FOREIGN_US = /(?:^|[^a-z])U\.? ?S\.?(?= |,|_|$)|U\.S\.|DVIDS|seabees|partnership|trains? with|training with|USACE|US Special Forces/i;
function categoryUrl(category) {
  return 'https://commons.wikimedia.org/w/api.php?' + new URLSearchParams({ action: 'query', format: 'json', list: 'categorymembers', cmtitle: category, cmtype: 'file', cmlimit: '20' });
}
function infantrySteps(job) {
  const army = infantry.ARMIES[job.country]?.english, role = infantry.ROLES[job.role]?.[1];
  if (!army || role === undefined) throw Error('Неизвестная страна или роль');
  const steps = [];
  if (CATEGORIES[job.country]) steps.push({ category: CATEGORIES[job.country], query: CATEGORIES[job.country], role: 'general' });
  // extended: каталог просит снимок именно этой роли — сначала узкие запросы «армия + роль».
  if (job.extended) for (const query of ROLE_QUERIES[job.country]?.[job.role] || []) steps.push({ query, role: job.role });
  if (job.extended && !ROLE_QUERIES[job.country] && ADJECTIVE[job.country]) for (const word of ROLE_WORDS[job.role] || []) steps.push({ query: ADJECTIVE[job.country] + ' ' + word, role: job.role });
  if (role) steps.push({ query: army + ' soldier ' + role, role: job.role });
  // Боец той же специальности без привязки к армии — раньше общего фото армии.
  const thematic = infantry.thematicQuery(job.country, job.role);
  if (thematic) steps.push({ query: thematic, role: job.role, thematic: true });
  steps.push({ query: army + ' soldiers', role: 'general' }, { query: army, role: 'general' });
  return steps;
}
async function findInfantryPhoto(client, job, cache = new Map()) {
  const low = [];
  for (const step of infantrySteps(job)) {
    let values = cache.get(step.query);
    if (!values) {
      let url = common.commonsSearchUrl(step.query, null, 20);
      if (step.category) {
        const json = await client.request(categoryUrl(step.category));
        const names = (json?.query?.categorymembers || []).map(p => p.title).filter(common.allowedInfantryFile).slice(0, 20);
        if (!names.length) { cache.set(step.query, []); continue; }
        url = common.commonsSearchUrl('', names);
      }
      values = common.commonsCandidates(await client.request(url), true, true).filter(c => step.category || step.thematic || fitsArmy(c, job.country));
      if (step.role === 'general') cache.set(step.query, values);
    }
    const decorate = c => ({ ...c, query: step.query, role: step.role, matchedBy: step.category ? 'category' : 'search', ...(step.thematic ? { thematic: true } : {}) });
    // Одна армия — разные снимки для разных ролей: уже занятые другими ролями файлы пропускаются.
    const free = job.exclude ? values.filter(c => !job.exclude.has(c.commonsUrl)) : values;
    const high = free.find(c => c.quality !== 'low');
    if (high) return decorate(high);
    low.push(...free.map(decorate));
  }
  return low.sort((a, b) => b.score - a.score)[0] || null;
}
module.exports = { CATEGORIES, NATION, MODERN, ADJECTIVE, ROLE_WORDS, ROLE_QUERIES, yearLimit, categoryUrl, infantrySteps, findInfantryPhoto, fitsArmy, oldYear };
