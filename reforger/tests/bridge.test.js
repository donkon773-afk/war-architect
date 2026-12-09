'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createServer, parseArgs } = require('../bridge/server');
const { validateRequest, validateReply, replySchema } = require('../bridge/protocol');
const { loadMacsRuntime } = require('../bridge/macs-provider');

function request(extra = {}) {
  return {
    requestId: 'req-1', sessionId: 'session-1', channel: 'SQUAD', text: 'Медик, останься здесь',
    roster: [{ id: 'R0', name: 'Смит', role: 'Медик' }, { id: 'R1', name: 'Джонс', role: 'Радист' }],
    targets: [{ id: 'T0', label: 'Здание на прицеле' }],
    context: { map: 'Everon', phase: 'Удержать плацдарм', location: 'Западное побережье', speaker: 'R0: Смит', history: [] },
    ...extra
  };
}

const answer = extra => ({ intent: 'order', action: 'HOLD', recipients: ['R0'], targetId: '', say: 'Остаюсь здесь.', ...extra });

async function withServer(options, work) {
  const server = createServer(options);
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = (body, headers = {}, url = '/v1/interpret') => fetch(`${base}${url}`, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: typeof body === 'string' ? body : JSON.stringify(body) });
  try { return await work({ server, base, post }); }
  finally {
    server.closeAllConnections?.();
    await new Promise(resolve => server.close(resolve));
  }
}

test('default mock HTTP server exposes health and never executes model or keyword orders', async () => {
  await withServer({}, async ({ base, post }) => {
    const health = await (await fetch(`${base}/health`)).json();
    assert.equal(health.mode, 'mock');
    assert.equal(health.provider, null);
    const res = await post(request());
    assert.equal(res.status, 200);
    const reply = await res.json();
    assert.equal(reply.action, 'NONE');
    assert.equal(reply.requestId, 'req-1');
    assert.match(reply.say, /тестовом режиме/);
  });
});

test('HTTP semantic order can address a soldier by role, without rigid callsigns', async () => {
  let seen;
  await withServer({ mode: 'test', interpret: async value => { seen = value; return answer(); } }, async ({ post }) => {
    const res = await post(request());
    assert.equal(res.status, 200);
    assert.deepEqual((await res.json()).recipients, ['R0']);
    assert.equal(seen.text, 'Медик, останься здесь');
    assert.deepEqual(seen.roster, request().roster);
  });
});

test('conversations, reports, conditions, unclear intent and NPC channel cannot execute an action', () => {
  const req = validateRequest(request());
  for (const intent of ['conversation', 'report', 'conditional', 'unclear']) {
    const reply = validateReply(answer({ intent }), req);
    assert.equal(reply.action, 'NONE', intent);
    assert.deepEqual(reply.recipients, []);
  }
  assert.equal(validateReply(answer(), { ...req, channel: 'NPC' }).action, 'NONE');
});

test('model cannot invent soldiers, targets, actions, scripts or coordinates', () => {
  const req = validateRequest(request());
  for (const proposal of [
    answer({ recipients: ['R9'] }), answer({ recipients: [] }), answer({ recipients: ['ALL'] }),
    answer({ action: 'MOVE', targetId: 'T9' }), answer({ action: 'MOVE', targetId: '' }),
    answer({ action: 'EXEC' }), answer({ pos: [100, 0, 100] }), answer({ requestId: 'other' })
  ]) assert.throws(() => validateReply(proposal, req), error => error.code === 'INVALID_MODEL_REPLY');
  const move = validateReply(answer({ action: 'MOVE', targetId: 'T0' }), req);
  assert.equal(move.targetId, 'T0');
  assert.equal(move.action, 'MOVE');
  assert.equal(replySchema(req).properties.targetId.enum.includes('T9'), false);
});

test('malformed, oversized and browser-origin requests fail before calling provider', async () => {
  let calls = 0;
  await withServer({ mode: 'test', interpret: async () => { calls++; return answer(); }, maxBodyBytes: 2048 }, async ({ post }) => {
    assert.equal((await post('{')).status, 400);
    assert.equal((await post(request({ channel: 'ADMIN' }))).status, 400);
    assert.equal((await post(request({ version: 7 }))).status, 400);
    assert.equal((await post(request({ text: 'x'.repeat(4000) }))).status, 413);
    assert.equal((await post(request(), { origin: 'https://example.test' })).status, 403);
    assert.equal((await post(request(), { 'content-type': 'text/plain' })).status, 415);
    assert.equal((await post(request(), {}, '/wrong')).status, 404);
    assert.equal(calls, 0);
  });
});

test('strict request bounds reject duplicate ids, oversized rosters and control characters', () => {
  for (const value of [
    request({ roster: [request().roster[0], request().roster[0]] }),
    request({ targets: [{ id: 'T0', label: 'x', pos: [1, 2, 3] }] }),
    request({ roster: Array.from({ length: 33 }, (_, i) => ({ id: `R${i}`, name: 'Soldier' })) }),
    request({ text: 'Go\u0000' }), request({ protocolVersion: 2 }), request({ requestId: '../data' }),
    request({ context: { history: Array.from({ length: 13 }, () => ({ player: 'x', npc: 'y' })) } })
  ]) assert.throws(() => validateRequest(value));
});

test('retries share one provider call; reusing request id with changed content returns conflict', async () => {
  let calls = 0;
  await withServer({ mode: 'test', interpret: async () => { calls++; await new Promise(resolve => setTimeout(resolve, 15)); return answer(); } }, async ({ post }) => {
    const responses = await Promise.all([post(request()), post(request())]);
    assert.ok(responses.every(res => res.status === 200));
    assert.equal(calls, 1);
    assert.equal((await post(request({ text: 'Другой приказ' }))).status, 409);
    assert.equal(calls, 1);
  });
});

test('history persists between requests for the same session and speaker, isolated from other sessions', async () => {
  const seen = [];
  await withServer({ mode: 'test', interpret: async value => { seen.push(value); return answer({ action: 'NONE', recipients: [], intent: 'conversation', say: 'Наконец можно передохнуть.' }); } }, async ({ post }) => {
    await post(request({ channel: 'NPC', text: 'Как дела?' }));
    await post(request({ requestId: 'req-2', channel: 'NPC', text: 'Устал?' }));
    await post(request({ sessionId: 'session-2', channel: 'NPC', text: 'Привет' }));
    assert.equal(seen[1].context.history.length, 1);
    assert.equal(seen[1].context.history[0].player, 'Как дела?');
    assert.equal(seen[2].context.history.length, 0);
  });
});

test('provider timeout returns NONE and keeps outstanding provider in concurrency budget', async () => {
  let complete;
  await withServer({ mode: 'test', maxInflight: 1, timeoutMs: 15, interpret: () => new Promise(resolve => { complete = resolve; }) }, async ({ post }) => {
    const res = await post(request());
    assert.equal(res.status, 504);
    assert.equal((await res.json()).action, 'NONE');
    assert.equal((await post(request({ requestId: 'req-2' }))).status, 429);
    complete(answer());
    await new Promise(resolve => setImmediate(resolve));
  });
});

test('upstream secrets and exception bodies never reach HTTP responses', async () => {
  await withServer({ mode: 'test', interpret: async () => { throw new Error('Bearer SECRET should never leave provider'); } }, async ({ post }) => {
    const res = await post(request());
    const content = await res.text();
    assert.equal(res.status, 502);
    assert.doesNotMatch(content, /SECRET|Bearer/);
    assert.equal(JSON.parse(content).action, 'NONE');
  });
});

test('MACS integration reads current selected primary and keeps keys in memory without writes or fallback', async () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'reforger-macs-test-'));
  fs.mkdirSync(path.join(root, 'control'));
  const settingsFile = path.join(root, 'control', 'settings.json');
  fs.writeFileSync(settingsFile, JSON.stringify({ agents: [], roles: [] }));
  const before = fs.readFileSync(settingsFile, 'utf8');
  let selectedContext, selectedConfig, seenAgent, seenRequest;
  const primary = { id: 'selected', model: 'chosen-model', kind: 'openai', fallbackModel: 'unexpected-model' };
  Object.defineProperty(primary, 'apiKey', { value: 'test-secret', enumerable: false });
  const modules = {
    'control/settings.js': {
      loadSettings: () => ({ launch: {}, agents: [] }),
      bridgeConfig: () => ({ roles: [], agents: [], reserves: true }),
      bridgeEnv: (_, store) => ({ PRIVATE: store.get('slot') })
    },
    'control/secrets.js': { createSecretStore: () => ({ get: () => 'test-secret' }) },
    'agents/registry.js': {
      prepareAgents: (config, env) => { assert.equal(env.PRIVATE, 'test-secret'); return config; },
      resolveChain: (config, role, context) => { assert.equal(role, 'rp'); selectedConfig = config; selectedContext = context; return [primary]; },
      instructionsFor: () => 'Помни историю разговора.'
    },
    'agents/index.js': { structured: async (agent, req) => { seenAgent = agent; seenRequest = req; return { data: answer() }; } }
  };
  try {
    const runtime = loadMacsRuntime({ macsRoot: root, routingMission: 'Reforger2038', moduleLoader: file => modules[path.relative(root, file).replaceAll('\\', '/')] });
    await runtime.interpret(validateRequest(request()));
    assert.equal(seenAgent.apiKey, 'test-secret');
    assert.equal(seenAgent.model, 'chosen-model');
    assert.equal(seenAgent.fallbackModel, '');
    assert.equal(seenAgent.serverFallback, false);
    assert.equal(selectedConfig.reserves, false);
    assert.equal(selectedContext.mission, 'Reforger2038');
    assert.equal(selectedContext.mode, 'OPENWORLD');
    assert.equal(seenRequest.schema.properties.action.enum.includes('HOLD'), true);
    assert.equal(fs.readFileSync(settingsFile, 'utf8'), before);
    assert.doesNotMatch(JSON.stringify(runtime.descriptor), /test-secret/);
    modules['agents/registry.js'].resolveChain = () => [];
    assert.throws(() => loadMacsRuntime({ macsRoot: root, moduleLoader: file => modules[path.relative(root, file).replaceAll('\\', '/')] }), /disabled/);
  } finally {
    // Only this exact mkdtemp directory under the OS temp directory is removed.
    assert.equal(path.dirname(path.resolve(root)), path.resolve(os.tmpdir()));
    assert.match(path.basename(root), /^reforger-macs-test-/);
    fs.rmSync(root, { recursive: true, force: true });
  }
});

test('CLI stays mock by default and only explicit --live enables configured provider', () => {
  assert.equal(parseArgs([]).live, false);
  assert.equal(parseArgs(['--live', '--macs-root', 'C:/MACS']).live, true);
  assert.equal(parseArgs([]).port, 8098);
  assert.throws(() => parseArgs(['--port', '0']));
  assert.throws(() => parseArgs(['--host', '0.0.0.0']));
  assert.throws(() => loadMacsRuntime({ macsRoot: 'C:/missing-reforger-macs' }), /not found/);
});

test('health reports the build id of the bridge code so a stale running bridge is detectable', async () => {
  const { bridgeBuildId } = require('../bridge/build-id');
  await withServer({}, async ({ base }) => {
    const health = await (await fetch(`${base}/health`)).json();
    assert.match(health.build, /^[a-f0-9]{16}$/);
    assert.equal(health.build, bridgeBuildId());
  });
  const copy = fs.mkdtempSync(path.join(os.tmpdir(), 'reforger-build-id-'));
  try {
    for (const name of fs.readdirSync(path.join(__dirname, '../bridge')).filter(file => file.endsWith('.js'))) fs.copyFileSync(path.join(__dirname, '../bridge', name), path.join(copy, name));
    assert.equal(bridgeBuildId(copy), bridgeBuildId());
    fs.appendFileSync(path.join(copy, 'world-service.js'), '\n// changed\n');
    assert.notEqual(bridgeBuildId(copy), bridgeBuildId());
  } finally { fs.rmSync(copy, { recursive: true, force: true }); }
});
