'use strict';
// node --test tests/llm-behaviour-test.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const gen = require('../tools/build-llm-behaviour-test');

const server = fs.readFileSync(path.join(__dirname, '..', 'tools', 'llm-behaviour-test', 'initServer.sqf'), 'utf8');
const client = fs.readFileSync(path.join(__dirname, '..', 'tools', 'llm-behaviour-test', 'initPlayerLocal.sqf'), 'utf8');

test('description: Jev-Luna commands WEST, EAST and GUER in STORY mode; Zeus and parameters', () => {
  const ext = gen.descriptionExt([]);
  assert.match(ext, /class CfgJevLuna \{forceMode="STORY";sides\[\]=\{"WEST","EAST","GUER"\};/);
  assert.match(ext, /class zeusPrepare \{preInit=1;\};class zeusServer \{\};class zeusClient \{\};/);
  for (const p of ['WALLM_Act1', 'WALLM_Limit', 'WALLM_Dismount', 'WALLM_DismountDist', 'WALLM_Observer']) assert.ok(ext.includes(`class ${p} {`), p);
  assert.match(ext, /import CfgRemoteExec as CfgRemoteExecMod;class CfgRemoteExec:CfgRemoteExecMod \{class Functions/);
  assert.match(ext, /class BIS_fnc_showNotification \{allowedTargets=0;/);
  assert.match(gen.missionSqm(), /type="C_man_1";[^}]*position\[\]=\{6700,0,5700\};\};class Attributes \{isPlayer=1;isPlayable=1;name="wallm_player"/);
  assert.equal(gen.design().world, 'Takistan');
  assert.equal(gen.design().jevLuna, true);
});

test('forces: three hostile armies, five squads each, bases ~5 km apart', () => {
  assert.match(server, /resistance setFriend \[west, 0\]; west setFriend \[resistance, 0\];/);
  assert.match(server, /resistance setFriend \[east, 0\]; east setFriend \[resistance, 0\];/);
  assert.match(server, /private _r = 5000 \/ sqrt 3;/, 'equilateral triangle with 5 km sides');
  for (const c of ['CUP_B_M1126_ICV_M2_Desert', 'rhs_btr80a_msv', 'CUP_O_BTR80A_TK', 'rhsusf_m1a2sep1d_usarmy', 'RHS_M2A3', 'rhs_t90a_tv', 'rhs_bmp2_msv', 'CUP_O_T72_TKA', 'CUP_O_BMP2_TKA', 'rhs_vdv_recon_sergeant', 'CUP_O_TK_Spotter', 'rhsusf_army_ocp_sniper']) assert.ok(server.includes(`"${c}"`), c);
  assert.match(server, /\["WEST", west, "США"/);
  assert.match(server, /\["EAST", east, "РФ"/);
  assert.match(server, /\["GUER", resistance, "Армия Такистана"/);
  assert.match(server, /for "_i" from 0 to 2 do \{\s*private _v = \[_tank/, 'three tanks');
  assert.match(server, /allTurrets \[_veh, false\]/, 'full crews without FFV seats');
  for (const role of ['"ARMOR"', '"MECHANIZED"', '"INFANTRY"', '"RECON"', '"ASSAULT"']) assert.ok(server.includes(role), role);
  assert.match(server, /_u moveInCargo _v;/, 'IFVs carry the dismount squads');
  assert.match(server, /_u moveInCargo _bv;/, 'the APC carries the assault squad');
  assert.ok(!server.includes('"DEFENSE"'), 'the fifth squad is the APC assault detachment');
  assert.match(server, /WALLM_mech pushBack \[_ag, _bv, _sg, "mounted", _key, "assault"\];/);
  const big = server.match(/"rhsusf_army_ocp_squadleader", "rhsusf_army_ocp_teamleader", "rhsusf_army_ocp_autorifleman", "rhsusf_army_ocp_machinegunner"[^\]]*\]/)[0];
  assert.equal(big.split(',').length, 12, 'large mixed infantry group: 12 soldiers');
});

test('story, dismount and behaviour journal', () => {
  assert.match(server, /\["act1_recon"[\s\S]*"RETURN_FIRE"/);
  assert.match(server, /\["act2_battle"/);
  assert.match(server, /if \(_nearest >= 0 && \{_nearest < 600\}\) exitWith \{ "противник ближе 600 м" \};/);
  assert.match(server, /_distTarget < WALLM_dismountDist/);
  assert.match(server, /\[_dg, \["INFANTRY", "ASSAULT"\] select \(_kind == "assault"\)\] call JLC_fnc_registerGroup;/, 'dismounted squad handed to Jev-Luna (assault squad keeps ASSAULT)');
  for (const tag of ['SPAWN', 'STRATEGY', 'TACTIC', 'DIRECTIVE', 'STATE', 'CONTACT', 'DISMOUNT', 'KILLED', 'CAPTURE', 'SUMMARY']) assert.ok(server.includes(`"${tag} `) || server.includes(`["${tag} `), tag);
  assert.match(server, /toInfantry=%1m/, 'tank support distance is logged');
  assert.match(server, /toDismount=%1m/, 'IFV gun support distance is logged');
  assert.match(client, /\[\] spawn NeroOP_fnc_zeusClient;/);
  assert.match(client, /\["GUER", "#6bd36b", "Армия Такистана"\]/);
});
