'use strict';

// Isolated SP engine/UI acceptance. No player profile or existing scenario is reused.
// node tools/run-acw-qa.js [--hidden | --direct] [--rhs] [--zen] [--save-load] [--minutes 8]
// --hidden uses a separate Windows desktop and may run alongside the player's Arma.
const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');
const {ROOT, SOURCE, OUT, SHELL, packMission, sha256, stamp} = require('./build-acw');
const {resolveArmaRoot, selectMods} = require('./start-acw');
const {missionInitArg, launchClient} = require('./start-australia2038');
const {assertNoArmaProcesses, readArmaProcesses, modParameterLine} = require('./run-becti-engine-audit');

const QA_NAME = 'ACW_QA.australia';
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const REQUIRED_CHECKS = ['ZEUS_ASSIGNED', 'ZEUS_OPEN_INTERFACE', 'ZEUS_EXISTING_VEHICLE', 'ZEUS_EXISTING_PROP',
  'ZEUS_EXISTING_UNIT', 'ZEUS_ATTRIBUTES_VEHICLE', 'ZEUS_ATTRIBUTES_PROP', 'ZEUS_ATTRIBUTES_UNIT',
  'ZEUS_UI_DAMAGE_EDIT', 'ZEUS_UI_FUEL_EDIT', 'ZEUS_REOPEN', 'ZEUS_INVENTORY_CACHE',
  'ZEUS_PROP_INVALID_REJECTED', 'ZEUS_PROP_UI_POSITION', 'ZEUS_PROP_UI_DIRECTION', 'ZEUS_PROP_UI_DAMAGE', 'ZEUS_PROP_UI_FLAGS', 'ZEUS_UI_CLOSED',
  'CONTRACT_AIRLIFT_PHYSICAL_COMPLETE', 'CONTRACT_AIRLIFT_REWARD'];
const REQUIRED_CONTRACT_CHECKS = ['RESCUE','SUPPLY','EOD','RECON','DEFEND','SEAD','INTERCEPT','CSAR','AIRLIFT']
  .flatMap(name => [`CONTRACT_${name}_PHYSICAL_COMPLETE`, `CONTRACT_${name}_REWARD`]);
const REQUIRED_SAVE_CHECKS = ['SAVE_LOADED_EVENT', 'SAVE_MATCHING_SNAPSHOT', 'SAVE_WRITE_STARTED', 'SAVE_WRITE_FINISHED',
  'SAVE_SCORE', 'SAVE_INTEL', 'SAVE_TARGETS_DEAD', 'SAVE_ASSET_COUNT', 'SAVE_ASSET_OWNERSHIP',
  'SAVE_GROUP_COUNT', 'SAVE_GROUP_OWNERSHIP', 'SAVE_NO_REINITIALIZATION', 'SAVE_ZEUS_ASSIGNMENT',
  'SAVE_ZEUS_SERVER_LOOP', 'SAVE_ZEUS_CLIENT_LOOP', 'SAVE_CAMPAIGN_LOOP', 'SAVE_HIGH_COMMAND',
  'SAVE_OPEN_UI', 'SAVE_OPEN_ZEUS', 'SAVE_ZEUS_ATTRIBUTES', 'SAVE_KEYS_REATTACHED',
  'FINAL_READY_AFTER_LOAD', 'FINAL_180_SECONDS', 'FINAL_WAVES', 'FINAL_VICTORY',
  'FINAL_TASKS', 'FINAL_REWARD', 'FINAL_REWARD_ONCE', 'FINAL_FREEPLAY'];

// This is Windows CreateProcess quoting, never shell text.
function quoteWindowsArgument(value) {
  return '"' + String(value).replace(/(\\*)"/g, '$1$1\\"').replace(/(\\+)$/, '$1$1') + '"';
}

function assertSteamRunning() {
  const result = cp.spawnSync('tasklist.exe', ['/FI', 'IMAGENAME eq steam.exe', '/FO', 'CSV', '/NH'],
    {encoding: 'utf8', windowsHide: true, timeout: 10000});
  if (result.error || result.status !== 0 || !/^"steam\.exe",/im.test(result.stdout || '')) {
    throw Error('Hidden QA requires an already running Steam session; it will not open Steam or its launcher');
  }
}

function startHiddenClient(armaRoot, args, run) {
  assertSteamRunning();
  const executable = path.join(armaRoot, 'arma3_x64.exe');
  const hiddenArgs = ['-multirun', '-noSound', '-cpuCount=2', '-exThreads=1', '-maxMem=4096', ...args];
  const launcher = cp.spawn(SHELL, ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'acw-hidden-desktop-run.ps1')], {
    cwd: armaRoot, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'],
    env: {...process.env, SteamAppId: '107410', SteamGameId: '107410', A38QA_EXE: executable,
      A38QA_ARGS: hiddenArgs.map(quoteWindowsArgument).join(' '), A38QA_CWD: armaRoot}
  });
  let output = '';
  launcher.stdout.on('data', chunk => {
    output += chunk.toString();
    fs.appendFileSync(path.join(run, 'hidden-launcher.log'), chunk);
  });
  launcher.stderr.on('data', chunk => {fs.appendFileSync(path.join(run, 'hidden-launcher.log'), chunk);});
  return {launcher, executable, readPid: () => Number(output.match(/PID=(\d+)/)?.[1]) || null};
}

function configureHiddenProfile(profile, run) {
  const user = path.join(profile, 'Users', 'ACW_QA');
  fs.mkdirSync(user, {recursive: true});
  fs.writeFileSync(path.join(user, 'ACW_QA.Arma3Profile'),
    'version=2;\nsceneComplexity=100000;\nshadowZDistance=0;\nviewDistance=600;\npreferredObjectViewDistance=400;\nterrainGrid=50;\n');
  const cfg = path.join(run, 'hidden-graphics.cfg');
  fs.writeFileSync(cfg, 'language="English";\nWindowed=1;\nwinX=0;\nwinY=0;\nwinWidth=800;\nwinHeight=600;\n' +
    'winDefWidth=800;\nwinDefHeight=600;\nfullScreenWidth=800;\nfullScreenHeight=600;\nrenderWidth=800;\nrenderHeight=600;\n' +
    'multiSampleCount=1;\nmultiSampleQuality=0;\nparticlesQuality=0;\ncloudsQuality=0;\npipQuality=0;\ndynamicLightsQuality=0;\n' +
    'PPAA=0;\nppSSAO=0;\nppCaustics=0;\nppHaze=0;\nppBloom=0;\nppRotBlur=0;\nppRadialBlur=0;\nppDOF=0;\n' +
    'vsync=0;\nGPU_MaxFramesAhead=1;\nGPU_DetectedFramesAhead=1;\n');
  return cfg;
}

function setQaResourceBudget(identity, par, armaRoot) {
  // Address exactly the owned QA PID and verify both its unique parameter file and executable again.
  const script = '$ErrorActionPreference="Stop"; $qaId=[int]$env:ACW_QA_PID; ' +
    '$qaCim=Get-CimInstance Win32_Process -Filter ("ProcessId="+$qaId); ' +
    'if(!$qaCim -or !$qaCim.CommandLine.Contains($env:ACW_QA_PARAMS) -or $qaCim.ExecutablePath -ne $env:ACW_QA_EXE){throw "QA process identity changed"}; ' +
    '$qaProcess=Get-Process -Id $qaId; $qaProcess.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal; ' +
    '$qaAllowed=$qaProcess.ProcessorAffinity.ToInt64(); $qaBits=@(); ' +
    'for($qaBit=0;$qaBit -lt 63;$qaBit++){if(($qaAllowed -band ([long]1 -shl $qaBit)) -ne 0){$qaBits+=$qaBit}}; ' +
    '$qaMask=[long]0; foreach($qaBit in ($qaBits | Select-Object -Last 2)){$qaMask=$qaMask -bor ([long]1 -shl $qaBit)}; ' +
    'if($qaMask -gt 0){$qaProcess.ProcessorAffinity=[IntPtr]$qaMask}; ' +
    '[pscustomobject]@{Id=$qaId;Priority=$qaProcess.PriorityClass.ToString();Affinity=$qaProcess.ProcessorAffinity.ToInt64()} | ConvertTo-Json -Compress';
  const result = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-Command', script], {
    encoding: 'utf8', windowsHide: true, timeout: 10000,
    env: {...process.env, ACW_QA_PID: String(identity.ProcessId), ACW_QA_PARAMS: par, ACW_QA_EXE: path.join(armaRoot, 'arma3_x64.exe')}
  });
  if (result.error || result.status !== 0) throw Error('Cannot apply the isolated QA resource limit: ' + (result.error?.message || result.stderr));
  return JSON.parse(result.stdout);
}

function findQaProcess(par, armaRoot) {
  const script = '$ErrorActionPreference="Stop"; Get-CimInstance Win32_Process -Filter "Name=\'arma3_x64.exe\'" | ' +
    'Where-Object { $_.CommandLine -and $_.CommandLine.Contains($env:ACW_QA_PARAMS) -and $_.ExecutablePath -eq $env:ACW_QA_EXE } | ' +
    'Select-Object ProcessId,CreationDate,ExecutablePath | ConvertTo-Json -Compress';
  const result = cp.spawnSync(SHELL, ['-NoProfile', '-NonInteractive', '-Command', script],
    {env: {...process.env, ACW_QA_PARAMS: par, ACW_QA_EXE: path.join(armaRoot, 'arma3_x64.exe')}, encoding: 'utf8', windowsHide: true, timeout: 10000});
  if (result.error || result.status !== 0) throw Error('Cannot identify QA process: ' + (result.error?.message || result.stderr));
  if (!result.stdout.trim()) return null;
  const candidates = [JSON.parse(result.stdout)].flat();
  if (candidates.length !== 1) throw Error('Multiple processes use the isolated QA parameters; refusing automatic cleanup');
  return candidates[0];
}

function sameProcess(a, b) {
  return Boolean(a && b && a.ProcessId === b.ProcessId && a.CreationDate === b.CreationDate && a.ExecutablePath === b.ExecutablePath);
}

function buildQa(run, {saveLoad = false, contractsOnly = false} = {}) {
  const source = path.join(run, QA_NAME);
  if (fs.existsSync(source)) throw Error('QA source path already exists: ' + source);
  fs.cpSync(SOURCE, source, {recursive: true, errorOnExist: true, force: false});
  fs.mkdirSync(path.join(source, 'tests'), {recursive: true});
  const suites = contractsOnly ? ['acw-contracts-bootstrap.sqf', 'acw-contracts-qa.sqf', 'acw-qa-watchdog.sqf'] :
    ['acw-client-qa.sqf', 'acw-zeus-qa.sqf', 'acw-contracts-qa.sqf', 'acw-campaign-qa.sqf', 'acw-qa-watchdog.sqf', ...(saveLoad ? ['acw-save-qa.sqf','acw-finale-qa.sqf'] : [])];
  for (const name of suites) {
    const test = path.join(ROOT, 'tests', name);
    if (!fs.existsSync(test)) throw Error('QA suite not ready: ' + test);
    fs.copyFileSync(test, path.join(source, name));
    fs.copyFileSync(test, path.join(source, 'tests', name));
  }
  fs.appendFileSync(path.join(source, 'acw', 'functions.hpp'), '\nclass ACW_QAProbe { class Probe { class watchdog {file="acw-qa-watchdog.sqf";preInit=1;}; }; };\n');
  if (saveLoad) fs.appendFileSync(path.join(source, 'acw', 'functions.hpp'), '\nclass ACW_SaveQA { class QA { class saveProbe {file="acw-save-qa.sqf";preInit=1;}; }; };\n');
  fs.appendFileSync(path.join(source, 'init.sqf'), `\nACW_QA_saveEnabled=${saveLoad};\nif (hasInterface) then {[] execVM "${contractsOnly ? 'acw-contracts-bootstrap.sqf' : 'acw-client-qa.sqf'}";};\n`);
  const pbo = path.join(run, QA_NAME + '.pbo');
  const packed = packMission(source, pbo);
  return {source, pbo, ...packed};
}

function parseReport(text, {saveLoad = false, contractsOnly = false} = {}) {
  const lines = text.split(/\r?\n/);
  const qa = lines.filter(line => line.includes('[ACW][QA]'));
  const checks = qa.map(line => line.match(/\[ACW\]\[QA\]\s+(PASS|FAIL)\s+([A-Z0-9_]+)/)).filter(Boolean)
    .map(match => ({name: match[2], passed: match[1] === 'PASS'}));
  const required = contractsOnly ? REQUIRED_CONTRACT_CHECKS : [...REQUIRED_CHECKS, ...(saveLoad ? REQUIRED_SAVE_CHECKS : [])];
  const missing = required.filter(name => !checks.some(check => check.name === name));
  const ownErrors = [], externalErrors = [];
  lines.forEach((line, i) => {
    if (!/Error in expression|ErrorMessage:|Error loading|Cannot load mission|Cannot create non-ai vehicle|Bad vehicle type/i.test(line)) return;
    const block = [line];
    for (const next of lines.slice(i + 1, i + 24)) {
      if (/Error in expression|ErrorMessage:/i.test(next)) break;
      // A later diagnostic is not part of this stack trace. Otherwise an engine
      // particle error is attributed to ACW merely because a PASS follows it.
      if (/^\s*\d+:\d+:\d+\s+"\[ACW\]\[QA\]\s+(?:PASS|FAIL|DONE)\b/.test(next)) break;
      block.push(next);
      if (/\bFile .+?, line \d+/i.test(next)) break;
    }
    const message = block.join('\n');
    (/\bACW_|\bACW\b|Australia_CivilWar_2035|[\\/]acw[\\/]|[\\/]DCW[\\/]|[\\/]__cur_(?:sp|mp)\./i.test(message) ? ownErrors : externalErrors).push(message);
  });
  return {done: qa.some(line => /\[ACW\]\[QA\]\s+DONE(?:\s|$|\")/.test(line)), checks,
    failed: checks.filter(check => !check.passed).map(check => check.name), missing,
    ownErrors: [...new Set(ownErrors)], externalErrors: [...new Set(externalErrors)], qa};
}

async function removeMatchingPbo(file, expectedHash) {
  for (let attempt = 0; attempt < 3; attempt++) {
    if (!fs.existsSync(file)) return {removed: true, alreadyAbsent: true};
    if (sha256(fs.readFileSync(file)) !== expectedHash) return {removed: false, reason: 'PBO changed since QA installation; preserved'};
    try {fs.unlinkSync(file); return {removed: true};}
    catch (error) {
      if (!['EPERM', 'EBUSY', 'EACCES'].includes(error.code) || attempt === 2) throw error;
      await sleep(5000);
    }
  }
}

async function main() {
  const hidden = process.argv.includes('--hidden');
  const saveLoad = process.argv.includes('--save-load');
  const contractsOnly = process.argv.includes('--contracts-only');
  if (saveLoad && contractsOnly) throw Error('--contracts-only runs separately from --save-load');
  if (hidden && process.platform !== 'win32') throw Error('--hidden requires Windows desktops');
  const minuteAt = process.argv.indexOf('--minutes');
  const minutes = minuteAt >= 0 ? Number(process.argv[minuteAt + 1]) : 8;
  if (!Number.isFinite(minutes) || minutes < 1 || minutes > 10) throw Error('--minutes must be between 1 and 10');
  if (hidden) assertSteamRunning();
  else assertNoArmaProcesses(readArmaProcesses());
  const armaRoot = resolveArmaRoot();
  const selected = selectMods(armaRoot, {rhs: process.argv.includes('--rhs'), zen: process.argv.includes('--zen')});
  const installed = path.join(armaRoot, 'Missions', QA_NAME + '.pbo');
  if (fs.existsSync(installed)) throw Error('Temporary QA PBO already exists; preserve it and inspect the previous QA report: ' + installed);
  const run = path.join(OUT, 'qa-sessions', stamp());
  const profile = path.join(run, 'profile');
  fs.mkdirSync(profile, {recursive: true});
  const graphics = hidden ? configureHiddenProfile(profile, run) : null;
  const qaBuild = buildQa(run, {saveLoad, contractsOnly});
  const par = path.join(run, 'mods.txt');
  fs.writeFileSync(par, modParameterLine(selected.mods, armaRoot));
  if (!hidden) assertNoArmaProcesses(readArmaProcesses());
  fs.mkdirSync(path.dirname(installed), {recursive: true});
  fs.copyFileSync(qaBuild.pbo, installed, fs.constants.COPYFILE_EXCL);
  if (sha256(fs.readFileSync(installed)) !== qaBuild.sha256) throw Error('QA PBO copy checksum mismatch');
  const started = Date.now();
  const args = ['-noSplash', '-skipIntro', '-noPause', '-window', '-world=empty', '-showScriptErrors',
    '-profiles=' + profile, '-name=ACW_QA', '-par=' + par, missionInitArg(QA_NAME, true)];
  if (graphics) args.push('-cfg=' + graphics);
  let observedProcess = null, rpt = null, rptText = '', launchError = null, failure = null, completed = false, timedOut = false;
  let launcher = null, hiddenLaunch = null, resourceBudget = null;
  let cleanup = {processStopped: false, pbo: null, error: null};
  const state = {startedAt: new Date(started).toISOString(), run, profile, installed, source: qaBuild.source,
    pboSha256: qaBuild.sha256, mods: selected.selected, skippedMods: selected.skipped, minutes, hidden, graphics, saveLoad, contractsOnly};
  fs.writeFileSync(path.join(run, 'state.json'), JSON.stringify(state, null, 2) + '\n');
  console.log(JSON.stringify({event: 'QA_STARTED', run, profile, mods: selected.selected.map(mod => mod.name), minutes, hidden, saveLoad}));
  try {
    if (hidden) {
      hiddenLaunch = startHiddenClient(armaRoot, args, run);
      launcher = hiddenLaunch.launcher;
    } else launcher = launchClient(armaRoot, args, process.argv.includes('--direct')).launcher;
    launcher.once('error', error => {launchError = error;});
    while (Date.now() - started < minutes * 60000) {
      await sleep(5000);
      if (launchError) throw launchError;
      const current = findQaProcess(par, armaRoot);
      if (current && !observedProcess) {
        if (hidden && hiddenLaunch.readPid() !== current.ProcessId) throw Error('Hidden launcher PID does not match the isolated QA process');
        observedProcess = current;
        if (hidden) {
          resourceBudget = setQaResourceBudget(current, par, armaRoot);
          fs.writeFileSync(path.join(run, 'resource-budget.json'), JSON.stringify(resourceBudget, null, 2) + '\n');
        }
        fs.writeFileSync(path.join(run, 'process.json'), JSON.stringify(current, null, 2) + '\n');
        console.log(JSON.stringify({event: 'QA_CLIENT', pid: current.ProcessId}));
      }
      if (!rpt) {
        const logs = fs.readdirSync(profile).filter(name => /\.rpt$/i.test(name)).map(name => path.join(profile, name));
        rpt = logs.find(file => fs.readFileSync(file, 'utf8').includes(par)) || null;
      }
      if (rpt) {
        rptText = fs.readFileSync(rpt, 'utf8');
        if (parseReport(rptText, {saveLoad, contractsOnly}).done) {completed = true; break;}
      }
      if (observedProcess && !sameProcess(current, observedProcess)) throw Error('Isolated QA client exited before DONE');
      if (hidden && !current && launcher.exitCode !== null) throw Error('Hidden launcher exited before QA started; inspect hidden-launcher.log');
      if (!current && Date.now() - started > 90000) throw Error('No isolated QA client appeared within 90 seconds');
    }
    timedOut = !completed && Date.now() - started >= minutes * 60000;
  } catch (error) {failure = error.stack || error.message;}
  finally {
    try {
      const current = findQaProcess(par, armaRoot);
      if (current && !observedProcess) {
        if (hidden && hiddenLaunch?.readPid() !== current.ProcessId) throw Error('Hidden QA PID was not confirmed by its launcher; process and PBO preserved');
        observedProcess = current;
      }
      if (current && sameProcess(current, observedProcess)) {
        process.kill(current.ProcessId);
        await sleep(5000);
        const remaining = findQaProcess(par, armaRoot);
        if (sameProcess(remaining, current)) throw Error('Matching QA client is still running; temporary PBO preserved');
        cleanup.processStopped = true;
      } else if (current) throw Error('QA process identity changed; process and temporary PBO preserved');
      else cleanup.processStopped = true;
      cleanup.pbo = await removeMatchingPbo(installed, qaBuild.sha256);
      // This is our own PowerShell child, holding only the hidden desktop handle.
      if (hidden && launcher && launcher.exitCode === null && launcher.signalCode === null) launcher.kill();
    } catch (error) {cleanup.error = error.message;}
  }
  if (rpt) rptText = fs.readFileSync(rpt, 'utf8');
  const parsed = parseReport(rptText, {saveLoad, contractsOnly});
  const success = parsed.done && !parsed.failed.length && !parsed.missing.length && !parsed.ownErrors.length && !failure && !timedOut && !cleanup.error && cleanup.pbo?.removed;
  const report = {...state, finishedAt: new Date().toISOString(), elapsedSeconds: Math.round((Date.now() - started) / 1000), rpt,
    success: Boolean(success), timedOut, failure, cleanup, resourceBudget, ...parsed};
  fs.writeFileSync(path.join(run, 'qa-report.json'), JSON.stringify(report, null, 2) + '\n');
  const readable = [`rpt: ${rpt}`, `success: ${Boolean(success)}`, `done: ${parsed.done}`, `elapsed seconds: ${report.elapsedSeconds}`,
    `checks: ${parsed.checks.length}`, `failed: ${parsed.failed.join(', ') || 'none'}`, `missing: ${parsed.missing.join(', ') || 'none'}`,
    `mission script error blocks: ${parsed.ownErrors.length}`, `external error blocks: ${parsed.externalErrors.length}`,
    `cleanup: ${JSON.stringify(cleanup)}`, `failure: ${failure || 'none'}`, '', ...parsed.qa,
    '', 'Mission errors:', ...parsed.ownErrors, '', 'External errors:', ...parsed.externalErrors].join('\n');
  fs.writeFileSync(path.join(run, 'qa-report.txt'), readable + '\n');
  fs.writeFileSync(path.join(OUT, 'qa-latest.json'), JSON.stringify({run, report: path.join(run, 'qa-report.json'), success: Boolean(success)}, null, 2) + '\n');
  console.log(JSON.stringify({event: 'QA_FINISHED', success: Boolean(success), run, rpt, checks: parsed.checks.length,
    failed: parsed.failed, missing: parsed.missing, ownErrors: parsed.ownErrors.length, externalErrors: parsed.externalErrors.length, cleanup, failure}, null, 2));
  if (!success) process.exitCode = 2;
  return report;
}

if (require.main === module) main().catch(error => {console.error(error.stack); process.exitCode = 1;});
module.exports = {QA_NAME, REQUIRED_CHECKS, REQUIRED_SAVE_CHECKS, quoteWindowsArgument, assertSteamRunning, startHiddenClient, configureHiddenProfile,
  setQaResourceBudget, findQaProcess, sameProcess, buildQa, parseReport, removeMatchingPbo, main};
