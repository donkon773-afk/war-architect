'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const CATALOG_PATH = path.join(__dirname, '..', 'a3ue-extender', 'addons', 'maps', 'catalog', 'antistasi-ultimate-v12.0.3-worlds.json');
const EXPECTED_COMMIT = 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90';
const HASH_RE = /^[a-f0-9]{64}$/i;

function sha256(data) { return crypto.createHash('sha256').update(data).digest('hex'); }
function bad(message) { throw Error(message); }
function string(value, field, max = 300) {
  if (typeof value !== 'string' || !value.trim() || value.length > max || /[\u0000-\u001f]/.test(value)) bad(`${field}: некорректное значение.`);
  return value;
}
function digest(value, field) {
  if (typeof value !== 'string' || !HASH_RE.test(value)) bad(`${field}: отсутствует SHA-256.`);
  return value.toLowerCase();
}
function stringArray(value, field, { allowEmpty = true } = {}) {
  if (!Array.isArray(value) || (!allowEmpty && value.length === 0) || value.length > 4096) bad(`${field}: ожидается список зависимостей.`);
  const seen = new Set();
  for (const entry of value) {
    if (typeof entry !== 'string' || !/^[A-Za-z0-9_]+$/.test(entry)) bad(`${field}: есть неподдерживаемый addon ID.`);
    if (seen.has(entry)) bad(`${field}: addon ID повторяется.`);
    seen.add(entry);
  }
  return value;
}
function validateWorld(world, index) {
  const prefix = `worlds[${index}]`;
  if (!world || typeof world !== 'object' || Array.isArray(world)) bad(`${prefix}: ожидается объект.`);
  const worldId = string(world.worldId, `${prefix}.worldId`, 80);
  const missionClass = string(world.missionClass, `${prefix}.missionClass`, 120);
  const title = string(world.title, `${prefix}.title`, 240);
  if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(worldId) || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(missionClass)) bad(`${prefix}: неподдерживаемый world ID или mission class.`);
  const d = world.dependencies;
  if (!d || typeof d !== 'object' || Array.isArray(d)) bad(`${prefix}: отсутствует блок dependencies.`);
  const requiredAddons = stringArray(d.addonConfigRequiredAddons, `${prefix}.dependencies.addonConfigRequiredAddons`, { allowEmpty: false });
  const missionAddons = stringArray(d.missionAddons, `${prefix}.dependencies.missionAddons`);
  const missionAddonsAuto = stringArray(d.missionAddonsAuto, `${prefix}.dependencies.missionAddonsAuto`);
  const missionAddonUnion = stringArray(d.missionAddonUnion, `${prefix}.dependencies.missionAddonUnion`);
  const pboScan = d.localPboScan;
  if (!pboScan || typeof pboScan !== 'object' || Array.isArray(pboScan)) bad(`${prefix}: отсутствует локальный addon PBO scan.`);
  const scanId = string(pboScan.scanId, `${prefix}.dependencies.localPboScan.scanId`, 100);
  if (!/^a3u-v12\.0\.3-local-installed-pbo-scan-\d{4}-\d{2}-\d{2}$/.test(scanId)) bad(`${prefix}: неизвестный local PBO scan ID.`);
  const scannedAtUtc = string(pboScan.scannedAtUtc, `${prefix}.dependencies.localPboScan.scannedAtUtc`, 40);
  if (Number.isNaN(Date.parse(scannedAtUtc)) || !scannedAtUtc.endsWith('Z')) bad(`${prefix}: некорректное время local PBO scan.`);
  const coverage = string(pboScan.coverage, `${prefix}.dependencies.localPboScan.coverage`, 500);
  if (!/installed-file scan, not active modline/i.test(coverage)) bad(`${prefix}: coverage нельзя трактовать как active modline.`);
  const missingPatchIds = stringArray(pboScan.missingFromLocalPboScan, `${prefix}.dependencies.localPboScan.missingFromLocalPboScan`);
  const presentPatchIds = stringArray(pboScan.scannedPatchIdsPresent, `${prefix}.dependencies.localPboScan.scannedPatchIdsPresent`);
  if ([...missingPatchIds, ...presentPatchIds].some(id => !missionAddonUnion.includes(id)) ||
      new Set([...missingPatchIds, ...presentPatchIds]).size !== missionAddonUnion.length ||
      missionAddonUnion.some(id => !missingPatchIds.includes(id) && !presentPatchIds.includes(id))) bad(`${prefix}: local PBO scan does not partition missionAddonUnion.`);
  if (!requiredAddons.includes('A3A_core')) bad(`${prefix}: отсутствует подтверждённая зависимость A3A_core.`);
  const expectedUnion = [...new Set([...missionAddons, ...missionAddonsAuto])].sort();
  if (JSON.stringify([...missionAddonUnion].sort()) !== JSON.stringify(expectedUnion)) bad(`${prefix}: missionAddonUnion не совпадает с missionAddons и missionAddonsAuto.`);
  const a = world.availability;
  if (!a || typeof a !== 'object' || a.evidence !== 'scan-evidence-only' || a.missionFilePresentInInstalledMapsPbo !== true || a.status !== 'mission-file-present-in-scanned-maps-pbo') bad(`${prefix}: нет подтверждённого scan-only наличия mission.sqm.`);
  const expectedResolution = missingPatchIds.length ? 'some-mission-patch-ids-absent-from-local-pbo-scan' : 'all-mission-patch-ids-found-in-local-pbo-scan';
  if (a.installedPatchInventoryResolution !== expectedResolution || !a.patchScanEvidence || a.patchScanEvidence.scanId !== pboScan.scanId || a.patchScanEvidence.scannedAtUtc !== pboScan.scannedAtUtc || a.patchScanEvidence.evidence !== 'installed-file-scan-only') bad(`${prefix}: availability не соответствует local PBO scan.`);
  const wp = world.provenance;
  if (!wp || typeof wp !== 'object' || !/(^|[\\/])mission\.sqm$/i.test(string(wp.installedMissionEntry, `${prefix}.provenance.installedMissionEntry`, 500))) bad(`${prefix}: отсутствует путь mission.sqm в проверенном PBO.`);
  const missionSha = digest(wp.installedMissionSha256, `${prefix}.provenance.installedMissionSha256`);
  if (!Number.isSafeInteger(wp.installedMissionBytes) || wp.installedMissionBytes <= 0) bad(`${prefix}: некорректный размер mission.sqm.`);
  string(wp.sourceRegistration, `${prefix}.provenance.sourceRegistration`, 300);
  return {
    missionClass, worldId, title,
    dependencies: { addonConfigRequiredAddons: requiredAddons, missionAddons, missionAddonsAuto, missionAddonUnion, localPboScan: { scanId, scannedAtUtc, coverage, missingFromLocalPboScan: missingPatchIds, scannedPatchIdsPresent: presentPatchIds } },
    availability: { status: a.status, evidence: a.evidence, missionFilePresentInInstalledMapsPbo: true, installedPatchInventoryResolution: a.installedPatchInventoryResolution, patchScanEvidence: a.patchScanEvidence },
    provenance: { sourceRegistration: wp.sourceRegistration, installedMissionEntry: wp.installedMissionEntry, installedMissionSha256: missionSha, installedMissionBytes: wp.installedMissionBytes }
  };
}

function validateCatalog(catalog, { catalogSha256, pinnedCatalogSha256, pinnedReportSha256, scanReport, actualReportSha256 } = {}) {
  if (!catalog || typeof catalog !== 'object' || Array.isArray(catalog)) bad('Каталог: ожидается JSON-объект.');
  const actualCatalogSha = digest(catalogSha256, 'Catalog SHA-256');
  if (digest(pinnedCatalogSha256, 'Pinned catalog SHA-256') !== actualCatalogSha) bad('Catalog SHA-256 does not match integration-manifest pin; selection blocked.');
  if (catalog.schemaVersion !== 1 || catalog.catalogId !== 'antistasi-ultimate-worlds' || catalog.evidenceMode !== 'scan-evidence-only') bad('Каталог имеет неподдерживаемую схему или режим доказательств.');
  const target = catalog.target;
  if (!target || target.mod !== 'Antistasi Ultimate' || target.workshopId !== '3020755032' || target.version !== '12.0.3' || target.gitTag !== 'v12.0.3' || target.gitCommit !== EXPECTED_COMMIT) bad('Catalog version/workshop/source mismatch; выбор карты заблокирован.');
  const p = catalog.provenance;
  if (!p || typeof p !== 'object') bad('Каталог не содержит provenance.');
  const sourceMapHash = digest(p.sourceMapConfig?.sha256, 'Source map config SHA-256');
  const sourceParamsHash = digest(p.sourceMissionParams?.sha256, 'Source Params.hpp SHA-256');
  const installedMapHash = digest(p.installedMapsPbo?.sha256, 'Installed maps.pbo SHA-256');
  const installedConfigHash = digest(p.installedConfig?.sha256, 'Installed config SHA-256');
  if (p.installedMissionParams?.sourceByteIdentical !== true || digest(p.installedMissionParams?.sha256, 'Installed Params.hpp SHA-256') !== sourceParamsHash) bad('Mission Params hash mismatch; выбор карты заблокирован.');
  if (!/^byte-identical-after-removing-packaging-only-/i.test(string(p.installedConfig?.normalizedComparison, 'Installed config comparison', 300))) bad('Installed config comparison is not source-compatible.');
  const patchScan = p.localPboPatchScan;
  const reportSha = digest(patchScan?.reportSha256, 'Local PBO scan report SHA-256');
  if (digest(pinnedReportSha256, 'Pinned local PBO report SHA-256') !== reportSha) bad('Local PBO scan report SHA-256 does not match integration-manifest pin.');
  if (actualReportSha256 && digest(actualReportSha256, 'Actual local PBO scan report SHA-256') !== reportSha) bad('Local PBO scan report hash mismatch; выбор заблокирован.');
  if (!patchScan || typeof patchScan !== 'object' || !/^a3u-v12\.0\.3-local-installed-pbo-scan-\d{4}-\d{2}-\d{2}$/.test(string(patchScan.scanId, 'Local PBO scan ID', 100)) || !Number.isSafeInteger(patchScan.scannedPboCount) || !Number.isSafeInteger(patchScan.decodedConfigBinCount) || !Number.isSafeInteger(patchScan.uniqueCfgPatchesClassCount) || !Number.isSafeInteger(patchScan.worldsWithMissingFromLocalPboScan) || !Number.isSafeInteger(patchScan.uniqueMissingMissionPatchIdCount) || !scanReport) bad('Local addon PBO scan is incomplete.');
  const scanAt = string(patchScan.scannedAtUtc, 'Local PBO scan timestamp', 40);
  if (Number.isNaN(Date.parse(scanAt)) || !scanAt.endsWith('Z')) bad('Local addon PBO scan timestamp is invalid.');
  const worlds = catalog.worlds;
  if (!Array.isArray(worlds) || worlds.length !== 67 || p.registeredWorldCount !== worlds.length || p.registeredWorldMissionFilesFound !== worlds.length || !Number.isInteger(p.missionEntriesInMapsPbo) || p.missionEntriesInMapsPbo < worlds.length) bad('Каталог неполон или содержит неподтверждённое число миров.');
  const seenWorlds = new Set(), seenClasses = new Set();
  const validatedWorlds = worlds.map(validateWorld);
  for (const world of validatedWorlds) {
    if (seenWorlds.has(world.worldId.toLowerCase()) || seenClasses.has(world.missionClass.toLowerCase())) bad('Каталог содержит повторяющиеся worldId или missionClass.');
    seenWorlds.add(world.worldId.toLowerCase()); seenClasses.add(world.missionClass.toLowerCase());
  }
  if (scanReport.schemaVersion !== 1 || scanReport.scanId !== patchScan.scanId || scanReport.scannedAtUtc !== scanAt || scanReport.target?.workshopId !== target.workshopId || scanReport.target?.version !== target.version || scanReport.target?.gitCommit !== target.gitCommit || scanReport.catalogIdentity?.catalogId !== catalog.catalogId || scanReport.catalogIdentity?.schemaVersion !== catalog.schemaVersion || scanReport.catalogIdentity?.sourceConfigSha256?.toLowerCase() !== sourceMapHash || scanReport.catalogIdentity?.installedMapsPboSha256?.toLowerCase() !== installedMapHash || scanReport.summary?.registeredWorldCount !== worlds.length || scanReport.worlds?.length !== worlds.length || scanReport.summary?.worldsWithMissingFromLocalPboScan !== patchScan.worldsWithMissingFromLocalPboScan || !Array.isArray(scanReport.summary?.uniqueMissingMissionPatchIds) || scanReport.summary.uniqueMissingMissionPatchIds.length !== patchScan.uniqueMissingMissionPatchIdCount || !Array.isArray(scanReport.coverage?.scanErrors) || scanReport.coverage.scanErrors.length !== 0) bad('Local addon PBO scan report does not match pinned catalog/version.');
  if (!Array.isArray(scanReport.worlds) || scanReport.worlds.some(row => !row || typeof row !== 'object' || typeof row.worldId !== 'string')) bad('Local addon PBO scan report has malformed world rows.');
  const scanRows = new Map(scanReport.worlds.map(row => [row.worldId, row]));
  if (scanRows.size !== worlds.length) bad('Local addon PBO scan report has duplicate world IDs.');
  for (const world of validatedWorlds) {
    const row = scanRows.get(world.worldId), local = world.dependencies.localPboScan;
    if (!row || local.scanId !== patchScan.scanId || local.scannedAtUtc !== scanAt || row.missingCount !== local.missingFromLocalPboScan.length ||
        JSON.stringify([...row.missingFromLocalPboScan].sort()) !== JSON.stringify([...local.missingFromLocalPboScan].sort()) ||
        JSON.stringify([...row.foundInLocalPboScan].sort()) !== JSON.stringify([...local.scannedPatchIdsPresent].sort())) bad(`Local scan evidence does not match ${world.worldId}.`);
  }
  if (validatedWorlds.filter(w => w.dependencies.localPboScan.missingFromLocalPboScan.length > 0).length !== patchScan.worldsWithMissingFromLocalPboScan) bad('Catalog missing-dependency summary does not match world rows.');
  if (!Array.isArray(catalog.limitations) || !catalog.limitations.some(x => /runtime CfgWorlds presence/i.test(x)) || !catalog.limitations.some(x => /absent IDs are scan findings only/i.test(x))) bad('Каталог не декларирует обязательные runtime/dependency ограничения.');
  const catalogRef = {
    catalogId: catalog.catalogId, schemaVersion: catalog.schemaVersion, catalogSha256: actualCatalogSha,
    workshopId: target.workshopId, sourceVersion: target.version, sourceCommit: target.gitCommit,
    sourceMapConfigSha256: sourceMapHash, sourceMissionParamsSha256: sourceParamsHash, installedMapsPboSha256: installedMapHash, localPboScanReportSha256: reportSha
  };
  return {
    ready: true, status: 'ready', catalogRef,
    provenance: {
      capturedAt: string(catalog.capturedAt, 'capturedAt', 40), evidenceMode: catalog.evidenceMode,
      target: { workshopId: target.workshopId, version: target.version, gitTag: target.gitTag, gitCommit: target.gitCommit },
      sourceMapConfigSha256: sourceMapHash, sourceMissionParamsSha256: sourceParamsHash,
      installedMapsPboSha256: installedMapHash, installedConfigSha256: installedConfigHash,
      installedParamsSourceByteIdentical: p.installedMissionParams.sourceByteIdentical,
      localPboPatchScan: { scanId: patchScan.scanId, scannedAtUtc: patchScan.scannedAtUtc, scannedPboCount: patchScan.scannedPboCount, decodedConfigBinCount: patchScan.decodedConfigBinCount, uniqueCfgPatchesClassCount: patchScan.uniqueCfgPatchesClassCount, worldsWithMissingFromLocalPboScan: patchScan.worldsWithMissingFromLocalPboScan, uniqueMissingMissionPatchIdCount: patchScan.uniqueMissingMissionPatchIdCount, reportSha256: reportSha },
      registeredWorldCount: p.registeredWorldCount, missionEntriesInMapsPbo: p.missionEntriesInMapsPbo,
      registeredWorldMissionFilesFound: p.registeredWorldMissionFilesFound
    },
    limitations: catalog.limitations.map(x => string(x, 'catalog limitation', 500)),
    worlds: validatedWorlds
  };
}

function loadManifestPin(manifestPath) {
  let manifest;
  try { manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8')); }
  catch (error) { return { ready: false, status: error.code === 'ENOENT' ? 'missing-catalog-pin' : 'invalid-catalog-pin', message: `Pinned catalog hash unavailable: ${error.message}` }; }
  const entry = manifest.modules?.find(item => item.id === 'maps')?.catalog;
  if (!entry || entry.path !== 'addons/maps/catalog/antistasi-ultimate-v12.0.3-worlds.json' || entry.schemaVersion !== 1 || entry.targetVersion !== '12.0.3' || !HASH_RE.test(entry.sha256 || '') || !HASH_RE.test(entry.scanReportSha256 || '') || entry.scanReportPath !== 'addons/maps/catalog/local-pbo-scan-2026-10-28.json' || entry.evidenceMode !== 'scan-evidence-only' || entry.runtimeCfgWorldsVerified !== false || entry.terrainWrpVerified !== false || entry.activeModlineVerified !== false || entry.launchabilityVerified !== false || entry.registeredWorldCount !== 67 || entry.worldsWithMissingFromLocalPboScan !== 21 || entry.uniqueMissingMissionPatchIds !== 69 || entry.historicalAggregateReproduced !== false || typeof entry.historicalAggregateNote !== 'string') return { ready: false, status: 'missing-catalog-pin', message: 'integration-manifest.json has no valid pinned catalog/report SHA or scan-only gate; world selection blocked.' };
  return { ready: true, catalogSha256: entry.sha256.toLowerCase(), reportSha256: entry.scanReportSha256.toLowerCase(), scanReportPath: entry.scanReportPath, worldsWithMissingFromLocalPboScan: entry.worldsWithMissingFromLocalPboScan, uniqueMissingMissionPatchIds: entry.uniqueMissingMissionPatchIds, historicalAggregateNote: entry.historicalAggregateNote };
}
async function loadCatalog({ catalogPath = CATALOG_PATH, manifestPath = path.join(__dirname, '..', 'a3ue-extender', 'integration-manifest.json') } = {}) {
  const pin = loadManifestPin(manifestPath);
  if (!pin.ready) return pin;
  let raw, stat;
  try { stat = fs.statSync(catalogPath); raw = fs.readFileSync(catalogPath, 'utf8'); }
  catch (error) { if (error.code === 'ENOENT') return { ready: false, status: 'missing-catalog', message: 'Pinned A3U catalog отсутствует; выбор карты заблокирован.' }; return { ready: false, status: 'catalog-read-error', message: `Не удалось прочитать catalog: ${error.message}` }; }
  const rawSha = sha256(raw);
  if (rawSha !== pin.catalogSha256) return { ready: false, status: 'catalog-hash-mismatch', message: 'Catalog SHA-256 does not match integration-manifest pin; world selection blocked.', catalogSha256: rawSha, pinnedSha256: pin.catalogSha256 };
  let catalog;
  try { catalog = JSON.parse(raw); }
  catch (error) { return { ready: false, status: 'catalog-invalid-json', message: `Catalog JSON некорректен: ${error.message}` }; }
  let scanReport, actualReportSha;
  try {
    const reportName = catalog?.provenance?.localPboPatchScan?.reportFile;
    if (typeof reportName !== 'string' || path.basename(reportName) !== reportName || !/^local-pbo-scan-\d{4}-\d{2}-\d{2}\.json$/.test(reportName)) bad('Local PBO scan report filename is not allowlisted.');
    if (path.basename(pin.scanReportPath || '') !== reportName) bad('Catalog report path does not match pinned integration-manifest report path.');
    const reportRaw = fs.readFileSync(path.join(path.dirname(catalogPath), reportName));
    actualReportSha = sha256(reportRaw);
    if (actualReportSha !== pin.reportSha256) return { ready: false, status: 'scan-report-hash-mismatch', message: 'Local PBO scan report SHA-256 does not match integration-manifest pin; world selection blocked.', reportSha256: actualReportSha, pinnedSha256: pin.reportSha256 };
    scanReport = JSON.parse(reportRaw.toString('utf8'));
  } catch (error) {
    return { ready: false, status: error.code === 'ENOENT' ? 'missing-scan-report' : 'invalid-scan-report', message: `Local addon scan report unavailable/invalid: ${error.message}. Выбор заблокирован.` };
  }
  try {
    const result = validateCatalog(catalog, { catalogSha256: rawSha, pinnedCatalogSha256: pin.catalogSha256, pinnedReportSha256: pin.reportSha256, scanReport, actualReportSha256: actualReportSha });
    if (result.provenance.localPboPatchScan.worldsWithMissingFromLocalPboScan !== pin.worldsWithMissingFromLocalPboScan || result.provenance.localPboPatchScan.uniqueMissingMissionPatchIdCount !== pin.uniqueMissingMissionPatchIds) return { ready: false, status: 'catalog-summary-pin-mismatch', message: 'Catalog scan summary differs from the integration-manifest pin; world selection blocked.', catalogSha256: rawSha };
    return { ...result, catalogFile: path.basename(catalogPath), catalogBytes: stat.size, historicalAggregateNote: pin.historicalAggregateNote, installedPboHashEvidenceMode: 'catalog-captured-provenance-not-rehashed-at-request-time' };
  } catch (error) {
    return { ready: false, status: 'catalog-source-mismatch', message: error.message, catalogSha256: rawSha };
  }
}

module.exports = { CATALOG_PATH, validateCatalog, loadCatalog, loadManifestPin };
