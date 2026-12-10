'use strict';
/* 09.12.2026: add terrains that scan-worlds.js misses (CUP headers, some workshop maps) to dist/worlds.json,
 * using dist/wrps-20261209.json from tools/list-wrps.js. Idempotent. Usage: node tools/register-extra-worlds.js [extraModPath…] */
const fs = require('node:fs'), path = require('node:path');
const root = path.resolve(__dirname, '..'), file = path.join(root, 'dist/worlds.json');
const reg = JSON.parse(fs.readFileSync(file, 'utf8'));
const wrps = JSON.parse(fs.readFileSync(path.join(root, 'dist/wrps-20261209.json'), 'utf8'));
const NAMES = { sara: ['Sara', 'Sahrani'], sara_dbe1: ['Sara_dbe1', 'United Sahrani'], saralite: ['SaraLite', 'Southern Sahrani'], chernarus_summer: ['Chernarus_Summer', 'Chernarus (Summer)'], chernarus_winter: ['Chernarus_Winter', 'Chernarus (Winter)'], cup_chernarus_a3: ['CUP_Chernarus_A3', 'Chernarus 2020'], eden: ['Eden', 'Everon'], abel: ['Abel', 'Malden (CWA)'], cain: ['Cain', 'Kolgujev'], noe: ['Noe', 'Nogova'], desert_island: ['Desert_Island', 'Desert Island'], zargabad: ['Zargabad', 'Zargabad'], cup_zargabad_a3: ['cup_Zargabad_a3', 'Zargabad 2025'], woodland_acr: ['Woodland_ACR', 'Bukovina'], mountains_acr: ['Mountains_ACR', 'Takistan Mountains'], intro: ['Intro', 'Rahmadi'], porto: ['Porto', 'Porto'], utes: ['Utes', 'Utes'], bootcamp_acr: ['Bootcamp_ACR', 'Bystrica'], desert_e: ['Desert_E', 'Desert'], provinggrounds_pmc: ['ProvingGrounds_PMC', 'Proving Grounds'], shapur_baf: ['Shapur_BAF', 'Shapur'], mef_alaska2035: ['mef_alaska2035', 'Alaska 2035'], chernarus_2035: ['Chernarus_2035', 'Chernarus 2035'], oski_ire: ['oski_ire', 'County Fermanagh'], rhspkl: ['rhspkl', 'Prei Khmaoch Luong'], bro_oregon_winter: ['Bro_Oregon_Winter', 'Tamarack Narrows (Winter)'], tembelan: ['Tembelan', 'Tembelan Island'], newyork_lumnuon: ['NewYork_Lumnuon', 'New York City'], luhansk_west: ['luhansk_west', 'Катеринівка (GRM)'] };
const added = [];
for (const w of wrps) {
  if (w.known || w.ver !== 'OPRW25' || !(w.size >= 1000 && w.size <= 100000)) continue;
  const n = NAMES[w.base.toLowerCase()]; if (!n) continue;
  if (reg.worlds.some(x => x.id.toLowerCase() === n[0].toLowerCase())) continue;
  reg.worlds.push({ id: n[0], world: n[0], label: n[1], mod: w.mod, modPath: w.modPath, size: w.size, sizeSource: 'WRP header', preview: '', sourcePbo: w.pbo, locations: [], airports: [], metadataFallback: true });
  added.push(n[0]);
}
fs.writeFileSync(file, JSON.stringify(reg, null, 2));
console.log(JSON.stringify({ added, total: reg.worlds.length }));
