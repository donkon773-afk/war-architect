'use strict';

const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const REQUIRED_PBOS = Object.freeze([
  'wa_a3ue_ai.pbo',
  'wa_a3ue_air.pbo',
  'wa_a3ue_fires.pbo',
  'wa_a3ue_integration.pbo'
]);

const WORKSHOP_ID = '3020755032';
const APP_ID = '107410';
const SHA256_HEX = /^[a-f0-9]{64}$/i;
const MISSION_TEMPLATE_REGEX = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;

function fail(message) {
  throw new Error(message);
}

function assertAbsolutePath(value, label) {
  if (typeof value !== 'string' || !value.trim()) {
    fail(`${label} must be a non-empty string path.`);
  }
  if (/[";\r\n]/.test(value)) {
    fail(`${label} contains unsafe command-line characters.`);
  }
  if (!path.isAbsolute(value)) {
    fail(`${label} must be an explicit absolute path: ${value}`);
  }
  return path.resolve(value);
}

function pathsOverlap(left, right) {
  const l = path.resolve(left).replace(/[\\/]+$/, '').toLowerCase();
  const r = path.resolve(right).replace(/[\\/]+$/, '').toLowerCase();
  if (l === r) return true;
  if (l.startsWith(r + path.sep)) return true;
  if (r.startsWith(l + path.sep)) return true;
  return false;
}

function assertNoReparseAncestors(targetPath) {
  let cursor = path.dirname(path.resolve(targetPath));
  while (cursor) {
    if (fs.existsSync(cursor)) {
      try {
        const stat = fs.lstatSync(cursor);
        if (stat.isSymbolicLink()) {
          fail(`Output path has a reparse-point ancestor: ${cursor}`);
        }
      } catch (err) {
        if (err.message.includes('reparse-point ancestor')) throw err;
      }
    }
    const parent = path.dirname(cursor);
    if (!parent || parent === cursor) break;
    cursor = parent;
  }
}

function isUnderTemp(targetPath, tempDir = os.tmpdir()) {
  const resolvedTarget = path.resolve(targetPath);
  const resolvedTemp = path.resolve(tempDir);

  const bases = [resolvedTemp];
  try {
    const realTemp = fs.realpathSync(resolvedTemp);
    if (realTemp.toLowerCase() !== resolvedTemp.toLowerCase()) bases.push(realTemp);
  } catch {}

  const targets = [resolvedTarget];
  let parent = path.dirname(resolvedTarget);
  while (parent && parent !== path.dirname(parent)) {
    if (fs.existsSync(parent)) {
      try {
        const realParent = fs.realpathSync(parent);
        const relToParent = path.relative(parent, resolvedTarget);
        targets.push(path.resolve(realParent, relToParent));
      } catch {}
      break;
    }
    parent = path.dirname(parent);
  }

  for (const base of bases) {
    for (const target of targets) {
      const rel = path.relative(base, target);
      if (rel && !rel.startsWith('..') && !path.isAbsolute(rel)) {
        if (process.platform === 'win32') {
          const baseNorm = base.toLowerCase().replace(/[\\/]+$/, '') + path.sep;
          const targetNorm = target.toLowerCase();
          if (targetNorm.startsWith(baseNorm)) return true;
        } else {
          return true;
        }
      }
    }
  }
  return false;
}

function computeFileSha256(filePath) {
  const bytes = fs.readFileSync(filePath);
  return crypto.createHash('sha256').update(bytes).digest('hex').toLowerCase();
}

function buildAntistasiIsolatedSessionPlan(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    fail('Input must be a valid configuration object.');
  }

  // 1. Resolve repo root
  const repoRoot = input.repoRoot ? path.resolve(input.repoRoot) : path.resolve(__dirname, '..');
  if (!fs.existsSync(repoRoot) || !fs.statSync(repoRoot).isDirectory()) {
    fail(`Repository root does not exist: ${repoRoot}`);
  }

  // 2. Client & Server executables
  const clientExe = assertAbsolutePath(input.armaClientExe, 'armaClientExe');
  const serverExe = assertAbsolutePath(input.armaServerExe, 'armaServerExe');

  if (path.basename(clientExe).toLowerCase() !== 'arma3_x64.exe') {
    fail(`armaClientExe must be arma3_x64.exe; received: ${path.basename(clientExe)}`);
  }
  if (!fs.existsSync(clientExe) || !fs.statSync(clientExe).isFile()) {
    fail(`Arma client executable not found: ${clientExe}`);
  }

  if (path.basename(serverExe).toLowerCase() !== 'arma3server_x64.exe') {
    fail(`armaServerExe must be arma3server_x64.exe; received: ${path.basename(serverExe)}`);
  }
  if (!fs.existsSync(serverExe) || !fs.statSync(serverExe).isFile()) {
    fail(`Arma server executable not found: ${serverExe}`);
  }

  const armaRoot = path.dirname(clientExe);
  if (armaRoot.toLowerCase() !== path.dirname(serverExe).toLowerCase()) {
    fail('armaClientExe and armaServerExe must reside in the same installation root directory.');
  }

  // 3. Workshop mod directory & meta.cpp
  const workshopDir = assertAbsolutePath(input.workshopModDirectory, 'workshopModDirectory');
  if (!fs.existsSync(workshopDir) || !fs.statSync(workshopDir).isDirectory()) {
    fail(`Workshop mod directory not found: ${workshopDir}`);
  }

  const normWorkshop = workshopDir.replaceAll('\\', '/');
  if (!normWorkshop.endsWith(`content/${APP_ID}/${WORKSHOP_ID}`)) {
    fail(`workshopModDirectory must end with content/${APP_ID}/${WORKSHOP_ID}; received: ${workshopDir}`);
  }

  const metaCppPath = path.join(workshopDir, 'meta.cpp');
  if (!fs.existsSync(metaCppPath) || !fs.statSync(metaCppPath).isFile()) {
    fail(`Workshop meta.cpp not found at: ${metaCppPath}`);
  }
  const metaCppContent = fs.readFileSync(metaCppPath, 'utf8');
  if (!/^\s*publishedid\s*=\s*3020755032\s*;/m.test(metaCppContent)) {
    fail(`Workshop meta.cpp did not verify publishedid ${WORKSHOP_ID}.`);
  }

  // Keep every generated profile/session outside the complete Steam library
  // tree, not just the content/ directory containing this Workshop item.
  const steamTree = path.resolve(workshopDir, '..', '..', '..', '..');

  // 4. Derive candidateModDirectory and CandidateManifest from a3ue-extender/integration-manifest.json
  const integrationManifestPath = path.join(repoRoot, 'a3ue-extender', 'integration-manifest.json');

  if (!fs.existsSync(integrationManifestPath) || !fs.statSync(integrationManifestPath).isFile()) {
    fail(`Integration manifest not found: ${integrationManifestPath}`);
  }

  let integrationManifest;
  try {
    integrationManifest = JSON.parse(fs.readFileSync(integrationManifestPath, 'utf8'));
  } catch (err) {
    fail(`Failed to parse integration manifest: ${err.message}`);
  }

  const candidateBuild = integrationManifest?.candidateBuild;
  if (!candidateBuild || typeof candidateBuild !== 'object') {
    fail('Integration manifest is missing candidateBuild section.');
  }

  const buildOutput = candidateBuild.buildOutput;
  if (typeof buildOutput !== 'string' || !buildOutput.trim()) {
    fail('candidateBuild.buildOutput must be a non-empty string.');
  }

  const candidateModDirectory = path.resolve(repoRoot, buildOutput);
  const distDir = path.resolve(repoRoot, 'dist');
  if (path.dirname(candidateModDirectory).toLowerCase() !== distDir.toLowerCase()
      || !/^a3ue-extender-candidate-[A-Za-z0-9._-]+$/.test(path.basename(candidateModDirectory))) {
    fail(`candidateModDirectory must be a direct child of dist directory: ${distDir}; received: ${candidateModDirectory}`);
  }
  if (!fs.existsSync(candidateModDirectory) || !fs.statSync(candidateModDirectory).isDirectory()) {
    fail(`Candidate mod directory not found: ${candidateModDirectory}`);
  }

  // Derive CandidateManifest
  const reportRel = candidateBuild.sourceComparisonReport;
  if (typeof reportRel !== 'string' || !/^docs\/CANDIDATE-PREFLIGHT-[A-Za-z0-9._-]+\.json$/.test(reportRel)) {
    fail('candidateBuild.sourceComparisonReport must name a candidate report under a3ue-extender/docs.');
  }

  const docsDir = path.join(repoRoot, 'a3ue-extender', 'docs');
  const candidateManifest = path.resolve(path.dirname(integrationManifestPath), reportRel);
  if (path.dirname(candidateManifest).toLowerCase() !== docsDir.toLowerCase()) {
    fail('Candidate report must be a direct child of a3ue-extender/docs.');
  }
  if (!fs.existsSync(candidateManifest) || !fs.statSync(candidateManifest).isFile()) {
    fail(`Candidate report not found: ${candidateManifest}`);
  }

  let report;
  try {
    report = JSON.parse(fs.readFileSync(candidateManifest, 'utf8'));
  } catch (err) {
    fail(`Failed to parse candidate report: ${err.message}`);
  }

  if (report.verified !== true) {
    fail('Candidate report must be verified (verified: true).');
  }
  if (String(report.candidate || '').replaceAll('\\', '/') !== buildOutput.replaceAll('\\', '/')) {
    fail('Candidate report identity does not match candidateBuild.buildOutput.');
  }
  if (!report.candidateBuild?.files || typeof report.candidateBuild.files !== 'object') {
    fail('Candidate report is missing candidateBuild.files.');
  }

  // Compare all 4 actual PBO SHA-256 values against report and integration manifest
  const imFiles = candidateBuild.files;
  if (!imFiles || typeof imFiles !== 'object') {
    fail('Integration manifest candidateBuild.files is missing or invalid.');
  }
  const imKeys = Object.keys(imFiles).sort();
  const requiredKeys = REQUIRED_PBOS.slice().sort();
  if (JSON.stringify(imKeys) !== JSON.stringify(requiredKeys)) {
    fail(`Integration manifest candidateBuild must pin exactly the 4 required PBOs: ${requiredKeys.join(', ')}`);
  }

  const reportFiles = report.candidateBuild.files;
  const repKeys = Object.keys(reportFiles).sort();
  if (JSON.stringify(repKeys) !== JSON.stringify(requiredKeys)) {
    fail(`Candidate report must pin exactly the 4 required PBOs: ${requiredKeys.join(', ')}`);
  }

  const candidateAddonsDir = path.join(candidateModDirectory, 'addons');
  if (!fs.existsSync(candidateAddonsDir) || !fs.statSync(candidateAddonsDir).isDirectory()) {
    fail(`Candidate addons directory not found: ${candidateAddonsDir}`);
  }

  const candidatePboSha256 = {};
  for (const pboName of REQUIRED_PBOS) {
    const pboPath = path.join(candidateAddonsDir, pboName);
    if (!fs.existsSync(pboPath) || !fs.statSync(pboPath).isFile()) {
      fail(`Candidate is missing required PBO: ${pboName}`);
    }
    const actualHash = computeFileSha256(pboPath);
    const imHash = String(imFiles[pboName]?.sha256 || '').toLowerCase();
    const repHash = String(reportFiles[pboName]?.sha256 || '').toLowerCase();

    if (!SHA256_HEX.test(imHash)) {
      fail(`Integration manifest SHA-256 for ${pboName} is invalid.`);
    }
    if (!SHA256_HEX.test(repHash)) {
      fail(`Candidate report SHA-256 for ${pboName} is invalid.`);
    }

    if (actualHash !== imHash) {
      fail(`Actual SHA-256 for ${pboName} does not match integration manifest.`);
    }
    if (actualHash !== repHash) {
      fail(`Actual SHA-256 for ${pboName} does not match candidate report.`);
    }

    candidatePboSha256[pboName] = actualHash;
  }

  // 5. Dependency mod directories
  const rawDependencies = input.dependencyModDirectories ?? [];
  if (!Array.isArray(rawDependencies)) {
    fail('dependencyModDirectories must be an array of absolute paths.');
  }

  const seenDeps = new Set();
  const dependencyModDirectories = rawDependencies.map((dep, idx) => {
    const depPath = assertAbsolutePath(dep, `dependencyModDirectories[${idx}]`);
    if (!fs.existsSync(depPath) || !fs.statSync(depPath).isDirectory()) {
      fail(`Dependency mod directory not found: ${depPath}`);
    }
    if (pathsOverlap(depPath, candidateModDirectory)) {
      fail(`Dependency directory overlaps candidate directory: ${depPath}`);
    }
    const key = depPath.toLowerCase();
    if (seenDeps.has(key)) {
      fail(`Duplicate dependency mod directory: ${depPath}`);
    }
    seenDeps.add(key);
    return depPath;
  });

  // 6. Mission template & Port
  const missionTemplate = input.missionTemplate || 'Antistasi_Altis.Altis';
  if (typeof missionTemplate !== 'string' || !MISSION_TEMPLATE_REGEX.test(missionTemplate)) {
    fail(`Invalid missionTemplate: "${missionTemplate}". Must match missionName.terrainName pattern.`);
  }

  if (input.port === undefined || input.port === null || input.port === '') {
    fail('port is required.');
  }
  const port = Number(input.port);
  if (!Number.isInteger(port) || port < 2302 || port > 64996) {
    fail(`Invalid port: ${input.port}. Must be an integer between 2302 and 64996.`);
  }

  // 7. Output paths: profileRoot and sessionDirectory
  const profileRoot = assertAbsolutePath(input.profileRoot, 'profileRoot');
  const sessionDirectory = assertAbsolutePath(input.sessionDirectory, 'sessionDirectory');

  const tempDir = os.tmpdir();
  if (!isUnderTemp(profileRoot, tempDir)) {
    fail(`profileRoot must be located under OS temp directory: ${profileRoot}`);
  }
  if (!isUnderTemp(sessionDirectory, tempDir)) {
    fail(`sessionDirectory must be located under OS temp directory: ${sessionDirectory}`);
  }

  if (fs.existsSync(profileRoot)) {
    fail(`profileRoot must not already exist: ${profileRoot}`);
  }
  if (fs.existsSync(sessionDirectory)) {
    fail(`sessionDirectory must not already exist: ${sessionDirectory}`);
  }

  assertNoReparseAncestors(profileRoot);
  assertNoReparseAncestors(sessionDirectory);

  // Disjointness check
  if (pathsOverlap(profileRoot, sessionDirectory)) {
    fail('profileRoot and sessionDirectory must be disjoint from each other.');
  }
  if (pathsOverlap(profileRoot, armaRoot)) {
    fail('profileRoot overlaps Arma installation directory.');
  }
  if (pathsOverlap(profileRoot, steamTree)) {
    fail('profileRoot overlaps Steam Workshop directory.');
  }
  if (pathsOverlap(profileRoot, candidateModDirectory)) {
    fail('profileRoot overlaps candidate mod directory.');
  }
  if (dependencyModDirectories.some(dependency => pathsOverlap(profileRoot, dependency))) {
    fail('profileRoot overlaps a dependency mod directory.');
  }

  if (pathsOverlap(sessionDirectory, armaRoot)) {
    fail('sessionDirectory overlaps Arma installation directory.');
  }
  if (pathsOverlap(sessionDirectory, steamTree)) {
    fail('sessionDirectory overlaps Steam Workshop directory.');
  }
  if (pathsOverlap(sessionDirectory, candidateModDirectory)) {
    fail('sessionDirectory overlaps candidate mod directory.');
  }
  if (dependencyModDirectories.some(dependency => pathsOverlap(sessionDirectory, dependency))) {
    fail('sessionDirectory overlaps a dependency mod directory.');
  }

  // 8. Construct argv for tools/start-a3ue-isolated-mp-test.ps1
  const scriptPath = path.resolve(repoRoot, 'tools', 'start-a3ue-isolated-mp-test.ps1');

  const argv = [
    '-ArmaClientExe', clientExe,
    '-ArmaServerExe', serverExe,
    '-WorkshopModDirectory', workshopDir,
    '-CandidateModDirectory', candidateModDirectory,
    ...(dependencyModDirectories.length > 0
      ? ['-DependencyModDirectories', JSON.stringify(dependencyModDirectories)]
      : []),
    '-ProfileRoot', profileRoot,
    '-SessionDirectory', sessionDirectory,
    '-CandidateManifest', candidateManifest,
    '-MissionTemplate', missionTemplate,
    '-Port', String(port)
  ];

  if (input.serverStartupTimeoutSeconds) {
    const sTimeout = Number(input.serverStartupTimeoutSeconds);
    if (Number.isInteger(sTimeout) && sTimeout >= 30 && sTimeout <= 300) {
      argv.push('-ServerStartupTimeoutSeconds', String(sTimeout));
    }
  }
  if (input.clientNetworkValidationWindowSeconds) {
    const cTimeout = Number(input.clientNetworkValidationWindowSeconds);
    if (Number.isInteger(cTimeout) && cTimeout >= 30 && cTimeout <= 300) {
      argv.push('-ClientNetworkValidationWindowSeconds', String(cTimeout));
    }
  }
  if (input.adminUid && /^[0-9]{17}$/.test(input.adminUid)) {
    argv.push('-AdminUid', input.adminUid);
  }
  if (input.windowed) {
    argv.push('-Windowed');
  }

  return {
    format: 'war-architect-antistasi-isolated-session-plan-v1',
    script: scriptPath,
    scriptPath,
    argv,
    launchRequested: false,
    expectedProcessCount: 0,
    armaClientExe: clientExe,
    armaServerExe: serverExe,
    workshopModDirectory: workshopDir,
    candidateModDirectory,
    candidateManifest,
    dependencyModDirectories,
    profileRoot,
    sessionDirectory,
    missionTemplate,
    port,
    candidatePboSha256
  };
}

buildAntistasiIsolatedSessionPlan.buildAntistasiIsolatedSessionPlan = buildAntistasiIsolatedSessionPlan;
module.exports = buildAntistasiIsolatedSessionPlan;
module.exports.buildAntistasiIsolatedSessionPlan = buildAntistasiIsolatedSessionPlan;
module.exports.REQUIRED_PBOS = REQUIRED_PBOS;
module.exports.WORKSHOP_ID = WORKSHOP_ID;
module.exports.APP_ID = APP_ID;
