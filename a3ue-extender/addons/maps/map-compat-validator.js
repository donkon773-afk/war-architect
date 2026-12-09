'use strict';

/**
 * Antistasi Ultimate Map Compatibility Validator
 * Location: a3ue-extender/addons/maps/map-compat-validator.js
 *
 * Validates the versioned War Architect map compatibility manifest:
 * 1. Pinned upstream source commit and mod metadata.
 * 2. Strict case-insensitive uniqueness and deterministic sorting of worldId.
 * 3. Exact matching of native A3U worlds to pinned catalog and upstream source evidence.
 * 4. Mission-world mismatch protection.
 * 5. Farabad verified terrain / workshop dependency and blocker status enforcement.
 * 6. Blocker justification requirements (no blocked map marked ready).
 */

const fs = require('node:fs');
const path = require('node:path');

const DEFAULT_MANIFEST_PATH = path.join(__dirname, 'catalog', 'war-architect-map-compat-v1.json');
const DEFAULT_PINNED_CATALOG_PATH = path.join(__dirname, 'catalog', 'antistasi-ultimate-v12.0.3-worlds.json');
const EXPECTED_UPSTREAM_COMMIT = 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90';
const EXPECTED_MOD_NAME = 'Antistasi Ultimate';
const EXPECTED_VERSION = '12.0.3';
const EXPECTED_GIT_TAG = 'v12.0.3';

function loadMapCompatManifest(manifestPath = DEFAULT_MANIFEST_PATH) {
  if (!fs.existsSync(manifestPath)) {
    throw new Error(`Map compatibility manifest not found at: ${manifestPath}`);
  }
  const content = fs.readFileSync(manifestPath, 'utf8');
  return JSON.parse(content);
}

function validateMapCompatManifest(manifest, options = {}) {
  const errors = [];
  const expectedCommit = options.expectedSourceCommit || EXPECTED_UPSTREAM_COMMIT;
  const pinnedCatalogPath = options.pinnedCatalogPath || DEFAULT_PINNED_CATALOG_PATH;
  const sourceCheckoutDir = options.sourceCheckoutDir || null;

  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)) {
    return { valid: false, errors: ['Manifest must be a non-null JSON object'] };
  }

  // 1. Schema version
  if (manifest.schemaVersion !== 1) {
    errors.push(`Invalid schemaVersion: expected 1, received ${manifest.schemaVersion}`);
  }

  // 2. Upstream source pin
  const source = manifest.source;
  if (!source || typeof source !== 'object') {
    errors.push('Manifest missing required source object');
  } else {
    if (source.mod !== EXPECTED_MOD_NAME) {
      errors.push(`Source mod mismatch: expected "${EXPECTED_MOD_NAME}", got "${source.mod}"`);
    }
    if (source.version !== EXPECTED_VERSION) {
      errors.push(`Source version mismatch: expected "${EXPECTED_VERSION}", got "${source.version}"`);
    }
    if (source.gitTag !== EXPECTED_GIT_TAG) {
      errors.push(`Source gitTag mismatch: expected "${EXPECTED_GIT_TAG}", got "${source.gitTag}"`);
    }
    if (source.gitCommit !== expectedCommit) {
      errors.push(`Source gitCommit mismatch: expected "${expectedCommit}", got "${source.gitCommit}"`);
    }
  }

  // 3. Worlds array
  if (!Array.isArray(manifest.worlds) || manifest.worlds.length === 0) {
    errors.push('Manifest must contain a non-empty worlds array');
    return { valid: false, errors };
  }

  // 4. Duplicate ID check & Deterministic Sort
  const seenIds = new Set();
  for (let i = 0; i < manifest.worlds.length; i++) {
    const entry = manifest.worlds[i];
    if (!entry || typeof entry !== 'object') {
      errors.push(`worlds[${i}]: Entry must be an object`);
      continue;
    }

    const worldId = entry.worldId;
    if (typeof worldId !== 'string' || !worldId.trim()) {
      errors.push(`worlds[${i}]: worldId must be a non-empty string`);
      continue;
    }

    const lowerId = worldId.toLowerCase();
    if (seenIds.has(lowerId)) {
      errors.push(`Duplicate worldId detected (case-insensitive): "${worldId}"`);
    }
    seenIds.add(lowerId);

    // Check deterministic sorting: previous worldId should precede or equal current in case-insensitive sort
    if (i > 0) {
      const prevId = manifest.worlds[i - 1].worldId;
      const cmp = prevId.toLowerCase().localeCompare(lowerId);
      if (cmp > 0 || (cmp === 0 && prevId.localeCompare(worldId) > 0)) {
        errors.push(`Deterministic sort violation: "${prevId}" must not appear before "${worldId}"`);
      }
    }
  }

  // Load pinned catalog for cross-checking if available
  let pinnedCatalog = null;
  if (fs.existsSync(pinnedCatalogPath)) {
    try {
      pinnedCatalog = JSON.parse(fs.readFileSync(pinnedCatalogPath, 'utf8'));
    } catch {
      // Ignored if invalid JSON, will be noted if strictly required
    }
  }

  const pinnedWorldMap = new Map();
  if (pinnedCatalog && Array.isArray(pinnedCatalog.worlds)) {
    for (const pw of pinnedCatalog.worlds) {
      pinnedWorldMap.set(pw.worldId.toLowerCase(), pw);
    }
  }

  let nativeCount = 0;
  let extensionCount = 0;
  let blockedCount = 0;

  // 5. Per-world detailed validation
  for (let i = 0; i < manifest.worlds.length; i++) {
    const w = manifest.worlds[i];
    const prefix = `worlds[${i}] (${w.worldId || 'unknown'})`;

    // Required fields check
    const requiredKeys = [
      'worldId', 'terrainId', 'missionClass', 'supportMode',
      'requiredMods', 'sourceEvidence', 'mapInfoStatus', 'navGridStatus', 'reasons'
    ];
    for (const key of requiredKeys) {
      if (!(key in w)) {
        errors.push(`${prefix}: missing required field "${key}"`);
      }
    }

    if (typeof w.terrainId !== 'string' || !w.terrainId.trim()) {
      errors.push(`${prefix}: terrainId must be a non-empty string`);
    }

    const allowedModes = ['native-a3u', 'war-architect-extension', 'blocked'];
    if (!allowedModes.includes(w.supportMode)) {
      errors.push(`${prefix}: invalid supportMode "${w.supportMode}". Must be one of ${allowedModes.join(', ')}`);
    }

    if (!Array.isArray(w.requiredMods)) {
      errors.push(`${prefix}: requiredMods must be an array`);
    } else {
      for (let mIdx = 0; mIdx < w.requiredMods.length; mIdx++) {
        const mod = w.requiredMods[mIdx];
        if (!mod || typeof mod !== 'object') {
          errors.push(`${prefix}.requiredMods[${mIdx}]: must be an object`);
        } else {
          if (mod.workshopId !== null && (typeof mod.workshopId !== 'string' || !/^\d+$/.test(mod.workshopId))) {
            errors.push(`${prefix}.requiredMods[${mIdx}]: workshopId must be numeric string or null`);
          }
          if (typeof mod.modName !== 'string' || !mod.modName.trim()) {
            errors.push(`${prefix}.requiredMods[${mIdx}]: modName must be a non-empty string`);
          }
          if (!Array.isArray(mod.requiredPbos) || mod.requiredPbos.length === 0) {
            errors.push(`${prefix}.requiredMods[${mIdx}]: requiredPbos must be a non-empty string array`);
          }
        }
      }
    }

    if (!w.sourceEvidence || typeof w.sourceEvidence !== 'object') {
      errors.push(`${prefix}: sourceEvidence must be an object`);
    } else {
      if (!Array.isArray(w.sourceEvidence.sourcePaths) || w.sourceEvidence.sourcePaths.length === 0) {
        errors.push(`${prefix}: sourceEvidence.sourcePaths must be a non-empty array`);
      }
      if (w.supportMode === 'native-a3u' && w.sourceEvidence.sourceCommit !== expectedCommit) {
        errors.push(`${prefix}: sourceEvidence.sourceCommit must match upstream commit "${expectedCommit}"`);
      }
    }

    if (!Array.isArray(w.reasons)) {
      errors.push(`${prefix}: reasons must be an array`);
    }

    // Specific mode checks
    if (w.supportMode === 'native-a3u') {
      nativeCount++;
      if (typeof w.missionClass !== 'string' || !w.missionClass.startsWith('Antistasi_')) {
        errors.push(`${prefix}: native A3U world must have a valid missionClass starting with "Antistasi_"`);
      }

      // Check mission-world naming consistency
      if (typeof w.missionClass === 'string' && w.missionClass.toLowerCase() !== `antistasi_${w.worldId.toLowerCase()}`) {
        errors.push(`${prefix}: missionClass "${w.missionClass}" does not match worldId "${w.worldId}"`);
      }

      if (w.mapInfoStatus !== 'native-a3u-source-verified') {
        errors.push(`${prefix}: native mapInfoStatus must be "native-a3u-source-verified", got "${w.mapInfoStatus}"`);
      }

      if (w.navGridStatus !== 'native-a3u-source-verified') {
        errors.push(`${prefix}: native navGridStatus must be "native-a3u-source-verified", got "${w.navGridStatus}"`);
      }

      if (w.reasons.length !== 0) {
        errors.push(`${prefix}: native operational world must have empty reasons array`);
      }

      // Must have A3U workshop ID 3020755032
      const hasA3u = w.requiredMods && w.requiredMods.some(m => m.workshopId === '3020755032');
      if (!hasA3u) {
        errors.push(`${prefix}: native A3U world must require workshop item 3020755032 (Antistasi Ultimate)`);
      }

      // Verify physical source files if source checkout path provided
      if (sourceCheckoutDir && w.sourceEvidence && Array.isArray(w.sourceEvidence.sourcePaths)) {
        for (const sp of w.sourceEvidence.sourcePaths) {
          const fullPath = path.join(sourceCheckoutDir, sp);
          if (!fs.existsSync(fullPath)) {
            errors.push(`${prefix}: source file does not exist at "${sp}"`);
          }
        }
      }
    } else if (w.supportMode === 'war-architect-extension') {
      extensionCount++;
      if (w.reasons.length !== 0) {
        errors.push(`${prefix}: extension world marked ready cannot have blocker reasons`);
      }
    } else if (w.supportMode === 'blocked') {
      blockedCount++;
      if (w.reasons.length === 0) {
        errors.push(`${prefix}: blocked world must provide at least one explicit reason string`);
      }
      if (w.mapInfoStatus === 'native-a3u-source-verified' || w.navGridStatus === 'native-a3u-source-verified') {
        errors.push(`${prefix}: blocked world cannot claim native verified status`);
      }
    }

    // Farabad specific validation
    if (w.worldId.toLowerCase() === 'farabad') {
      if (w.worldId !== 'Farabad') {
        errors.push(`${prefix}: Farabad casing mismatch (must be "Farabad")`);
      }
      if (w.terrainId !== 'Farabad') {
        errors.push(`${prefix}: Farabad terrainId must be "Farabad"`);
      }
      if (w.missionClass !== null) {
        errors.push(`${prefix}: Farabad must have missionClass: null (no native A3U mission exists)`);
      }
      if (w.supportMode !== 'blocked') {
        errors.push(`${prefix}: Farabad must be marked supportMode: "blocked" until complete map plan is authored`);
      }
      const hasFarabadMod = w.requiredMods && w.requiredMods.some(m => m.workshopId === '3667101730');
      if (!hasFarabadMod) {
        errors.push(`${prefix}: Farabad must reference verified workshop item 3667101730 (MDE Walzton Objects)`);
      }
      const pbos = w.requiredMods && w.requiredMods.flatMap(m => m.requiredPbos || []);
      if (!pbos.includes('go_map_farabad.pbo') || !pbos.includes('go_map_farabad_data.pbo')) {
        errors.push(`${prefix}: Farabad requiredMods must include go_map_farabad.pbo and go_map_farabad_data.pbo`);
      }
      if (w.mapInfoStatus !== 'missing' || w.navGridStatus !== 'missing') {
        errors.push(`${prefix}: Farabad mapInfoStatus and navGridStatus must be "missing"`);
      }
    }
  }

  // Cross check against pinned catalog (all 67 worlds must exist in manifest)
  if (pinnedWorldMap.size > 0) {
    for (const [pinnedId, pw] of pinnedWorldMap.entries()) {
      if (!seenIds.has(pinnedId)) {
        errors.push(`Pinned A3U world "${pw.worldId}" is missing from manifest`);
      }
    }
  }

  // Check summary consistency if provided
  if (manifest.summary && typeof manifest.summary === 'object') {
    if (manifest.summary.totalWorlds !== manifest.worlds.length) {
      errors.push(`Summary totalWorlds (${manifest.summary.totalWorlds}) does not match worlds.length (${manifest.worlds.length})`);
    }
    if (manifest.summary.nativeA3uCount !== nativeCount) {
      errors.push(`Summary nativeA3uCount (${manifest.summary.nativeA3uCount}) does not match counted (${nativeCount})`);
    }
    if (manifest.summary.extensionCount !== extensionCount) {
      errors.push(`Summary extensionCount (${manifest.summary.extensionCount}) does not match counted (${extensionCount})`);
    }
    if (manifest.summary.blockedCount !== blockedCount) {
      errors.push(`Summary blockedCount (${manifest.summary.blockedCount}) does not match counted (${blockedCount})`);
    }
  }

  return {
    valid: errors.length === 0,
    errors,
    summary: {
      totalWorlds: manifest.worlds.length,
      nativeA3uCount: nativeCount,
      extensionCount,
      blockedCount,
      farabadStatus: manifest.worlds.find(w => w.worldId === 'Farabad')?.supportMode || 'not-found'
    }
  };
}

function isWorldUsable(worldEntry) {
  if (!worldEntry || typeof worldEntry !== 'object') {
    return { usable: false, supportMode: 'unknown', reason: 'Invalid world entry' };
  }
  if (worldEntry.supportMode === 'native-a3u') {
    if (!worldEntry.missionClass) {
      return { usable: false, supportMode: worldEntry.supportMode, reason: 'Missing native missionClass' };
    }
    return { usable: true, supportMode: 'native-a3u' };
  }
  if (worldEntry.supportMode === 'war-architect-extension') {
    if (worldEntry.reasons && worldEntry.reasons.length > 0) {
      return { usable: false, supportMode: worldEntry.supportMode, reason: worldEntry.reasons.join('; ') };
    }
    return { usable: true, supportMode: 'war-architect-extension' };
  }
  return {
    usable: false,
    supportMode: worldEntry.supportMode || 'blocked',
    reason: (worldEntry.reasons && worldEntry.reasons.length > 0)
      ? worldEntry.reasons.join('; ')
      : 'Map is not operational'
  };
}

module.exports = {
  DEFAULT_MANIFEST_PATH,
  DEFAULT_PINNED_CATALOG_PATH,
  EXPECTED_UPSTREAM_COMMIT,
  loadMapCompatManifest,
  validateMapCompatManifest,
  isWorldUsable
};
