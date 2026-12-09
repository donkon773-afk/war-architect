"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const fires = path.join(root, "a3ue-extender", "addons", "fires");
const providerPath = path.join(fires, "functions", "fn_buildServerSnapshot.sqf");
const provider = fs.readFileSync(providerPath, "utf8");
const config = fs.readFileSync(path.join(fires, "config.cpp"), "utf8");
const planner = fs.readFileSync(path.join(fires, "functions", "fn_planFireTask.sqf"), "utf8");
const noFireValidator = fs.readFileSync(path.join(fires, "functions", "fn_validateNoFireZoneSnapshot.sqf"), "utf8");
const worldCatalog = JSON.parse(fs.readFileSync(path.join(root, "a3ue-extender", "addons", "maps", "catalog", "antistasi-ultimate-v12.0.3-worlds.json"), "utf8"));

function findPinnedA3uSource() {
  const candidates = [
    process.env.A3UE_A3U_SOURCE_ROOT,
    path.join(process.env.LOCALAPPDATA || "", "Temp", "AW_A3AU_v12.0.3", "A3A"),
    path.join(process.env.LOCALAPPDATA || "", "Temp", "wa-a3ue-source-compare-78ec325a7f1d4c839a6a5de7a23b1d78"),
  ].filter(Boolean);
  return candidates.find(candidate => fs.existsSync(path.join(candidate, "core", "functions", "init", "fn_initVarServer.sqf")));
}

test("read-only fire provider is registered and cannot emit planner-eligible data", () => {
  assert.match(config, /class\s+buildServerSnapshot\s*\{\s*\};/);
  assert.match(provider, /if\s*\(!isServer\)/);
  assert.match(provider, /if\s*\(isRemoteExecuted\)/);
  assert.match(provider, /A3UE_AI_dryRunOnly/);
  assert.match(provider, /A3UE_AI_tacticalContactSnapshots/);
  assert.match(provider, /receivedAtServerTime/);
  assert.match(provider, /_ageAtReceipt\s*\+\s*_elapsedSinceReceipt/);
  assert.match(provider, /_maxContactAge\s*=\s*15/);
  assert.match(provider, /\["positionFrame",\s*"UNKNOWN"\]/);
  assert.match(provider, /\["targetRecords",\s*\[\]\]/);
  assert.match(provider, /\["noFireZonesComplete",\s*false\]/);
  assert.match(provider, /\["dispatchEligible",\s*false\]/);
  assert.match(provider, /\["dispatchAuthorized",\s*false\]/);
  assert.match(provider, /\["providerStatus",\s*"PARTIAL_FAIL_CLOSED"\]/);
  assert.match(provider, /\["assets",\s*\[\]\]/);
  assert.match(provider, /\["friendlies",\s*\[\]\]/);
  assert.match(provider, /\["recentFireLogComplete",\s*false\]/);
  assert.match(planner, /WA_A3UE_Fires_fnc_validateFireTask/);
  assert.match(planner, /WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot/);
  assert.match(noFireValidator, /NO_FIRE_ZONE_SNAPSHOT_INCOMPLETE/);
  assert.doesNotMatch(provider, /WA_A3UE_Fires_fnc_planFireTask|A3A_fnc_(requestSupport|createSupport|getArtilleryRanges)|remoteExec|createVehicle|setVariable|spawn\b|\bsleep\b/);
});

test("provider A3U inputs match the pinned v12.0.3 source contracts", t => {
  assert.equal(worldCatalog.target.version, "12.0.3");
  assert.equal(worldCatalog.target.gitTag, "v12.0.3");
  assert.equal(worldCatalog.target.gitCommit, "ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90");
  const sourceRoot = findPinnedA3uSource();
  if (!sourceRoot) {
    t.skip("A3U v12.0.3 source checkout not present; source pin remains recorded in campaign catalog");
    return;
  }

  // These are the pinned A3U relative paths that define the read-only source
  // contract used by this provider. Use A3UE_A3U_SOURCE_ROOT to select a clean
  // local checkout; the temporary comparison checkout is only a fallback.
  const initVars = fs.readFileSync(path.join(sourceRoot, "core", "functions", "init", "fn_initVarServer.sqf"), "utf8");
  const supportRequest = fs.readFileSync(path.join(sourceRoot, "core", "functions", "Supports", "fn_requestSupport.sqf"), "utf8");
  assert.match(initVars, /A3A_resourcesDefenceOcc\s*=/);
  assert.match(initVars, /A3A_resourcesDefenceInv\s*=/);
  assert.match(supportRequest, /A3A_supportCallInProgress\s*=\s*true/);
  assert.match(provider, /A3A_resourcesDefenceOcc/);
  assert.match(provider, /A3A_resourcesDefenceInv/);
  assert.match(provider, /A3A_supportCallInProgress/);
});
