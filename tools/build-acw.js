'use strict';

// Build the standalone Australia Civil War scenario. --install targets Missions only.
const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');
const crypto = require('node:crypto');
const {resolveArmaRoot} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses} = require('./run-becti-engine-audit');

const ROOT = path.resolve(__dirname, '..');
const NAME = 'Australia_CivilWar_2035.australia';
const SOURCE = path.join(ROOT, 'missions', NAME);
const OUT = path.join(ROOT, 'dist', 'australia-civil-war');
const SHELL = fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe') ? 'C:/Program Files/PowerShell/7/pwsh.exe' : 'powershell.exe';
const sha256 = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const stamp = () => new Date().toISOString().replace(/[:.]/g, '-');

function filesUnder(root, relative = '') {
  return fs.readdirSync(path.join(root, relative), {withFileTypes: true}).flatMap(entry => {
    const child = path.join(relative, entry.name);
    if (entry.isSymbolicLink()) throw Error('Source must not contain links: ' + child);
    return entry.isDirectory() ? filesUnder(root, child) : entry.isFile() ? [child] : [];
  }).sort();
}

function packMission(source, target) {
  fs.mkdirSync(path.dirname(target), {recursive: true});
  const result = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-File', path.join(__dirname, 'pack-pbo.ps1'),
    '-SourceDir', source, '-OutputDir', path.dirname(target), '-OutputPbo', path.basename(target), '-Mission'],
  {encoding: 'utf8', windowsHide: true, timeout: 120000, maxBuffer: 2 * 1024 * 1024});
  if (result.error || result.status !== 0) throw Error('PBO build failed: ' + (result.error?.message || result.stdout + result.stderr));
  const verified = cp.spawnSync(process.execPath, [path.join(__dirname, 'verify-pbo.js'), target, source, '--mission'],
    {encoding: 'utf8', windowsHide: true, timeout: 120000, maxBuffer: 2 * 1024 * 1024});
  if (verified.error || verified.status !== 0) throw Error('PBO verification failed: ' + (verified.error?.message || verified.stdout + verified.stderr));
  return {sha256: sha256(fs.readFileSync(target)), bytes: fs.statSync(target).size, verification: verified.stdout.trim()};
}

function sourceArchive(source, target) {
  // Environment arguments avoid quoting source names as executable PowerShell text.
  const result = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-Command',
    '$ErrorActionPreference="Stop"; Compress-Archive -LiteralPath $env:ACW_ARCHIVE_SOURCE -DestinationPath $env:ACW_ARCHIVE_TARGET -Force'],
  {encoding: 'utf8', windowsHide: true, timeout: 120000, env: {...process.env, ACW_ARCHIVE_SOURCE: source, ACW_ARCHIVE_TARGET: target}});
  if (result.error || result.status !== 0) throw Error('Source ZIP failed: ' + (result.error?.message || result.stdout + result.stderr));
  return {sha256: sha256(fs.readFileSync(target)), bytes: fs.statSync(target).size};
}

function installMission(pbo, expectedHash, armaRoot = resolveArmaRoot()) {
  assertNoArmaProcesses(readArmaProcesses());
  const target = path.resolve(armaRoot, 'Missions', NAME + '.pbo');
  const missionRoot = path.resolve(armaRoot, 'Missions');
  if (path.dirname(target) !== missionRoot) throw Error('Install target escaped Missions');
  fs.mkdirSync(missionRoot, {recursive: true});
  let backup = null;
  if (fs.existsSync(target)) {
    const oldHash = sha256(fs.readFileSync(target));
    if (oldHash === expectedHash) return {target, sha256: oldHash, unchanged: true, backup};
    backup = path.join(OUT, 'backups', stamp(), NAME + '.pbo');
    fs.mkdirSync(path.dirname(backup), {recursive: true});
    fs.copyFileSync(target, backup, fs.constants.COPYFILE_EXCL);
    if (sha256(fs.readFileSync(backup)) !== oldHash) throw Error('Installed PBO backup failed verification');
  }
  // Recheck immediately before writing; another game session may have started during packaging.
  assertNoArmaProcesses(readArmaProcesses());
  fs.copyFileSync(pbo, target);
  const installedHash = sha256(fs.readFileSync(target));
  if (installedHash !== expectedHash) throw Error('Installed PBO does not match the verified build');
  return {target, sha256: installedHash, unchanged: false, backup};
}

function build({install = false, archive = true} = {}) {
  for (const file of ['mission.sqm', 'description.ext', 'init.sqf']) {
    if (!fs.existsSync(path.join(SOURCE, file))) throw Error('Mission source incomplete: ' + file);
  }
  fs.mkdirSync(OUT, {recursive: true});
  const sourceFiles = filesUnder(SOURCE).map(file => ({path: file.replaceAll(path.sep, '/'), sha256: sha256(fs.readFileSync(path.join(SOURCE, file)))}));
  const pbo = path.join(OUT, NAME + '.pbo');
  const packed = packMission(SOURCE, pbo);
  const zip = archive ? path.join(OUT, NAME + '-source.zip') : null;
  const zipped = zip ? sourceArchive(SOURCE, zip) : null;
  // A source writer racing the build must not produce a falsely coherent manifest.
  for (const file of sourceFiles) {
    if (sha256(fs.readFileSync(path.join(SOURCE, file.path))) !== file.sha256) throw Error('Source changed during build; repeat packaging: ' + file.path);
  }
  if (filesUnder(SOURCE).length !== sourceFiles.length) throw Error('Source file list changed during build; repeat packaging');
  const installed = install ? installMission(pbo, packed.sha256) : null;
  const manifest = {name: NAME, title: 'Australia Civil War 2035', builtAt: new Date().toISOString(), source: SOURCE,
    pbo: {path: pbo, ...packed}, archive: zipped ? {path: zip, ...zipped} : null, sourceFiles, installed,
    validationScope: 'PBO checksums and exact source entries verified. This is not an Arma engine acceptance result.'};
  fs.writeFileSync(path.join(OUT, 'build-manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  return manifest;
}

if (require.main === module) {
  try {
    const result = build({install: process.argv.includes('--install'), archive: !process.argv.includes('--no-zip')});
    console.log(JSON.stringify({pbo: result.pbo, archive: result.archive, files: result.sourceFiles.length, installed: result.installed}, null, 2));
  } catch (error) {console.error(error.stack); process.exitCode = 1;}
}
module.exports = {ROOT, NAME, SOURCE, OUT, SHELL, sha256, stamp, filesUnder, packMission, sourceArchive, installMission, build};
