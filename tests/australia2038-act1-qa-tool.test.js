'use strict';
// The tool of the first engine run of Act I: what it may start, what it changes in the copy, how it reads the RPT.
const test = require('node:test'), assert = require('node:assert');
const fs = require('node:fs'), path = require('node:path');
const {standInText, parseRpt, QA_PREFIX, SERVER_EXE} = require('../tools/run-act1-server-qa');

const toolPath = path.join(__dirname, '..', 'tools', 'run-act1-server-qa.js');
const tool = fs.readFileSync(toolPath, 'utf8');
const launcher = fs.readFileSync(path.join(__dirname, '..', 'tools', 'hidden-desktop-run.ps1'), 'utf8');
const harness = fs.readFileSync(path.join(__dirname, 'australia2038-act1-native.sqf'), 'utf8');

test('only the dedicated server is ever started, on a desktop nobody sees', () => {
 assert.equal(SERVER_EXE, 'arma3server_x64.exe');
 const code = tool.replace(/^\s*\/\/.*$/gm, '');
 assert.doesNotMatch(code, /launchClient|missionInitArg/);
 assert.doesNotMatch(code, /['"`]arma3(_x64)?\.exe/);
 assert.match(code, /assertNoArmaProcesses\(readArmaProcesses\(\)\)/);
 assert.match(code, /startHidden\(exe, args, arma\)/);
 assert.match(launcher, /CreateDesktop/);
 assert.match(launcher, /lpDesktop = "WinSta0\\\\" \+ desktopName/);
 assert.doesNotMatch(launcher, /SwitchDesktop/);
});

test('a stop names one process id, never an image name or a tree', () => {
 assert.doesNotMatch(tool, /taskkill[^\n]*\/IM/);
 assert.doesNotMatch(tool, /taskkill[^\n]*\/T\b/);
 assert.doesNotMatch(tool, /Stop-Process/);
});

test('MACS, the advisor and the radio model stay off in the copy', () => {
 for (const key of ['A38_MACS', 'A38_RadioLLM', 'A38_LLM']) assert.match(tool, new RegExp(`\\['${key}', 0\\]`));
 assert.match(harness, /"MACS_OFF"/);
 assert.match(harness, /"NO_MODEL_CALLS"/);
});

test('the QA PBO has a name of its own and goes away by its hash', () => {
 assert.match(QA_PREFIX, /^A38Act1QA_/);
 assert.match(tool, /COPYFILE_EXCL/);
 assert.match(tool, /sha256\(file\) !== expectedSha/);
 assert.doesNotMatch(tool, /Australia2038_V2[^\n]*(unlink|rmSync|copyFile)/);
});

test('stand-in substitution covers every form of the mission', () => {
 const cases = [
  ['isPlayer _x', '(_x getVariable ["A38QA_P", false])'],
  ['!isPlayer _unit', '!(_unit getVariable ["A38QA_P", false])'],
  ['isPlayer leader group _x', '(leader group _x getVariable ["A38QA_P", false])'],
  ['isPlayer (leader group _npc)', '((leader group _npc) getVariable ["A38QA_P", false])'],
  ['getPlayerUID _x == ""', '(_x getVariable ["A38QA_UID", ""]) == ""'],
  ['getPlayerUID player', '(player getVariable ["A38QA_UID", ""])'],
  ['allPlayers select { alive _x }', '(missionNamespace getVariable ["A38QA_PLAYERS", []]) select { alive _x }'],
 ];
 for (const [from, to] of cases) assert.equal(standInText(from), to);
});

test('the whole mission source keeps no player command after the substitution', () => {
 const root = path.join(__dirname, '..', 'missions', 'Australia2038.australia');
 const walk = dir => fs.readdirSync(dir, {withFileTypes: true}).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
 const scripts = walk(root).filter(f => f.endsWith('.sqf'));
 assert.ok(scripts.length > 100);
 for (const file of scripts) {
  const code = standInText(fs.readFileSync(file, 'utf8')).replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\r\n]*/g, '');
  assert.doesNotMatch(code, /\b(isPlayer|getPlayerUID|allPlayers)\b/, file);
 }
});

test('the RPT is read into checks and script errors of the mission, the harness and others', () => {
 const rpt = [
  '18:00:00 [A38][FACTION] US -> BLU_F (FALLBACK): infantry 56',
  '18:00:01 [A38][ACT1] PASS A38_READY ',
  '18:00:02 [A38][ACT1] FAIL ARTY_TARGET_DAMAGED hurt 0',
  '18:00:03 Error in expression <foo>',
  '18:00:03   Error position: <foo>',
  '18:00:03   Error Undefined variable in expression: foo',
  '18:00:03 File mpmissions\\__cur_mp.australia\\functions\\sofSupport\\fn_supportTick.sqf..., line 12',
  '18:00:04 Error in expression <bar>',
  '18:00:04   Error position: <bar>',
  '18:00:04 File mpmissions\\__cur_mp.australia\\a38_act1_native.sqf..., line 7',
  '18:00:05 Error in expression <baz>',
  '18:00:05 File A3\\functions_f\\misc\\fn_x.sqf..., line 3',
  '18:00:06 [A38][ACT1] DONE',
 ].join('\r\n');
 const r = parseRpt(rpt);
 assert.equal(r.done, true);
 assert.equal(r.passed, 1);
 assert.deepEqual(r.failed.map(f => f.name), ['ARTY_TARGET_DAMAGED']);
 assert.equal(r.errors.length, 1);
 assert.equal(r.harness.length, 1);
 assert.equal(r.external.length, 1);
 assert.deepEqual(r.factions, ['US -> BLU_F (FALLBACK): infantry 56']);
});
