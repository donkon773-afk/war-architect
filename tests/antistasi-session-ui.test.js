'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const clientScript = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'antistasi-session-manifest.js'), 'utf8');

function createPage(fetch) {
  const elements = new Map();
  const getElementById = id => {
    if (!elements.has(id)) elements.set(id, {
      id, value: id === 'sessionManifestJson' ? '{}' : '', textContent: '', disabled: false,
      children: [], replaceChildren() { this.children = []; }, append(child) { this.children.push(child); },
      setAttribute(name, value) { this[name] = value; }
    });
    return elements.get(id);
  };
  vm.runInNewContext(clientScript, {
    document: { getElementById },
    window: { NERO_SESSION_TOKEN: 'test-session-token' },
    fetch,
    JSON,
    Error,
    confirm: () => true
  }, { filename: 'antistasi-session-manifest.js' });
  return { get: getElementById };
}

function response(value, ok = true) {
  return { ok, status: ok ? 200 : 400, json: async () => value };
}

test('Stage 11 button posts a fixed mission and port, then requires a verified no-process result', async () => {
  let resolvePost;
  const requests = [];
  const page = createPage((url, init = {}) => {
    requests.push({ url, init });
    if (url === '/api/antistasi-session-manifests') return Promise.resolve(response([]));
    return new Promise(resolve => { resolvePost = resolve; });
  });
  const button = page.get('planIsolatedSessionDryRun');
  const pending = button.onclick();
  assert.equal(button.disabled, true);
  const post = requests.find(item => item.url === '/api/antistasi-isolated-session-plan');
  assert.ok(post);
  assert.equal(post.init.method, 'POST');
  assert.equal(post.init.headers['x-nero-session'], 'test-session-token');
  assert.deepEqual(JSON.parse(post.init.body), { missionTemplate: 'Antistasi_Altis.Altis', port: 23701 });

  resolvePost(response({ verified: true, launchRequested: false, spawnedProcesses: [], port: 23701, candidatePboSha256: {} }));
  await pending;
  assert.equal(button.disabled, false);
  assert.match(page.get('antistasiPreflightStatus').textContent, /Arma не запускалась/);
  assert.match(page.get('antistasiPreflightPreview').textContent, /candidatePboSha256/);
});

test('Stage 11 button fails closed when the server response does not prove zero spawned processes', async () => {
  const page = createPage(async url => url === '/api/antistasi-session-manifests'
    ? response([])
    : response({ verified: true, launchRequested: false, spawnedProcesses: [{ role: 'server' }] }));
  const button = page.get('planIsolatedSessionDryRun');
  await button.onclick();
  assert.equal(button.disabled, false);
  assert.match(page.get('antistasiPreflightStatus').textContent, /Arma не запускалась/);
  assert.match(page.get('antistasiPreflightPreview').textContent, /Игровые процессы не запускались/);
});

test('existing metadata preflight action remains wired independently', async () => {
  const requests = [];
  const page = createPage(async (url, init = {}) => {
    requests.push({ url, init });
    return url === '/api/antistasi-session-manifests'
      ? response([])
      : response({ launchReady: false, expectedParity: { exact: true, observedLauncherParity: true } });
  });
  await page.get('previewAntistasiModProfile').onclick();
  assert.ok(requests.some(item => item.url === '/api/antistasi-launch-preflight'));
});
