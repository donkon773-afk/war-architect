'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { projectFiles } = require('./project-files');

const ROOT = path.resolve(__dirname, '..');
const MODS = [
  { id: '615EEBD9BDFEEE9B', name: 'Takistan', version: '1.0.6' },
  { id: '60B524F7A5AE96A8', name: 'ArmaTerrainCore', version: '1.1.10' },
  { id: '61F0D506562D9BC9', name: 'Outside Terrain Core', version: '1.1.0' }
];
function read(file) { try { return fs.readFileSync(file, 'utf8'); } catch { return ''; } }
function folders(dir) { try { return fs.readdirSync(dir, { withFileTypes: true }).filter(x => x.isDirectory()).map(x => path.join(dir, x.name)); } catch { return []; } }
function scanAddons(root) {
  return folders(root).flatMap(dir => projectFiles(dir).flatMap(projectFile => {
    const project = read(path.join(dir, projectFile));
    const id = project.match(/\bGUID\s+"([A-F\d]{16})"/i)?.[1]?.toUpperCase();
    if (!id) return [];
    return [{ id, name: project.match(/\bTITLE\s+"([^"]+)"/)?.[1] || path.basename(dir), path: dir, projectFile,
      packed: fs.existsSync(path.join(dir, 'data.pak')), resourceDatabase: fs.existsSync(path.join(dir, 'resourceDatabase.rdb')) }];
  }));
}
function inspect(options = {}) {
  const game = options.game || process.env.REFORGER_GAME || 'D:\\SteamLibrary\\steamapps\\common\\Arma Reforger';
  const addons = options.addons || process.env.REFORGER_ADDONS || path.join(process.env.USERPROFILE || '', 'Documents', 'My Games', 'ArmaReforger', 'addons');
  const installed = scanAddons(addons);
  const gameInstalled = fs.existsSync(path.join(game, 'ArmaReforgerSteam.exe')) && fs.existsSync(path.join(game, 'addons', 'data', 'ArmaReforger.gproj'));
  const workbenchCandidates = options.workbenchCandidates || [
    process.env.REFORGER_WORKBENCH,
    ...['C:\\Program Files (x86)\\Steam', 'C:\\SteamLibrary', 'D:\\SteamLibrary', 'H:\\SteamLibrary'].map(x => path.join(x, 'steamapps', 'common', 'Arma Reforger Tools', 'Workbench', 'ArmaReforgerWorkbenchSteamDiag.exe'))
  ].filter(Boolean);
  const workbench = workbenchCandidates.find(x => fs.existsSync(x)) || null;
  const airController = installed.find(x => x.id === '69A4D664A6284E06') || null;
  const takistan = MODS.map(mod => {
    const local = installed.find(x => x.id === mod.id);
    return { ...mod, installed: Boolean(local), packed: Boolean(local?.packed), resourceDatabase: Boolean(local?.resourceDatabase), path: local?.path || null, workshop: `https://reforger.armaplatform.com/workshop/${mod.id}` };
  });
  return {
    schemaVersion: 1, checkedAt: new Date().toISOString(), game, gameInstalled, addons, workbench,
    addonSource: path.join(ROOT, 'addon'), installedAddonCount: installed.length,
    standardMaps: ['Everon', 'Arland', 'Kolguyev'], takistan, airController,
    gates: { nativeCompileToolAvailable: Boolean(workbench) || fs.existsSync(path.join(game, 'ArmaReforgerSteamDiag.exe')), takistanDependenciesPresent: takistan.every(x => x.installed && x.packed && x.resourceDatabase),
      airControllerPresent: Boolean(airController?.packed && airController?.resourceDatabase),
      campaignWorldsBuilt: ['Everon','Arland','Kolguyev'].every(map => fs.existsSync(path.join(ROOT,'addon','Worlds','FracturedFrontier',`AW_${map}.ent`))) && fs.existsSync(path.join(ROOT,'takistan','Worlds','FracturedFrontier','AW_Takistan.ent')),
      inGameCampaignVerified: false },
    note: 'Disk inventory is not a gameplay verdict. Custom campaign native checks are recorded separately in runtime/world-*/world-result.json; see docs/CAMPAIGN_BUILD_2026-11-15_RU.md for the tested scope.'
  };
}
if (require.main === module) {
  const result = inspect();
  if (process.argv.includes('--write')) {
    fs.mkdirSync(path.join(ROOT, 'runtime'), { recursive: true });
    fs.writeFileSync(path.join(ROOT, 'runtime', 'preflight.json'), JSON.stringify(result, null, 2) + '\n');
  }
  console.log(JSON.stringify(result, null, 2));
}
module.exports = { inspect, scanAddons, MODS };
