'use strict';
const infantry = require('../control-center/infantry-photos');
const common = require('./photo-common');
const CATEGORIES = {
  russia: 'Category:Soldiers of the Russian Ground Forces',
  us: 'Category:United States Army soldiers in Afghanistan'
};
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
      let url = common.commonsSearchUrl(step.query);
      if (step.category) {
        const json = await client.request(categoryUrl(step.category));
        const names = (json?.query?.categorymembers || []).map(p => p.title).filter(common.allowedInfantryFile).slice(0, 20);
        if (!names.length) { cache.set(step.query, []); continue; }
        url = common.commonsSearchUrl('', names);
      }
      values = common.commonsCandidates(await client.request(url), true, true);
      if (step.role === 'general') cache.set(step.query, values);
    }
    const decorate = c => ({ ...c, query: step.query, role: step.role, matchedBy: step.category ? 'category' : 'search' });
    const high = values.find(c => c.quality !== 'low');
    if (high) return decorate(high);
    low.push(...values.map(decorate));
  }
  return low.sort((a, b) => b.score - a.score)[0] || null;
}
module.exports = { CATEGORIES, categoryUrl, infantrySteps, findInfantryPhoto };
