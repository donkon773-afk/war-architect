'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { prepareAntistasiIsolatedSessionDryRun } = require('../control-center/antistasi-isolated-session-dry-run');

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-antistasi-cc-dryrun-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const hashes = {
    'wa_a3ue_ai.pbo': 'a'.repeat(64),
    'wa_a3ue_air.pbo': 'b'.repeat(64),
    'wa_a3ue_fires.pbo': 'c'.repeat(64),
    'wa_a3ue_integration.pbo': 'd'.repeat(64)
  };
  const sessionDirectory = path.join(root, 'WA-A3UE-CC-DRYRUN-abc123-SESSION-abc123');
  const plan = {
    launchRequested: false,
    argv: [],
    sessionDirectory,
    missionTemplate: 'Antistasi_Altis.Altis',
    port: 23701,
    candidateModDirectory: path.join(root, 'candidate'),
    candidateManifest: path.join(root, 'candidate-report.json'),
    candidatePboSha256: hashes
  };
  const defaults = { sourceSession: 'source-session' };
  return { root, hashes, sessionDirectory, plan, defaults };
}

function optionsFor(fx, mutateRecord) {
  return {
    tempRoot: fx.root,
    id: 'abc123abc123abc123abc123abc123ab',
    readDefaults: () => fx.defaults,
    buildPlan: input => {
      assert.equal(input.missionTemplate, 'Antistasi_Altis.Altis');
      assert.equal(input.port, 23701);
      return fx.plan;
    },
    runScript: async plan => {
      assert.equal(plan, fx.plan);
      fs.mkdirSync(plan.sessionDirectory, { recursive: true });
      const record = {
        format: 'war-architect-a3ue-isolated-mp-session-v1',
        mode: 'dedicated-server-headless-client-player',
        launchRequested: false,
        spawnedProcesses: [],
        sessionDirectory: plan.sessionDirectory,
        missionTemplate: plan.missionTemplate,
        port: plan.port,
        candidatePboSha256: structuredClone(plan.candidatePboSha256)
      };
      mutateRecord?.(record);
      fs.writeFileSync(path.join(plan.sessionDirectory, 'session.json'), JSON.stringify(record));
    }
  };
}

test('verified dry-run returns session identity and pinned candidate hashes', async t => {
  const fx = fixture(t);
  const result = await prepareAntistasiIsolatedSessionDryRun({ missionTemplate: 'Antistasi_Altis.Altis', port: 23701 }, optionsFor(fx));

  assert.equal(result.verified, true);
  assert.equal(result.launchRequested, false);
  assert.deepEqual(result.spawnedProcesses, []);
  assert.equal(result.sessionDirectory, fx.sessionDirectory);
  assert.equal(result.runtimeDefaultsFrom, 'source-session');
  assert.deepEqual(result.candidatePboSha256, fx.hashes);
});

test('dry-run rejects client supplied runtime paths or launch overrides before running', async t => {
  const fx = fixture(t);
  let ran = false;
  const options = optionsFor(fx);
  options.runScript = async () => { ran = true; };

  await assert.rejects(
    prepareAntistasiIsolatedSessionDryRun({ port: 23701, sessionDirectory: 'C:\\game', launch: true }, options),
    /Неизвестные поля запроса/
  );
  assert.equal(ran, false);
});

test('dry-run refuses a plan builder result containing the Arma launch switch', async t => {
  const fx = fixture(t);
  const options = optionsFor(fx);
  options.buildPlan = () => ({ ...fx.plan, launchRequested: true, argv: ['-Launch'] });
  let ran = false;
  options.runScript = async () => { ran = true; };
  await assert.rejects(
    prepareAntistasiIsolatedSessionDryRun({ port: 23701 }, options),
    /запуска Arma/
  );
  assert.equal(ran, false);
});

test('dry-run fails closed if session output requests launch or reports processes', async t => {
  const fx = fixture(t);
  await assert.rejects(
    prepareAntistasiIsolatedSessionDryRun({ port: 23701 }, optionsFor(fx, record => {
      record.launchRequested = true;
      record.spawnedProcesses.push({ role: 'server', pid: 1234 });
    })),
    /не прошёл проверку dry-run/
  );
});

test('dry-run fails closed if generated candidate hashes do not match the verified plan', async t => {
  const fx = fixture(t);
  await assert.rejects(
    prepareAntistasiIsolatedSessionDryRun({ port: 23701 }, optionsFor(fx, record => {
      record.candidatePboSha256['wa_a3ue_ai.pbo'] = 'f'.repeat(64);
    })),
    /не прошёл проверку dry-run/
  );
});
