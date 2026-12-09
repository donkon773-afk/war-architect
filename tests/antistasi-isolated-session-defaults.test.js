'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { readLatestRuntimeDefaults } = require('../control-center/antistasi-isolated-session-defaults');

function createSession(root, name, launchRequested) {
  const sessionDirectory = path.join(root, name);
  const armaRoot = path.join(root, 'Arma 3');
  const armaClientExe = path.join(armaRoot, 'arma3_x64.exe');
  const armaServerExe = path.join(armaRoot, 'arma3server_x64.exe');
  const workshopModDirectory = path.join(root, 'steamapps', 'workshop', 'content', '107410', '3020755032');
  const dependency = path.join(root, 'mods', 'CBA');
  fs.mkdirSync(sessionDirectory, { recursive: true });
  fs.mkdirSync(armaRoot, { recursive: true });
  fs.mkdirSync(workshopModDirectory, { recursive: true });
  fs.mkdirSync(dependency, { recursive: true });
  fs.writeFileSync(armaClientExe, 'client');
  fs.writeFileSync(armaServerExe, 'server');
  fs.writeFileSync(path.join(workshopModDirectory, 'meta.cpp'), 'publishedid = 3020755032;');
  const roles = ['server', 'headless-client', 'player-client'];
  fs.writeFileSync(path.join(sessionDirectory, 'session.json'), JSON.stringify({
    format: 'war-architect-a3ue-isolated-mp-session-v1',
    mode: 'dedicated-server-headless-client-player',
    sessionId: 'a'.repeat(32),
    sessionDirectory,
    launchRequested,
    workshopPublishedId: '3020755032',
    armaClientExe,
    armaServerExe,
    workshopModDirectory,
    dependencyModDirectories: [dependency],
    spawnedProcesses: launchRequested ? roles.map(role => ({ role, pid: 1000 })) : []
  }));
  return { sessionDirectory, armaClientExe, armaServerExe, workshopModDirectory, dependency };
}

test('runtime defaults ignore dry-run records and use the latest launched isolated session', t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-runtime-defaults-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const launched = createSession(root, 'WA-A3UE-R13-SESSION-20261029-r13-engine-01', true);
  const dryRun = createSession(root, 'WA-A3UE-CC-DRYRUN-abcdef-SESSION-abcdef12', false);
  fs.utimesSync(dryRun.sessionDirectory, new Date(Date.now() + 10000), new Date(Date.now() + 10000));

  const result = readLatestRuntimeDefaults(root);
  assert.equal(result.sourceSession, path.basename(launched.sessionDirectory));
  assert.equal(result.armaClientExe, launched.armaClientExe);
  assert.equal(result.armaServerExe, launched.armaServerExe);
  assert.equal(result.workshopModDirectory, launched.workshopModDirectory);
  assert.deepEqual(result.dependencyModDirectories, [launched.dependency]);
});

test('runtime defaults fail closed when temporary history contains only a dry-run plan', t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-runtime-defaults-dryrun-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  createSession(root, 'WA-A3UE-CC-DRYRUN-abcdef-SESSION-abcdef12', false);

  assert.throws(() => readLatestRuntimeDefaults(root), /Не нашёл проверенную локальную конфигурацию Arma\/A3U/);
});
