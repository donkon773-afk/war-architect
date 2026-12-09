'use strict';
// node --test tests/awx-addon.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const cp = require('node:child_process');
const { verify, parseConfig } = require('../tools/verify-awx-sqf.js');

const root = path.resolve(__dirname, '..');
const addonDir = path.join(root, 'awx', 'addons', 'awx_core');
const overrideDir = path.join(addonDir, 'functions', 'overrides');
const a3uAddons = process.env.AWX_A3U_SOURCE || path.join(process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local'), 'Temp', 'AW_A3AU_v12.0.3', 'A3A', 'addons');
const a3uCore = path.join(a3uAddons, 'core', 'functions');
const haveA3U = fs.existsSync(a3uCore);
const GUARD = 'isClass (missionConfigFile >> "CfgWarArchitectAWX")';
const REL = '#include "..\\..\\script_component.hpp"';
const ABS = '#include "\\x\\A3A\\addons\\core\\script_component.hpp"';

// override name -> A3U category folder
const OVERRIDES = {
  checkWinCondition: 'Base',
  checkLossCondition: 'Base',
  chooseAttack: 'Base',
  zoneCheck: 'Base',
  initGarrisons: 'init',
  assignBossIfNone: 'OrgPlayers',
  tierCheck: 'OrgPlayers',
  onPlayerRespawn: 'proxy',
};

const read = file => fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
const listSqf = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e =>
  e.isDirectory() ? listSqf(path.join(dir, e.name)) : e.name.endsWith('.sqf') ? [path.join(dir, e.name)] : []);

// Splits an override into header, AWX blocks and the remaining (should-be original) text.
function dissect(text) {
  const headerEnd = text.indexOf('AWX-HEADER */\n');
  assert.ok(text.startsWith('/* AWX-HEADER') && headerEnd > 0, 'override must start with the AWX-HEADER comment');
  const header = text.slice(0, headerEnd + 'AWX-HEADER */\n'.length);
  const lines = text.slice(header.length).split('\n');
  const kept = [];
  const blocks = [];
  let block = null;
  for (const line of lines) {
    const t = line.trim();
    if (t === '// AWX-BEGIN') { assert.equal(block, null, 'nested AWX-BEGIN'); block = []; continue; }
    if (t === '// AWX-END') { assert.notEqual(block, null, 'AWX-END without AWX-BEGIN'); blocks.push(block); block = null; continue; }
    if (block) block.push(line); else kept.push(line);
  }
  assert.equal(block, null, 'unterminated AWX block');
  return { header, blocks, body: kept.join('\n') };
}

test('verifier: SQF-VM parses every addon file and CfgFunctions matches the files', () => {
  const result = verify();
  assert.deepEqual(result.errors, [], result.errors.join('\n\n'));
  assert.equal(result.parsedFiles, result.totalFiles);
  assert.ok(result.parsedFiles >= 41, `parsed ${result.parsedFiles}`);
  assert.equal(result.configParsed, true);
  assert.equal(result.overrides.length, Object.keys(OVERRIDES).length);
});

test('verifier CLI exits 0', () => {
  const r = cp.spawnSync(process.execPath, [path.join(root, 'tools', 'verify-awx-sqf.js')], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});

test('overrides keep the original A3U v12.0.3 body outside the AWX blocks', { skip: !haveA3U && `A3U source not found at ${a3uCore}` }, () => {
  for (const [name, category] of Object.entries(OVERRIDES)) {
    const original = read(path.join(a3uCore, category, `fn_${name}.sqf`));
    const { body } = dissect(read(path.join(overrideDir, `fn_${name}.sqf`)));
    assert.equal(body.split(ABS).join(REL), original, `fn_${name}.sqf differs from A3U outside AWX blocks`);
    if (original.includes(REL)) assert.ok(body.includes(ABS), `fn_${name}.sqf must use the absolute include`);
  }
});

test('every AWX block is guarded by the CfgWarArchitectAWX check', () => {
  for (const name of Object.keys(OVERRIDES)) {
    const { blocks, header } = dissect(read(path.join(overrideDir, `fn_${name}.sqf`)));
    assert.ok(blocks.length >= 1, `fn_${name}.sqf has no AWX block`);
    assert.match(header, /Copyright \(c\) 2023 Antistasi Ultimate Team/);
    assert.match(header, /MIT License/);
    for (const block of blocks) {
      const code = block.map(l => l.trim()).filter(l => l && !l.startsWith('//'));
      assert.ok(code.length >= 1, `fn_${name}.sqf: empty AWX block`);
      for (const line of code) {
        assert.ok(line.startsWith(`if (${GUARD}`), `fn_${name}.sqf: unguarded AWX statement: ${line}`);
        assert.match(line, /\bexitWith\s*\{.*\};$/, `fn_${name}.sqf: AWX statement must be a single guarded exitWith: ${line}`);
      }
    }
  }
});

test('no new functions under the A3A tag; overrides merge into the A3U categories', () => {
  const cfg = parseConfig(fs.readFileSync(path.join(addonDir, 'config.cpp'), 'utf8'));
  const funcs = cfg.children.find(c => c.name === 'CfgFunctions');
  const a3a = funcs.children.find(c => c.name === 'A3A');
  const found = {};
  for (const cat of a3a.children) for (const fn of cat.children) found[fn.name] = cat.name;
  assert.deepEqual(found, OVERRIDES);
  if (haveA3U) {
    const coreCfg = fs.readFileSync(path.join(a3uAddons, 'core', 'CfgFunctions.hpp'), 'utf8');
    for (const [name, category] of Object.entries(OVERRIDES)) {
      const start = coreCfg.indexOf(`        class ${category} {`);
      assert.ok(start >= 0, `A3U category ${category}`);
      const next = coreCfg.slice(start + 10).search(/\n {8}class \w+ *\{/);
      const section = next < 0 ? coreCfg.slice(start) : coreCfg.slice(start, start + 10 + next);
      assert.match(section, new RegExp(`class ${name} *\\{\\}`), `${name} not in A3U category ${category}`);
    }
  }
  const awx = funcs.children.find(c => c.name === 'AWX');
  assert.equal(awx.props.tag, 'AWX');
});

test('every AWX_fnc_* reference is declared, every A3A/A3U function reference exists in A3U', () => {
  const cfgText = fs.readFileSync(path.join(addonDir, 'config.cpp'), 'utf8');
  const declared = new Set([...cfgText.matchAll(/^\s{12}class (\w+) \{/gm)].map(m => m[1].toLowerCase()));
  const a3uNames = new Set();
  if (haveA3U) {
    for (const addon of fs.readdirSync(a3uAddons)) {
      const f = path.join(a3uAddons, addon, 'CfgFunctions.hpp');
      if (fs.existsSync(f)) for (const m of fs.readFileSync(f, 'utf8').matchAll(/class (\w+)\s*\{/g)) a3uNames.add(m[1].toLowerCase());
    }
  }
  for (const file of listSqf(path.join(addonDir, 'functions'))) {
    const text = read(file);
    for (const m of text.matchAll(/\bAWX_fnc_(\w+)/g)) {
      assert.ok(declared.has(m[1].toLowerCase()), `${path.basename(file)}: AWX_fnc_${m[1]} is not declared`);
    }
    if (haveA3U) {
      for (const m of text.matchAll(/\b(?:A3A|A3U|A3A_events|SCRT)_fnc_(\w+)/gi)) {
        assert.ok(a3uNames.has(m[1].toLowerCase()), `${path.basename(file)}: ${m[0]} not found in A3U CfgFunctions`);
      }
    }
  }
});

test('files derived from A3U keep the copyright notice; license file is shipped', () => {
  assert.ok(fs.existsSync(path.join(addonDir, 'LICENSE-A3U.txt')));
  assert.match(fs.readFileSync(path.join(addonDir, 'LICENSE-A3U.txt'), 'utf8'), /Copyright \(c\) 2023 Antistasi Ultimate Team/);
  for (const file of listSqf(path.join(addonDir, 'functions'))) {
    const text = read(file);
    if (/Derived (in part )?from Antistasi Ultimate|Verbatim copy of Antistasi Ultimate/.test(text)) {
      const head = text.slice(0, 1500);
      assert.match(head, /Copyright \(c\) 2023 Antistasi Ultimate Team/, path.basename(file));
      assert.match(head, /Copyright \(c\) 2019 Barbolani/, path.basename(file));
    }
  }
});

test('addon files: prefix, mod.cpp, CfgPatches dependencies', () => {
  assert.equal(fs.readFileSync(path.join(addonDir, '$PBOPREFIX$'), 'utf8').trim(), 'x\\wa_awx\\addons\\awx_core');
  assert.match(fs.readFileSync(path.join(root, 'awx', 'mod.cpp'), 'utf8'), /name = "War Architect — Antistasi Architect";/);
  const cfg = fs.readFileSync(path.join(addonDir, 'config.cpp'), 'utf8');
  assert.match(cfg, /requiredAddons\[\] = \{"A3A_core", "A3A_maps", "A3A_ultimate", "A3A_events", "A3A_gui", "cba_main"\};/);
  for (const own of listSqf(path.join(addonDir, 'functions')).filter(f => !f.includes(`${path.sep}overrides${path.sep}`))) {
    for (const m of read(own).matchAll(/#include\s+"([^"]+)"/g)) assert.equal(m[1], '\\x\\A3A\\addons\\core\\script_component.hpp', path.basename(own));
  }
});

const pbo = path.join(root, 'dist', '@WarArchitect_AWX', 'addons', 'awx_core.pbo');
test('packed PBO matches the source (verify-pbo.js)', { skip: !fs.existsSync(pbo) && 'dist/@WarArchitect_AWX/addons/awx_core.pbo not built' }, () => {
  const r = cp.spawnSync(process.execPath, [path.join(root, 'tools', 'verify-pbo.js'), pbo, addonDir, 'x\\wa_awx\\addons\\awx_core'], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stdout + r.stderr);
  const result = JSON.parse(r.stdout);
  assert.equal(result.verified, true);
  assert.equal(result.contentsMatchSource, true);
  assert.ok(fs.existsSync(path.join(root, 'dist', '@WarArchitect_AWX', 'mod.cpp')), 'mod.cpp next to addons/');
});

// ---- strategic weapons and neural air defence ------------------------------
const strategicDir = path.join(addonDir, 'functions', 'strategic');
const strat = name => read(path.join(strategicDir, `fn_${name}.sqf`));

test('strategic: every function is declared in class Strategic and the pure ones run in SQF-VM', () => {
  const cfg = parseConfig(fs.readFileSync(path.join(addonDir, 'config.cpp'), 'utf8'));
  const awx = cfg.children.find(c => c.name === 'CfgFunctions').children.find(c => c.name === 'AWX');
  const category = awx.children.find(c => c.name === 'Strategic');
  assert.ok(category, 'CfgFunctions >> AWX >> Strategic');
  assert.equal(category.props.file, '\\x\\wa_awx\\addons\\awx_core\\functions\\strategic');
  const files = fs.readdirSync(strategicDir).filter(f => f.endsWith('.sqf')).map(f => f.slice(3, -4)).sort();
  assert.deepEqual(category.children.map(c => c.name).sort(), files);
  const result = verify();
  assert.deepEqual(result.errors, [], result.errors.join('\n\n'));
  assert.ok(result.assertions >= 50, `SQF-VM assertions: ${result.assertions}`);
  for (const fn of ['adGate', 'stratGate', 'artyGate', 'cmChance', 'missileGate', 'adFuse', 'missileRange', 'missileCompatible']) assert.ok(result.pureFunctions.includes(`AWX_fnc_${fn}`), fn);
});

test('strategic: gated by CfgWarArchitectAWX >> Strategic and the per-side feature flag', () => {
  const CLASS = 'isClass (missionConfigFile >> "CfgWarArchitectAWX" >> "Strategic")';
  // the gate itself: no class -> false; only Occupants/Invaders; feature must be 1
  const enabled = strat('stratEnabled');
  assert.ok(enabled.includes(`if !(${CLASS}) exitWith { false };`));
  assert.match(enabled, /!\(_side in \[Occupants, Invaders\]\)\}\) exitWith \{ false \};/);
  assert.match(enabled, /\[_side, _feature, 0\] call AWX_fnc_stratCfg\) == 1/);
  assert.ok(strat('stratCfg').includes('if !(isClass _base) exitWith { _default };'));
  // entry points exit before doing anything when nothing is enabled
  assert.ok(strat('stratInit').split('\n').find(l => l.startsWith('if')).includes(`if !(${CLASS}) exitWith {};`));
  assert.match(strat('adLoop'), /private _sides = \[Occupants, Invaders\] select \{ \[_x, "airDefense"\] call AWX_fnc_stratEnabled \};\nif \(_sides isEqualTo \[\]\) exitWith \{\};/);
  assert.match(strat('artyLoop'), /private _sides = \[Occupants, Invaders\] select \{ \[_x, "artillery"\] call AWX_fnc_stratEnabled \};\nif \(_sides isEqualTo \[\]\) exitWith \{\};/);
  assert.match(strat('stratLoop'), /\[_side, _x select 1\] call AWX_fnc_stratEnabled/);
  assert.match(strat('stratRequest'), /\[_side, _feature\] call AWX_fnc_stratEnabled\n\] call AWX_fnc_stratGate;/);
  assert.ok(strat('stratPlayer').includes(`if !(${CLASS}) exitWith {};`));
  assert.match(strat('stratPlayer'), /\["Strategic", "playerStrikes"\], 0\] call AWX_fnc_cfg\) != 1\) exitWith \{\};/);
  // hooks: server start after its own CfgWarArchitectAWX guard, headless clients and clients from postInit
  const server = read(path.join(addonDir, 'functions', 'fn_serverStart.sqf'));
  assert.ok(server.indexOf('call AWX_fnc_stratInit;') > server.indexOf('if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};'));
  const post = read(path.join(addonDir, 'functions', 'fn_postInit.sqf'));
  assert.ok(post.indexOf('call AWX_fnc_stratInit;') > post.indexOf('if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};'));
  assert.ok(post.includes('[] spawn AWX_fnc_stratPlayer;'));
  // loops are started only from stratInit
  for (const file of listSqf(path.join(addonDir, 'functions'))) {
    const text = read(file);
    for (const loop of ['adLoop', 'artyLoop', 'stratLoop']) if (text.includes(`spawn AWX_fnc_${loop}`)) assert.equal(path.basename(file), 'fn_stratInit.sqf', `${loop} started from ${path.basename(file)}`);
  }
});

test('strategic: air defence never fires on friends and is limited without a radar', () => {
  const iff = strat('adIFF');
  assert.match(iff, /\(_side getFriend _tside\) < 0\.6/, 'engine friendship table (A3U gameMode 2) decides');
  assert.match(iff, /if \(_tside in \[sideUnknown, civilian, sideLogic\]\) exitWith \{ false \};/, 'unknown IFF is not hostile');
  assert.match(iff, /_target getVariable \["AWX_side", sideUnknown\]/, 'explicit launch allegiance first');
  const fired = strat('adFired');
  assert.match(fired, /if !\(\[_side, _target\] call AWX_fnc_adIFF\) exitWith \{\s*deleteVehicle _p;/, 'launch at a non-hostile is deleted');
  assert.match(fired, /if \(!_external && \{\(_v distance _target\) > _own\}\) exitWith \{\s*deleteVehicle _p;/, 'no radar link: beyond own sight denied');
  assert.match(fired, /setMagazineTurretAmmo/, 'denied round is returned');
  const loop = strat('adLoop');
  assert.match(loop, /\(\[_x, "visualRange", 4000\] call AWX_fnc_stratCfg\) max 500/);
  assert.match(loop, /\(\[_x, "radarLink", 3000\] call AWX_fnc_stratCfg\) max 100/);
  assert.match(loop, /checkVisibility \[_eye, getPosASL _x\]\) > 0\.2/, 'own candidates must be seen');
  assert.match(loop, /call AWX_fnc_adGate;/);
  assert.match(loop, /_candidates = _candidates select \{ \[_side, _x select 1\] call AWX_fnc_adIFF \};/);
  assert.match(loop, /\[_v, _target, _limit, _external\] call AWX_fnc_adEngage/, 'fires at the radar-tracked target at once');
  assert.match(strat('adEngage'), /_v setVariable \["AWX_adAimAt", if \(_external\) then \{ time - 2 \} else \{ time \}\];/, 'radar-supported launch does not wait for aim time');
  assert.match(strat('stratTargets'), /\(_side getFriend _x\) < 0\.6/, 'strike targets only on hostile sides');
  assert.match(strat('stratRequest'), /рядом с целью свои или союзные войска/);
});

test('strategic: physical flight and interception, A3U budgets and supports', () => {
  assert.match(strat('stratRequest'), /\[-_cost, _side, "attack"\] call A3A_fnc_addEnemyResources;/);
  assert.match(strat('stratRequest'), /A3A_resourcesAttackOcc[\s\S]*A3A_resourcesAttackInv/);
  assert.match(strat('stratTargets'), /A3A_curHQInfoOcc[\s\S]*A3A_curHQInfoInv/);
  assert.match(strat('stratMissile'), /spawn AWX_fnc_cruiseTrack;/);
  assert.match(strat('cruiseTrack'), /if \(_proxy getVariable \["AWX_weaponHit", false\]\) then \{\s*deleteVehicle _p;/, 'interception deletes the missile only after a weapon hit');
  assert.match(strat('stratGuide'), /triggerAmmo _p/);
  assert.doesNotMatch(strat('stratGuide'), /setDamage/, 'no synthetic damage');
  assert.match(strat('stratTu95'), /forceWeaponFire/);
  assert.match(strat('stratLaunch'), /doArtilleryFire/);
  assert.match(strat('stratLaunch'), /A3A_fnc_safeVehicleSpawn/);
  assert.match(strat('artyLoop'), /targetsQuery \[objNull, _enemy, "", \[\], _maxAge\]/, 'reported contacts only');
  assert.match(strat('artyLoop'), /PATCOM_ArtilleryBusy/);
  assert.match(strat('stratApply'), /\["ARTILLERY", "MORTAR", "HOWITZER"\]/);
});
