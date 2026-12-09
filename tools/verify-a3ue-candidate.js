'use strict';

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const REPO_ROOT = path.resolve(__dirname, '..');
const EXTENDER_ROOT = path.join(REPO_ROOT, 'a3ue-extender');
const DIST_ROOT = path.join(REPO_ROOT, 'dist');
const REQUIRED = Object.freeze({
  'wa_a3ue_ai.pbo': {
    prefix: 'x\\wa_a3ue\\addons\\ai',
    files: [
      'config.bin',
      'functions/fn_aiRuntimeInit.sqf', 'functions/fn_aiRuntimeInit.sqfc',
      'functions/fn_aiValidateIntent.sqf', 'functions/fn_aiValidateIntent.sqfc',
      'functions/fn_aiAcceptIntent.sqf', 'functions/fn_aiAcceptIntent.sqfc',
      'functions/fn_aiAcceptBridgeResponse.sqf', 'functions/fn_aiAcceptBridgeResponse.sqfc',
      'functions/fn_aiGetAcceptedIntent.sqf', 'functions/fn_aiGetAcceptedIntent.sqfc',
      'functions/fn_aiDispatchCounterAttack.sqf', 'functions/fn_aiDispatchCounterAttack.sqfc',
      'functions/fn_aiRunCounterAttack.sqf', 'functions/fn_aiRunCounterAttack.sqfc',
      'functions/fn_aiCounterAttackAck.sqf', 'functions/fn_aiCounterAttackAck.sqfc',
      'functions/fn_aiRollbackCounterAttack.sqf', 'functions/fn_aiRollbackCounterAttack.sqfc',
      'functions/fn_aiTrimCounterAttackHistory.sqf', 'functions/fn_aiTrimCounterAttackHistory.sqfc',
      'functions/fn_aiTrimCounterAttackRunnerLedger.sqf', 'functions/fn_aiTrimCounterAttackRunnerLedger.sqfc',
      'functions/fn_aiRequestTacticalContacts.sqf', 'functions/fn_aiRequestTacticalContacts.sqfc',
      'functions/fn_aiCollectTacticalContacts.sqf', 'functions/fn_aiCollectTacticalContacts.sqfc',
      'functions/fn_aiAcceptTacticalContacts.sqf', 'functions/fn_aiAcceptTacticalContacts.sqfc',
      'functions/fn_aiBuildTacticalSnapshot.sqf', 'functions/fn_aiBuildTacticalSnapshot.sqfc',
      'functions/fn_aiScheduleTacticalContacts.sqf', 'functions/fn_aiScheduleTacticalContacts.sqfc'
    ]
  },
  'wa_a3ue_air.pbo': {
    prefix: 'x\\wa_a3ue\\addons\\air',
    files: [
      'config.bin',
      'functions/fn_getMissileProfile.sqf', 'functions/fn_getMissileProfile.sqfc',
      'functions/fn_getRadarTemplateClasses.sqf', 'functions/fn_getRadarTemplateClasses.sqfc',
      'functions/fn_inspectAircraftClasses.sqf', 'functions/fn_inspectAircraftClasses.sqfc',
      'functions/fn_extractFactionAircraft.sqf', 'functions/fn_extractFactionAircraft.sqfc',
      'functions/fn_inspectFactionAircraft.sqf', 'functions/fn_inspectFactionAircraft.sqfc',
      'functions/fn_onAIVehicleInit.sqf', 'functions/fn_onAIVehicleInit.sqfc',
      'functions/fn_onRadarPairAIVehInit.sqf', 'functions/fn_onRadarPairAIVehInit.sqfc',
      'functions/fn_onRadarPairLocationSpawned.sqf', 'functions/fn_onRadarPairLocationSpawned.sqfc',
      'functions/fn_planEnemyLongRangeSortie.sqf', 'functions/fn_planEnemyLongRangeSortie.sqfc',
      'functions/fn_queryPhysicalDefenceAssets.sqf', 'functions/fn_queryPhysicalDefenceAssets.sqfc',
      'functions/fn_reconcileRadarPairs.sqf', 'functions/fn_reconcileRadarPairs.sqfc',
      'functions/fn_resolveRadarTemplateRole.sqf', 'functions/fn_resolveRadarTemplateRole.sqfc',
      'functions/fn_registerAIVehicleInitAdapter.sqf', 'functions/fn_registerAIVehicleInitAdapter.sqfc',
      'functions/fn_registerRadarPairObserver.sqf', 'functions/fn_registerRadarPairObserver.sqfc',
      'functions/fn_shouldLogSensorSummary.sqf', 'functions/fn_shouldLogSensorSummary.sqfc',
      'functions/fn_validateLinkedRadarDryRun.sqf', 'functions/fn_validateLinkedRadarDryRun.sqfc'
    ]
  },
  'wa_a3ue_fires.pbo': {
    prefix: 'x\\wa_a3ue\\addons\\fires',
    files: [
      'config.bin',
      'functions/fn_buildServerSnapshot.sqf', 'functions/fn_buildServerSnapshot.sqfc',
      'functions/fn_planFireTask.sqf', 'functions/fn_planFireTask.sqfc',
      'functions/fn_registerArtilleryObserver.sqf', 'functions/fn_registerArtilleryObserver.sqfc',
      'functions/fn_inspectArtilleryCandidates.sqf', 'functions/fn_inspectArtilleryCandidates.sqfc',
      'functions/fn_summarizeArtilleryAmmo.sqf', 'functions/fn_summarizeArtilleryAmmo.sqfc',
      'functions/fn_validateFireTask.sqf', 'functions/fn_validateFireTask.sqfc',
      'functions/fn_validateNoFireZoneSnapshot.sqf', 'functions/fn_validateNoFireZoneSnapshot.sqfc'
    ]
  },
  'wa_a3ue_integration.pbo': {
    prefix: 'x\\wa_a3ue\\addons\\integration',
    files: [
      'config.bin',
      'functions/fn_planIntentFireDryRun.sqf', 'functions/fn_planIntentFireDryRun.sqfc',
      'functions/fn_planAcceptedIntentFireDryRun.sqf', 'functions/fn_planAcceptedIntentFireDryRun.sqfc'
    ]
  }
});

function sha256(bytes) {
  return crypto.createHash('sha256').update(bytes).digest('hex').toUpperCase();
}

function sourceFilesForAddon(fileName) {
  const moduleName = fileName.slice('wa_a3ue_'.length, -'.pbo'.length);
  const sourceRoot = path.resolve(EXTENDER_ROOT, 'addons', moduleName);
  const files = [];
  function visit(directory) {
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
      const fullPath = path.join(directory, entry.name);
      if (entry.isDirectory()) visit(fullPath);
      else if (entry.isFile()) {
        const relative = path.relative(sourceRoot, fullPath).split(path.sep).join('/');
        if (relative === 'config.cpp' || relative === '$PBOPREFIX$') continue;
        files.push(relative);
      } else throw new Error(`Unsupported addon source input: ${fullPath}.`);
    }
  }
  visit(sourceRoot);
  return files.sort();
}

function expectedPboEntries(fileName) {
  const required = REQUIRED[fileName];
  if (!required) throw new Error(`Unexpected addon PBO name: ${fileName}.`);
  const sourceFiles = sourceFilesForAddon(fileName);
  const expected = new Set(['config.bin', ...required.files, ...sourceFiles]);
  for (const sourceFile of sourceFiles) {
    if (sourceFile.toLowerCase().endsWith('.sqf')) expected.add(`${sourceFile}c`);
  }
  return [...expected].sort();
}

function parsePbo(bytes) {
  if (!Buffer.isBuffer(bytes)) throw new TypeError('PBO bytes must be a Buffer.');
  if (bytes.length < 64) throw new Error('PBO is too small.');
  const bodyEnd = bytes.length - 21;
  if (bytes[bodyEnd] !== 0) throw new Error('PBO checksum separator is missing.');
  const storedSha1 = bytes.subarray(bodyEnd + 1);
  const actualSha1 = crypto.createHash('sha1').update(bytes.subarray(0, bodyEnd)).digest();
  const checksumValid = storedSha1.equals(actualSha1);

  const state = { offset: 0 };
  function cString() {
    const end = bytes.indexOf(0, state.offset);
    if (end < 0 || end >= bodyEnd) throw new Error(`Unterminated PBO string at byte ${state.offset}.`);
    const value = bytes.subarray(state.offset, end).toString('ascii');
    state.offset = end + 1;
    return value;
  }
  function uint32() {
    if (state.offset + 4 > bodyEnd) throw new Error(`Truncated PBO header at byte ${state.offset}.`);
    const value = bytes.readUInt32LE(state.offset);
    state.offset += 4;
    return value;
  }

  if (cString() !== '') throw new Error('PBO Vers header marker is missing.');
  if (uint32() !== 0x56657273) throw new Error('Unexpected PBO header method.');
  for (let i = 0; i < 4; i += 1) uint32();
  const properties = {};
  while (true) {
    const key = cString();
    if (!key) break;
    properties[key.toLowerCase()] = cString();
  }

  const entries = [];
  const names = new Set();
  while (true) {
    const name = cString().replaceAll('\\', '/');
    if (!name) {
      if (state.offset + 20 > bodyEnd) throw new Error('PBO end-of-headers marker is truncated.');
      for (const byte of bytes.subarray(state.offset, state.offset + 20)) {
        if (byte !== 0) throw new Error('PBO end-of-headers marker is invalid.');
      }
      state.offset += 20;
      break;
    }
    if (names.has(name)) throw new Error(`Duplicate PBO entry: ${name}.`);
    names.add(name);
    const packingMethod = uint32();
    const originalSize = uint32();
    const reserved = uint32();
    const timestamp = uint32();
    const dataSize = uint32();
    entries.push({ name, packingMethod, originalSize, reserved, timestamp, dataSize, dataOffset: null });
  }

  let dataOffset = state.offset;
  for (const entry of entries) {
    if (dataOffset + entry.dataSize > bodyEnd) throw new Error(`PBO entry exceeds payload: ${entry.name}.`);
    entry.dataOffset = dataOffset;
    dataOffset += entry.dataSize;
  }
  if (dataOffset !== bodyEnd) throw new Error(`${bodyEnd - dataOffset} unreferenced byte(s) remain before checksum.`);

  return {
    properties,
    entries,
    checksumValid,
    internalSha1: actualSha1.toString('hex').toUpperCase()
  };
}

function inspectPbo(filePath, fileName, bytes) {
  const required = REQUIRED[fileName];
  if (!required) throw new Error(`Unexpected addon PBO name: ${fileName}.`);
  const parsed = parsePbo(bytes);
  const actualPrefix = parsed.properties.prefix || null;
  const names = new Set(parsed.entries.map(entry => entry.name.toLowerCase()));
  const missingFiles = required.files.filter(name => !names.has(name.toLowerCase()));
  const errors = [];
  const expectedEntries = expectedPboEntries(fileName);
  const actualEntries = parsed.entries.map(entry => entry.name).sort();
  const missingEntries = expectedEntries.filter(name => !actualEntries.includes(name));
  const unexpectedEntries = actualEntries.filter(name => !expectedEntries.includes(name));
  if (!parsed.checksumValid) errors.push('Internal PBO SHA-1 checksum does not match.');
  if (actualPrefix !== required.prefix) errors.push(`PBO prefix is ${JSON.stringify(actualPrefix)}, expected ${JSON.stringify(required.prefix)}.`);
  if (missingFiles.length) errors.push(`Missing required addon files: ${missingFiles.join(', ')}.`);
  if (missingEntries.length) errors.push(`Missing expected PBO entries: ${missingEntries.join(', ')}.`);
  if (unexpectedEntries.length) errors.push(`Unexpected PBO entries: ${unexpectedEntries.join(', ')}.`);

  return {
    path: path.relative(REPO_ROOT, path.resolve(filePath)).replaceAll(path.sep, '/'),
    sizeBytes: bytes.length,
    sha256: sha256(bytes),
    internalSha1: parsed.internalSha1,
    expectedPrefix: required.prefix,
    actualPrefix,
    requiredFiles: required.files,
    expectedEntries,
    missingFiles,
    missingEntries,
    unexpectedEntries,
    entries: parsed.entries.map(entry => entry.name),
    verified: errors.length === 0,
    errors
  };
}

function compareEmbeddedSqfSources(fileName, parsed, bytes) {
  const moduleName = fileName.slice('wa_a3ue_'.length, -'.pbo'.length);
  const sourceRoot = path.resolve(EXTENDER_ROOT, 'addons', moduleName);
  const rootPrefix = `${sourceRoot}${path.sep}`;
  const sourceFiles = sourceFilesForAddon(fileName);
  const sourceNames = new Set(sourceFiles.map(name => name.toLowerCase()));
  const sourceEntries = parsed.entries.filter(entry => sourceNames.has(entry.name.replaceAll('\\', '/').toLowerCase()));
  const files = [];
  const errors = [];

  for (const entry of sourceEntries) {
    const normalized = entry.name.replaceAll('\\', '/');
    const segments = normalized.split('/');
    if (path.posix.isAbsolute(normalized) || segments.some(segment => segment === '..' || segment === '.')) {
      errors.push(`Unsafe source path in PBO: ${entry.name}.`);
      continue;
    }
    const sourcePath = path.resolve(sourceRoot, ...segments);
    if (!sourcePath.startsWith(rootPrefix)) {
      errors.push(`Addon source path escapes root: ${entry.name}.`);
      continue;
    }
    if (entry.packingMethod !== 0) {
      errors.push(`Cannot compare compressed source PBO entry: ${entry.name}.`);
      continue;
    }
    let sourceBytes;
    try {
      sourceBytes = fs.readFileSync(sourcePath);
    } catch {
      errors.push(`SQF source file is missing: ${sourcePath}.`);
      continue;
    }
    const packedBytes = bytes.subarray(entry.dataOffset, entry.dataOffset + entry.dataSize);
    const same = packedBytes.equals(sourceBytes);
    files.push({
      path: entry.name.replaceAll('\\', '/'),
      sourceSha256: sha256(sourceBytes),
      pboSha256: sha256(packedBytes),
      byteIdentical: same
    });
    if (!same) errors.push(entry.name.toLowerCase().endsWith('.sqf')
      ? `Embedded SQF differs from source: ${entry.name}.`
      : `Embedded source differs from addon input: ${entry.name}.`);
  }

  if (sourceEntries.length !== sourceFiles.length) errors.push(`PBO contains ${sourceEntries.length} raw addon source entries; expected ${sourceFiles.length}: ${fileName}.`);
  const sourceInputSha256 = sha256(Buffer.from(JSON.stringify(files.map(file => [file.path, file.sourceSha256])
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))), 'utf8'));
  return {
    method: 'raw uncompressed addon input bytes compared with current source; SQFC and config.bin are compiled outputs',
    comparedFileCount: files.length,
    expectedFileCount: sourceFiles.length,
    sourceInputSha256,
    files,
    verified: errors.length === 0 && files.length === sourceFiles.length,
    errors
  };
}

function assertFreshCandidateDirectory(candidatePath, options = {}) {
  const resolved = path.resolve(candidatePath);
  const relative = path.relative(DIST_ROOT, resolved);
  if (!relative || relative.startsWith('..') || path.isAbsolute(relative)) {
    throw new Error(`Candidate must be a child directory of ${DIST_ROOT}.`);
  }
  if (!/^a3ue-extender-candidate-[A-Za-z0-9._-]+$/.test(path.basename(resolved))) {
    throw new Error('Candidate directory name must match a3ue-extender-candidate-<build-id>.');
  }
  const addonsDir = path.join(resolved, 'addons');
  if (!fs.statSync(resolved, { throwIfNoEntry: false })?.isDirectory()) throw new Error('Candidate directory does not exist.');
  if (!fs.statSync(addonsDir, { throwIfNoEntry: false })?.isDirectory()) throw new Error('Candidate has no addons directory.');

  const maxAgeMs = options.maxAgeMs ?? 24 * 60 * 60 * 1000;
  const now = options.now ?? Date.now();
  const addonSourceRoot = path.join(EXTENDER_ROOT, 'addons');
  let newestSourceMtime = 0;
  function visit(directory) {
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
      const fullPath = path.join(directory, entry.name);
      if (entry.isDirectory()) visit(fullPath);
      else if (entry.isFile()) newestSourceMtime = Math.max(newestSourceMtime, fs.statSync(fullPath).mtimeMs);
    }
  }
  for (const addon of ['ai', 'air', 'fires', 'integration']) visit(path.join(addonSourceRoot, addon));

  const addonEntries = fs.readdirSync(addonsDir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
  const expectedNames = Object.keys(REQUIRED).sort();
  const files = addonEntries.filter(entry => entry.isFile()).map(entry => entry.name).sort();
  const nonFiles = addonEntries.filter(entry => !entry.isFile()).map(entry => `${entry.name}${entry.isDirectory() ? '/' : ''}`);
  if (JSON.stringify(files) !== JSON.stringify(expectedNames) || nonFiles.length > 0) {
    throw new Error(`Candidate must contain exactly four expected PBOs and no extra files or directories; found: ${[...files, ...nonFiles].join(', ') || '(none)'}.`);
  }
  for (const name of files) {
    const mtime = fs.statSync(path.join(addonsDir, name)).mtimeMs;
    if (now - mtime > maxAgeMs) throw new Error(`Candidate is stale: ${name} is older than ${Math.round(maxAgeMs / 3600000)} hours.`);
    if (mtime < newestSourceMtime) throw new Error(`Candidate is stale: ${name} predates the latest addon source change.`);
  }
  return { resolved, addonsDir, newestSourceMtime };
}

function sourceManifestPath(candidatePath) {
  return path.join(path.resolve(candidatePath), 'source-input-manifest.json');
}

function buildSourceInputManifest(candidatePath, report) {
  const failed = report.addons.filter(addon => !addon.sourceComparison || !addon.sourceComparison.verified);
  if (failed.length) throw new Error(`Cannot create source-input manifest; addon verification failed: ${failed.map(addon => path.basename(addon.path)).join(', ')}.`);
  return {
    schemaVersion: 1,
    candidate: path.relative(REPO_ROOT, path.resolve(candidatePath)).replaceAll(path.sep, '/'),
    createdAt: new Date().toISOString(),
    pboSha256: report.candidateBuild.files,
    addonInputs: Object.fromEntries(report.addons.map(addon => [path.basename(addon.path), {
      sourceInputSha256: addon.sourceComparison.sourceInputSha256,
      files: Object.fromEntries(addon.sourceComparison.files.map(file => [file.path, file.sourceSha256]))
    }]))
  };
}

function verifySourceInputManifest(candidatePath, report) {
  const filePath = sourceManifestPath(candidatePath);
  if (!fs.existsSync(filePath)) return { present: false, verified: null, path: null };
  let manifest;
  try {
    manifest = JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch (error) {
    return { present: true, verified: false, path: filePath, errors: [`Source input manifest is invalid JSON: ${error.message}`] };
  }
  const failed = report.addons.filter(addon => !addon.sourceComparison || !addon.sourceComparison.verified);
  if (failed.length) {
    return {
      present: true,
      verified: false,
      path: filePath,
      errors: [`Cannot verify source-input manifest because addon inspection failed: ${failed.map(addon => path.basename(addon.path)).join(', ')}.`]
    };
  }
  const expected = buildSourceInputManifest(candidatePath, report);
  const comparable = value => JSON.stringify({
    schemaVersion: value.schemaVersion,
    candidate: value.candidate,
    pboSha256: value.pboSha256,
    addonInputs: value.addonInputs
  });
  const matches = comparable(manifest) === comparable(expected);
  return {
    present: true,
    verified: matches,
    path: filePath,
    errors: matches ? [] : ['Source input manifest does not match current addon inputs and candidate PBO hashes.']
  };
}

function verifyCandidate(candidatePath, options = {}) {
  const fresh = assertFreshCandidateDirectory(candidatePath, options);
  const addons = [];
  for (const fileName of Object.keys(REQUIRED).sort()) {
    const filePath = path.join(fresh.addonsDir, fileName);
    try {
      const bytes = fs.readFileSync(filePath);
      const parsed = parsePbo(bytes);
      const inspected = inspectPbo(filePath, fileName, bytes);
      inspected.sourceComparison = compareEmbeddedSqfSources(fileName, parsed, bytes);
      if (!inspected.sourceComparison.verified) {
        inspected.verified = false;
        inspected.errors.push(...inspected.sourceComparison.errors);
      }
      addons.push(inspected);
    } catch (error) {
      addons.push({ path: filePath, verified: false, errors: [error.message] });
    }
  }
  const report = {
    schemaVersion: 1,
    candidate: path.relative(REPO_ROOT, fresh.resolved).replaceAll(path.sep, '/'),
    checkedAt: new Date(options.now ?? Date.now()).toISOString(),
    verified: addons.length === Object.keys(REQUIRED).length && addons.every(addon => addon.verified),
    candidateBuild: {
      files: Object.fromEntries(addons.map(addon => [path.basename(addon.path), { sha256: addon.sha256 }]))
    },
    addons
  };
  report.sourceInputManifest = verifySourceInputManifest(candidatePath, report);
  if (report.sourceInputManifest.present && !report.sourceInputManifest.verified) report.verified = false;
  return report;
}

module.exports = {
  REQUIRED, parsePbo, inspectPbo, sourceFilesForAddon, expectedPboEntries,
  compareEmbeddedSqfSources, assertFreshCandidateDirectory,
  sourceManifestPath, buildSourceInputManifest, verifySourceInputManifest, verifyCandidate
};

if (require.main === module) {
  const candidate = process.argv[2];
  if (!candidate) {
    process.stderr.write('Usage: node tools/verify-a3ue-candidate.js <dist/a3ue-extender-candidate-...> [--write-source-manifest]\n');
    process.exitCode = 2;
  } else {
    try {
      let report = verifyCandidate(candidate);
      if (process.argv.includes('--write-source-manifest') && report.verified) {
        const manifestFile = sourceManifestPath(candidate);
        if (!fs.existsSync(manifestFile)) {
          fs.writeFileSync(manifestFile, `${JSON.stringify(buildSourceInputManifest(candidate, report), null, 2)}\n`, { flag: 'wx' });
        }
        report = verifyCandidate(candidate);
      }
      process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
      if (!report.verified) process.exitCode = 1;
    } catch (error) {
      process.stdout.write(`${JSON.stringify({ schemaVersion: 1, candidate: path.relative(REPO_ROOT, path.resolve(candidate)).replaceAll(path.sep, '/'), verified: false, errors: [error.message] }, null, 2)}\n`);
      process.exitCode = 1;
    }
  }
}
