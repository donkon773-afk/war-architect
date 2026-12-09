'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { parseProject, resolveClosure, decodeInstalledDatabase } = require('./mod-inventory');
const { listPak } = require('./asset-reader');
const { buildResourceDatabase } = require('./asset-build-rdb');

const ROOT = path.resolve(__dirname, '..');
const GAME_ADDONS = 'D:/SteamLibrary/steamapps/common/Arma Reforger/addons';
const FIXES = [
  { id: 'AAF0382038000003', source: 'compat-core', owners: ['6AA282336705EED2'] },
  { id: 'AAF0382038000004', source: 'compat-wcs', owners: ['615CC2D870A39838', '629B2BA37EFFD577'] },
  { id: 'AAF0382038000005', source: 'compat-rhs', owners: ['595F2BF2F44836FB'] }
];
const OFFICIAL = [{ id: '6566A2D70498DA6B', folder: 'rally', project: 'RallyDLC.gproj' }];

// Inspect the ordinary installed game project, not entitlement or Workshop APIs.
// An absent/partial official installation never becomes an assumed external ID.
function scanOfficial(gameAddons = GAME_ADDONS) {
  const addons = [], issues = [];
  for (const spec of OFFICIAL) {
    const directory = path.join(gameAddons, spec.folder);
    try {
      const projectFile = path.join(directory, spec.project);
      const project = parseProject(fs.readFileSync(projectFile, 'utf8'));
      if (project.id !== spec.id) throw new Error('Official project GUID differs');
      const rdbPath = path.join(directory, 'resourceDatabase.rdb');
      if (fs.statSync(rdbPath).size > 64 * 1024 * 1024) throw new Error('Official resource index exceeds limit');
      const entries = decodeInstalledDatabase(fs.readFileSync(rdbPath));
      const packages = fs.readdirSync(directory).filter(name => /\.pak$/i.test(name));
      if (!packages.length) throw new Error('Official content packages are missing');
      const packed = new Set(packages.flatMap(name => listPak(path.join(directory, name)).map(entry => entry.path.toLowerCase())));
      if (!entries.some(entry => !(entry.flags & 1))) throw new Error('Official resource index has no files');
      for (const entry of entries) {
        if (entry.flags & 1) continue;
        const relative = entry.name.replaceAll('\\', '/');
        if (relative.split('/').some(part => part === '..') || path.isAbsolute(relative)) throw new Error('Invalid official resource path');
        if (!packed.has(relative.toLowerCase()) && !fs.existsSync(path.join(directory, relative))) throw new Error(`Official resource payload is missing: ${relative}`);
      }
      addons.push({ ...project, path: directory, projectFile: spec.project, origin: 'official', sourceManaged: false, official: true });
    } catch (error) {
      issues.push({ id: spec.id, code: 'OFFICIAL_CONTENT_UNAVAILABLE', message: error.message });
    }
  }
  return { addons, issues };
}

function resolveMods(inventory, roots, { compatibility = 'Auto', sourceRoot, official = { addons: [], issues: [] } } = {}) {
  if (!['Auto', 'None'].includes(compatibility)) throw new Error('Compatibility must be Auto or None');
  const requested = [...new Set(roots.map(id => String(id).toUpperCase()))];
  if (compatibility === 'None' && requested.some(id => FIXES.some(fix => fix.id === id))) throw new Error('None baseline cannot explicitly request a compatibility addon');
  let addons = [...inventory.addons.map(addon => ({ ...addon, origin: 'installed', sourceManaged: false, official: false })), ...official.addons];
  const initial = resolveClosure({ addons }, requested);
  const selected = new Set(initial.orderedIds);
  const enabledFixes = compatibility === 'Auto' ? FIXES.filter(fix => fix.owners.every(id => selected.has(id))) : [];
  if (sourceRoot) {
    // Only the explicitly owned GUIDs are replaceable. Other duplicates still fail.
    for (const fix of enabledFixes) {
      const directory = path.resolve(sourceRoot, fix.source);
      const projectFile = path.join(directory, 'addon.gproj');
      const project = parseProject(fs.readFileSync(projectFile, 'utf8'));
      if (project.id !== fix.id) throw new Error(`Unexpected source project GUID for ${fix.source}`);
      addons = addons.filter(addon => addon.id !== fix.id);
      addons.push({ ...project, path: directory, projectFile: 'addon.gproj', origin: 'source', sourceManaged: true, official: false, sourceVersion: '0.1.0' });
    }
  }
  const result = resolveClosure({ addons }, [...requested, ...enabledFixes.map(fix => fix.id)]);
  if (compatibility === 'None' && result.orderedIds.some(id => FIXES.some(fix => fix.id === id))) throw new Error('None baseline dependency graph includes a compatibility addon');
  return {
    ...result,
    requestedRootIds: requested,
    compatibilityMode: compatibility,
    selectedFixIds: enabledFixes.map(fix => fix.id),
    // Includes ordinary official projects. Launchers must not omit them as external.
    loadedIds: result.orderedIds,
    inventoryIssues: inventory.issues || [],
    officialIssues: official.issues || []
  };
}

function sourceFiles(directory) {
  const found = [];
  function walk(relative = '') {
    for (const entry of fs.readdirSync(path.join(directory, relative), { withFileTypes: true })) {
      if (entry.name === '.cache' || entry.name === '.git') continue;
      const name = path.join(relative, entry.name);
      if (entry.isSymbolicLink()) throw new Error('Source/staging tree contains a symbolic link');
      if (entry.isDirectory()) walk(name);
      else if (entry.isFile()) found.push(name);
    }
  }
  walk(); return found.sort();
}

function stageSourceFixes(closure, destination, { workspaceRoot = ROOT, build = buildResourceDatabase } = {}) {
  if (!closure.ok) throw new Error('Cannot stage an incomplete dependency closure');
  const runtime = path.join(path.resolve(workspaceRoot), 'runtime');
  const stage = path.resolve(destination);
  if (!stage.startsWith(runtime + path.sep)) throw new Error('Source fixes can only be staged under workspace runtime');
  fs.mkdirSync(stage, { recursive: true });
  const realRuntime = fs.realpathSync(runtime), realStage = fs.realpathSync(stage);
  if (!realStage.startsWith(realRuntime + path.sep)) throw new Error('Staging junction redirects outside runtime');
  for (const mod of closure.orderedAddons.filter(addon => addon.sourceManaged)) {
    const fix = FIXES.find(candidate => candidate.id === mod.id);
    if (!fix || fs.realpathSync(mod.path) !== fs.realpathSync(path.join(workspaceRoot, fix.source))) throw new Error('Refusing unowned source project');
    build(mod.path);
    const target = path.join(stage, fix.id);
    if (path.dirname(path.resolve(target)) !== stage) throw new Error('Unexpected staging target');
    if (fs.existsSync(target)) {
      if (fs.lstatSync(target).isSymbolicLink()) throw new Error('Staged source addon must not be a junction');
      const previous = parseProject(fs.readFileSync(path.join(target, 'addon.gproj'), 'utf8'));
      if (previous.id !== fix.id) throw new Error('Refusing to replace another staged project');
      sourceFiles(target); // Reject nested junctions before deleting the owned copy.
      fs.rmSync(target, { recursive: true });
    }
    const files = sourceFiles(mod.path);
    fs.cpSync(mod.path, target, { recursive: true, filter: filename => !filename.split(path.sep).some(part => part === '.cache' || part === '.git') });
    for (const file of files) {
      const digest = filename => crypto.createHash('sha256').update(fs.readFileSync(filename)).digest('hex');
      if (digest(path.join(mod.path, file)) !== digest(path.join(target, file))) throw new Error(`Staged source differs: ${file}`);
    }
  }
}

module.exports = { FIXES, OFFICIAL, GAME_ADDONS, scanOfficial, resolveMods, stageSourceFixes };
