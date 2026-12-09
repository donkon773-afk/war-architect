'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { loadA3UEConfig, validateA3UEConfig } = require('../bridge/a3ue-config');
const { createA3UERuntime, safeLog } = require('../bridge/start-a3ue');
const { encodeRequest, OUT_SECTION } = require('../bridge/a3ue-protocol');
const { toSqfValue } = require('../bridge/protocol');

async function tempDir(t) {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'wa-a3ue-runtime-'));
  t.after(() => fs.rm(dir, { recursive: true, force: true }));
  return dir;
}

function validConfig(iniFolder) {
  return {
    enabled: true,
    transport: { iniFolder, pollMs: 100 },
    models: {
      STRATEGIC: { baseUrl: 'https://strategic.invalid/v1', model: 'strategic-model', apiKey: 'test-secret-strategic' },
      TACTICAL: { baseUrl: 'http://127.0.0.1:1234/v1', model: 'tactical-model', apiKey: 'test-secret-tactical' },
      REACTIVE: { baseUrl: 'https://reactive.invalid/v1', model: 'reactive-fast', apiKey: 'test-secret-reactive' }
    },
    limits: { maxPending: 2, deadlineMs: 5000, writeReserveMs: 500, maxHandled: 64 },
    logging: { enabled: true, maxEventsPerMinute: 3 }
  };
}

test('defaults disabled without WA_A3UE_CONFIG and does not attempt a config read', async () => {
  let reads = 0;
  const config = await loadA3UEConfig({ env: {}, readFile: async () => { reads++; throw new Error('unexpected read'); }, stat: async () => { reads++; throw new Error('unexpected stat'); } });
  assert.deepEqual(config, { enabled: false, sourcePath: null });
  assert.equal(reads, 0);
  const runtime = createA3UERuntime({ config });
  assert.deepEqual(await runtime.start(), { status: 'disabled' });
});

test('loads only the path named by WA_A3UE_CONFIG and returns the three validated tiers', async t => {
  const dir = await tempDir(t);
  const configPath = path.join(dir, 'fake-config.json');
  const configFile = validConfig(dir);
  await fs.writeFile(configPath, JSON.stringify(configFile), 'utf8');
  const loaded = await loadA3UEConfig({ env: { WA_A3UE_CONFIG: configPath } });
  assert.equal(loaded.enabled, true);
  assert.equal(loaded.sourcePath, configPath);
  assert.deepEqual(Object.keys(loaded.models), ['STRATEGIC', 'TACTICAL', 'REACTIVE']);
  assert.equal(loaded.models.REACTIVE.model, 'reactive-fast');
  assert.equal(loaded.models.STRATEGIC.apiKey, 'test-secret-strategic');
});

test('validates bounded limits and rejects unbounded or incomplete tier configuration', () => {
  const base = validConfig(path.join(os.tmpdir(), 'fake-ini-folder'));
  assert.throws(() => validateA3UEConfig({ ...base, limits: { ...base.limits, maxPending: 100 } }), error => error.code === 'invalid_max_pending');
  const missingTier = structuredClone(base);
  delete missingTier.models.REACTIVE;
  assert.throws(() => validateA3UEConfig(missingTier), error => error.code === 'invalid_reactive_model');
  const extraTier = structuredClone(base);
  extraTier.models.DEFAULT = { baseUrl: 'https://invalid.test', model: 'default' };
  assert.throws(() => validateA3UEConfig(extraTier), error => error.code === 'invalid_models');
});

test('routes each tier through injected completion without network or INI writes', async t => {
  const dir = await tempDir(t);
  const config = validConfig(dir);
  const completedModels = [];
  const writtenKeys = [];
  let outbox = `[${OUT_SECTION}]\r\n`;
  const runtime = createA3UERuntime({
    config,
    configPath: path.join(dir, 'fake-config.json'),
    logWrite: () => {},
    lockDirectory: path.join(dir, 'locks'),
    completion: async (_request, model) => {
      completedModels.push(model.model);
      return { actions: [], summary: 'test completion' };
    },
    readFile: async () => outbox,
    writeResponse: async (_file, _section, key) => { writtenKeys.push(key); }
  });

  for (const [index, tier] of ['STRATEGIC', 'TACTICAL', 'REACTIVE'].entries()) {
    await runtime.bridge.initialize();
    const request = {
      sessionId: 'session-test', requestId: `request-${index}`, missionEpoch: 1, commandEpoch: index,
      side: 'WEST', tier, stateRevision: index, snapshotServerTime: 10, expiresAtServerTime: 50, snapshot: []
    };
    const encoded = toSqfValue(encodeRequest(request));
    outbox = `[${OUT_SECTION}]\r\n${request.requestId} = ${encoded}\r\n`;
    const result = await runtime.bridge.pollOnce();
    assert.equal(result.results[0].status, 'written');
  }
  runtime.stop();
  assert.deepEqual(completedModels, ['strategic-model', 'tactical-model', 'reactive-fast']);
  assert.deepEqual(writtenKeys, ['request-0', 'request-1', 'request-2']);
});

test('prevents a duplicate runtime for the same config path and releases the lock', async t => {
  const dir = await tempDir(t);
  const configPath = path.join(dir, 'fake-config.json');
  const lockDirectory = path.join(dir, 'locks');
  const config = validConfig(dir);
  const dependencies = { lockDirectory, readFile: async () => `[${OUT_SECTION}]\r\n`, logWrite: () => {} };
  const first = createA3UERuntime({ config, configPath, ...dependencies });
  const second = createA3UERuntime({ config, configPath, ...dependencies });
  assert.deepEqual(await first.start(), { status: 'started' });
  await assert.rejects(second.start(), error => error.code === 'instance_already_running');
  first.stop();
  assert.deepEqual(await second.start(), { status: 'started' });
  second.stop();
});

test('bounds logging rate and accepts only non-sensitive allowlisted fields', () => {
  let clock = 1000;
  const lines = [];
  const log = safeLog({ enabled: true, maxEventsPerMinute: 1 }, { now: () => clock, write: line => lines.push(line) });
  log('a3ue_model_failed', { requestId: 'request-1', code: 'deadline', durationMs: 12, apiKey: 'test-secret', prompt: 'sensitive text' });
  log('a3ue_model_failed', { requestId: 'request-2', code: 'model_failed' });
  assert.equal(lines.length, 1);
  assert.deepEqual(JSON.parse(lines[0]), { event: 'a3ue_model_failed', requestId: 'request-1', code: 'deadline', durationMs: 12 });
  assert.equal(lines[0].includes('test-secret'), false);
  assert.equal(lines[0].includes('sensitive text'), false);
  clock += 60001;
  log('a3ue_bridge_started');
  assert.equal(lines.length, 2);
});

