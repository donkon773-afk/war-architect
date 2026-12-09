'use strict';

// Evaluate caller-supplied observations; no installed scan implies an active modline.
function assessCompatibility({ expectedVersion, observedVersion, requiredPatches, activePatches } = {}) {
  const versionPattern = /^\d+\.\d+\.\d+$/;
  const validVersion = value => typeof value === 'string' && versionPattern.test(value);
  if (!validVersion(expectedVersion)) throw new TypeError('expectedVersion must be an exact x.y.z version');
  if (!Array.isArray(requiredPatches) || requiredPatches.some(x => typeof x !== 'string' || !x.trim())) {
    throw new TypeError('requiredPatches must be an array of nonempty patch names');
  }
  if (activePatches !== undefined && (!Array.isArray(activePatches) || activePatches.some(x => typeof x !== 'string' || !x.trim()))) {
    throw new TypeError('activePatches must be an array of nonempty patch names or omitted');
  }
  if (observedVersion !== undefined && !validVersion(observedVersion)) throw new TypeError('observedVersion must be an exact x.y.z version or omitted');
  const required = [...new Map(requiredPatches.map(x => [x.trim().toLowerCase(), x.trim()])).values()];
  const active = activePatches === undefined ? null : new Set(activePatches.map(x => x.trim().toLowerCase()));
  const missingPatches = active ? required.filter(x => !active.has(x.toLowerCase())) : [];
  const versionStatus = observedVersion === undefined ? 'unknown' : observedVersion === expectedVersion ? 'match' : 'mismatch';
  const patchStatus = active === null ? 'unknown' : missingPatches.length ? 'missing' : 'present';
  return {
    status: versionStatus === 'mismatch' || patchStatus === 'missing' ? 'blocked' : 'unverified',
    expectedVersion, observedVersion: observedVersion ?? null, versionStatus,
    patchStatus, missingPatches,
    limitations: ['Caller-supplied version and patch names are not independently authenticated.', 'Presence does not establish runtime behavior, class availability, signature trust or absence of conflicts.']
  };
}
module.exports = { assessCompatibility };
