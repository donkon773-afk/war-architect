'use strict';

// Australia 2038: Fractured Nation — sector generation, packing, optional install and launcher preset.
//   node tools/build-australia2038.js             generate data/sectors.sqf and pack the PBO
//   node tools/build-australia2038.js --install   also copy the PBO into Arma 3 Missions/MPMissions (Arma must be closed)
//   node tools/build-australia2038.js --sectors   only regenerate data/sectors.sqf

const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process'), crypto = require('node:crypto');
const ROOT = path.resolve(__dirname, '..');
const NAME = 'Australia2038_V3.australia';
const SOURCE = path.join(ROOT, 'missions', 'Australia2038.australia');
const OUT = path.join(ROOT, 'dist', 'australia2038');
const LOCATIONS = path.join(ROOT, 'docs', 'australia2038', 'data', 'australia-locations.json');

// Strategic sectors. Every position comes from a CfgWorlds >> australia >> Names class (location / objects).
// at: the centre of the real houses where the map label stands beside them (control-center map data, house layer).
const SECTORS = [
 {id: 'W_PERTH', location: 'Perth', name: 'Перт', region: 'WEST', value: 10, hub: true, radius: 900, objects: [['airport', 'perth_airport'], ['prison', 'perthprison'], ['naval', 'garden_island'], ['naval', 'cape_peron'], ['island', 'rottnest_island']], links: ['W_LEONORA', 'W_NULLARBOR'], sea: ['T_HOBART']},
 {id: 'W_LEONORA', at: [9540,21428], location: 'leonara', name: 'Леонора', region: 'SOUTHWEST', value: 4, hub: false, radius: 400, objects: [], links: ['W_PERTH', 'W_NULLARBOR', 'NW_WILLARE'], sea: []},
 {id: 'W_NULLARBOR', at: [19300,16410], location: 'Nullabor_Plains', name: 'Налларбор', region: 'SOUTHWEST', value: 5, hub: false, radius: 500, objects: [], links: ['W_PERTH', 'W_LEONORA', 'S_PORTLINCOLN', 'C_COOBER'], sea: []},
 {id: 'NW_WILLARE', at: [8784,26295], location: 'willare', name: 'Уилларе', region: 'NORTHWEST', value: 6, hub: true, radius: 500, objects: [['airstrip', 'airstrip2'], ['camp', 'abandoned_camp1']], links: ['W_LEONORA', 'N_DARWIN', 'C_PINEGAP'], sea: []},
 {id: 'N_DARWIN', at: [15823,33252], location: 'darwin', name: 'Дарвин', region: 'NORTH', value: 9, hub: true, radius: 900, objects: [['airport', 'darwin_airport'], ['island', 'tiwi_island']], links: ['NW_WILLARE', 'C_ALICE', 'NE_MOUNTISA'], sea: []},
 {id: 'C_ALICE', location: 'alice', name: 'Алис-Спрингс', region: 'CENTRAL', value: 6, hub: false, radius: 700, objects: [['airport', 'Alice_airport'], ['prison', 'aliceprison']], links: ['N_DARWIN', 'C_PINEGAP', 'C_COOBER', 'NE_MOUNTISA'], sea: []},
 {id: 'C_PINEGAP', at: [19581,24086], location: 'pinegap', name: 'Пайн-Гэп', region: 'CENTRAL', value: 7, hub: false, radius: 500, objects: [], links: ['C_ALICE', 'NW_WILLARE'], sea: []},
 {id: 'C_COOBER', location: 'Coober', name: 'Кубер-Педи', region: 'CENTRAL', value: 4, hub: false, radius: 500, objects: [], links: ['C_ALICE', 'W_NULLARBOR', 'S_PORTLINCOLN', 'S_ADELAIDE', 'E_BROKENHILL'], sea: []},
 {id: 'S_PORTLINCOLN', at: [20797,12788], location: 'port_lincoln', name: 'Порт-Линкольн', region: 'SOUTH', value: 4, hub: false, radius: 500, objects: [], links: ['W_NULLARBOR', 'C_COOBER', 'S_ADELAIDE'], sea: []},
 {id: 'S_ADELAIDE', location: 'Adelaide', name: 'Аделаида', region: 'SOUTH', value: 9, hub: false, radius: 900, objects: [['airport', 'adelaide_airport'], ['industry', 'factory1'], ['island', 'Kangaroo_island']], links: ['S_PORTLINCOLN', 'C_COOBER', 'S_TAILEM', 'E_BROKENHILL'], sea: []},
 {id: 'S_TAILEM', location: 'Tailem_bend', name: 'Тейлем-Бенд', region: 'SOUTH', value: 4, hub: false, radius: 400, objects: [], links: ['S_ADELAIDE', 'SE_MILDURA', 'SE_MELBOURNE'], sea: []},
 {id: 'SE_MILDURA', location: 'Mil', name: 'Милдьюра', region: 'SOUTHEAST', value: 4, hub: false, radius: 500, objects: [], links: ['S_TAILEM', 'SE_MELBOURNE', 'E_BROKENHILL'], sea: []},
 {id: 'SE_MELBOURNE', at: [31125,11125], location: 'Melbourne', name: 'Мельбурн', region: 'SOUTHEAST', value: 10, hub: true, radius: 900, objects: [['airport', 'Tullamarine_airport'], ['industry', 'factory2'], ['island', 'phillip_island']], links: ['S_TAILEM', 'SE_MILDURA', 'E_SYDNEY'], sea: ['T_HOBART']},
 {id: 'E_BROKENHILL', location: 'Broken_hill', name: 'Брокен-Хилл', region: 'EAST', value: 5, hub: false, radius: 500, objects: [['airstrip', 'airstrip']], links: ['C_COOBER', 'S_ADELAIDE', 'SE_MILDURA', 'E_BATHURST', 'NE_TOOWOOMBA'], sea: []},
 {id: 'E_BATHURST', at: [33557,13080], location: 'bathurst', name: 'Батерст', region: 'EAST', value: 5, hub: true, radius: 500, objects: [['military', 'army_base1'], ['industry', 'Lumber_yard1']], links: ['E_BROKENHILL', 'E_SYDNEY', 'NE_TOOWOOMBA'], sea: []},
 {id: 'E_SYDNEY', location: 'sydney', name: 'Сидней', region: 'EAST', value: 10, hub: true, radius: 900, objects: [['airport', 'sydney_airport'], ['prison', 'sydneyprison'], ['power', 'powerstation1']], links: ['E_BATHURST', 'SE_MELBOURNE', 'NE_BRISBANE'], sea: []},
 {id: 'NE_TOOWOOMBA', location: 'Toowoomba', name: 'Тувумба', region: 'NORTHEAST', value: 5, hub: false, radius: 500, objects: [], links: ['E_BROKENHILL', 'E_BATHURST', 'NE_BRISBANE', 'NE_MOUNTISA'], sea: []},
 {id: 'NE_BRISBANE', at: [38125,20125], location: 'Brisbane', name: 'Брисбен', region: 'NORTHEAST', value: 9, hub: true, radius: 900, objects: [['airport', 'brisbane_airport'], ['prison', 'brisbaneprison'], ['island', 'moreton_island']], links: ['NE_TOOWOOMBA', 'E_SYDNEY', 'NE_CAIRNS'], sea: []},
 {id: 'NE_MOUNTISA', location: 'mount_isa', name: 'Маунт-Айза', region: 'NORTHEAST', value: 6, hub: false, radius: 500, objects: [['airstrip', 'airstrip1']], links: ['N_DARWIN', 'C_ALICE', 'NE_TOOWOOMBA', 'NE_CAIRNS'], sea: []},
 {id: 'NE_CAIRNS', location: 'cairns', name: 'Кэрнс', region: 'NORTHEAST', value: 6, hub: false, radius: 600, objects: [['airport', 'cairns_airport'], ['military', 'support_base']], links: ['NE_MOUNTISA', 'NE_BRISBANE'], sea: []},
 {id: 'T_HOBART', at: [33142,3909], location: 'hobart', name: 'Хобарт', region: 'TASMANIA', value: 7, hub: true, radius: 700, objects: [['airport', 'tassie_airport'], ['city', 'Launceston'], ['port', 'tassiedocks']], links: [], sea: ['SE_MELBOURNE', 'W_PERTH']},
];

const sqfString = s => '"' + String(s).replaceAll('"', '""') + '"';
const sqf = v => Array.isArray(v) ? '[' + v.map(sqf).join(',') + ']' : typeof v === 'string' ? sqfString(v) : typeof v === 'boolean' ? (v ? 'true' : 'false') : String(v);

function loadLocations() {
 const doc = JSON.parse(fs.readFileSync(LOCATIONS, 'utf8'));
 const byClass = new Map(doc.locations.map(l => [l.class, l]));
 return {doc, byClass};
}

function resolveSectors() {
 const {doc, byClass} = loadLocations();
 const ids = new Set(SECTORS.map(s => s.id));
 const pos = cls => {
  const l = byClass.get(cls);
  if (!l) throw Error(`Location class ${cls} is not in ${path.relative(ROOT, LOCATIONS)}`);
  return l.position;
 };
 for (const s of SECTORS) {
  for (const l of [...s.links, ...s.sea]) {
   if (!ids.has(l)) throw Error(`${s.id} links to unknown sector ${l}`);
   const other = SECTORS.find(x => x.id === l);
   if (![...other.links, ...other.sea].includes(s.id)) throw Error(`link ${s.id} -> ${l} is not symmetric`);
  }
 }
 return {worldName: doc.worldName, sectors: SECTORS.map(s => ({...s, position: s.at || pos(s.location), objectPositions: s.objects.map(([type, cls]) => [type, cls, pos(cls)])}))};
}

function writeSectors() {
 const {worldName, sectors} = resolveSectors();
 if (worldName !== 'australia') throw Error('Location registry is not for world australia');
 const rows = sectors.map(s => sqf([s.id, s.name, s.region, [s.position[0], s.position[1], 0], s.radius, s.value, s.hub, s.objectPositions.map(([t, c, p]) => [t, c, [p[0], p[1], 0]]), s.links, s.sea]));
 const text = `// Generated by tools/build-australia2038.js from docs/australia2038/data/australia-locations.json. Do not edit by hand.\n// [id, name, region, position, radius, value, logisticsHub, objects [type, mapClass, position], landLinks, seaLinks]\n[\n ${rows.join(',\n ')}\n]\n`;
 fs.writeFileSync(path.join(SOURCE, 'data', 'sectors.sqf'), text);
 return sectors;
}

const PRESET_MODS = [
 ['450814997', 'CBA_A3', 'required'],
 ['583496184', 'CUP Terrains - Core', 'Australia FIXED dependency'],
 ['3353444531', 'Australia FIXED', 'required'],
 ['1858075458', 'LAMBS_Danger.fsm', 'optional tactical AI'],
 ['843425103', 'RHSAFRF', 'faction'],
 ['843577117', 'RHSUSAF', 'faction'],
 ['843593391', 'RHSGREF', 'faction'],
 ['843632231', 'RHSSAF', 'faction dependency'],
 ['1562282342', 'VME PLA Mod', 'faction'],
 ['1673456286', '3CB Factions', 'faction'],
 ['1661066023', 'RKSL Studios: Attachments v3.02', '3CB BAF Weapons dependency'],
 ['893328083', '3CB BAF Equipment', 'faction'],
 ['893339590', '3CB BAF Weapons', 'faction'],
 ['893346105', '3CB BAF Units', 'faction'],
 ['893349825', '3CB BAF Vehicles', 'faction'],
 ['497660133', 'CUP Weapons', 'CFP dependency'],
 ['497661914', 'CUP Units', 'CFP dependency'],
 ['541888371', 'CUP Vehicles', 'CFP dependency'],
 ['1369691841', 'Community Factions Project (CFP)', 'faction: Iran, Bundeswehr'],
 ['620019431', 'Task Force Arrowhead Radio', 'Armée Française dependency'],
 ['1941037416', 'Armée Française', 'faction: France (02.11.2026)'],
 ['463939057', 'ace', 'Task Force Canada dependency: ace_main, ace_csw'],
 ['2770236561', 'TFC_CORE', 'faction: Canada (07.11.2026)'],
 ['2770242574', 'TFC_CA', 'faction: Canada (07.11.2026)'],
 ['2971219389', 'ADF Re-Cut [Beta]', 'faction: Australia (07.11.2026)'],
 ['2578187969', 'PLA Armored Vehicles Pack', 'Chinese Armed Forces dependency'],
 ['2895780628', 'Chinese Armed Forces (2025)', 'faction: China (02.11.2026)'],
 ['1768992669', 'INIDBI2 - Official extension', 'optional, LLM advisor transport'],
 ['1779063631', 'Zeus Enhanced', 'developer tool'],
 ['623475643', '3den Enhanced', 'developer tool'],
];

function writePreset() {
 const rows = PRESET_MODS.map(([id, name]) => `        <tr data-type="ModContainer">
          <td data-type="DisplayName">${name}</td>
          <td><span class="from-steam">Steam</span></td>
          <td><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=${id}" data-type="Link">https://steamcommunity.com/sharedfiles/filedetails/?id=${id}</a></td>
        </tr>`).join('\n');
 const html = `<?xml version="1.0" encoding="utf-8"?>
<html>
  <!--Created by build-australia2038.js: Australia 2038 stage 1 mod set-->
  <head>
    <meta name="arma:Type" content="preset" />
    <meta name="arma:PresetName" content="Australia 2038" />
    <meta name="generator" content="Arma 3 Launcher - https://arma3.com" />
    <title>Arma 3</title>
  </head>
  <body>
    <h1>Arma 3  - Preset <strong>Australia 2038</strong></h1>
    <div class="mod-list">
      <table>
${rows}
      </table>
    </div>
  </body>
</html>
`;
 fs.mkdirSync(OUT, {recursive: true});
 fs.writeFileSync(path.join(OUT, 'Australia2038.preset2.html'), html);
}

function build({install = false} = {}) {
 const sectors = writeSectors();
 writePreset();
 const ps = fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe') ? 'C:/Program Files/PowerShell/7/pwsh.exe' : 'powershell.exe';
 const packed = cp.spawnSync(ps, ['-NoProfile', '-File', path.join(__dirname, 'pack-pbo.ps1'), '-SourceDir', SOURCE, '-OutputDir', OUT, '-OutputPbo', NAME + '.pbo', '-Mission'], {encoding: 'utf8', windowsHide: true, timeout: 120000});
 if (packed.status !== 0) throw Error(packed.stdout + packed.stderr);
 const pbo = path.join(OUT, NAME + '.pbo');
 const sha256 = crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex');
 let installed = [];
 if (install) {
  const safety = require('./run-becti-engine-audit');
  safety.assertNoArmaProcesses(safety.readArmaProcesses());
  const configured = JSON.parse(fs.readFileSync(path.join(__dirname, 'warlords-launch.json'), 'utf8')).armaRoot;
  const armaRoot = fs.existsSync(path.join(configured, 'arma3_x64.exe')) ? configured : 'H:/SteamLibrary/steamapps/common/Arma 3';
  for (const folder of ['Missions', 'MPMissions']) {
   const target = path.join(armaRoot, folder, NAME + '.pbo');
   fs.mkdirSync(path.dirname(target), {recursive: true});
   if (fs.existsSync(target) && crypto.createHash('sha256').update(fs.readFileSync(target)).digest('hex') !== sha256) {
    const backup = path.join(OUT, 'backups', new Date().toISOString().replace(/[:.]/g, '-'), folder);
    fs.mkdirSync(backup, {recursive: true});
    fs.copyFileSync(target, path.join(backup, NAME + '.pbo'));
   }
   fs.copyFileSync(pbo, target);
   installed.push(target);
  }
 }
 const manifest = {name: NAME, pbo, sha256, sectors: sectors.length, installed, builtAt: new Date().toISOString()};
 fs.writeFileSync(path.join(OUT, 'manifest.json'), JSON.stringify(manifest, null, 2));
 console.log(JSON.stringify(manifest));
 return manifest;
}

if (require.main === module) {
 try {
  if (process.argv.includes('--sectors')) console.log(writeSectors().length + ' sectors written');
  else build({install: process.argv.includes('--install')});
 } catch (e) { console.error(e.stack); process.exitCode = 1; }
}
module.exports = {build, resolveSectors, writeSectors, PRESET_MODS, SECTORS, SOURCE, NAME, OUT};
