'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const root = path.resolve('a3ue-extender');
const setupRoot = path.join(root, 'addons/integration/functions/Setup');
const read = file => fs.readFileSync(path.join(setupRoot, file), 'utf8');
const config = fs.readFileSync(path.join(root, 'addons/integration/config.cpp'), 'utf8');
const adapter = require(path.join(root, 'setup-campaign-package-adapter.js'));
const SESSION_ID = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const sessionManifest = () => ({
  sessionId: SESSION_ID,
  worldName: 'Altis',
  missionClass: 'Antistasi_Altis',
  transport: { setupDbName: `WA_A3UE_setup_${SESSION_ID}` }
});
const packageOptions = extra => ({
  packageId: '33333333-3333-4333-8333-333333333333',
  issuedUtc: [2026, 10, 29, 11, 0, 0],
  expiresUtc: [2026, 10, 29, 11, 5, 0],
  sessionManifest: sessionManifest(),
  ...extra
});

function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  return value;
}

function sourcePackage() {
  const pkg = {
    format: 'war-architect-antistasi-campaign-package-v1',
    status: 'validated-unapplied',
    target: { workshopId: '3020755032', version: '12.0.3', sourceCommit: 'ac1d1a2', worldId: 'Altis', missionClass: 'Antistasi_Altis' },
    catalogPins: { campaign: { sha256: 'a'.repeat(64) }, worlds: { sha256: 'b'.repeat(64) } },
    drafts: { campaign: { id: '11111111-1111-4111-8111-111111111111', revision: 3 }, worldSelection: { id: '22222222-2222-4222-8222-222222222222', revision: 2 } },
    a3aSaveDataFields: {
      startType: 'new', factions: ['Occ_A', 'Inv_A', 'Reb_A', 'Civ_A', 'Riv_A'], addonVics: [], DLC: [],
      params: [['gameMode', 1], ['areRivalsEnabled', 1]]
    },
    fieldEvidence: { factionOrder: ['Occ', 'Inv', 'Reb', 'Civ', 'Riv'] }
  };
  pkg.packageSha256 = crypto.createHash('sha256').update(JSON.stringify(stable(pkg))).digest('hex');
  return pkg;
}

test('campaign package adapter verifies source hash and creates bounded INIDBI2 envelope', () => {
  const result = adapter.adaptCampaignPackage(sourcePackage(), packageOptions());
  assert.equal(result.database, `WA_A3UE_setup_${SESSION_ID}`);
  assert.equal(result.section, 'in');
  assert.equal(result.key, '33333333-3333-4333-8333-333333333333');
  assert.ok(Buffer.byteLength(result.wire, 'utf8') <= 8192);
  assert.match(result.wire, /^\["WA_A3UE_CAMPAIGN_SETUP_V1"/);
  assert.match(result.wire, /"Altis","Antistasi_Altis"/);
  assert.match(result.wire, /"Occ_A","Inv_A","Reb_A","Civ_A","Riv_A"/);
  assert.match(result.wire, /"gameMode",1/);
});

test('campaign package adapter rejects stale hash, reused-invalid TTL and mutable unsupported save fields', () => {
  const base = sourcePackage();
  assert.throws(() => adapter.adaptCampaignPackage({ ...base, packageSha256: 'f'.repeat(64) }, packageOptions()), /canonical package content/);
  assert.throws(() => adapter.adaptCampaignPackage(base, packageOptions({ expiresUtc: [2026, 10, 29, 11, 10, 1] })), /ten minutes/);
  const withAddon = { ...base, a3aSaveDataFields: { ...base.a3aSaveDataFields, addonVics: ['SomeAddon'] } };
  withAddon.packageSha256 = crypto.createHash('sha256').update(JSON.stringify(stable(withAddon))).digest('hex');
  assert.throws(() => adapter.adaptCampaignPackage(withAddon, packageOptions()), /empty addon\/DLC/);
});

test('campaign package adapter requires the exact selected session transport binding', () => {
  const pkg = sourcePackage();
  assert.throws(() => adapter.adaptCampaignPackage(pkg, packageOptions({
    sessionManifest: { ...sessionManifest(), transport: { setupDbName: 'WA_A3UE_setup_shared' } }
  })), /setupDbName/);
  assert.throws(() => adapter.adaptCampaignPackage(pkg, packageOptions({
    sessionManifest: { ...sessionManifest(), sessionId: 'not-a-session-id' }
  })), /32 hexadecimal/);
  assert.throws(() => adapter.adaptCampaignPackage(pkg, packageOptions({
    sessionManifest: { ...sessionManifest(), worldName: 'Tanoa' }
  })), /does not match/);
});

test('importer is opt-in, uses A3U native controls and preserves the native Start/Confirm path', () => {
  const init = read('fn_setupImporterInit.sqf');
  const attach = read('fn_setupImporterAttachButton.sqf');
  const request = read('fn_setupImporterRequest.sqf');
  const server = read('fn_setupImporterRequestServer.sqf');
  const deliver = read('fn_setupImporterDeliver.sqf');
  const ack = read('fn_setupImporterAckServer.sqf');
  const validate = read('fn_setupValidateCampaignPackage.sqf');
  assert.match(config, /"A3A_gui"/);
  assert.match(init, /WA_A3UE_setupPackageImportEnabled[\s\S]*?false[\s\S]*?CBA_fnc_addSetting/);
  assert.match(attach, /WA_A3UE_setupPackageImportEnabled/);
  assert.match(request, /WA_A3UE_setupPackageImportEnabled/);
  assert.match(server, /remoteExecutedOwner/);
  assert.match(server, /owner _setupPlayer == _sender/);
  assert.match(server, /admin owner _setupPlayer == 2/);
  assert.match(server, /consumedPackageIds/);
  assert.ok(server.indexOf('consumedPackageIds') < server.indexOf('deleteKey', server.indexOf('consumedPackageIds')));
  assert.match(deliver, /remoteExecutedOwner != 2/);
  assert.match(deliver, /_expectedTarget isEqualTo player/);
  assert.match(deliver, /owner _expectedTarget == clientOwner/);
  assert.match(deliver, /diag_tickTime \+ 10/);
  assert.match(deliver, /lbData/);
  assert.match(deliver, /lbValue/);
  assert.match(deliver, /A3A_fnc_setupLoadgameTab/);
  assert.match(deliver, /A3A_fnc_setupDialog/);
  assert.match(deliver, /cbChecked _newGame[\s\S]*?cbChecked _copyGame[\s\S]*?cbChecked _oldParams[\s\S]*?NEW_GAME_SELECTION_NOT_RETAINED[\s\S]*?_start ctrlEnable true[\s\S]*?\["APPLIED", "OK"/);
  assert.match(deliver, /A3A_fnc_startGame/); // the comment explicitly states the native endpoint is retained
  assert.doesNotMatch(deliver, /remoteExec(Call)?\s*\[\s*"A3A_fnc_startGame"/);
  assert.match(ack, /remoteExecutedOwner/);
  assert.match(ack, /WA_A3UE_SETUP_ACK_V1/);
  assert.match(ack, /APPLY_REJECTED" && \{_reason == "IMPORT_DISABLED"\}/);
  assert.match(ack, /"IMPORT_DISABLED", "NEW_GAME_SELECTION_NOT_RETAINED"/);
  assert.match(deliver, /_setupTouched[\s\S]*?\["update"\] call A3A_fnc_setupLoadgameTab/);
  assert.match(deliver, /новые поля|Некоторые поля могли измениться/);
  assert.match(deliver, /if \(_setupTouched\) then \{[\s\S]*?hint "Импорт не завершён[\s\S]*?Проверьте настройки кампании перед запуском/);
  assert.match(deliver, /_button ctrlSetText "Проверьте поля"/);
  assert.match(deliver, /NEW_GAME_SELECTION_NOT_RETAINED[\s\S]*?_finalFactionError[\s\S]*?_finalPairs[\s\S]*?_finalParamError[\s\S]*?_start ctrlEnable true/);
  assert.match(deliver, /\["newGameCheck"\][\s\S]*?_start ctrlEnable false/);
  assert.match(server, /setupGetTransportDbName/);
  assert.match(server, /\["in", _packageKey\]/);
  assert.match(server, /\["state", "consumedPackageIds"\]/);
  assert.match(ack, /setupGetTransportDbName/);
  assert.match(ack, /\["out", _packageId/);
  assert.match(validate, /PACKAGE_EXPIRED_OR_CLOCK_INVALID/);
  assert.match(validate, /PARAMETER_VALUE_NOT_ALLOWED/);
  assert.match(validate, /TARGET_MISSION_MISMATCH/);
  assert.doesNotMatch(server + deliver + validate, /\bcompile\b/);
});
