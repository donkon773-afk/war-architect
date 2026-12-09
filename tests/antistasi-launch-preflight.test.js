'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { blank } = require('../control-center/antistasi-session-manifest-store');
const { buildAntistasiLaunchPreflight, loadIntegrationManifest } = require('../control-center/antistasi-launch-preflight');

const sha = value => crypto.createHash('sha256').update(value).digest('hex');
function fixture() {
  const manifest = blank();
  manifest.readiness = 'incomplete';
  manifest.source.version = '12.0.3';
  manifest.source.sourceCompatibilityRef = 'Antistasi Ultimate v12.0.3 source ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90';
  manifest.source.installedFingerprint = sha('installed-au-captured-fingerprint');
  manifest.modProfile.id = 'test-profile';
  manifest.modProfile.label = 'Test common profile';
  manifest.modProfile.fingerprint = sha('common-profile');
  manifest.modProfile.entries = [
    { workshopId: '450814997', name: 'CBA_A3', version: '3.18.3.250625', sha256: sha('cba') },
    { workshopId: '3020755032', name: 'Antistasi Ultimate', version: '12.0.3', sha256: sha('a3u') }
  ];
  return manifest;
}

function unloadedCandidateManifest() {
  const manifest = loadIntegrationManifest();
  const buildOutput = String(manifest.candidateBuild?.buildOutput || '').replaceAll('\\', '/');
  const candidateId = buildOutput.match(/-(r\d+)$/i)?.[1]?.toLowerCase();
  // Tests for the package/hash contract need a safe, non-live candidate state.
  // The real integration manifest can truthfully describe an active engine run.
  manifest.integrationStatus = 'source-and-candidate-package-verified; synthetic preflight fixture';
  manifest.candidateBuild.verification = 'Synthetic candidate PBO package verified; not installed into the normal Arma mod directory.';
  manifest.candidateBuild.activeRuntimeStatus = 'not-loaded';
  manifest.candidateBuild.runtimeStatusBuildId = candidateId;
  return manifest;
}

test('preflight generates identical client/server/HC profiles and exposes candidate hashes only', () => {
  const result = buildAntistasiLaunchPreflight(fixture(), unloadedCandidateManifest());
  assert.equal(result.preflightStatus, 'profile-preview-ready');
  assert.equal(result.launchReady, false);
  assert.equal(result.source.version, '12.0.3');
  assert.equal(result.expectedParity.exact, true);
  assert.equal(result.expectedParity.observedLauncherParity, 'not-verified');
  assert.deepEqual(result.roles.client.expectedModEntries, result.roles.server.expectedModEntries);
  assert.deepEqual(result.roles.server.expectedModEntries, result.roles.headlessClient.expectedModEntries);
  assert.deepEqual(result.roles.client.expectedModEntries.map(entry => entry.workshopId), ['450814997', '3020755032'], 'preflight must preserve the explicitly configured launcher order');
  assert.equal(result.extenderCandidate.pboArtifacts.length, 4);
  assert.ok(result.extenderCandidate.pboArtifacts.every(pbo => /^[a-f0-9]{64}$/.test(pbo.sha256)));
  assert.equal(result.extenderCandidate.installed, false);
  assert.equal(result.extenderCandidate.runtimeLoaded, false);
  assert.equal(result.runtimeGates.server.includes('no dedicated-server launcher'), true);
  assert.equal(result.runtimeGates.headlessClient.includes('no headless-client launcher'), true);
});

test('preflight fails closed for missing, duplicate, incomplete, or version-mismatched mods', () => {
  const missingA3u = fixture(); missingA3u.modProfile.entries = missingA3u.modProfile.entries.filter(entry => entry.workshopId !== '3020755032');
  assert.throws(() => buildAntistasiLaunchPreflight(missingA3u), /missing Antistasi Ultimate Workshop/);

  const duplicate = fixture(); duplicate.modProfile.entries.push({ ...duplicate.modProfile.entries[0] });
  assert.throws(() => buildAntistasiLaunchPreflight(duplicate), /Duplicate Workshop ID/);

  const incomplete = fixture(); incomplete.modProfile.entries[1].sha256 = null;
  assert.throws(() => buildAntistasiLaunchPreflight(incomplete), /every mod needs Workshop ID/);

  const wrongA3u = fixture(); wrongA3u.modProfile.entries.find(entry => entry.workshopId === '3020755032').version = '12.0.2';
  assert.throws(() => buildAntistasiLaunchPreflight(wrongA3u), /A3U mod entry version\/name/);
});

test('preflight fails closed when candidate PBO manifest is incomplete or mismatched', () => {
  const missing = unloadedCandidateManifest(); delete missing.candidateBuild.files['wa_a3ue_air.pbo'];
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), missing), /exactly four pinned extender candidate PBO hashes/);
  const malformed = unloadedCandidateManifest(); malformed.candidateBuild.files['wa_a3ue_ai.pbo'].sha256 = 'bad';
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), malformed), /invalid SHA-256/);
  const wrongTarget = unloadedCandidateManifest(); wrongTarget.target.workshopId = '999';
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), wrongTarget), /candidate package evidence/);
  const missingIsolationEvidence = unloadedCandidateManifest();
  missingIsolationEvidence.candidateBuild.verification = 'Candidate package built and verified; installed status unknown.';
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), missingIsolationEvidence), /candidate package evidence/);
  const currentCandidateMarkedLoaded = loadIntegrationManifest();
  currentCandidateMarkedLoaded.candidateBuild.activeRuntimeStatus = 'loaded';
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), currentCandidateMarkedLoaded), /current candidate is not explicitly marked uninstalled and unloaded/);
  const missingRuntimeStatus = loadIntegrationManifest();
  delete missingRuntimeStatus.candidateBuild.activeRuntimeStatus;
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), missingRuntimeStatus), /current candidate is not explicitly marked uninstalled and unloaded/);
  const staleBuildIdentity = loadIntegrationManifest();
  staleBuildIdentity.candidateBuild.buildOutput = staleBuildIdentity.candidateBuild.buildOutput.replace(/r\d+$/i, 'r9');
  staleBuildIdentity.candidateBuild.sourceComparisonReport = staleBuildIdentity.candidateBuild.sourceComparisonReport.replace(/r\d+\.json$/i, 'r9.json');
  assert.throws(() => buildAntistasiLaunchPreflight(fixture(), staleBuildIdentity), /current candidate is not explicitly marked uninstalled and unloaded/);
});

test('preflight rejects an incompatible A3U session source identity', () => {
  const wrong = fixture(); wrong.source.sourceCompatibilityRef = 'some unrelated source';
  assert.throws(() => buildAntistasiLaunchPreflight(wrong), /pinned A3U 12.0.3 source compatibility/);
});
