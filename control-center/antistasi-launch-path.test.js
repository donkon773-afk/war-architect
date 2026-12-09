'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const { EventEmitter } = require('node:events');
const resolver = require('./antistasi-project-path');

function fixtureRoot(t, { marker = true, bridge = true } = {}) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-antistasi-root-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'bridge')); fs.mkdirSync(path.join(root, 'tools'));
  if (bridge) fs.writeFileSync(path.join(root, 'bridge', 'server.js'), '');
  fs.writeFileSync(path.join(root, 'tools', 'antistasi-launch.json'), '{}');
  fs.writeFileSync(path.join(root, 'AGENTS.md'), marker ? '# AGENTS.md — NeroAI 5.0 [Antistasi] (проект и доска ОТДЕЛЬНЫЕ)\n' : '# other project\n');
  return root;
}

test('resolver skips the wrong sibling path and picks the verified Antistasi checkout', t => {
  const good = fixtureRoot(t), noMarker = fixtureRoot(t, { marker: false }), noBridge = fixtureRoot(t, { bridge: false });
  const wrong = path.join(os.tmpdir(), `wa-missing-${process.pid}-${Date.now()}`);
  const r = resolver.resolveAntistasiRoot({ candidates: [{ root: wrong, source: 'legacy-sibling' }, { root: noMarker, source: 'a' }, { root: noBridge, source: 'b' }, { root: good, source: 'desktop-ii' }] });
  assert.equal(r.ready, true); assert.equal(r.root, path.resolve(good)); assert.equal(r.source, 'desktop-ii');
  assert.deepEqual(r.checked[1].missing, ['AGENTS.md marker']);
  assert(r.checked[2].missing.includes(path.join('bridge', 'server.js')));
  const none = resolver.resolveAntistasiRoot({ candidates: [{ root: wrong, source: 'legacy-sibling' }] });
  assert.equal(none.ready, false); assert.equal(none.status, 'antistasi-root-not-found');
  assert.equal(resolver.projectRoot({ candidates: [{ root: wrong, source: 'x' }] }), resolver.LEGACY_SIBLING);
  const env = resolver.defaultCandidates({ WA_NEROAI_ANTISTASI_ROOT: good });
  assert.equal(env[0].source, 'env:WA_NEROAI_ANTISTASI_ROOT');
  assert.equal(env.at(-1).root, resolver.LEGACY_SIBLING, 'legacy sibling is only the last resort');
});

test('core uses the resolved checkout on this PC instead of the non-existent sibling', () => {
  const core = require('./core'), resolved = resolver.resolveAntistasiRoot();
  assert.equal(core.projects.antistasi, resolved.ready ? resolved.root : resolver.LEGACY_SIBLING);
  if (resolved.ready) assert.deepEqual(resolver.checkRoot(core.projects.antistasi), []);
});

async function launch({ mode, rootPresent = true }) {
  const writes = [], launches = [], runs = []; let modelChecks = 0;
  const state = { nodes: [{ id: 'main', label: 'Test node' }], selected: { scenario: 'antistasi', map: 'Australia', mode, primaryNode: 'main', primaryModel: 'test', army: {}, parameters: {}, dev: true } };
  const core = { project: 'C:/test/WA', projects: { warlords: 'C:/test/WA', antistasi: 'C:/test/Antistasi' }, load: () => state, validate: s => s, models: async () => { modelChecks++; return [{ id: 'test' }]; }, makeConfig: () => ({ lmStudio: {}, transport: {} }), atomic: (file, value) => writes.push({ file, value }), read: () => ({ armaRoot: 'C:/test/Arma', lmStudio: {}, transport: {} }), publicState: () => ({ missionNames: {} }) };
  const execFile = (c, a, o, cb) => { runs.push({ command: c, args: a }); cb(null, '0', ''); };
  execFile[require('node:util').promisify.custom] = async (command, args) => { runs.push({ command, args }); return { stdout: '0', stderr: '' }; };
  const fakeFs = { ...fs, existsSync: p => rootPresent || !String(p).replace(/\\/g, '/').startsWith('C:/test/Antistasi'), mkdirSync: () => {}, openSync: () => 3, closeSync: () => {}, readFileSync: () => '', writeFileSync: () => {} };
  const req = name => {
    if (name === './core') return core;
    if (name === 'node:fs') return fakeFs;
    if (name === './runtime-identity') return require('./runtime-identity');
    if (name === './addon-package') return require('./addon-package');
    // 30.10 (A19): the gate itself is covered by antistasi-launch-gate.test.js; here only its presence is required.
    if (name === './antistasi-launch-gate') return { assertGateCurrent: gate => { if (!gate) throw new Error('gate missing'); return true; } };
    if (name === 'node:child_process') return { execFile, spawn: (command, args) => { launches.push({ command, args }); const child = new EventEmitter(); child.kill = () => {}; queueMicrotask(() => child.emit('exit', 0)); return child; } };
    return require(name);
  };
  req.main = null;
  const mod = { exports: {} }, context = { require: req, module: mod, __dirname, process, console, Buffer, URL, setTimeout, clearTimeout, queueMicrotask };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, 'server.js'), 'utf8'), context, { filename: 'server.js' });
  await mod.exports.prepareAndLaunch(state.selected, { documentId: 'doc', revision: 1, sha256: 'x', title: 'Документ', worldId: 'Altis', aiMode: mode === 'native' ? 'native' : 'one-llm', expectedMods: [] });
  return { request: writes.find(w => w.file.endsWith('launch-request.json'))?.value, runs, launches, modelChecks };
}

test('native Antistasi launch checks no model, packs no NeroAI addon and passes the resolved root', async () => {
  const r = await launch({ mode: 'native' });
  assert.equal(r.modelChecks, 0);
  assert(!r.runs.some(x => x.args.includes('-OutputPbo')), 'no NeroAI5 pack in native mode');
  assert.equal(r.request.mode, 'native');
  assert.equal(r.request.projectRoot, 'C:/test/Antistasi');
  assert.equal(r.request.antistasiRoot, 'C:/test/Antistasi');
  assert.equal(r.launches.length, 1);
});

test('one-LLM Antistasi launch still checks the model and packs its candidate', async () => {
  const r = await launch({ mode: 'single' });
  assert.equal(r.modelChecks, 1);
  assert(r.runs.some(x => x.args.includes('NeroAI5.pbo')));
  assert.equal(r.request.projectRoot, 'C:/test/Antistasi');
});

test('a wrong or incomplete Antistasi root blocks the launch before anything is built', async () => {
  await assert.rejects(launch({ mode: 'native', rootPresent: false }), /не найдена или неполна/);
});

test('launch helper validates the requested root and keeps native sessions free of bridge and NeroAI addon', () => {
  const source = fs.readFileSync(path.join(__dirname, 'launch.ps1'), 'utf8');
  assert(source.includes("$native=($request.scenario -eq 'antistasi' -and $request.mode -eq 'native')"));
  assert.match(source, /\$noBridge=\(\$vanilla -or \$tactical -or \$native(?: -or \$jevluna)?\)/);
  assert(source.indexOf('$request.antistasiRoot') < source.indexOf('$projectPath='), 'root resolved before project path is chosen');
  assert(source.includes("throw 'Antistasi project root is missing from the launch request'"));
  assert(source.indexOf('if (-not $native) {') < source.indexOf('Copy-Item -LiteralPath $candidate'), 'candidate install is skipped in native mode');
  assert(source.includes('if ($native) {$mods=@($mods | Where-Object {(Split-Path -Leaf $_) -ne $addonFolder})}'));
  assert(source.indexOf('if ($games.Count)') < source.indexOf('Copy-Item'));
});
