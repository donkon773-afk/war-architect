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
function oldYear(name, country) {
  const limit = country === 'ussr' ? 1945 : 1990;
  return [...String(name).replace(/_/g, ' ').matchAll(/(?:^|[^0-9])(1[6-9]\d\d)(?=[^0-9]|$)/g)].some(m => Number(m[1]) < limit);
}
function fitsArmy(candidate, country) {
  const name = String(candidate.name || '').replace(/_/g, ' '), limit = country === 'ussr' ? 1945 : 1990;
  return !!NATION[country]?.test(name) && !oldYear(name, country) && !MACHINE.test(name) && !(candidate.year && candidate.year < limit);
}
function categoryUrl(category) {
  return 'https://commons.wikimedia.org/w/api.php?' + new URLSearchParams({ action: 'query', format: 'json', list: 'categorymembers', cmtitle: category, cmtype: 'file', cmlimit: '20' });
}
function infantrySteps(job) {
  const army = infantry.ARMIES[job.country]?.english, role = infantry.ROLES[job.role]?.[1];
  if (!army || role === undefined) throw Error('Неизвестная страна или роль');
  const steps = [];
  if (CATEGORIES[job.country]) steps.push({ category: CATEGORIES[job.country], query: CATEGORIES[job.country], role: 'general' });
  if (role) steps.push({ query: army + ' soldier ' + role, role: job.role });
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
      values = common.commonsCandidates(await client.request(url), true, true).filter(c => step.category || fitsArmy(c, job.country));
      if (step.role === 'general') cache.set(step.query, values);
    }
    const decorate = c => ({ ...c, query: step.query, role: step.role, matchedBy: step.category ? 'category' : 'search' });
    const high = values.find(c => c.quality !== 'low');
    if (high) return decorate(high);
    low.push(...values.map(decorate));
  }
  return low.sort((a, b) => b.score - a.score)[0] || null;
}
module.exports = { CATEGORIES, NATION, categoryUrl, infantrySteps, findInfantryPhoto, fitsArmy, oldYear };
