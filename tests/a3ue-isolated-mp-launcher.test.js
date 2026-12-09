'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const repo = path.resolve(__dirname, '..');
const script = path.join(repo, 'tools', 'start-a3ue-isolated-mp-test.ps1');
const networkValidationScript = path.join(repo, 'tools', 'a3ue-isolated-network-validation.ps1');
const launcher = fs.readFileSync(script, 'utf8');
const networkValidation = fs.readFileSync(networkValidationScript, 'utf8');
const pwsh = require('./pwsh-path').findPwsh();

function invokeValidation(extraArgs) {
  const placeholder = path.join(os.tmpdir(), 'wa-a3ue-validation-only');
  return spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive', '-File', script,
    '-ArmaClientExe', path.join(placeholder, 'arma3_x64.exe'),
    '-ArmaServerExe', path.join(placeholder, 'arma3server_x64.exe'),
    '-WorkshopModDirectory', path.join(placeholder, 'steamapps', 'workshop', 'content', '107410', '3020755032'),
    '-CandidateModDirectory', path.join(placeholder, 'candidate'),
    '-ProfileRoot', path.join(placeholder, 'profiles'),
    '-SessionDirectory', path.join(placeholder, 'session'),
    '-CandidateManifest', path.join(placeholder, 'manifest.json'),
    '-Port', '23450',
    ...extraArgs,
  ], { encoding: 'utf8', windowsHide: true });
}

function invokeNetworkValidation(scriptBody) {
  const quotedPath = networkValidationScript.replace(/'/g, "''");
  const command = `. '${quotedPath}'\n${scriptBody}`;
  return spawnSync(pwsh, ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', command], {
    encoding: 'utf8',
    windowsHide: true,
  });
}

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-a3ue-mp-launcher-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const arma = path.join(root, 'arma');
  fs.mkdirSync(arma, { recursive: true });
  const clientExe = path.join(arma, 'arma3_x64.exe');
  const serverExe = path.join(arma, 'arma3server_x64.exe');
  fs.writeFileSync(clientExe, 'launcher test only');
  fs.writeFileSync(serverExe, 'launcher test only');

  const workshop = path.join(root, 'steamapps', 'workshop', 'content', '107410', '3020755032');
  fs.mkdirSync(workshop, { recursive: true });
  fs.writeFileSync(path.join(workshop, 'meta.cpp'), 'publishedid = 3020755032;');

  const candidate = path.join(root, 'candidate');
  const addons = path.join(candidate, 'addons');
  fs.mkdirSync(addons, { recursive: true });
  const files = {};
  for (const name of ['wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo']) {
    const contents = `fake ${name}; dry-run fixture only`;
    fs.writeFileSync(path.join(addons, name), contents);
    files[name] = { sha256: crypto.createHash('sha256').update(contents).digest('hex') };
  }
  const manifest = path.join(root, 'candidate-manifest.json');
  fs.writeFileSync(manifest, JSON.stringify({ verified: true, candidateBuild: { files } }));
  return {
    clientExe, serverExe, workshop, candidate, manifest,
    profiles: path.join(root, 'profiles'),
    session: path.join(root, 'session'),
  };
}

function invokeFixture(fx, { adminUid = '', missionTemplate = 'Antistasi_Altis.Altis', clientNetworkValidationWindowSeconds = 120 } = {}) {
  return spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive', '-File', script,
    '-ArmaClientExe', fx.clientExe,
    '-ArmaServerExe', fx.serverExe,
    '-WorkshopModDirectory', fx.workshop,
    '-CandidateModDirectory', fx.candidate,
    '-ProfileRoot', fx.profiles,
    '-SessionDirectory', fx.session,
    '-CandidateManifest', fx.manifest,
    '-MissionTemplate', missionTemplate,
    '-Port', '45210',
    '-ClientNetworkValidationWindowSeconds', String(clientNetworkValidationWindowSeconds),
    ...(adminUid ? ['-AdminUid', adminUid] : []),
  ], { encoding: 'utf8', windowsHide: true });
}

test('MP launcher writes valid server.cfg strings and separates profile caches by process', () => {
  assert.match(launcher, /hostname = "War Architect isolated A3UE test";/);
  assert.doesNotMatch(launcher, /hostname\s*=\s*""War Architect/);
  assert.match(launcher, /headlessClients\[\]\s*=\s*\{ "127\.0\.0\.1" \};/);
  assert.match(launcher, /localClient\[\]\s*=\s*\{ "127\.0\.0\.1" \};/);
  assert.match(launcher, /template = "\$MissionTemplate";/);
  assert.doesNotMatch(launcher, /template = ""\$MissionTemplate/);
  assert.match(launcher, /persistent = 1;/);
  assert.match(launcher, /loopback = 1;/);
  assert.match(launcher, /\$serverArgs\s*=\s*@\('-ip=127\.0\.0\.1'/);
  assert.match(launcher, /\$serverLine\s*=\s*\(\$serverArgs\s*\|/);
  assert.match(launcher, /Start-Process\s+-FilePath\s+\$serverExe\s+-ArgumentList\s+\$serverLine/);
  assert.match(launcher, /kickDuplicate = 0;/);
  assert.match(launcher, /if\s*\(\$Launch\s+-and\s+\(Get-Process\s+-Name\s+arma3_x64,\s*arma3server_x64/);
  assert.match(launcher, /Get-A3UEIsolatedPortConflict\s+-Port\s+\$Port/);
  const serverStartupValidation = launcher.slice(launcher.indexOf('$serverStartupDeadline'), launcher.indexOf('$hcArgs'));
  assert.doesNotMatch(serverStartupValidation, /Write-A3UEEndpointValidationFailure[^\r\n]*\r?\n\s*if\s*\(\$networkStatus\.GameUdpFound\)/);
  assert.match(serverStartupValidation, /if\s*\(\$networkStatus\.NonLoopbackUdp\.Count\s*-gt\s*0[\s\S]*?Write-A3UEEndpointValidationFailure[\s\S]*?if\s*\(\$networkStatus\.GameUdpFound\)/);
  assert.match(serverStartupValidation, /if\s*\(-not\s*\$networkStatus\.Valid\)\s*\{\s*Write-A3UEEndpointValidationFailure/);
  assert.match(launcher, /\[ValidateRange\(2302,\s*64996\)\]\[int\]\$Port/);
  assert.match(launcher, /if\s*\(\$Launch\)\s*\{\s*\$portConflict\s*=\s*Get-A3UEIsolatedPortConflict\s+-Port\s+\$Port/);
  assert.match(networkValidation, /foreach\s*\(\$candidatePort\s+in\s+\$Port\.\.\(\$Port\s*\+\s*4\)\)/);
  assert.match(networkValidation, /Get-A3UEIsolatedPortOccupancy\s+-Port\s+\$candidatePort/);
  assert.match(networkValidation, /Get-NetTCPConnection\s+-LocalPort\s+\$Port\s+-State\s+Listen\s+-ErrorAction\s+Stop/);
  assert.match(networkValidation, /Get-NetTCPConnection\s+-ErrorAction\s+Stop/);
  assert.match(networkValidation, /ExternalTcpConnections/);
  assert.match(launcher, /Write-A3UEExternalTcpObservations/);
  assert.match(launcher, /Write-A3UEEndpointValidationFailure/);
  assert.match(networkValidation, /udpViolations/);
  assert.match(launcher, /Get-A3UEIsolatedServerPortDiagnostics\s+-Port\s+\$Port\s+-ProcessId\s+\$server\.Id/);
  assert.match(launcher, /\$hcArgs\s*=\s*@\('-client',\s*'-ip=127\.0\.0\.1'/);
  assert.match(launcher, /Get-A3UEIsolatedServerPortDiagnostics\s+-Port\s+\$Port\s+-ProcessId\s+\$server\.Id\s+-AdditionalProcessIds\s+@\(\$hc\.Id\)/);
  assert.match(launcher, /\$clientArgs\s*=\s*@\('-noLauncher',\s*'-noSplash',\s*'-skipIntro',\s*'-ip=127\.0\.0\.1',\s*'-connect=127\.0\.0\.1'/);
  assert.match(launcher, /Get-A3UEIsolatedServerPortDiagnostics\s+-Port\s+\$Port\s+-ProcessId\s+\$server\.Id\s+-AdditionalProcessIds\s+@\(\$hc\.Id,\s*\$client\.Id\)\s+-AllowedPlayerClientUdpProcessId\s+\$clientUdpAllowance/);
  assert.match(launcher, /Dedicated server, headless client, or player client exposed a non-loopback endpoint during startup validation/);
  assert.match(launcher, /\[ValidateRange\(30, 300\)\]\[int\]\$ClientNetworkValidationWindowSeconds\s*=\s*120/);
  assert.match(launcher, /clientNetworkValidationWindowSeconds\s*=\s*\$ClientNetworkValidationWindowSeconds/);
  assert.match(launcher, /\[switch\]\$AllowPlayerClientEphemeralUdp/);
  assert.match(launcher, /allowPlayerClientEphemeralUdp\s*=\s*\[bool\]\$AllowPlayerClientEphemeralUdp/);
  assert.match(launcher, /AllowedPlayerClientUdpProcessId\s+\$clientUdpAllowance/);
  assert.match(launcher, /Write-A3UEAllowedPlayerClientUdpObservations/);
  assert.match(launcher, /\$clientNetworkValidationDeadline\s*=\s*\[DateTime\]::UtcNow\.AddSeconds\(\$ClientNetworkValidationWindowSeconds\)/);
  assert.match(launcher, /do\s*\{[\s\S]*?\$testProcessIds\s*=\s*@\(\$server\.Id,\s*\$hc\.Id,\s*\$client\.Id\)[\s\S]*?\$liveTestProcesses\s*=\s*@\(\$testProcessIds\s*\|\s*Where-Object\s*\{\s*Get-Process\s+-Id\s+\$_[\s\S]*?Get-A3UEIsolatedServerPortDiagnostics\s+-Port\s+\$Port\s+-ProcessId\s+\$server\.Id\s+-AdditionalProcessIds\s+@\(\$hc\.Id,\s*\$client\.Id\)\s+-AllowedPlayerClientUdpProcessId\s+\$clientUdpAllowance[\s\S]*?Start-Sleep\s+-Seconds\s+2[\s\S]*?\}\s*while\s*\(\[DateTime\]::UtcNow\s+-lt\s+\$clientNetworkValidationDeadline\)/);
  assert.match(launcher, /while\s*\(-not\s*\$client\s*-and\s*\[DateTime\]::UtcNow\s*-lt\s*\$deadline\)/);
  assert.match(launcher, /serverAndHcStatus\s*=\s*Get-A3UEIsolatedServerPortDiagnostics[\s\S]*?waiting for the player client/);
  assert.match(launcher, /while\s*\(Get-Process\s+-Id\s+\$client\.Id[\s\S]*?during the monitored session[\s\S]*?Start-Sleep\s+-Seconds\s+2[\s\S]*?Player client exited; stopped the remaining recorded server and HC test processes/);
  assert.match(launcher, /CommandLine\s+-like\s+"\*WA_A3UE_P_\$sessionId\*/);
  assert.match(launcher, /Endpoint diagnostics:/);
  assert.match(launcher, /\[ValidateRange\(30, 300\)\]\[int\]\$ServerStartupTimeoutSeconds\s*=\s*180/);
  assert.match(launcher, /do\s*\{[\s\S]*?if\s*\(\$networkStatus\.NonLoopbackUdp\.Count\s*-gt\s*0[\s\S]*?if\s*\(\$networkStatus\.GameUdpFound\)\s*\{\s*break\s*\}[\s\S]*?Start-Sleep\s+-Seconds\s+2[\s\S]*?\}\s*while\s*\(\[DateTime\]::UtcNow\s+-lt\s+\$serverStartupDeadline\)/);
  assert.match(launcher, /\$serverProfiles\s*=\s*Join-Path\s+\$profiles\s+'server'/);
  assert.match(launcher, /\$hcProfiles\s*=\s*Join-Path\s+\$profiles\s+'headless-client'/);
  assert.match(launcher, /\$clientProfiles\s*=\s*Join-Path\s+\$profiles\s+'player-client'/);
  assert.match(launcher, /"-profiles=\$serverProfiles"/);
  assert.match(launcher, /"-profiles=\$hcProfiles"/);
  assert.match(launcher, /"-profiles=\$clientProfiles"/);
});

test('isolated port preflight treats only an empty local-port lookup as free', () => {
  const free = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
$result = Get-A3UEIsolatedPortOccupancy -Port 45210
if ($result.UdpInUse -or $result.TcpInUse) { exit 1 }
'FREE_PORT_ACCEPTED'
`);
  assert.equal(free.status, 0, free.stderr);
  assert.match(free.stdout, /FREE_PORT_ACCEPTED/);

  const occupied = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) @([pscustomobject]@{LocalPort=$LocalPort}) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; @() }
$result = Get-A3UEIsolatedPortOccupancy -Port 45210
if (-not $result.UdpInUse -or $result.TcpInUse) { exit 1 }
'UDP_OCCUPIED_DETECTED'
`);
  assert.equal(occupied.status, 0, occupied.stderr);
  assert.match(occupied.stdout, /UDP_OCCUPIED_DETECTED/);

  const unexpected = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) throw 'permission denied' }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; @() }
try { Get-A3UEIsolatedPortOccupancy -Port 45210; exit 1 } catch { if ($_.Exception.Message -notmatch 'permission denied') { exit 2 } }
'LOOKUP_FAILURE_PRESERVED'
`);
  assert.equal(unexpected.status, 0, unexpected.stderr);
  assert.match(unexpected.stdout, /LOOKUP_FAILURE_PRESERVED/);

  const unexpectedTcp = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; throw 'TCP permission denied' }
try { Get-A3UEIsolatedPortOccupancy -Port 45210; exit 1 } catch { if ($_.Exception.Message -notmatch 'TCP permission denied') { exit 2 } }
'TCP_LOOKUP_FAILURE_PRESERVED'
`);
  assert.equal(unexpectedTcp.status, 0, unexpectedTcp.stderr);
  assert.match(unexpectedTcp.stdout, /TCP_LOOKUP_FAILURE_PRESERVED/);
});

test('isolated port preflight checks exactly the five launch ports and reports UDP or TCP conflicts', () => {
  const available = invokeNetworkValidation(`
$script:queriedPorts = @()
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) $script:queriedPorts += [int]$LocalPort; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; $script:queriedPorts += [int]$LocalPort; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
$conflict = Get-A3UEIsolatedPortConflict -Port 45210
if ($null -ne $conflict) { exit 1 }
if (($script:queriedPorts -join ',') -ne '45210,45210,45211,45211,45212,45212,45213,45213,45214,45214') { exit 2 }
'EXACT_FIVE_PORTS_CHECKED'
`);
  assert.equal(available.status, 0, available.stderr);
  assert.match(available.stdout, /EXACT_FIVE_PORTS_CHECKED/);

  const udpConflict = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) if ($LocalPort -eq 45214) { return @([pscustomobject]@{LocalPort=$LocalPort}) }; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
$conflict = Get-A3UEIsolatedPortConflict -Port 45210
if ($conflict.Protocol -ne 'UDP' -or $conflict.Port -ne 45214) { exit 1 }
'UDP_RANGE_CONFLICT_FOUND'
`);
  assert.equal(udpConflict.status, 0, udpConflict.stderr);
  assert.match(udpConflict.stdout, /UDP_RANGE_CONFLICT_FOUND/);

  const tcpConflict = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; if ($LocalPort -eq 45211) { return @([pscustomobject]@{LocalPort=$LocalPort}) }; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
$conflict = Get-A3UEIsolatedPortConflict -Port 45210
if ($conflict.Protocol -ne 'TCP' -or $conflict.Port -ne 45211) { exit 1 }
'TCP_RANGE_CONFLICT_FOUND'
`);
  assert.equal(tcpConflict.status, 0, tcpConflict.stderr);
  assert.match(tcpConflict.stdout, /TCP_RANGE_CONFLICT_FOUND/);

  const laterTcpFailure = invokeNetworkValidation(`
function Get-NetUDPEndpoint { param($LocalPort,$ErrorAction) throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
function Get-NetTCPConnection { param($LocalPort,$State,$ErrorAction) if ($State -ne 'Listen') { throw 'wrong TCP state filter' }; if ($LocalPort -eq 45213) { throw 'TCP permission denied on later launch port' }; throw [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'), 'CmdletizationQuery_NotFound,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null) }
try { Get-A3UEIsolatedPortConflict -Port 45210; exit 1 } catch { if ($_.Exception.Message -notmatch 'TCP permission denied on later launch port') { exit 2 } }
'LATER_TCP_FAILURE_PRESERVED'
`);
  assert.equal(laterTcpFailure.status, 0, laterTcpFailure.stderr);
  assert.match(laterTcpFailure.stdout, /LATER_TCP_FAILURE_PRESERVED/);
});

test('MP launcher uses Steam for player authentication without a connection password', () => {
  assert.match(launcher, /password = "";/);
  assert.match(launcher, /Steam must be running so the player client can initialize SteamAPI/);
  assert.match(launcher, /\$steamLaunchArgs\s*=\s*@\('-applaunch',\s*'107410'\)\s*\+\s*\$clientArgs/);
  assert.match(launcher, /launchMethod='steam-applaunch'/);
});

test('MP launcher can run the isolated player windowed for interactive test setup', () => {
  assert.match(launcher, /\[switch\]\$Windowed/);
  assert.match(launcher, /if\s*\(\$Windowed\)\s*\{\s*\$clientArgs\s*\+=\s*'-window'\s*\}/);
});

test('MP launcher records its bounded client network window and rejects values outside the supported range', t => {
  const fx = fixture(t);
  const result = invokeFixture(fx, { clientNetworkValidationWindowSeconds: 135 });
  assert.equal(result.status, 0, result.stderr);
  const identity = JSON.parse(fs.readFileSync(path.join(fx.session, 'session.json'), 'utf8'));
  assert.equal(identity.clientNetworkValidationWindowSeconds, 135);

  for (const invalid of ['29', '301']) {
    const rejected = invokeValidation(['-ClientNetworkValidationWindowSeconds', invalid]);
    assert.notEqual(rejected.status, 0, rejected.stdout);
    assert.match(`${rejected.stdout}\n${rejected.stderr}`, /ClientNetworkValidationWindowSeconds/);
  }
});

test('MP launcher opt-in admin UID is scoped to the temporary config, not session identity', t => {
  assert.match(launcher, /\[string\]\$AdminUid\s*=\s*''/);
  assert.match(launcher, /\$AdminUid\s+-cnotmatch\s+'\\A\[0-9\]\{17\}\\z'/);
  assert.match(launcher, /admins\[\]\s*=\s*\{ `"\$AdminUid`" \};/);
  assert.match(launcher, /\$adminAllowlist\s*=\s*'admins\[\]\s*=\s*\{\};'/);
  assert.match(launcher, /passwordAdmin = "\$adminPassword";/);
  assert.doesNotMatch(launcher, /#login|serverCommand/i);
  assert.ok(launcher.includes("$MissionTemplate -cnotmatch '\\A[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\z'"));

  const uid = '76561198000000000';
  const fx = fixture(t);
  const result = invokeFixture(fx, { adminUid: uid });
  assert.equal(result.status, 0, result.stderr);
  const config = fs.readFileSync(path.join(fx.session, 'config', 'server.cfg'), 'utf8');
  const identity = fs.readFileSync(path.join(fx.session, 'session.json'), 'utf8');
  assert.match(config, new RegExp(`admins\\[\\] = \\{ "${uid}" \\};`));
  assert.doesNotMatch(identity, new RegExp(uid));
  assert.match(identity, /"launchRequested": false/);

  const noAdminFx = fixture(t);
  const noAdminResult = invokeFixture(noAdminFx);
  assert.equal(noAdminResult.status, 0, noAdminResult.stderr);
  assert.match(fs.readFileSync(path.join(noAdminFx.session, 'config', 'server.cfg'), 'utf8'), /admins\[\] = \{\};/);
});

test('MP launcher rejects newline-suffixed and non-ASCII Steam UID values before file checks', () => {
  const invalidUids = ['76561198000000000\n', '٧٦٥٦١١٩٨٠٠٠٠٠٠٠٠'];
  for (const uid of invalidUids) {
    const result = invokeValidation(['-AdminUid', uid]);
    assert.notEqual(result.status, 0, result.stdout);
    assert.match(`${result.stdout}\n${result.stderr}`, /AdminUid must be a 17-digit Steam UID/);
  }
});

test('MP launcher rejects newline-suffixed and config-injection mission templates', t => {
  for (const missionTemplate of ['Antistasi_Altis.Altis\n', 'Antistasi_Altis.Altis; execVM "x.sqf"', 'Антистази.Альтис']) {
    const fx = fixture(t);
    const result = invokeFixture(fx, { missionTemplate });
    assert.notEqual(result.status, 0, result.stdout);
    assert.match(`${result.stdout}\n${result.stderr}`, /MissionTemplate must be a simple missionName\.terrainName value/);
    assert.equal(fs.existsSync(fx.session), false);
  }
});

test('isolated network validator checks the server-owned UDP and TCP port range behaviorally', () => {
  const accepted = invokeNetworkValidation(`
$udp = @([pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 })
$tcp = @([pscustomobject]@{ LocalPort = 45212; LocalAddress = '::1'; OwningProcess = 2468 })
if (-not (Test-A3UEIsolatedServerPorts -Port 45210 -ProcessId 2468 -UdpEndpoints $udp -TcpListeners $tcp)) { exit 1 }
'ACCEPTED_LOOPBACK'
`);
  assert.equal(accepted.status, 0, accepted.stderr);
  assert.match(accepted.stdout, /ACCEPTED_LOOPBACK/);

  const rejectsWildcardQueryPort = invokeNetworkValidation(`
$udp = @(
  [pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 },
  [pscustomobject]@{ LocalPort = 45212; LocalAddress = '0.0.0.0'; OwningProcess = 2468 }
)
$tcp = @()
if (Test-A3UEIsolatedServerPorts -Port 45210 -ProcessId 2468 -UdpEndpoints $udp -TcpListeners $tcp) { exit 1 }
'REJECTED_WILDCARD'
`);
  assert.equal(rejectsWildcardQueryPort.status, 0, rejectsWildcardQueryPort.stderr);
  assert.match(rejectsWildcardQueryPort.stdout, /REJECTED_WILDCARD/);

  const rejectsRemoteTcpListener = invokeNetworkValidation(`
$udp = @([pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 })
$tcp = @([pscustomobject]@{ LocalPort = 45214; LocalAddress = '192.168.50.5'; OwningProcess = 2468 })
if (Test-A3UEIsolatedServerPorts -Port 45210 -ProcessId 2468 -UdpEndpoints $udp -TcpListeners $tcp) { exit 1 }
'REJECTED_REMOTE_TCP'
`);
  assert.equal(rejectsRemoteTcpListener.status, 0, rejectsRemoteTcpListener.stderr);
  assert.match(rejectsRemoteTcpListener.stdout, /REJECTED_REMOTE_TCP/);

  assert.match(networkValidation, /\$Port\.\.\(\$Port\s*\+\s*4\)/);
});

test('isolated network diagnostics identify the exact server-owned endpoint that failed loopback validation', () => {
  const result = invokeNetworkValidation(`
$udp = @(
  [pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 },
  [pscustomobject]@{ LocalPort = 45212; LocalAddress = '0.0.0.0'; OwningProcess = 2468 }
)
$tcp = @([pscustomobject]@{ LocalPort = 45214; LocalAddress = '192.168.1.20'; OwningProcess = 2468 })
$report = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -UdpEndpoints $udp -TcpListeners $tcp
if ($report.Valid -or -not $report.GameUdpFound) { exit 1 }
if ($report.NonLoopbackUdp[0].LocalAddress -ne '0.0.0.0' -or $report.NonLoopbackTcp[0].LocalPort -ne 45214) { exit 1 }
'DIAGNOSTICS_OK'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /DIAGNOSTICS_OK/);
});

test('isolated network diagnostics report outbound TCP egress separately from game transport isolation', () => {
  const result = invokeNetworkValidation(`
$udp = @([pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 })
$listeners = @([pscustomobject]@{ LocalPort = 45214; LocalAddress = '127.0.0.1'; OwningProcess = 2468 })
$connections = @(
  [pscustomobject]@{ OwningProcess = 2468; LocalAddress = '192.168.1.50'; LocalPort = 50123; RemoteAddress = '203.0.113.5'; RemotePort = 443; State = 'Established' },
  [pscustomobject]@{ OwningProcess = 2468; LocalAddress = '0.0.0.0'; LocalPort = 50124; RemoteAddress = '0.0.0.0'; RemotePort = 0; State = 'Bound' },
  [pscustomobject]@{ OwningProcess = 2468; LocalAddress = '127.0.0.1'; LocalPort = 50125; RemoteAddress = '127.0.0.1'; RemotePort = 80; State = 'Established' }
)
$report = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -UdpEndpoints $udp -TcpListeners $listeners -TcpConnections $connections
if (-not $report.Valid -or -not $report.ExternalTcpEgressObserved -or $report.ExternalTcpConnections.Count -ne 1) { exit 1 }
if ($report.ExternalTcpConnections[0].RemoteAddress -ne '203.0.113.5' -or $report.ExternalTcpConnections[0].State -ne 'Established') { exit 1 }
'EGRESS_RECORDED_SEPARATELY'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /EGRESS_RECORDED_SEPARATELY/);
});

test('isolated TCP watcher snapshots connections and records each external endpoint once', () => {
  const result = invokeNetworkValidation(`
$ErrorActionPreference = 'Stop'
$fixtureConnections = @(
  [pscustomobject]@{ OwningProcess = 2468; LocalAddress = '192.168.1.50'; LocalPort = 50123; RemoteAddress = '203.0.113.5'; RemotePort = 443; State = 'Established' },
  [pscustomobject]@{ OwningProcess = 2468; LocalAddress = '127.0.0.1'; LocalPort = 45212; RemoteAddress = '0.0.0.0'; RemotePort = 0; State = 'Listen' }
)
function Get-NetTCPConnection { param($ErrorAction) return $fixtureConnections }
$snapshot = Get-A3UETcpEndpointSnapshot
if ($snapshot.Connections.Count -ne 2 -or $snapshot.Listeners.Count -ne 1) { exit 1 }
$status = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -UdpEndpoints @([pscustomobject]@{ OwningProcess = 2468; LocalAddress = '127.0.0.1'; LocalPort = 45210 }) -TcpListeners $snapshot.Listeners -TcpConnections $snapshot.Connections
$path = Join-Path $env:TEMP ('wa-a3ue-network-' + [guid]::NewGuid().ToString('N') + '.jsonl')
$seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
try {
  Write-A3UEExternalTcpObservations -NetworkStatus $status -OutputPath $path -Seen $seen
  Write-A3UEExternalTcpObservations -NetworkStatus $status -OutputPath $path -Seen $seen
  $rows = [System.IO.File]::ReadAllLines($path, [System.Text.Encoding]::UTF8)
  if ($rows.Count -ne 1 -or ($rows[0] | ConvertFrom-Json).classification -ne 'external-tcp-egress-purpose-unverified') { exit 1 }
} finally { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force } }
'TCP_EGRESS_LOGGED_ONCE'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /TCP_EGRESS_LOGGED_ONCE/);
});

test('isolated network validator rejects HC wildcard binds outside the server port range while keeping server game port local', () => {
  const result = invokeNetworkValidation(`
$udp = @(
  [pscustomobject]@{ LocalPort = 45210; LocalAddress = '127.0.0.1'; OwningProcess = 2468 },
  [pscustomobject]@{ LocalPort = 45235; LocalAddress = '0.0.0.0'; OwningProcess = 3579 }
)
$tcp = @([pscustomobject]@{ LocalPort = 45214; LocalAddress = '127.0.0.1'; OwningProcess = 2468 })
$report = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -AdditionalProcessIds @(3579) -UdpEndpoints $udp -TcpListeners $tcp
if ($report.Valid -or $report.NonLoopbackUdp.Count -ne 1 -or $report.NonLoopbackUdp[0].LocalPort -ne 45235) { exit 1 }
'HC_WILDCARD_REJECTED'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /HC_WILDCARD_REJECTED/);
});

test('isolated network diagnostics allow only explicitly opted-in player-client IPv4 ephemeral UDP sockets', () => {
  const result = invokeNetworkValidation(`
$initial = @([pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 45210; OwningProcess = 2468 })
$tcp = @([pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 45211; OwningProcess = 2468 })
$firstScan = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -AdditionalProcessIds @(9753) -UdpEndpoints $initial -TcpListeners $tcp
$laterScan = $initial + @(
  [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = 61579; OwningProcess = 9753 },
  [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = 61580; OwningProcess = 3579 },
  [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = 45100; OwningProcess = 9753 },
  [pscustomobject]@{ LocalAddress = '::'; LocalPort = 61581; OwningProcess = 9753 }
)
$strictStatus = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -AdditionalProcessIds @(9753, 3579) -UdpEndpoints $laterScan -TcpListeners $tcp
$clientStatus = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -AdditionalProcessIds @(9753, 3579) -AllowedPlayerClientUdpProcessId 9753 -UdpEndpoints $laterScan -TcpListeners $tcp
if (-not $firstScan.Valid -or $strictStatus.Valid -or $strictStatus.NonLoopbackUdp.Count -ne 4) { exit 1 }
if ($clientStatus.Valid -or $clientStatus.AllowedPlayerClientUdp.Count -ne 1 -or $clientStatus.AllowedPlayerClientUdp[0].LocalPort -ne 61579) { exit 2 }
if ($clientStatus.NonLoopbackUdp.Count -ne 3 -or @($clientStatus.NonLoopbackUdp | Where-Object { $_.OwningProcess -eq 3579 }).Count -ne 1 -or @($clientStatus.NonLoopbackUdp | Where-Object { $_.LocalAddress -eq '::' }).Count -ne 1) { exit 3 }
'CLIENT_ALLOWANCE_SCOPED_TO_PID_ADDRESS_AND_DYNAMIC_PORT'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /CLIENT_ALLOWANCE_SCOPED_TO_PID_ADDRESS_AND_DYNAMIC_PORT/);
});

test('isolated network diagnostics reject multiple late wildcard and non-loopback endpoints on all test processes', () => {
  const result = invokeNetworkValidation(`
$udp = @([pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 45210; OwningProcess = 2468 })
$tcp = @([pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 45211; OwningProcess = 2468 })
foreach ($port in 61579..61603) {
  if ($port -ne 61594) { $udp += [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = $port; OwningProcess = 9753 } }
}
$udp += [pscustomobject]@{ LocalAddress = '::'; LocalPort = 61604; OwningProcess = 9753 }
$tcp += [pscustomobject]@{ LocalAddress = '192.168.50.20'; LocalPort = 61605; OwningProcess = 9753 }
$report = Get-A3UEIsolatedServerPortDiagnostics -Port 45210 -ProcessId 2468 -AdditionalProcessIds @(9753) -UdpEndpoints $udp -TcpListeners $tcp
if ($report.Valid -or $report.NonLoopbackUdp.Count -ne 25 -or $report.NonLoopbackTcp.Count -ne 1) { exit 1 }
'ALL_LATE_BINDS_REJECTED'
`);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /ALL_LATE_BINDS_REJECTED/);
});
