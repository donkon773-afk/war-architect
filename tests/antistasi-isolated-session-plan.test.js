'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const {
  buildAntistasiIsolatedSessionPlan,
  REQUIRED_PBOS
} = require('../control-center/antistasi-isolated-session-plan');

const repoRoot = path.resolve(__dirname, '..');
const startScript = path.join(repoRoot, 'tools', 'start-a3ue-isolated-mp-test.ps1');
const pwsh = require('./pwsh-path').findPwsh();

function sha(content) {
  return crypto.createHash('sha256').update(content).digest('hex').toLowerCase();
}

function createStubFixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-plan-test-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));

  // Arma install stub
  const armaDir = path.join(root, 'arma');
  fs.mkdirSync(armaDir, { recursive: true });
  const clientExe = path.join(armaDir, 'arma3_x64.exe');
  const serverExe = path.join(armaDir, 'arma3server_x64.exe');
  fs.writeFileSync(clientExe, 'arma client stub');
  fs.writeFileSync(serverExe, 'arma server stub');

  // Steam workshop stub
  const workshopDir = path.join(root, 'steamapps', 'workshop', 'content', '107410', '3020755032');
  fs.mkdirSync(workshopDir, { recursive: true });
  fs.writeFileSync(path.join(workshopDir, 'meta.cpp'), 'publishedid = 3020755032;');

  // Fixture repo structure
  const fixtureRepo = path.join(root, 'repo');
  const fixtureTools = path.join(fixtureRepo, 'tools');
  fs.mkdirSync(fixtureTools, { recursive: true });
  fs.copyFileSync(startScript, path.join(fixtureTools, 'start-a3ue-isolated-mp-test.ps1'));
  fs.copyFileSync(
    path.join(repoRoot, 'tools', 'a3ue-isolated-network-validation.ps1'),
    path.join(fixtureTools, 'a3ue-isolated-network-validation.ps1')
  );

  const distDir = path.join(fixtureRepo, 'dist');
  const candidateName = 'a3ue-extender-candidate-fixture-test-r1';
  const candidateDir = path.join(distDir, candidateName);
  const addonsDir = path.join(candidateDir, 'addons');
  fs.mkdirSync(addonsDir, { recursive: true });

  const pboFiles = {};
  for (const name of REQUIRED_PBOS) {
    const payload = `fixture content for ${name}; testing only`;
    fs.writeFileSync(path.join(addonsDir, name), payload);
    pboFiles[name] = {
      bytes: Buffer.byteLength(payload),
      sha256: sha(payload)
    };
  }

  // Preflight candidate report
  const extenderDocsDir = path.join(fixtureRepo, 'a3ue-extender', 'docs');
  fs.mkdirSync(extenderDocsDir, { recursive: true });
  const reportRel = 'docs/CANDIDATE-PREFLIGHT-fixture-test-r1.json';
  const reportPath = path.join(fixtureRepo, 'a3ue-extender', reportRel);
  const reportData = {
    schemaVersion: 1,
    candidate: `dist/${candidateName}`,
    checkedAt: new Date().toISOString(),
    verified: true,
    candidateBuild: {
      files: {
        'wa_a3ue_ai.pbo': { sha256: pboFiles['wa_a3ue_ai.pbo'].sha256 },
        'wa_a3ue_air.pbo': { sha256: pboFiles['wa_a3ue_air.pbo'].sha256 },
        'wa_a3ue_fires.pbo': { sha256: pboFiles['wa_a3ue_fires.pbo'].sha256 },
        'wa_a3ue_integration.pbo': { sha256: pboFiles['wa_a3ue_integration.pbo'].sha256 }
      }
    }
  };
  fs.writeFileSync(reportPath, JSON.stringify(reportData, null, 2), 'utf8');

  // Integration manifest
  const manifestData = {
    manifestVersion: 1,
    project: 'War Architect fixture test',
    target: {
      workshopId: '3020755032'
    },
    candidateBuild: {
      date: '2026-10-29',
      tool: 'HEMTT 1.23.1',
      buildOutput: `dist/${candidateName}`,
      pboCount: 4,
      files: pboFiles,
      sourceComparisonReport: reportRel
    }
  };
  const manifestPath = path.join(fixtureRepo, 'a3ue-extender', 'integration-manifest.json');
  fs.writeFileSync(manifestPath, JSON.stringify(manifestData, null, 2), 'utf8');

  // Non-existent profile and session directories under OS temp
  const profileRoot = path.join(root, 'profiles');
  const sessionDirectory = path.join(root, 'session');

  return {
    root,
    fixtureRepo,
    clientExe,
    serverExe,
    workshopDir,
    candidateDir,
    reportPath,
    manifestPath,
    pboFiles,
    profileRoot,
    sessionDirectory,
    port: 23402,
    missionTemplate: 'Antistasi_Altis.Altis'
  };
}

test('successfully builds deterministic session plan from fixture stub', t => {
  const fx = createStubFixture(t);
  const plan = buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [],
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    missionTemplate: fx.missionTemplate,
    port: fx.port
  });

  assert.equal(plan.launchRequested, false);
  assert.equal(plan.expectedProcessCount, 0);
  assert.equal(plan.missionTemplate, 'Antistasi_Altis.Altis');
  assert.equal(plan.port, 23402);
  assert.equal(plan.candidateModDirectory, fx.candidateDir);
  assert.equal(plan.candidateManifest, fx.reportPath);
  assert.equal(plan.argv.includes('-Launch'), false, 'Plan argv must never include -Launch switch');
  assert.ok(plan.argv.includes('-CandidateManifest'), 'Plan argv must include -CandidateManifest');

  const manifestIdx = plan.argv.indexOf('-CandidateManifest');
  assert.equal(plan.argv[manifestIdx + 1], fx.reportPath);

  assert.deepEqual(Object.keys(plan.candidatePboSha256).sort(), REQUIRED_PBOS.slice().sort());
  for (const name of REQUIRED_PBOS) {
    assert.equal(plan.candidatePboSha256[name], fx.pboFiles[name].sha256.toLowerCase());
  }
});

test('exact argv is accepted by tools/start-a3ue-isolated-mp-test.ps1 in dry-run mode', t => {
  const fx = createStubFixture(t);
  const plan = buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [],
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    missionTemplate: fx.missionTemplate,
    port: fx.port
  });

  // Verify running the script with the exact argv produces code 0 dry run
  const result = spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive',
    '-File', plan.scriptPath,
    ...plan.argv
  ], { encoding: 'utf8', windowsHide: true });

  assert.equal(result.status, 0, `PowerShell script failed: ${result.stderr || result.stdout}`);
  assert.match(result.stdout, /DRY RUN\. No Arma process was started\./);
  assert.match(result.stdout, /Candidate SHA-256:/);

  const sessionJsonPath = path.join(fx.sessionDirectory, 'session.json');
  assert.ok(fs.existsSync(sessionJsonPath), 'session.json must be written by the script');
  const sessionRecord = JSON.parse(fs.readFileSync(sessionJsonPath, 'utf8'));
  assert.equal(sessionRecord.launchRequested, false);
  assert.deepEqual(sessionRecord.spawnedProcesses, []);
  assert.equal(sessionRecord.candidateManifest, fx.reportPath);
});

test('handles non-empty dependencyModDirectories properly in argv', t => {
  const fx = createStubFixture(t);
  const dep1 = path.join(fx.root, 'mod_cba');
  fs.mkdirSync(dep1);

  const plan = buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [dep1],
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    missionTemplate: fx.missionTemplate,
    port: fx.port
  });

  assert.ok(plan.argv.includes('-DependencyModDirectories'));
  const depIdx = plan.argv.indexOf('-DependencyModDirectories');
  assert.equal(plan.argv[depIdx + 1], JSON.stringify([dep1]));

  const result = spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive',
    '-File', plan.scriptPath,
    ...plan.argv
  ], { encoding: 'utf8', windowsHide: true });

  assert.equal(result.status, 0, `Failed dry run with dependencies: ${result.stderr}`);
});

test('fails closed on missing, non-object, or invalid input', () => {
  assert.throws(() => buildAntistasiIsolatedSessionPlan(null), /must be a valid configuration object/);
  assert.throws(() => buildAntistasiIsolatedSessionPlan(undefined), /must be a valid configuration object/);
  assert.throws(() => buildAntistasiIsolatedSessionPlan('invalid'), /must be a valid configuration object/);
  assert.throws(() => buildAntistasiIsolatedSessionPlan([]), /must be a valid configuration object/);
});

test('fails closed on missing or invalid client/server executables', t => {
  const fx = createStubFixture(t);

  // Missing client exe
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: path.join(fx.root, 'nonexistent', 'arma3_x64.exe'),
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /client executable not found/);

  // Relative path
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: 'arma/arma3_x64.exe',
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /must be an explicit absolute path/);

  // Wrong client filename
  const wrongClient = path.join(path.dirname(fx.clientExe), 'arma3.exe');
  fs.writeFileSync(wrongClient, 'wrong');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: wrongClient,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /armaClientExe must be arma3_x64\.exe/);

  // Wrong server filename
  const wrongServer = path.join(path.dirname(fx.serverExe), 'server.exe');
  fs.writeFileSync(wrongServer, 'wrong');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: wrongServer,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /armaServerExe must be arma3server_x64\.exe/);

  // Client and server in different directories
  const otherArmaDir = path.join(fx.root, 'other_arma');
  fs.mkdirSync(otherArmaDir);
  const otherServer = path.join(otherArmaDir, 'arma3server_x64.exe');
  fs.writeFileSync(otherServer, 'server');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: otherServer,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /same installation root directory/);
});

test('fails closed on invalid workshopModDirectory and metadata', t => {
  const fx = createStubFixture(t);

  // Wrong workshop directory suffix
  const wrongSuffixDir = path.join(fx.root, 'steamapps', 'workshop', 'content', '107410', '999999');
  fs.mkdirSync(wrongSuffixDir, { recursive: true });
  fs.writeFileSync(path.join(wrongSuffixDir, 'meta.cpp'), 'publishedid = 3020755032;');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: wrongSuffixDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /workshopModDirectory must end with content\/107410\/3020755032/);

  // Missing meta.cpp
  const missingMetaDir = path.join(fx.root, 'steam2', 'content', '107410', '3020755032');
  fs.mkdirSync(missingMetaDir, { recursive: true });
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: missingMetaDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /meta\.cpp not found/);

  // meta.cpp with incorrect publishedid
  const wrongMetaDir = path.join(fx.root, 'steam3', 'content', '107410', '3020755032');
  fs.mkdirSync(wrongMetaDir, { recursive: true });
  fs.writeFileSync(path.join(wrongMetaDir, 'meta.cpp'), 'publishedid = 12345;');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: wrongMetaDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Workshop meta\.cpp did not verify publishedid 3020755032/);
});

test('fails closed on invalid missionTemplate or port', t => {
  const fx = createStubFixture(t);

  // Invalid missionTemplate
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    missionTemplate: 'invalid_template_no_extension',
    port: fx.port
  }), /Invalid missionTemplate/);

  // Missing port
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: null
  }), /port is required/);

  // Port out of range
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: 2301
  }), /Invalid port/);

  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: 65000
  }), /Invalid port/);
});

test('fails closed on invalid, existing, or overlapping output paths', t => {
  const fx = createStubFixture(t);

  // Pre-existing profileRoot
  fs.mkdirSync(fx.profileRoot);
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /profileRoot must not already exist/);
  fs.rmdirSync(fx.profileRoot);

  // Output path outside OS temp
  const nonTempDir = process.platform === 'win32' ? 'C:\\not_in_temp\\profiles' : '/not_in_temp/profiles';
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: nonTempDir,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /profileRoot must be located under OS temp directory/);

  // Overlapping profileRoot and sessionDirectory
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: path.join(fx.root, 'output_root'),
    sessionDirectory: path.join(fx.root, 'output_root', 'nested_session'),
    port: fx.port
  }), /profileRoot and sessionDirectory must be disjoint/);

  // profileRoot overlapping Arma root
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: path.join(path.dirname(fx.clientExe), 'profiles'),
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /profileRoot overlaps Arma installation directory|profileRoot must be located under OS temp/);

  // profileRoot overlapping the Steam library tree
  const steamOutput = path.join(fx.root, 'steamapps', 'profiles');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: steamOutput,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /profileRoot overlaps Steam Workshop directory/);
});

test('fails closed when candidate is not a direct child of dist', t => {
  const fx = createStubFixture(t);

  // Update manifest to point buildOutput outside dist
  const manifestData = JSON.parse(fs.readFileSync(fx.manifestPath, 'utf8'));
  manifestData.candidateBuild.buildOutput = 'addons/candidate-outside-dist';
  fs.writeFileSync(fx.manifestPath, JSON.stringify(manifestData, null, 2));

  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /candidateModDirectory must be a direct child of dist directory/);
});

test('fails closed when candidate report identity or report path differs from manifest', t => {
  const fx = createStubFixture(t);
  const reportData = JSON.parse(fs.readFileSync(fx.reportPath, 'utf8'));
  reportData.candidate = 'dist/a3ue-extender-candidate-another-build-r2';
  fs.writeFileSync(fx.reportPath, JSON.stringify(reportData, null, 2));
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Candidate report identity does not match/);

  const manifestData = JSON.parse(fs.readFileSync(fx.manifestPath, 'utf8'));
  manifestData.candidateBuild.sourceComparisonReport = '../../outside.json';
  fs.writeFileSync(fx.manifestPath, JSON.stringify(manifestData, null, 2));
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /must name a candidate report under a3ue-extender\/docs/);
});

test('fails closed on unverified candidate report or hash mismatch', t => {
  const fx = createStubFixture(t);

  // Unverified report
  const reportData = JSON.parse(fs.readFileSync(fx.reportPath, 'utf8'));
  reportData.verified = false;
  fs.writeFileSync(fx.reportPath, JSON.stringify(reportData, null, 2));

  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Candidate report must be verified/);

  // Restore verified report
  reportData.verified = true;
  fs.writeFileSync(fx.reportPath, JSON.stringify(reportData, null, 2));

  // Mutate one PBO on disk so hash differs
  const aiPbo = path.join(fx.candidateDir, 'addons', 'wa_a3ue_ai.pbo');
  fs.writeFileSync(aiPbo, 'tampered PBO content');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Actual SHA-256 for wa_a3ue_ai\.pbo does not match/);
});

test('fails closed on duplicate or candidate-overlapping dependency directories', t => {
  const fx = createStubFixture(t);
  const dep1 = path.join(fx.root, 'dep1');
  fs.mkdirSync(dep1);

  // Duplicate
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [dep1, dep1],
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Duplicate dependency mod directory/);

  // Overlapping candidate
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [fx.candidateDir],
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /Dependency directory overlaps candidate directory/);

  // Generated output cannot overlap a dependency addon either.
  const nestedProfile = path.join(dep1, 'profile-output');
  assert.throws(() => buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    dependencyModDirectories: [dep1],
    profileRoot: nestedProfile,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  }), /profileRoot overlaps a dependency mod directory/);
});

test('pure helper: calling buildAntistasiIsolatedSessionPlan performs no mutations or process spawns', t => {
  const fx = createStubFixture(t);

  const plan = buildAntistasiIsolatedSessionPlan({
    repoRoot: fx.fixtureRepo,
    armaClientExe: fx.clientExe,
    armaServerExe: fx.serverExe,
    workshopModDirectory: fx.workshopDir,
    profileRoot: fx.profileRoot,
    sessionDirectory: fx.sessionDirectory,
    port: fx.port
  });

  assert.ok(plan);
  // Pure function must not write session or profile directory
  assert.equal(fs.existsSync(fx.profileRoot), false);
  assert.equal(fs.existsSync(fx.sessionDirectory), false);
});

test('verifies live repository candidate build with temporary Arma/Steam/output stubs', t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-live-plan-test-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));

  const armaDir = path.join(root, 'arma');
  fs.mkdirSync(armaDir, { recursive: true });
  const clientExe = path.join(armaDir, 'arma3_x64.exe');
  const serverExe = path.join(armaDir, 'arma3server_x64.exe');
  fs.writeFileSync(clientExe, 'client');
  fs.writeFileSync(serverExe, 'server');

  const workshopDir = path.join(root, 'steamapps', 'workshop', 'content', '107410', '3020755032');
  fs.mkdirSync(workshopDir, { recursive: true });
  fs.writeFileSync(path.join(workshopDir, 'meta.cpp'), 'publishedid = 3020755032;');

  const profileRoot = path.join(root, 'profiles');
  const sessionDirectory = path.join(root, 'session');

  const plan = buildAntistasiIsolatedSessionPlan({
    armaClientExe: clientExe,
    armaServerExe: serverExe,
    workshopModDirectory: workshopDir,
    profileRoot,
    sessionDirectory,
    port: 23402
  });

  assert.equal(plan.launchRequested, false);
  assert.equal(plan.expectedProcessCount, 0);
  const integrationManifest = JSON.parse(fs.readFileSync(
    path.join(repoRoot, 'a3ue-extender', 'integration-manifest.json'),
    'utf8'
  ));
  assert.equal(
    plan.candidateModDirectory,
    path.resolve(repoRoot, integrationManifest.candidateBuild.buildOutput)
  );
  assert.ok(fs.existsSync(plan.candidateModDirectory));
  assert.ok(fs.existsSync(plan.candidateManifest));
  assert.equal(Object.keys(plan.candidatePboSha256).length, 4);

  // Also verify dry run with live candidate
  const result = spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive',
    '-File', plan.scriptPath,
    ...plan.argv
  ], { encoding: 'utf8', windowsHide: true });

  assert.equal(result.status, 0, `Live candidate dry run failed: ${result.stderr || result.stdout}`);
  assert.match(result.stdout, /DRY RUN\. No Arma process was started\./);
});
