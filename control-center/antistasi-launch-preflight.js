'use strict';

const fs = require('node:fs');
const path = require('node:path');
const manifestValidator = require('./antistasi-session-manifest-store');

const integrationManifestPath = path.join(__dirname, '..', 'a3ue-extender', 'integration-manifest.json');
const A3U_WORKSHOP_ID = '3020755032';
const A3U_VERSION = '12.0.3';
const A3U_COMMIT = 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90';
const EXPECTED_PBOS = {
  ai: 'wa_a3ue_ai.pbo', air: 'wa_a3ue_air.pbo', fires: 'wa_a3ue_fires.pbo', integration: 'wa_a3ue_integration.pbo'
};
const HASH = /^[a-f0-9]{64}$/i;
const ROLE_NAMES = ['client', 'server', 'headlessClient'];
function fail(message) { throw Error(message); }
function digest(value, name) { if (typeof value !== 'string' || !HASH.test(value)) fail(`${name}: missing/invalid SHA-256.`); return value.toLowerCase(); }
function loadIntegrationManifest(file = integrationManifestPath) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); }
  catch (error) { fail(`Integration manifest unavailable: ${error.message}`); }
}
function resolveCandidatePbos(manifest) {
  const build = manifest?.candidateBuild;
  // A candidate may be loaded from its isolated output directory for engine
  // validation while remaining absent from the normal Arma mod directory. Do
  // not confuse that runtime evidence with a production installation.
  const candidateVerification = String(build?.verification || '').toLowerCase();
  const integrationStatus = String(manifest?.integrationStatus || '').toLowerCase();
  const buildOutput = String(build?.buildOutput || '').replaceAll('\\', '/');
  const candidateName = path.posix.basename(buildOutput);
  const candidateId = candidateName.match(/^a3ue-extender-candidate-[a-z0-9._-]+-(r\d+)$/i)?.[1]?.toLowerCase();
  const expectedCandidateReport = candidateId
    ? `docs/CANDIDATE-PREFLIGHT-${candidateName.slice('a3ue-extender-candidate-'.length)}.json`
    : '';
  const currentCandidateUnloaded = candidateId
    && buildOutput === `dist/${candidateName}`
    && build?.sourceComparisonReport === expectedCandidateReport
    && build?.activeRuntimeStatus === 'not-loaded'
    && build?.runtimeStatusBuildId === candidateId;
  if (manifest?.target?.workshopId !== A3U_WORKSHOP_ID || !String(manifest.target.referenceSource || '').includes(`v12.0.3 tag at ${A3U_COMMIT}`) || !integrationStatus.startsWith('source-and-candidate-package-verified;') || build?.pboCount !== 4 || build?.tool !== 'HEMTT 1.23.1' || !candidateVerification.includes('not installed into the normal arma mod directory') || !currentCandidateUnloaded) fail('Extender candidate package evidence is missing or the current candidate is not explicitly marked uninstalled and unloaded.');
  const files = build.files;
  if (!files || typeof files !== 'object' || Array.isArray(files) || Object.keys(files).length !== 4) fail('Expected exactly four pinned extender candidate PBO hashes.');
  const modules = new Map((manifest.modules || []).map(module => [module.id, module]));
  const pboList = [];
  for (const [id, file] of Object.entries(EXPECTED_PBOS)) {
    const record = files[file], module = modules.get(id);
    if (!record || !module || !Number.isSafeInteger(record.bytes) || record.bytes <= 0 || typeof module.patchClass !== 'string') fail(`Extender candidate artifact ${file} is missing or malformed.`);
    pboList.push({ moduleId: id, file, patchClass: module.patchClass, bytes: record.bytes, sha256: digest(record.sha256, `${file} SHA-256`) });
  }
  const artifactNames = Object.keys(files).sort();
  if (JSON.stringify(artifactNames) !== JSON.stringify(Object.values(EXPECTED_PBOS).sort())) fail('Candidate PBO list contains a missing, duplicate, or unexpected artifact.');
  if (!manifest.blockedReasons?.some(reason => /not installed into the normal arma mod directory/i.test(reason))) fail('Integration manifest does not confirm that candidate PBOS remain uninstalled.');
  return pboList;
}
function normalizeModProfile(manifest) {
  const validation = manifestValidator.validate(manifest);
  if (validation.source.workshopId !== A3U_WORKSHOP_ID || validation.source.version !== A3U_VERSION || !validation.source.sourceCompatibilityRef || !validation.source.sourceCompatibilityRef.includes(A3U_COMMIT) || !validation.source.installedFingerprint) fail('Session manifest must identify pinned A3U 12.0.3 source compatibility and a captured installed fingerprint.');
  const profile = validation.modProfile;
  if (!profile.id || !profile.label || !HASH.test(profile.fingerprint || '') || !profile.entries.length) fail('A single named, fingerprinted unified mod profile is required.');
  const ids = new Set(), names = new Set();
  const entries = profile.entries.map((entry, index) => {
    if (!entry.workshopId || !entry.name || !entry.version || !entry.sha256) fail(`Mod profile entry ${index + 1} is incomplete; every mod needs Workshop ID, name, version, and SHA-256.`);
    const id = entry.workshopId.trim(), name = entry.name.trim().toLocaleLowerCase();
    if (!/^\d{1,20}$/.test(id) || !HASH.test(entry.sha256)) fail(`Mod profile entry ${index + 1} has invalid identity/fingerprint.`);
    if (ids.has(id)) fail(`Duplicate Workshop ID ${id} in unified mod profile.`);
    if (names.has(name)) fail(`Duplicate mod name ${entry.name} in unified mod profile.`);
    ids.add(id); names.add(name);
    return { workshopId: id, name: entry.name.trim(), version: entry.version.trim(), sha256: entry.sha256.toLowerCase() };
  });
  const a3u = entries.find(entry => entry.workshopId === A3U_WORKSHOP_ID);
  if (!a3u) fail(`Unified mod profile is missing Antistasi Ultimate Workshop ${A3U_WORKSHOP_ID}.`);
  if (a3u.version !== A3U_VERSION || !/antistasi ultimate/i.test(a3u.name)) fail('A3U mod entry version/name does not match Antistasi Ultimate 12.0.3.');
  // Preserve the operator's explicit mod order. Workshop dependency/load order is
  // not interchangeable with numeric Workshop ID sorting.
  return { id: profile.id, label: profile.label, fingerprint: profile.fingerprint.toLowerCase(), entries };
}
function buildAntistasiLaunchPreflight(sessionManifest, integrationManifest = loadIntegrationManifest()) {
  const profile = normalizeModProfile(sessionManifest);
  const candidatePbos = resolveCandidatePbos(integrationManifest);
  const roleProfiles = Object.fromEntries(ROLE_NAMES.map(role => [role, structuredClone(profile.entries)]));
  const profileSignatures = ROLE_NAMES.map(role => JSON.stringify(roleProfiles[role]));
  const exactGeneratedParity = profileSignatures.every(signature => signature === profileSignatures[0]);
  if (!exactGeneratedParity) fail('Generated client/server/headlessClient mod profile parity mismatch.');
  return {
    preflightStatus: 'profile-preview-ready', launchReady: false,
    source: { workshopId: A3U_WORKSHOP_ID, version: A3U_VERSION, sourceCommit: A3U_COMMIT, installedFingerprintCaptured: true, runtimeAvailability: 'unknown' },
    modProfile: profile,
    roles: Object.fromEntries(ROLE_NAMES.map(role => [role, { expectedModEntries: roleProfiles[role], profileFingerprint: profile.fingerprint }])),
    expectedParity: { roles: ROLE_NAMES, exact: exactGeneratedParity, basis: 'one canonical session manifest modProfile copied to each role', observedLauncherParity: 'not-verified' },
    extenderCandidate: { evidence: 'integration-manifest candidateBuild only', candidateOnly: true, installed: false, runtimeLoaded: false, pboArtifacts: candidatePbos },
    runtimeGates: { client: 'profile preview only; normal Control Center launcher is separate and unchanged', server: 'no dedicated-server launcher exists in current Antistasi Control Center flow', headlessClient: 'no headless-client launcher exists in current Antistasi Control Center flow', activeModlineVerified: false, actualPboFilesRehashed: false, requiredModSetCompleteness: 'unknown; no active modline dependency resolver in this preflight' },
    blockingGaps: ['No dedicated-server or headless-client launch flow was found in control-center/server.js or control-center/launch.ps1.', 'Candidate extender PBO hashes are pinned preview evidence only; candidate is not installed and Arma runtime loading is unverified.', 'Generated profile parity is a plan based on one manifest profile; actual client/server/HC modlines are not observed.', 'The source manifest does not provide a complete required-mod resolver or current active modline inventory; profile completeness is not established.']
  };
}

module.exports = { buildAntistasiLaunchPreflight, resolveCandidatePbos, normalizeModProfile, loadIntegrationManifest, A3U_WORKSHOP_ID, A3U_VERSION, A3U_COMMIT, ROLE_NAMES };
