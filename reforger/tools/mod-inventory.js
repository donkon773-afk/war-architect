'use strict';

// Reads project headers, resource indexes and selected PAK entries in place.
// No extraction, installation, package mutation or game execution.
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const { listPak } = require('./asset-reader');
const { decodeDatabase } = require('./asset-build-rdb');
const { projectFiles } = require('./project-files');

const GUID = /^[A-F0-9]{16}$/;
const EXTERNAL_IDS = ['58D0FB3206B6F859', '5614BBCCBB55ED1C', 'AAF0382038000001', 'AAF0382038000002'];
const ROOT = path.resolve(__dirname, '..');
const DEFAULT_ADDONS = process.env.REFORGER_ADDONS || path.join(process.env.USERPROFILE || '', 'Documents', 'My Games', 'ArmaReforger', 'addons');
const OUTPUT = path.join(ROOT, 'runtime/generated-mod-inventory.json');
const MAX_TEXT_BYTES = 4 * 1024 * 1024;
const FAMILY_RULES = [
  { family: 'MRZR', title: /^WCS_MRZR$/, names: ['MRZR_D4_M2HB_Olive.et', 'MRZR_D4_Unarmed_Olive.et'] },
  { family: 'M1A1', title: /^WCS_M1A1$/, names: ['M1A1_Olive.et', 'M1A1_TUSK_Olive.et'] },
  { family: 'M2A2', title: /M2A2/i, names: ['M2A2_Olive.et', 'M2A2_Green.et', 'M2A2.et', 'M2A2_Base.et'] },
  { family: 'Stryker', title: /^WCS_Stryker$/, names: ['Stryker_APC.et', 'Stryker_CROWS_Javelin.et', 'Stryker_MGS.et'] },
  { family: 'BMP1', title: /^WCS_BMP-1$/, names: ['BMP1_Green.et', 'BMP1P_Green.et'] },
  { family: 'BM21', title: /^WCS_BM-21$/, names: ['Ural4320_BM21.et'] },
  { family: 'KBA105', title: /^WCS_KBA-105$/, names: ['BTR70_KBA105_Green.et', 'BTR70_KBA105_9M113_Green.et'] },
  { family: 'WCS_Vehicles', title: /^WCS_Vehicles$/, names: ['M151A2_M2HB.et', 'BTR70.et', 'M1091_Tanker.et'] },
  { family: 'RHS', title: /^RHS_Core$|^RHS: Status Quo$/, names: ['Mi8MT_armed_black.et', 'Mi8MT_unarmed_transport.et'] },
  { family: 'RHS_Content', title: /^RHS.*(?:Content|Pack)/i, names: [] }
];

function parseProject(source) {
  // Project GUID and Dependencies occur at the top level in installed .gproj files.
  const id = source.match(/^\s*GUID\s+"([A-Fa-f0-9]{16})"/m)?.[1]?.toUpperCase();
  if (!id) throw new Error('Missing or invalid project GUID');
  const dependenciesBlock = source.match(/\bDependencies\s*\{([^{}]*)\}/);
  if (/\bDependencies\s*\{/.test(source) && !dependenciesBlock) throw new Error('Malformed Dependencies block');
  const dependencies = [...(dependenciesBlock?.[1] || '').matchAll(/"([A-Fa-f0-9]{16})"/g)].map(match => match[1].toUpperCase());
  const residue = (dependenciesBlock?.[1] || '').replace(/"[A-Fa-f0-9]{16}"|\/\/[^\r\n]*|\s/g, '');
  if (residue) throw new Error('Invalid dependency GUID');
  return { id, projectId: source.match(/^\s*ID\s+"([^"\r\n]*)"/m)?.[1] || '', name: source.match(/^\s*TITLE\s+"([^"\r\n]*)"/m)?.[1] || '', dependencies: [...new Set(dependencies)] };
}

function scanInstalled(addonsRoot = DEFAULT_ADDONS) {
  const resolved = path.resolve(addonsRoot);
  const addons = [], issues = [];
  for (const folder of fs.readdirSync(resolved, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name, 'en'))) {
    const directory = path.join(resolved, folder.name);
    if (!folder.isDirectory() && !(folder.isSymbolicLink() && fs.statSync(directory).isDirectory())) continue;
    for (const projectFile of projectFiles(directory)) {
      const project = path.join(directory, projectFile);
      try {
        if (fs.statSync(project).size > 1024 * 1024) throw new Error('Project header exceeds size limit');
        addons.push({ ...parseProject(fs.readFileSync(project, 'utf8')), path: directory, projectFile });
      } catch (error) { issues.push({ path: directory, projectFile, code: 'INVALID_PROJECT', message: error.message }); }
    }
  }
  return { addons, issues };
}

function resolveClosure(inventory, rootIds, { externalIds = EXTERNAL_IDS } = {}) {
  if (!inventory || !Array.isArray(inventory.addons) || !Array.isArray(rootIds)) throw new TypeError('Expected inventory and root ID array');
  const roots = [...new Set(rootIds.map(id => String(id).toUpperCase()))];
  if (roots.some(id => !GUID.test(id))) throw new TypeError('Root IDs must be exact project GUIDs');
  const byId = new Map();
  for (const addon of inventory.addons) {
    const id = addon.id.toUpperCase();
    if (!byId.has(id)) byId.set(id, []);
    byId.get(id).push(addon);
  }
  const external = new Set(externalIds.map(id => id.toUpperCase()));
  const visited = new Set(), visiting = [], usedExternal = new Set(), orderedAddons = [], missing = [], ambiguous = [], cycles = [];
  const seenMissing = new Set(), seenAmbiguous = new Set(), seenCycles = new Set();
  function visit(id, requiredBy) {
    if (external.has(id)) { usedExternal.add(id); return; }
    if (visiting.includes(id)) {
      const cycle = [...visiting.slice(visiting.indexOf(id)), id];
      const key = [...new Set(cycle)].sort().join(',');
      if (!seenCycles.has(key)) { seenCycles.add(key); cycles.push(cycle); }
      return;
    }
    const matches = byId.get(id) || [];
    if (!matches.length) {
      const key = `${requiredBy}/${id}`;
      if (!seenMissing.has(key)) { seenMissing.add(key); missing.push({ id, requiredBy }); }
      return;
    }
    if (matches.length > 1) {
      if (!seenAmbiguous.has(id)) { seenAmbiguous.add(id); ambiguous.push({ id, paths: matches.map(addon => addon.path) }); }
      return;
    }
    if (visited.has(id)) return;
    visiting.push(id);
    for (const dependency of matches[0].dependencies) visit(dependency.toUpperCase(), id);
    visiting.pop(); visited.add(id); orderedAddons.push(matches[0]);
  }
  for (const root of roots) visit(root, '');
  return { ok: !missing.length && !ambiguous.length && !cycles.length, rootIds: roots, orderedAddons, orderedIds: orderedAddons.map(addon => addon.id), externalIds: [...usedExternal].sort(), missing, ambiguous, cycles };
}

function indexAddon(addon) {
  const packages = new Map();
  let pakCount = 0, entryCount = 0;
  for (const name of fs.readdirSync(addon.path).filter(name => /\.pak$/i.test(name)).sort()) {
    const file = path.join(addon.path, name); pakCount++;
    for (const entry of listPak(file)) {
      const key = entry.path.toLowerCase();
      if (!packages.has(key)) packages.set(key, []);
      packages.get(key).push({ file, ...entry }); entryCount++;
    }
  }
  const rdbPath = path.join(addon.path, 'resourceDatabase.rdb');
  if (fs.statSync(rdbPath).size > 64 * 1024 * 1024) throw new Error('Resource index exceeds size limit');
  const resources = decodeInstalledDatabase(fs.readFileSync(rdbPath));
  return { resources, packages, pakCount, entryCount };
}

function decodeInstalledDatabase(bytes) {
  if (bytes.length < 32 || bytes.toString('ascii', 0, 4) !== 'FORM' || bytes.toString('ascii', 8, 12) !== 'RDBC') throw new Error('Not an RDBC index');
  const version = bytes.readUInt32LE(12);
  if (version === 7) return decodeDatabase(bytes);
  if (version !== 6) throw new Error(`Unsupported RDBC version ${version}`);
  if (bytes.readUInt32BE(4) + 8 !== bytes.length || bytes.readUInt32LE(16) !== bytes.length) throw new Error('RDB length mismatch');
  const count = bytes.readUInt32LE(28), entries = [];
  let offset = 32;
  for (let index = 0; index < count; index++) {
    if (offset + 4 > bytes.length) throw new Error('Truncated RDB name length');
    const nameLength = bytes.readUInt32LE(offset); offset += 4;
    if (nameLength < 1 || nameLength > 32768 || offset + nameLength + 22 > bytes.length || bytes[offset + nameLength - 1] !== 0) throw new Error('Invalid RDB name');
    const name = bytes.toString('utf8', offset, offset + nameLength - 1); offset += nameLength;
    const flags = bytes.readUInt32LE(offset); offset += 4;
    const reserved = bytes.readUInt16LE(offset); offset += 2;
    const guid = bytes.readBigUInt64LE(offset).toString(16).padStart(16, '0').toUpperCase(); offset += 8;
    // Version 6 stores source timestamp/size for every entry, including directories.
    const sourceTimestamp = bytes.readUInt32LE(offset), sourceSize = bytes.readUInt32LE(offset + 4); offset += 8;
    const entry = { name, flags, reserved, guid, sourceTimestamp, sourceSize };
    if (flags & 2) {
      if (offset + 8 > bytes.length) throw new Error('Truncated RDB metadata');
      entry.metaTimestamp = bytes.readUInt32LE(offset); entry.metaSize = bytes.readUInt32LE(offset + 4); offset += 8;
    }
    entries.push(entry);
  }
  if (offset !== bytes.length) throw new Error('Unparsed RDB bytes');
  return entries;
}

function readIndexed(entry) {
  if (entry.packedSize > MAX_TEXT_BYTES || entry.unpackedSize > MAX_TEXT_BYTES) throw new Error('Selected text entry exceeds size limit');
  const fd = fs.openSync(entry.file, 'r');
  try {
    const packed = Buffer.alloc(entry.packedSize);
    if (fs.readSync(fd, packed, 0, packed.length, entry.offset) !== packed.length) throw new Error('Truncated selected PAK entry');
    const bytes = entry.packedSize === entry.unpackedSize ? packed : zlib.inflateSync(packed, { maxOutputLength: MAX_TEXT_BYTES });
    if (bytes.length !== entry.unpackedSize) throw new Error('Selected PAK entry length mismatch');
    return bytes.toString('utf8');
  } finally { fs.closeSync(fd); }
}

function inspectResource(index, resource) {
  const matches = index.packages.get(resource.name.toLowerCase()) || [];
  if (matches.length !== 1) return { prefab: `{${resource.guid}}${resource.name}`, available: false, issue: matches.length ? 'AMBIGUOUS_PAK_RESOURCE' : 'RESOURCE_NOT_IN_PAK' };
  const source = readIndexed(matches[0]);
  const parent = source.match(/^\s*\w+\s*:\s*"(\{[A-Fa-f0-9]{16}\}[^"\r\n]+)"/)?.[1] || '';
  const components = [...new Set([...source.matchAll(/^\s+([A-Za-z_]\w*(?:Component|Muzzle|FuelNode))\s+(?:"[^"\r\n]*"\s*)?\{/gm)].map(match => match[1]))];
  return { prefab: `{${resource.guid}}${resource.name}`, available: true, package: path.basename(matches[0].file), parentPrefab: parent, rootClass: source.match(/^\s*([A-Za-z_]\w*)/)?.[1] || '', components };
}

function scriptEvidence(index) {
  const results = [];
  for (const entries of index.packages.values()) {
    if (entries.length !== 1 || !/^scripts\/.+\.c$/i.test(entries[0].path)) continue;
    const source = readIndexed(entries[0]);
    const lines = source.split(/\r?\n/);
    const hits = [];
    for (let i = 0; i < lines.length; i++) {
      if (/class\s+\w+\s*(?::|extends)\s*\w*(?:Fuel|Magazine|Muzzle|Rocket|Ammo)|class\s+WCS_Armament_(?:Weapon|Loadout)Component\b|\b(?:GetBarrelProjectile|ReloadBarrel|UnloadBarrel|GetFuelNodesList|GetFuelTankID|SetFuel|GetAmmoCount|SetAmmoCount|GetCurrentProjectileAmount|GetMaxProjectileAmount|GetDefaultProjectile|ResupplyProjectiles|ClearAllProjectiles|GetProjectilesInfo|LoadProjectileIntoSlot|CancelPendingFires)\s*\(/i.test(lines[i])) {
        hits.push({ line: i + 1, code: lines[i].trim().slice(0, 220) });
      }
    }
    if (hits.length) results.push({ path: entries[0].path, hits });
  }
  return results;
}

function inspectInstalled({ addonsRoot = DEFAULT_ADDONS } = {}) {
  const inventory = scanInstalled(addonsRoot);
  const matrix = [], addonDetails = [], issues = [...inventory.issues];
  const indexes = new Map();
  for (const addon of inventory.addons) {
    if (EXTERNAL_IDS.includes(addon.id)) { addonDetails.push({ ...addon, sourceManaged: true }); continue; }
    try {
      const index = indexAddon(addon); indexes.set(addon.path, index);
      const scripts = scriptEvidence(index);
      addonDetails.push({ ...addon, pakCount: index.pakCount, pakEntries: index.entryCount, rdbEntries: index.resources.length,
        prefabCount: index.resources.filter(resource => /\.et$/i.test(resource.name)).length, scriptEvidence: scripts });
    } catch (error) { issues.push({ id: addon.id, code: 'INVALID_CONTENT_INDEX', message: error.message }); addonDetails.push({ ...addon, contentReadable: false }); }
  }
  for (const rule of FAMILY_RULES) {
    for (const addon of inventory.addons.filter(addon => rule.title.test(addon.projectId) || rule.title.test(addon.name))) {
      const closure = resolveClosure(inventory, [addon.id]);
      const index = indexes.get(addon.path);
      const candidates = [];
      if (index) {
        for (const name of rule.names) {
          const resources = index.resources.filter(resource => path.posix.basename(resource.name).toLowerCase() === name.toLowerCase() && GUID.test(resource.guid) && resource.guid !== '0000000000000000');
          for (const resource of resources) candidates.push(inspectResource(index, resource));
        }
      }
      matrix.push({ family: rule.family, rootId: addon.id, name: addon.name, dependenciesReady: closure.ok, orderedIds: closure.orderedIds,
        missing: closure.missing, ambiguous: closure.ambiguous, cycles: closure.cycles, representatives: candidates,
        nativeVerified: false, note: candidates.length ? 'Exact RDB GUID and PAK text checked; prefab inheritance and runtime behavior still require native verification.' : 'No matching standalone vehicle in this package; it may be a patch or asset pack.' });
    }
  }
  const graph = resolveClosure(inventory, inventory.addons.filter(addon => !EXTERNAL_IDS.includes(addon.id)).map(addon => addon.id));
  return { schemaVersion: 1, generatedAt: new Date().toISOString(), installedCount: inventory.addons.length, externalIds: EXTERNAL_IDS,
    addons: addonDetails, graphIssues: { missing: graph.missing, ambiguous: graph.ambiguous, cycles: graph.cycles }, issues, matrix,
    persistenceScope: { captured: ['inventory parent/storage/slot/prefab', 'magazine ammo count and prefab', 'chamber boolean per barrel', 'fire mode', 'active handheld weapon', 'fuel litres per manager/tank and saved container item', 'native rocket projectile resource per barrel and current barrel index', 'WCS projectile queue exact occupied/empty slots', 'WCS dispenser remaining charges and projectile prefab'],
      notCaptured: ['arbitrary manually repacked magazine mixed-round sequence', 'third-party autoloader queues and selected feed outside the supported adapters', 'fuel tank damage/leaks and transfer mode', 'other custom script state outside supported native components and WCS adapters'],
      verdict: 'Static compatibility inventory only. No claim that a listed vehicle survived native save/reload.' } };
}

module.exports = { scanInstalled, resolveClosure, parseProject, indexAddon, decodeInstalledDatabase, inspectResource, inspectInstalled, EXTERNAL_IDS, OUTPUT };
if (require.main === module) {
  const args = process.argv.slice(2);
  let addonsRoot = DEFAULT_ADDONS, write = false;
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--write') write = true;
    else if (args[i] === '--addons' && args[i + 1]) addonsRoot = args[++i];
    else throw new Error('Usage: node mod-inventory.js [--addons directory] [--write]');
  }
  const result = inspectInstalled({ addonsRoot });
  if (write) { fs.mkdirSync(path.dirname(OUTPUT), { recursive: true }); fs.writeFileSync(OUTPUT, `${JSON.stringify(result, null, 2)}\n`); }
  console.log(JSON.stringify({ installedCount: result.installedCount, matrix: result.matrix, graphIssues: result.graphIssues, issues: result.issues, ...(write ? { output: OUTPUT } : {}) }, null, 2));
}
