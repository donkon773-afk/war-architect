'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { loadSessionManifest } = require('./antistasi-campaign-publisher');

const SESSION_ID = /^[a-f0-9]{32}$/;
const SESSION_FORMAT = 'war-architect-a3ue-localhost-session-v1';
const CONFIG_NAME = 'control-center-setup-config.json';

function fail(code, statusCode = 409) {
  const error = new Error(code);
  error.code = code;
  error.statusCode = statusCode;
  throw error;
}

function within(root, candidate) {
  const relative = path.relative(path.resolve(root), path.resolve(candidate));
  return relative === '' || (!relative.startsWith('..') && !path.isAbsolute(relative));
}

function rejectLinkedPath(value, code) {
  const absolute = path.resolve(value);
  let cursor = absolute;
  while (cursor) {
    if (fs.existsSync(cursor) && fs.lstatSync(cursor).isSymbolicLink()) fail(code);
    const parent = path.dirname(cursor);
    if (parent === cursor) break;
    cursor = parent;
  }
  return absolute;
}

function readJson(file, code) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')); }
  catch { fail(code); }
}

function sha256(file) {
  return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

function inspectSession(sessionRootValue, { projectRoot, expectedSessionId } = {}) {
  const sessionRoot = rejectLinkedPath(sessionRootValue, 'session_directory_reparse');
  const stat = fs.lstatSync(sessionRoot);
  if (!stat.isDirectory() || stat.isSymbolicLink()) fail('session_directory_invalid');
  const manifestPath = rejectLinkedPath(path.join(sessionRoot, 'session.json'), 'session_manifest_reparse');
  const manifestStat = fs.lstatSync(manifestPath);
  if (!manifestStat.isFile() || manifestStat.isSymbolicLink()) fail('session_manifest_not_regular_file');
  const raw = readJson(manifestPath, 'session_manifest_invalid_json');
  if (!raw || raw.format !== SESSION_FORMAT || raw.status !== 'running' || raw.mode !== 'local-host'
      || !SESSION_ID.test(raw.sessionId || '') || (expectedSessionId && raw.sessionId !== expectedSessionId)) {
    fail('session_not_publishable');
  }

  const normalizedProject = path.resolve(projectRoot);
  const candidateRoot = rejectLinkedPath(path.join(normalizedProject, 'dist'), 'candidate_root_reparse');
  const candidateDirectory = rejectLinkedPath(raw.candidateDirectory, 'candidate_directory_reparse');
  if (!within(candidateRoot, candidateDirectory) || candidateRoot === candidateDirectory) fail('candidate_outside_dist');
  const candidateReportPath = rejectLinkedPath(raw.candidateManifestPath, 'candidate_manifest_reparse');
  if (!within(normalizedProject, candidateReportPath)) fail('candidate_manifest_outside_project');
  if (sha256(candidateReportPath).toLowerCase() !== String(raw.candidateManifestSha256 || '').toLowerCase()) fail('candidate_manifest_hash_mismatch');
  const candidateReport = readJson(candidateReportPath, 'candidate_manifest_invalid_json');
  if (candidateReport.verified !== true) fail('candidate_not_verified');
  const reportHashes = candidateReport.candidateBuild?.files;
  if (!reportHashes || typeof reportHashes !== 'object' || Array.isArray(reportHashes)) fail('candidate_hash_map_missing');
  const reportNames = Object.keys(reportHashes).sort();
  const sessionNames = Object.keys(raw.candidatePboSha256 || {}).sort();
  if (reportNames.length !== 4 || sessionNames.length !== 4 || reportNames.join('|') !== sessionNames.join('|')) fail('candidate_hash_map_mismatch');
  for (const name of sessionNames) {
    const expected = reportHashes[name]?.sha256;
    if (typeof expected !== 'string' || expected.toLowerCase() !== String(raw.candidatePboSha256[name]).toLowerCase()) fail('candidate_hash_map_mismatch');
  }

  const iniFolder = rejectLinkedPath(raw.transport?.iniFolder || '', 'setup_ini_folder_reparse');
  if (!fs.statSync(iniFolder).isDirectory() || !within(sessionRoot, iniFolder)) fail('setup_ini_folder_invalid');
  const manifest = loadSessionManifest({ sessionManifestPath: manifestPath, iniFolder });
  if (manifest.candidateDirectory !== raw.candidateDirectory) fail('candidate_directory_changed');
  return { sessionRoot, manifestPath, manifest, candidateReportPath };
}

function ensureSetupConfig(binding) {
  const configPath = path.join(binding.sessionRoot, CONFIG_NAME);
  rejectLinkedPath(configPath, 'setup_config_reparse');
  const config = {
    enabled: true,
    iniFolder: binding.manifest.transport.iniFolder,
    sessionManifestPath: binding.manifestPath
  };
  const contents = `${JSON.stringify(config, null, 2)}\n`;
  try {
    const fd = fs.openSync(configPath, 'wx', 0o600);
    try { fs.writeFileSync(fd, contents, 'utf8'); fs.fsyncSync(fd); }
    finally { fs.closeSync(fd); }
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
    rejectLinkedPath(configPath, 'setup_config_reparse');
    const current = fs.readFileSync(configPath, 'utf8');
    if (current !== contents) fail('setup_config_conflict');
  }
  return configPath;
}

async function resolveActiveSession(sessionId, options = {}) {
  if (!SESSION_ID.test(sessionId || '')) fail('session_id_invalid', 400);
  const tempRoot = rejectLinkedPath(options.tempRoot || os.tmpdir(), 'temp_root_reparse');
  const projectRoot = path.resolve(options.projectRoot || path.resolve(__dirname, '..'));
  let entries;
  try { entries = fs.readdirSync(tempRoot, { withFileTypes: true }); }
  catch { fail('temp_root_unavailable'); }
  for (const entry of entries) {
    if (!entry.isDirectory() || entry.isSymbolicLink() || !/^WA_A3UE_/i.test(entry.name)) continue;
    const sessionRoot = path.join(tempRoot, entry.name);
    try {
      const binding = inspectSession(sessionRoot, { projectRoot, expectedSessionId: sessionId });
      if (await options.verifyRunningSession?.(binding.manifest) !== true) continue;
      if (options.createConfig === false) return binding;
      const configPath = ensureSetupConfig(binding);
      return { ...binding, configPath, env: { WA_A3UE_SETUP_CONFIG: configPath } };
    } catch (error) {
      if (error.code === 'session_not_publishable' || error.code === 'candidate_outside_dist') continue;
      if (error.code === 'session_manifest_invalid_json' || error.code === 'session_manifest_not_regular_file') continue;
      if (error.code === 'candidate_manifest_hash_mismatch' || error.code === 'candidate_not_verified') continue;
      if (error.code === 'candidate_hash_map_mismatch' || error.code === 'candidate_hash_map_missing') continue;
      if (error.code === 'session_id_invalid') throw error;
      // A matching session that fails a security check must not be skipped in favor of another path.
      if (String(error.message).includes(sessionId)) throw error;
    }
  }
  fail('active_session_not_found', 404);
}

async function listActiveSessions(options = {}) {
  const tempRoot = rejectLinkedPath(options.tempRoot || os.tmpdir(), 'temp_root_reparse');
  const projectRoot = path.resolve(options.projectRoot || path.resolve(__dirname, '..'));
  let entries;
  try { entries = fs.readdirSync(tempRoot, { withFileTypes: true }); }
  catch { return []; }
  const rows = [];
  for (const entry of entries) {
    if (!entry.isDirectory() || entry.isSymbolicLink() || !/^WA_A3UE_/i.test(entry.name)) continue;
    try {
      const binding = inspectSession(path.join(tempRoot, entry.name), { projectRoot });
      if (await options.verifyRunningSession?.(binding.manifest) !== true) continue;
      rows.push({
        sessionId: binding.manifest.sessionId,
        startedAtUtc: binding.manifest.startedAtUtc,
        worldName: binding.manifest.worldName,
        missionClass: binding.manifest.missionClass,
        candidate: path.basename(binding.manifest.candidateDirectory)
      });
    } catch { /* Invalid, stale, or unrelated temp folders are not publishable sessions. */ }
  }
  return rows.sort((a, b) => a.startedAtUtc.localeCompare(b.startedAtUtc));
}

module.exports = { CONFIG_NAME, inspectSession, listActiveSessions, resolveActiveSession };
