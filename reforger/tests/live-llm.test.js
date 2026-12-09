'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { loadMacsRuntime, safeProviderFailure } = require('../bridge/macs-provider');
const { validateRequest, validateReply } = require('../bridge/protocol');
const { CASES, buildRequest, evaluate, parseArgs, runLive } = require('../tools/check-live-llm');

function providerFixture(kind, structured) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-live-provider-'));
  fs.mkdirSync(path.join(root, 'control'));
  fs.writeFileSync(path.join(root, 'control/settings.json'), '{"agents":[],"roles":[]}');
  const modules = {
    'control/settings.js': { loadSettings: () => ({}), bridgeConfig: () => ({}), bridgeEnv: () => ({}) },
    'control/secrets.js': { createSecretStore: () => ({}) },
    'agents/registry.js': { prepareAgents: () => ({}), resolveChain: () => [{ id: 'selected', kind, model: 'chosen-model', apiKey: 'DO_NOT_PRINT' }], instructionsFor: () => '' },
    'agents/index.js': { structured }
  };
  return { runtime: loadMacsRuntime({ macsRoot: root, moduleLoader: file => modules[path.relative(root, file).replaceAll('\\', '/')] }),
    cleanup: () => {
      assert.equal(path.dirname(root), path.resolve(os.tmpdir()));
      assert.match(path.basename(root), /^aw-live-provider-/);
      fs.rmSync(root, { recursive: true, force: true });
    } };
}

function rejectEmptyEnums(schema) {
  if (!schema || typeof schema !== 'object') return;
  if (Array.isArray(schema.enum) && schema.enum.includes('')) throw new Error('Vertex HTTP 400: response_schema enum values cannot be empty');
  for (const value of Object.values(schema)) if (value && typeof value === 'object') rejectEmptyEnums(value);
}

test('Vertex request schema accepts orders and empty native NPC arrays without empty enum literals', async () => {
  const fixture = providerFixture('vertex', async (agent, req) => {
    rejectEmptyEnums(req.schema);
    assert.equal(agent.model, 'chosen-model'); assert.equal(agent.fallbackModel, ''); assert.equal(agent.serverFallback, false);
    const request = JSON.parse(req.user).conversation;
    return { data: { intent: 'conversation', action: 'NONE', recipients: [], targetId: '', say: 'Я больше люблю чай.' }, model: 'chosen-model-served' };
  });
  try {
    for (const id of ['role-hold', 'civilian-chat']) {
      const request = validateRequest(buildRequest(CASES.find(x => x.id === id), 'test-live'));
      const proposal = await fixture.runtime.interpret(request);
      assert.equal(validateReply(proposal, request).action, 'NONE');
      assert.equal(fixture.runtime.getLastCall().actualModel, 'chosen-model-served');
      assert.doesNotMatch(JSON.stringify(fixture.runtime.getLastCall()), /DO_NOT_PRINT/);
    }
  } finally { fixture.cleanup(); }
});

test('provider failures retain useful classified diagnostics without secrets or bodies', async () => {
  const fixture = providerFixture('vertex', async () => { throw new Error('example HTTP 403: Bearer DO_NOT_PRINT raw upstream body'); });
  try {
    await assert.rejects(fixture.runtime.interpret(validateRequest(buildRequest(CASES[0], 'failed'))));
    assert.deepEqual(fixture.runtime.getLastCall().error, { code: 'UPSTREAM_HTTP', httpStatus: 403 });
    assert.doesNotMatch(JSON.stringify(fixture.runtime.getLastCall()), /DO_NOT_PRINT|Bearer|raw upstream|example/);
    assert.deepEqual(safeProviderFailure(new Error('timed out after 20000 ms; secret')), { code: 'UPSTREAM_TIMEOUT' });
  } finally { fixture.cleanup(); }
});

test('local civilian identity is explicit and distinct from the SOF player', async () => {
  const fixture = providerFixture('vertex', async (_, req) => {
    const payload = JSON.parse(req.user);
    assert.equal(payload.characterContext.currentSpeaker.role, 'civilian');
    assert.equal(payload.characterContext.currentSpeaker.identity, payload.conversation.context.speaker);
    assert.match(req.system, /не сочиняй/i);
    return { data: { intent: 'conversation', action: 'NONE', recipients: [], targetId: '', say: 'У меня дома кот.' }, model: 'chosen-model' };
  });
  try { await fixture.runtime.interpret(validateRequest(buildRequest(CASES.find(c => c.id === 'civilian-chat'), 'civilian-test'))); }
  finally { fixture.cleanup(); }
});

test('live harness requires explicit authorization and scores exact subsets, not mere HTTP success', async () => {
  assert.equal(parseArgs([]).live, false);
  await assert.rejects(runLive({ live: false }), /EXPLICIT_LIVE_REQUIRED/);
  assert.throws(() => parseArgs(['--cases', 'civilian-history']), /HISTORY_REQUIRES/);
  const c = CASES.find(x => x.id === 'two-specialists');
  const good = { intent: 'order', action: 'MOVE', recipients: ['R5', 'R3'], targetId: 'OBJECTIVE', say: 'Выдвигаемся вдвоём к пункту.' };
  assert.deepEqual(evaluate(c, good, 200), []);
  assert.ok(evaluate(c, { ...good, recipients: ['R3'] }, 200).some(x => x.startsWith('recipients:')));
  assert.ok(evaluate(c, good, 502).some(x => x.startsWith('HTTP_')));
  const memory = CASES.find(x => x.id === 'civilian-history');
  assert.ok(evaluate(memory, { intent: 'conversation', action: 'NONE', recipients: [], targetId: '', say: 'Не помню.' }, 200).includes('conversation_memory_missing'));
});
