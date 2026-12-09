'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { randomUUID } = require('node:crypto');

const SESSION_FORMAT = 'war-architect-a3ue-isolated-mp-session-v1';

function equalPboHashes(actual, expected) {
  const actualKeys = Object.keys(actual || {}).sort();
  const expectedKeys = Object.keys(expected || {}).sort();
  return JSON.stringify(actualKeys) === JSON.stringify(expectedKeys)
    && expectedKeys.every(name => String(actual[name]).toLowerCase() === String(expected[name]).toLowerCase());
}

async function prepareAntistasiIsolatedSessionDryRun(input, options = {}) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new Error('Тело запроса должно быть объектом.');
  const allowed = new Set(['missionTemplate', 'port']);
  const unknown = Object.keys(input).filter(key => !allowed.has(key));
  if (unknown.length) throw new Error(`Неизвестные поля запроса: ${unknown.join(', ')}.`);

  const tempRoot = options.tempRoot || os.tmpdir();
  const repoRoot = options.repoRoot || path.resolve(__dirname, '..');
  const defaults = (options.readDefaults || require('./antistasi-isolated-session-defaults').readLatestRuntimeDefaults)(tempRoot);
  const id = (options.id || randomUUID()).replaceAll('-', '');
  if (!/^[a-f0-9]{32}$/i.test(id)) throw new Error('Не удалось создать безопасный идентификатор dry-run.');
  const suffix = id.slice(0, 12);
  const planInput = {
    repoRoot,
    ...defaults,
    missionTemplate: input.missionTemplate || 'Antistasi_Altis.Altis',
    port: input.port,
    profileRoot: path.join(tempRoot, `WA-A3UE-CC-DRYRUN-${suffix}-PROFILES`),
    sessionDirectory: path.join(tempRoot, `WA-A3UE-CC-DRYRUN-${suffix}-SESSION-${suffix}`)
  };
  const plan = (options.buildPlan || require('./antistasi-isolated-session-plan').buildAntistasiIsolatedSessionPlan)(planInput);
  if (plan.launchRequested !== false || !Array.isArray(plan.argv) || plan.argv.includes('-Launch')) {
    throw new Error('Dry-run план содержит запрещённый параметр запуска Arma.');
  }
  const runner = options.runScript;
  if (typeof runner !== 'function') throw new Error('Не настроен изолированный dry-run runner.');
  await runner(plan);

  const sessionPath = path.join(plan.sessionDirectory, 'session.json');
  const sessionStat = fs.lstatSync(plan.sessionDirectory);
  const fileStat = fs.lstatSync(sessionPath);
  if (sessionStat.isSymbolicLink() || fileStat.isSymbolicLink() || !fileStat.isFile()) {
    throw new Error('Результат dry-run содержит недопустимый путь или файл.');
  }
  const record = JSON.parse(fs.readFileSync(sessionPath, 'utf8').replace(/^\uFEFF/, ''));
  if (record.format !== SESSION_FORMAT
      || record.mode !== 'dedicated-server-headless-client-player'
      || record.launchRequested !== false
      || !Array.isArray(record.spawnedProcesses)
      || record.spawnedProcesses.length !== 0
      || path.resolve(record.sessionDirectory || '') !== path.resolve(plan.sessionDirectory)
      || record.missionTemplate !== plan.missionTemplate
      || Number(record.port) !== plan.port
      || !equalPboHashes(record.candidatePboSha256, plan.candidatePboSha256)) {
    throw new Error('Сгенерированный session.json не прошёл проверку dry-run и хешей кандидата.');
  }

  return {
    format: 'war-architect-antistasi-isolated-session-dry-run-v1',
    verified: true,
    launchRequested: false,
    spawnedProcesses: [],
    sessionDirectory: plan.sessionDirectory,
    sessionJson: sessionPath,
    missionTemplate: plan.missionTemplate,
    port: plan.port,
    candidateModDirectory: plan.candidateModDirectory,
    candidateManifest: plan.candidateManifest,
    candidatePboSha256: plan.candidatePboSha256,
    runtimeDefaultsFrom: defaults.sourceSession
  };
}

module.exports = { prepareAntistasiIsolatedSessionDryRun, equalPboHashes };
