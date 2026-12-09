'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');

const repo = path.resolve(__dirname, '..');
const script = path.join(repo, 'tools', 'start-a3ue-isolated-test.ps1');
const pwsh = require('./pwsh-path').findPwsh();
const pboNames = ['wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo'];

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-a3ue-launcher-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const armaRoot = path.join(root, 'Arma Client');
  fs.mkdirSync(armaRoot, { recursive: true });
  const armaExe = path.join(armaRoot, 'arma3_x64.exe');
  fs.writeFileSync(armaExe, 'fake exe; tests never launch it');
  const workshop = path.join(root, 'SteamLibrary', 'steamapps', 'workshop', 'content', '107410', '3020755032');
  fs.mkdirSync(workshop, { recursive: true });
  fs.writeFileSync(path.join(workshop, 'meta.cpp'), 'protocol = 1;\npublishedid = 3020755032;\n');
  const candidate = path.join(root, 'candidate mod with spaces');
  fs.mkdirSync(path.join(candidate, 'addons'), { recursive: true });
  fs.writeFileSync(path.join(candidate, 'mod.cpp'), 'name = "test";');
  const files = {};
  for (const name of pboNames) {
    const contents = `fixture ${name}`;
    fs.writeFileSync(path.join(candidate, 'addons', name), contents);
    files[name] = { sha256: crypto.createHash('sha256').update(contents).digest('hex') };
  }
  const manifest = path.join(root, 'candidate-manifest.json');
  fs.writeFileSync(manifest, JSON.stringify({ files }));
  return {
    root, armaExe, workshop, candidate, manifest,
    profiles: path.join(root, 'fresh profile root'),
    session: path.join(root, 'session evidence')
  };
}

function invoke(fx, extra = []) {
  const dependencyArgs = fx.dependencies?.length ? ['-DependencyModDirectories', JSON.stringify(fx.dependencies)] : [];
  return spawnSync(pwsh, [
    '-NoLogo', '-NoProfile', '-NonInteractive', '-File', script,
    '-ArmaExe', fx.armaExe,
    '-WorkshopModDirectory', fx.workshop,
    '-CandidateModDirectory', fx.candidate,
    ...dependencyArgs,
    '-ProfileRoot', fx.profiles,
    '-SessionDirectory', fx.session,
    '-CandidateManifest', fx.manifest,
    ...extra
  ], { encoding: 'utf8', windowsHide: true });
}

test('rejects profile/session output under Steam Workshop before writing a session', t => {
  const fx = fixture(t);
  fx.profiles = path.join(fx.workshop, 'profiles');
  const result = invoke(fx);
  assert.notEqual(result.status, 0, result.stdout);
  assert.match(result.stderr, /outside and disjoint from Steam Workshop/i);
  assert.equal(fs.existsSync(fx.session), false);
});

test('defaults to dry run, pins four candidate hashes, and writes session identity without creating profile root', t => {
  const fx = fixture(t);
  const result = invoke(fx);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /DRY RUN\. No Arma process was started/);
  assert.equal(fs.existsSync(fx.profiles), false);
  const record = JSON.parse(fs.readFileSync(path.join(fx.session, 'session.json'), 'utf8'));
  assert.equal(record.mode, 'client-single-player-only');
  assert.equal(record.launchRequested, false);
  assert.equal(record.spawnedPid, null);
  assert.deepEqual(Object.keys(record.candidatePboSha256).sort(), [...pboNames].sort());
});

test('builds a quoted client-only argv with fresh profile and config roots', t => {
  const fx = fixture(t);
  const result = invoke(fx);
  assert.equal(result.status, 0, result.stderr);
  const record = JSON.parse(fs.readFileSync(path.join(fx.session, 'session.json'), 'utf8'));
  assert.ok(record.profileName.startsWith('WA_A3UE_'));
  assert.ok(record.argv.includes(`-profiles=${fx.profiles}`));
  assert.ok(record.argv.includes(`-cfg=${path.join(fx.session, 'config', 'basic.cfg')}`));
  assert.ok(record.argv.some(arg => arg === `-mod=${fx.workshop};${fx.candidate}`));
  assert.match(record.windowsCommandLine, /"-mod=[^"]*;[^"]*"/);
  assert.ok(!record.argv.some(arg => /^(?:-server|-connect|-client|-port)(?:=|$)/i.test(arg)));
  assert.equal(record.spawnedPid, null);
});

test('preserves the explicit dependency order before AU and the candidate in one mod list', t => {
  const fx = fixture(t);
  fx.dependencies = [path.join(fx.root, 'dependency CBA'), path.join(fx.root, 'dependency map')];
  for (const dependency of fx.dependencies) fs.mkdirSync(dependency);
  const result = invoke(fx);
  assert.equal(result.status, 0, result.stderr);
  const record = JSON.parse(fs.readFileSync(path.join(fx.session, 'session.json'), 'utf8'));
  const modArg = record.argv.find(arg => arg.startsWith('-mod='));
  assert.equal(modArg, `-mod=${fx.dependencies.join(';')};${fx.workshop};${fx.candidate}`);
  assert.deepEqual(record.dependencyModDirectories, fx.dependencies);
});

test('rejects duplicate, candidate-overlapping, and unsafe dependency paths', t => {
  const duplicate = fixture(t);
  const dependency = path.join(duplicate.root, 'dependency');
  fs.mkdirSync(dependency);
  duplicate.dependencies = [dependency, dependency];
  let result = invoke(duplicate);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Duplicate mod directory/i);
  assert.equal(fs.existsSync(duplicate.session), false);

  const overlapping = fixture(t);
  overlapping.dependencies = [path.join(overlapping.candidate, 'addons')];
  result = invoke(overlapping);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /overlap the candidate mod directory/i);
  assert.equal(fs.existsSync(overlapping.session), false);

  const unsafe = fixture(t);
  unsafe.dependencies = [path.join(unsafe.root, 'bad;mod')];
  result = invoke(unsafe);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /unsafe command-line character/i);
  assert.equal(fs.existsSync(unsafe.session), false);
});

