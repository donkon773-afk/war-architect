'use strict';
const catalog = require('./catalog/antistasi-ultimate-v12.0.3-worlds.json');
const manifest = require('./catalog/war-architect-map-compat-v1.json');
const { assessCompatibility } = require('../../compatibility-assessment');

// No installed-file scan is treated as an active runtime patch inventory.
function assessWorldCompatibility({ worldId, observedVersion, activePatchInventory } = {}) {
  if (typeof worldId !== 'string' || !worldId.trim()) throw new TypeError('worldId is required');
  const normalizedId = worldId.trim().toLowerCase();
  const world = catalog.worlds.find(item => item.worldId.toLowerCase() === normalizedId);
  if (!world) {
    const manifestWorld = manifest?.worlds?.find(item => item.worldId.toLowerCase() === normalizedId);
    if (manifestWorld) {
      const isBlocked = manifestWorld.supportMode === 'blocked';
      return {
        status: isBlocked ? 'blocked' : 'unverified',
        versionStatus: observedVersion ? (observedVersion === manifest.source.version ? 'match' : 'mismatch') : 'unknown',
        patchStatus: 'unknown',
        missingPatches: [],
        worldId: manifestWorld.worldId,
        terrainId: manifestWorld.terrainId,
        missionClass: manifestWorld.missionClass,
        supportMode: manifestWorld.supportMode,
        reasons: [...manifestWorld.reasons],
        source: {
          manifestSource: manifest.source,
          evidence: manifestWorld.sourceEvidence
        },
        limitations: [
          ...manifestWorld.reasons,
          'Custom terrain is not a native Antistasi Ultimate world.',
          'Missing native mission template, static mapInfo coordinates, and NavGrid road graph.'
        ]
      };
    }
    throw new RangeError(`World is not in catalog: ${worldId}`);
  }
  const deps = world.dependencies;
  if (!deps || !Array.isArray(deps.addonConfigRequiredAddons) || !Array.isArray(deps.missionAddonUnion)) {
    throw new Error('Catalog dependency data is incomplete');
  }
  if (activePatchInventory !== undefined && (!activePatchInventory || activePatchInventory.complete !== true || !Array.isArray(activePatchInventory.patches))) {
    throw new TypeError('activePatchInventory must explicitly contain complete: true and patches');
  }
  const assessment = assessCompatibility({
    expectedVersion: catalog.target.version, observedVersion,
    requiredPatches: [...deps.addonConfigRequiredAddons, ...deps.missionAddonUnion],
    activePatches: activePatchInventory?.patches
  });
  return { ...assessment, worldId: world.worldId, missionClass: world.missionClass,
    source: { catalogId: catalog.catalogId, capturedAt: catalog.capturedAt, gitCommit: catalog.target.gitCommit },
    limitations: [...assessment.limitations, 'Required patches are drawn from a historical source catalog; dynamically loaded and mod-specific dependencies may be missing.', 'A complete patch inventory must correspond to the actual server or client being evaluated.'] };
}
module.exports = { assessWorldCompatibility };
