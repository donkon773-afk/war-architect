"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const catalog = require("../a3ue-extender/addons/maps/catalog/antistasi-ultimate-v12.0.3-worlds.json");
const scan = require("../a3ue-extender/addons/maps/catalog/local-pbo-scan-2026-10-28.json");

test("A3U v12.0.3 catalog records all 67 source-registered mission worlds as scan evidence only", () => {
  assert.equal(catalog.schemaVersion, 1);
  assert.equal(catalog.evidenceMode, "scan-evidence-only");
  assert.equal(catalog.target.version, "12.0.3");
  assert.equal(catalog.target.gitCommit, "ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90");
  assert.equal(catalog.provenance.registeredWorldCount, 67);
  assert.equal(catalog.provenance.registeredWorldMissionFilesFound, 67);
  assert.equal(catalog.worlds.length, 67);
  assert.equal(catalog.provenance.localPboPatchScan.scanId, scan.scanId);
  assert.match(catalog.provenance.localPboPatchScan.reportSha256, /^[A-F0-9]{64}$/);
  const scanBytes = fs.readFileSync(path.join(__dirname, "../a3ue-extender/addons/maps/catalog/local-pbo-scan-2026-10-28.json"));
  assert.equal(crypto.createHash("sha256").update(scanBytes).digest("hex").toUpperCase(), catalog.provenance.localPboPatchScan.reportSha256);
  assert.equal(scan.coverage.configuredModFolderCount, 161);
  assert.equal(scan.coverage.scannedPboPaths.length, scan.coverage.scannedPboCount);
  assert.equal(scan.coverage.uniqueCfgPatchesClassCount, 5519);
  assert.equal(scan.summary.registeredWorldCount, 67);
  assert.equal(scan.summary.worldsWithMissingFromLocalPboScan, 21);
  assert.equal(scan.summary.uniqueMissingMissionPatchIdCount, 69);
  assert.match(scan.coverage.scopeDescription, /not the active client\/server\/HC launch modline/);
  assert.ok(scan.coverage.scanErrors.length === 0);
  assert.equal(new Set(catalog.worlds.map(world => world.worldId.toLowerCase())).size, 67);
  assert.equal(new Set(catalog.worlds.map(world => world.missionClass.toLowerCase())).size, 67);

  for (const world of catalog.worlds) {
    assert.equal(world.missionClass, `Antistasi_${world.worldId}`);
    assert.ok(world.title.length > 0);
    assert.match(world.provenance.installedMissionEntry, /mission\.sqm$/i);
    assert.match(world.provenance.installedMissionSha256, /^[A-F0-9]{64}$/);
    assert.equal(world.availability.evidence, "scan-evidence-only");
    assert.equal(world.availability.missionFilePresentInInstalledMapsPbo, true);
    assert.ok(["some-mission-patch-ids-absent-from-local-pbo-scan", "all-mission-patch-ids-found-in-local-pbo-scan"].includes(world.availability.installedPatchInventoryResolution));
    assert.equal(world.availability.patchScanEvidence.scanId, scan.scanId);
    assert.equal(world.availability.patchScanEvidence.scannedAtUtc, scan.scannedAtUtc);
    assert.equal(world.availability.status, "mission-file-present-in-scanned-maps-pbo");
    assert.ok(!/runnable|launchable|verified-available/i.test(world.availability.status));
    for (const key of ["addonConfigRequiredAddons", "missionAddons", "missionAddonsAuto", "missionAddonUnion"]) {
      assert.ok(Array.isArray(world.dependencies[key]), `${world.worldId}: ${key}`);
      assert.ok(world.dependencies[key].every(value => typeof value === "string"));
    }
    const scanRow = scan.worlds.find(row => row.worldId === world.worldId);
    assert.equal(world.dependencies.localPboScan.scanId, scan.scanId);
    assert.equal(world.dependencies.localPboScan.scannedAtUtc, scan.scannedAtUtc);
    assert.match(world.dependencies.localPboScan.coverage, /not active modline/);
    assert.ok(scanRow, `${world.worldId}: scan report row`);
    assert.equal(scanRow.missingCount, world.dependencies.localPboScan.missingFromLocalPboScan.length);
    assert.deepEqual(scanRow.missingFromLocalPboScan, world.dependencies.localPboScan.missingFromLocalPboScan);
    if (scanRow.missingCount > 0) assert.ok(scanRow.missingFromLocalPboScan.length > 0);
  }

  assert.match(catalog.provenance.installedMapsPbo.sha256, /^[A-F0-9]{64}$/);
  assert.equal(catalog.provenance.installedMissionParams.sourceByteIdentical, true);
  assert.ok(catalog.limitations.some(item => /CfgWorlds/.test(item) && /WRP/.test(item)));
  assert.ok(catalog.limitations.some(item => /modline/.test(item)));
  assert.ok(catalog.limitations.some(item => /not an Arma launchability claim/.test(item)));
  assert.ok(scan.limitations.some(item => /not the active launch modline/.test(item)));
  assert.ok(scan.limitations.some(item => /EBO/.test(item)));
  assert.ok(scan.limitations.some(item => /46\/67 worlds and 124 unique absent IDs/.test(item)));
});
