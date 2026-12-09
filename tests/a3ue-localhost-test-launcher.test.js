'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const repo = path.resolve(__dirname, '..');
const scriptPath = path.join(repo, 'tools', 'start-a3ue-localhost-test.ps1');
const contractPath = path.join(repo, 'tools', 'a3ue-localhost-session-contract.ps1');
const launcher = fs.readFileSync(scriptPath, 'utf8');
const contract = fs.readFileSync(contractPath, 'utf8');
const pwsh = require('./pwsh-path').findPwsh();

function runContract(body) {
  const quote = value => `'${value.replace(/'/g, "''")}'`;
  const command = `. ${quote(contractPath)}\n${body}`;
  return spawnSync(pwsh, ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', command], {
    encoding: 'utf8',
    windowsHide: true,
  });
}

test('local-host launcher uses regular Arma client and never starts a dedicated or client-mode server', () => {
  assert.match(launcher, /Get-CimInstance Win32_Process[\s\S]*?Name -ieq 'arma3_x64\.exe'/);
  assert.match(launcher, /Start-Process -FilePath \(\[string\]\$steam\.ExecutablePath\)/);
  assert.match(launcher, /'-applaunch', '107410'/);
  assert.match(launcher, /"-profiles=\$profileRoot"/);
  assert.match(launcher, /"-name=\$profileName"/);
  assert.match(launcher, /"-mod=\$cba;\$isolatedInidbi;\$au;\$candidate"/);
  assert.doesNotMatch(launcher, /Start-Process[\s\S]{0,240}arma3server_x64\.exe/i);
  assert.doesNotMatch(launcher, /'\-client'|passwordAdmin|admins\[\]/i);
  assert.doesNotMatch(launcher, /Stop-Process|\btaskkill\b|Kill-Process/);
  assert.doesNotMatch(launcher, /function Get-ClientIdentity\(\[int\]\$Pid/);
  assert.match(launcher, /function Get-ClientIdentity\(\[int\]\$ProcessId/);
  assert.match(launcher, /\^a3ue-extender-candidate-\.\*-r\\d\+\$/);
  assert.match(launcher, /CandidateModDirectory must point to a named extender candidate build/);
  assert.match(launcher, /verify-a3ue-candidate\.js/);
});

test('session manifest contract is session-bound and contains no credentials', () => {
  assert.match(contract, /format = 'war-architect-a3ue-localhost-session-v1'/);
  assert.match(contract, /setupDbName = "WA_A3UE_setup_\$SessionId"/);
  assert.doesNotMatch(contract, /password|credential|adminPassword/i);
  const result = runContract(`
$hashes = [ordered]@{ 'wa_a3ue_ai.pbo'='${'a'.repeat(64)}'; 'wa_a3ue_air.pbo'='${'b'.repeat(64)}'; 'wa_a3ue_fires.pbo'='${'c'.repeat(64)}'; 'wa_a3ue_integration.pbo'='${'d'.repeat(64)}' }
$m = New-A3UELocalHostManifest ('1' * 32) 'C:\\Arma\\arma3_x64.exe' 'C:\\Temp\\profile' 'C:\\Repo\\dist\\candidate-r32' 'C:\\Repo\\candidate.json' $hashes ('e' * 64) 'C:\\Temp\\inidbi2\\db' @('-noSplash', '-mod=C:\\Mods')
$m | ConvertTo-Json -Depth 8 -Compress
`);
  assert.equal(result.status, 0, result.stderr);
  const manifest = JSON.parse(result.stdout.trim());
  assert.equal(manifest.status, 'prepared');
  assert.equal(manifest.mode, 'local-host');
  assert.equal(manifest.transport.setupDbName, `WA_A3UE_setup_${'1'.repeat(32)}`);
  assert.equal(manifest.transport.iniFolder, 'C:\\Temp\\inidbi2\\db');
  assert.equal(manifest.candidatePboSha256['wa_a3ue_ai.pbo'], 'a'.repeat(64));
  assert.equal(manifest.candidateManifestPath, 'C:\\Repo\\candidate.json');
  assert.equal(manifest.candidateManifestSha256, 'e'.repeat(64));
  assert.equal(manifest.missionClass, null);
  assert.equal(manifest.missionFile, null);
  assert.equal(manifest.startedAtUtc, null);
  assert.equal(manifest.clientPid, null);
  assert.deepEqual(manifest.clientArgs, ['-noSplash', '-mod=C:\\Mods']);
  assert.equal('passwordAdmin' in manifest, false);
});

test('mission evidence requires A3U mission identity and CBA PostInit completion', () => {
  const valid = `
Mission file: Antistasi_Altis
Mission world: Altis
[CBA] (xeh) INFO: MISSIONINIT: missionName=Antistasi_Altis, missionVersion=54, worldName=Altis, isMultiplayer=true
[CBA] (xeh) INFO: PostInit finished.
`;
  const timestampedArmaRpt = valid.replace('Mission file:', '12:20:55  Mission file:').replace('Mission world:', '12:20:55  Mission world:');
  const invalidMission = valid.replace('Antistasi_Altis', 'SomeOtherMission');
  const missingPostInit = valid.replace('[CBA] (xeh) INFO: PostInit finished.', 'PostInit started.');
  for (const [label, input, expected] of [
    ['A3U mission', valid, 'Antistasi_Altis.Altis'],
    ['timestamped Arma RPT mission identity', timestampedArmaRpt, 'Antistasi_Altis.Altis'],
    ['wrong mission', invalidMission, null],
    ['mission without completed PostInit', missingPostInit, null],
    ['main menu log', 'sessionID: 0123456789abcdef', null],
  ]) {
    const encoded = Buffer.from(input, 'utf8').toString('base64');
    const result = runContract(`
$rpt = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('${encoded}'))
$evidence = Get-A3UEMissionEvidence $rpt
if ($evidence) { "$($evidence.missionClass)|$($evidence.missionFile)|$($evidence.worldName)" } else { 'NO_MISSION_EVIDENCE' }
`);
    assert.equal(result.status, 0, `${label}: ${result.stderr}`);
    assert.equal(result.stdout.trim(), expected ? 'Antistasi_Altis|Antistasi_Altis.Altis|Altis' : 'NO_MISSION_EVIDENCE', label);
  }
});

test('launcher keeps the original Workshop INIDBI2 database out of the local-host profile', () => {
  assert.match(launcher, /if \(\$sourceItem\.Name -ieq 'db'\) \{ continue \}/);
  assert.match(launcher, /Get-TreeDigest \$inidbi -ExcludeDb/);
  assert.match(launcher, /Get-TreeDigest \$isolatedInidbi -ExcludeDb/);
  assert.equal((launcher.match(/@\(Compare-Object \$sourceTree/g) || []).length, 2, 'empty comparison results must be treated as empty arrays under StrictMode');
  assert.match(launcher, /Temporary INIDBI2 db folder must start empty/);
  assert.match(contract, /transport = \[ordered\]@\{[\s\S]*?iniFolder = \$IniFolder/);
  assert.match(launcher, /status = 'running'/);
  assert.match(contract, /Mission file:[\s\S]*?PostInit finished/);
});
