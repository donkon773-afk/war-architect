'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');

const repo = path.resolve(__dirname, '..');
const script = path.join(repo, 'tools', 'collect-a3ue-isolated-evidence.ps1');
const mpScript = path.join(repo, 'tools', 'collect-a3ue-isolated-mp-evidence.ps1');
const pwsh = require('./pwsh-path').findPwsh();

function sessionFixture(t, spawnedPid = 987654321) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-a3ue-evidence-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const session = path.join(root, 'session');
  const profileRoot = path.join(root, 'fresh profile root');
  fs.mkdirSync(session);
  fs.mkdirSync(profileRoot);
  const sessionId = crypto.randomUUID().replaceAll('-', '');
  const createdAt = new Date(Date.now() - 60_000).toISOString();
  const record = {
    format: 'war-architect-a3ue-isolated-client-session-v1',
    sessionId,
    mode: 'client-single-player-only',
    launchRequested: true,
    createdAt,
    sessionDirectory: session,
    profileRoot,
    profileName: `WA_A3UE_${sessionId}`,
    spawnedPid
  };
  fs.writeFileSync(path.join(session, 'session.json'), JSON.stringify(record));
  return { root, session, profileRoot, record };
}

function invoke(session) {
  return spawnSync(pwsh, ['-NoLogo', '-NoProfile', '-NonInteractive', '-File', script, '-SessionDirectory', session], {
    encoding: 'utf8',
    windowsHide: true
  });
}

function mpSessionFixture(t, livePid = 987654321) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-a3ue-mp-evidence-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const session = path.join(root, 'session');
  const profileRoot = path.join(root, 'fresh mp profile root');
  fs.mkdirSync(session);
  for (const role of ['server', 'headless-client', 'player-client']) fs.mkdirSync(path.join(profileRoot, role), { recursive: true });
  const sessionId = crypto.randomUUID().replaceAll('-', '');
  const createdAt = new Date(Date.now() - 60_000).toISOString();
  const digest = 'a'.repeat(64);
  const record = {
    format: 'war-architect-a3ue-isolated-mp-session-v1',
    sessionId,
    mode: 'dedicated-server-headless-client-player',
    launchRequested: true,
    createdAt,
    sessionDirectory: session,
    profileRoot,
    missionTemplate: 'Antistasi_Altis.Altis',
    port: 23402,
    candidatePboSha256: {
      'wa_a3ue_ai.pbo': digest,
      'wa_a3ue_air.pbo': digest,
      'wa_a3ue_fires.pbo': digest,
      'wa_a3ue_integration.pbo': digest
    },
    spawnedProcesses: [
      { role: 'server', pid: livePid, exe: 'H:\\Arma 3\\arma3server_x64.exe', startedAtUtc: createdAt },
      { role: 'headless-client', pid: 987654322, exe: 'H:\\Arma 3\\arma3server_x64.exe', startedAtUtc: createdAt },
      { role: 'player-client', pid: 987654323, exe: 'H:\\Arma 3\\arma3_x64.exe', startedAtUtc: createdAt }
    ]
  };
  fs.writeFileSync(path.join(session, 'session.json'), JSON.stringify(record));
  return { root, session, profileRoot, record };
}

function invokeMp(session) {
  return spawnSync(pwsh, ['-NoLogo', '-NoProfile', '-NonInteractive', '-File', mpScript, '-SessionDirectory', session], {
    encoding: 'utf8',
    windowsHide: true
  });
}

test('requires the exact recorded process PID to be gone', t => {
  const fx = sessionFixture(t, process.pid);
  const result = invoke(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /recorded Arma PID .* is still running/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

test('rejects profile-tree reparse points that could expose RPT files outside the root', t => {
  const fx = sessionFixture(t);
  const outside = path.join(fx.root, 'outside');
  fs.mkdirSync(outside);
  fs.writeFileSync(path.join(outside, 'outside.rpt'), 'external RPT');
  const junction = path.join(fx.profileRoot, 'external-link');
  try {
    fs.symlinkSync(outside, junction, 'junction');
  } catch (error) {
    t.skip(`Directory junction creation unavailable: ${error.message}`);
    return;
  }
  const result = invoke(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Reparse point inside isolated profile tree/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

test('rejects stale RPTs that predate session.createdAt', t => {
  const fx = sessionFixture(t);
  const rpt = path.join(fx.profileRoot, 'stale.rpt');
  fs.writeFileSync(rpt, 'old log');
  const staleTime = new Date(Date.parse(fx.record.createdAt) - 10_000);
  fs.utimesSync(rpt, staleTime, staleTime);
  const result = invoke(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /No RPT newer than session\.createdAt/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

test('hashes only fresh in-root RPTs and records marker/error counts without log contents', t => {
  const fx = sessionFixture(t);
  const rpt = path.join(fx.profileRoot, 'Arma3_x64_2026-10-29_12-00-00.rpt');
  const content = [
    '[WA_A3UE][AIR][AIVEHINIT] observer_registered role=server owner=2',
    '[WA_A3UE][AIR][AIVEHINIT] observer_registration_failed result=false',
    '[WA_A3UE][AIR][AIVEHINIT] observed role=server machineOwner=2 vehicleNetId=42',
    'Error in expression <bad SQF>',
    'Error Undefined variable in expression'
  ].join('\r\n') + '\r\n';
  fs.writeFileSync(rpt, content);
  const result = invoke(fx.session);
  assert.equal(result.status, 0, result.stderr);
  const evidenceText = fs.readFileSync(path.join(fx.session, 'evidence.json'), 'utf8');
  const evidence = JSON.parse(evidenceText);
  assert.equal(evidence.contentIncluded, false);
  assert.equal(evidence.logs.length, 1);
  assert.equal(evidence.logs[0].relativeFilename, path.basename(rpt));
  assert.equal(evidence.logs[0].sizeBytes, Buffer.byteLength(content));
  assert.equal(evidence.logs[0].sha256, crypto.createHash('sha256').update(content).digest('hex'));
  assert.equal(evidence.logs[0].markers.aiVehicleInitRegistrations, 1);
  assert.equal(evidence.logs[0].markers.aiVehicleInitRegistrationFailures, 1);
  assert.equal(evidence.logs[0].markers.aiVehicleInitObservations, 1);
  assert.equal(evidence.logs[0].markers.sqfScriptErrorMatches, 2);
  assert.equal(evidence.totals.rptCount, 1);
  assert.equal(evidence.totals.sqfScriptErrorMatches, 2);
  assert.equal(evidenceText.includes('bad SQF'), false);
});

test('MP collector requires all recorded server, HC, and player PIDs to be gone', t => {
  const fx = mpSessionFixture(t, process.pid);
  const result = invokeMp(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /recorded Arma PID .* is still running/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

test('MP collector hashes three fresh RPTs and stores only bounded markers and build identity', t => {
  const fx = mpSessionFixture(t);
  fx.record.allowPlayerClientEphemeralUdp = true;
  fs.writeFileSync(path.join(fx.session, 'session.json'), JSON.stringify(fx.record));
  const contents = {
    server: '[A3UE AI] CBA proposal setting registered; enabled=false\n[A3UE AI] runtime initialized epoch=42 session=WA42_1_2 modelProposals=OFF nativeCounterattackDispatch=OFF firePlannerMode=DRY_RUN_ONLY\n[A3UE AI] dedicated WA_A3UE_in/WA_A3UE_out transport poller started; strategic model proposals=false; fire planner=DRY_RUN_ONLY; native counterattack dispatch=OFF (separate opt-in)\n[WA_A3UE][FIRES][ARTILLERY] observer_registered role=server owner=2 handler=0\n[WA_A3UE][FIRES][ARTILLERY] shot_observed role=server machineOwner=2\nMission file: Antistasi_Altis\n[A3UE TEST ONLY][CONTACT] probe_started\n[A3UE AI] tactical contact batch accepted faction=OCCUPANTS owner=2 count=2 invalid=0\n',
    'headless-client': '[WA_A3UE][AIR][AIVEHINIT] observer_registered role=headless-client owner=4\nMission file: Antistasi_Altis\n',
    'player-client': 'Mission file: Antistasi_Altis\nPostInit finished\n'
  };
  for (const [role, content] of Object.entries(contents)) {
    const file = path.join(fx.profileRoot, role, `${role}.rpt`);
    fs.writeFileSync(file, content);
    const fresh = new Date();
    fs.utimesSync(file, fresh, fresh);
  }
  fs.writeFileSync(path.join(fx.session, 'client-udp-observations.jsonl'), JSON.stringify({
    observedAtUtc: new Date().toISOString(),
    owningProcess: 987654323,
    localAddress: '0.0.0.0',
    localPort: 57347,
    classification: 'player-client-ephemeral-udp-wildcard'
  }) + '\n');
  const result = invokeMp(fx.session);
  assert.equal(result.status, 0, result.stderr);
  const evidenceText = fs.readFileSync(path.join(fx.session, 'evidence.json'), 'utf8');
  const evidence = JSON.parse(evidenceText);
  assert.equal(evidence.format, 'war-architect-a3ue-isolated-mp-evidence-v1');
  assert.equal(evidence.contentIncluded, false);
  assert.equal(evidence.playerClientUdpAllowance.present, true);
  assert.equal(evidence.playerClientUdpAllowance.endpointCount, 1);
  assert.equal(Date.parse(evidence.sessionStartedAtUtc), Date.parse(fx.record.createdAt));
  assert.equal(evidence.logs.length, 3);
  assert.equal(evidence.processes.length, 3);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.aiRuntimeInitialized, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.aiCbaProposalSettingRegistered, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.aiTransportPollerStarted, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.aiTacticalContactBatchesAccepted, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.aiContactProbeMarkers, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.artilleryObserverRegistrations, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('server/')).markers.artilleryShotsObserved, 1);
  assert.equal(evidence.logs.find(x => x.relativeFilename.startsWith('headless-client/')).markers.aiVehicleInitRegistrations, 1);
  assert.equal(evidenceText.includes('WA_A3UE_in/WA_A3UE_out'), false);
  assert.equal(evidenceText.includes(fx.profileRoot), false);
  assert.equal(evidenceText.includes('session directory'), false);
  assert.equal(evidenceText.includes('"pid"'), false);
});

test('MP collector hashes external TCP observation metadata without copying endpoint rows into evidence', t => {
  const fx = mpSessionFixture(t);
  const contents = {
    server: 'Mission file: Antistasi_Altis\n',
    'headless-client': 'Mission file: Antistasi_Altis\n',
    'player-client': 'Mission file: Antistasi_Altis\n'
  };
  for (const [role, content] of Object.entries(contents)) {
    const file = path.join(fx.profileRoot, role, `${role}.rpt`);
    fs.writeFileSync(file, content);
  }
  const networkRows = [
    {
      observedAtUtc: new Date().toISOString(),
      owningProcess: fx.record.spawnedProcesses[0].pid,
      localAddress: '192.168.1.50',
      localPort: 50123,
      remoteAddress: '203.0.113.5',
      remotePort: 443,
      state: 'Established',
      classification: 'external-tcp-egress-purpose-unverified'
    }
  ];
  const networkLog = `${networkRows.map(row => JSON.stringify(row)).join('\n')}\n`;
  fs.writeFileSync(path.join(fx.session, 'network-observations.jsonl'), networkLog);
  const result = invokeMp(fx.session);
  assert.equal(result.status, 0, result.stderr);
  const evidenceText = fs.readFileSync(path.join(fx.session, 'evidence.json'), 'utf8');
  const evidence = JSON.parse(evidenceText);
  assert.deepEqual(evidence.networkObservations, {
    present: true,
    relativeFilename: 'network-observations.jsonl',
    sizeBytes: Buffer.byteLength(networkLog),
    sha256: crypto.createHash('sha256').update(networkLog).digest('hex'),
    observationCount: 1,
    externalTcpEgressCount: 1,
    contentIncluded: false
  });
  assert.equal(evidenceText.includes('203.0.113.5'), false);
});

test('MP collector hashes bounded failed UDP endpoint snapshots without copying endpoint details into evidence', t => {
  const fx = mpSessionFixture(t);
  for (const [role, name] of [['server', 'server.rpt'], ['headless-client', 'hc.rpt'], ['player-client', 'player.rpt']]) {
    fs.writeFileSync(path.join(fx.profileRoot, role, name), 'Mission file: Antistasi_Altis\n');
  }
  const endpointRows = [{
    observedAtUtc: new Date().toISOString(),
    serverProcessId: fx.record.spawnedProcesses[0].pid,
    processIds: fx.record.spawnedProcesses.map(row => row.pid),
    expectedPorts: [23402, 23403, 23404, 23405, 23406],
    gameUdpFound: true,
    udpViolations: [{ owningProcess: fx.record.spawnedProcesses[0].pid, localAddress: '0.0.0.0', localPort: 52888 }],
    tcpListenerViolations: [],
    classification: 'loopback-endpoint-validation-failed'
  }];
  const endpointLog = `${endpointRows.map(row => JSON.stringify(row)).join('\n')}\n`;
  fs.writeFileSync(path.join(fx.session, 'endpoint-validation-failures.jsonl'), endpointLog);
  const result = invokeMp(fx.session);
  assert.equal(result.status, 0, result.stderr);
  const evidenceText = fs.readFileSync(path.join(fx.session, 'evidence.json'), 'utf8');
  const evidence = JSON.parse(evidenceText);
  assert.deepEqual(evidence.endpointValidationFailures, {
    present: true,
    relativeFilename: 'endpoint-validation-failures.jsonl',
    sizeBytes: Buffer.byteLength(endpointLog),
    sha256: crypto.createHash('sha256').update(endpointLog).digest('hex'),
    failedSnapshotCount: 1,
    contentIncluded: false
  });
  assert.equal(evidenceText.includes('0.0.0.0'), false);
  assert.equal(evidenceText.includes('52888'), false);
});

test('MP collector rejects endpoint failure rows for unrecorded processes', t => {
  const fx = mpSessionFixture(t);
  for (const [role, name] of [['server', 'server.rpt'], ['headless-client', 'hc.rpt'], ['player-client', 'player.rpt']]) {
    fs.writeFileSync(path.join(fx.profileRoot, role, name), 'Mission file: Antistasi_Altis\n');
  }
  const invalid = {
    observedAtUtc: new Date().toISOString(),
    serverProcessId: fx.record.spawnedProcesses[0].pid,
    processIds: fx.record.spawnedProcesses.map(row => row.pid),
    expectedPorts: [23402, 23403, 23404, 23405, 23406],
    gameUdpFound: true,
    udpViolations: [{ owningProcess: 31337, localAddress: '0.0.0.0', localPort: 52888 }],
    tcpListenerViolations: [],
    classification: 'loopback-endpoint-validation-failed'
  };
  fs.writeFileSync(path.join(fx.session, 'endpoint-validation-failures.jsonl'), `${JSON.stringify(invalid)}\n`);
  const result = invokeMp(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Endpoint violation row failed PID, address, or port validation/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

test('MP collector rejects malformed or unbounded network observation evidence', t => {
  const fx = mpSessionFixture(t);
  for (const [role, name] of [['server', 'server.rpt'], ['headless-client', 'hc.rpt'], ['player-client', 'player.rpt']]) {
    const file = path.join(fx.profileRoot, role, name);
    fs.writeFileSync(file, 'Mission file: Antistasi_Altis\n');
  }
  const invalid = {
    observedAtUtc: new Date().toISOString(),
    owningProcess: fx.record.spawnedProcesses[0].pid,
    localAddress: '192.168.1.50',
    localPort: 50123,
    remoteAddress: '127.0.0.1',
    remotePort: 443,
    state: 'Established',
    classification: 'external-tcp-egress-purpose-unverified'
  };
  fs.writeFileSync(path.join(fx.session, 'network-observations.jsonl'), `${JSON.stringify(invalid)}\n`);
  const result = invokeMp(fx.session);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /failed endpoint identity, range, state, or classification validation/i);
  assert.equal(fs.existsSync(path.join(fx.session, 'evidence.json')), false);
});

