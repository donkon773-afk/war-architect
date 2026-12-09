'use strict';

// Separate hosted campaign. Never writes to the singleplayer mission or its saves.
const fs = require('node:fs');
const path = require('node:path');
const {ROOT, sha256, stamp, filesUnder, packMission, sourceArchive} = require('./build-acw');
const {resolveArmaRoot} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses} = require('./run-becti-engine-audit');
const NAME = 'Australia_CivilWar_2035_Frontline.australia';
const SOURCE = path.join(ROOT, 'missions', 'Australia_CivilWar_2035_Host.australia');
const OUT = path.join(ROOT, 'dist', 'australia-civil-war-host');

function installMission(pbo, expectedHash, armaRoot = resolveArmaRoot()) {
  const parent = path.resolve(armaRoot, 'MPMissions');
  const target = path.join(parent, NAME + '.pbo');
  if (path.dirname(target) !== parent) throw Error('Invalid host mission install path');
  fs.mkdirSync(parent, {recursive: true});
  let backup = null;
  if (fs.existsSync(target)) {
    const previous = sha256(fs.readFileSync(target));
    if (previous === expectedHash) return {target, sha256: previous, unchanged: true, backup};
    // Existing mission could be in use. Replacement requires the game to be closed.
    assertNoArmaProcesses(readArmaProcesses());
    backup = path.join(OUT, 'backups', stamp(), NAME + '.pbo');
    fs.mkdirSync(path.dirname(backup), {recursive: true});
    fs.copyFileSync(target, backup, fs.constants.COPYFILE_EXCL);
    if (sha256(fs.readFileSync(backup)) !== previous) throw Error('Backup checksum mismatch');
    assertNoArmaProcesses(readArmaProcesses());
    fs.copyFileSync(pbo, target);
  } else {
    // Adding a new scenario does not modify the mission currently loaded by the player.
    fs.copyFileSync(pbo, target, fs.constants.COPYFILE_EXCL);
  }
  const actual = sha256(fs.readFileSync(target));
  if (actual !== expectedHash) throw Error('Host mission installation checksum mismatch');
  return {target, sha256: actual, unchanged: false, backup};
}

function build({install = false, archive = true} = {}) {
  for (const name of ['mission.sqm', 'description.ext', 'init.sqf']) {
    if (!fs.existsSync(path.join(SOURCE, name))) throw Error('Host mission source incomplete: ' + name);
  }
  fs.mkdirSync(OUT, {recursive: true});
  const sourceFiles = filesUnder(SOURCE).map(name => ({path: name.replaceAll(path.sep, '/'), sha256: sha256(fs.readFileSync(path.join(SOURCE, name)))}));
  const pbo = path.join(OUT, NAME + '.pbo');
  const packed = packMission(SOURCE, pbo);
  const zip = archive ? path.join(OUT, NAME + '-source.zip') : null;
  const zipped = zip ? sourceArchive(SOURCE, zip) : null;
  for (const file of sourceFiles) {
    if (sha256(fs.readFileSync(path.join(SOURCE, file.path))) !== file.sha256) throw Error('Source changed during build: ' + file.path);
  }
  if (filesUnder(SOURCE).length !== sourceFiles.length) throw Error('Source file list changed during build');
  const installed = install ? installMission(pbo, packed.sha256) : null;
  const manifest = {name: NAME, title: 'Австралия 2035: Южный крест — Превосходство', builtAt: new Date().toISOString(), source: SOURCE,
    pbo: {path: pbo, ...packed}, archive: zip ? {path: zip, ...zipped} : null, sourceFiles, installed,
    validationScope: 'Exact PBO/source bytes and installation checksums. Engine acceptance is recorded separately.'};
  fs.writeFileSync(path.join(OUT, 'build-manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  return manifest;
}

if (require.main === module) {
  try {
    const result = build({install: process.argv.includes('--install'), archive: !process.argv.includes('--no-zip')});
    console.log(JSON.stringify({pbo: result.pbo, archive: result.archive, files: result.sourceFiles.length, installed: result.installed}, null, 2));
  } catch (error) {console.error(error.stack); process.exitCode = 1;}
}
module.exports = {ROOT, NAME, SOURCE, OUT, sha256, stamp, filesUnder, packMission, sourceArchive, installMission, build};
