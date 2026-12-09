'use strict';
// Antistasi Architect (AWX) mission generator: copies the installed A3U map
// template, writes description.ext with `class CfgWarArchitectAWX` (contract:
// docs/ANTISTASI_ARCHITECT_AWX_RU.md §5), the AWX initServer prelude and, for
// the player-as-faction variant, extra playable slots in mission.sqm.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const model = require('../control-center/awx-scenario');
const tpl = require('../control-center/awx-template');
const pbo = require('../control-center/awx-pbo');
const rap = require('../control-center/awx-rap');

const SIDE_KEY = { occupants: 'occupants', invaders: 'invaders', rebels: 'rebels' };
const PLAYER_UNIT = { occupants: { side: 'West', type: 'B_Soldier_F', label: 'Оккупанты' }, invaders: { side: 'East', type: 'O_Soldier_F', label: 'Захватчики' } };

// ---- config text writer -------------------------------------------------
const q = s => `"${String(s).replace(/"/g, '""')}"`;
const val = v => (typeof v === 'string' ? q(v) : typeof v === 'boolean' ? (v ? '1' : '0') : Array.isArray(v) ? `{${v.map(val).join(',')}}` : String(v));
function cls(name, fields, indent = '    ') {
  const lines = [];
  for (const [k, v] of Object.entries(fields)) {
    if (v === undefined || v === null) continue;
    if (v && typeof v === 'object' && !Array.isArray(v)) lines.push(cls(k, v, indent + '    '));
    else lines.push(`${indent}    ${k}${Array.isArray(v) ? '[]' : ''} = ${val(v)};`);
  }
  return `${indent}class ${name} {\n${lines.join('\n')}\n${indent}};`;
}

// class Strategic (doc §5b): flags as 1/0, per-side numbers and class lists, radar classes
// = campaign RADAR catalogue + base list + scenario extras.
function strategicConfig(s) {
  const st = s.strategic || model.strategicDefaults();
  const side = d => {
    const out = {};
    for (const k of Object.keys(model.STRATEGIC_FLAGS)) out[k] = d[k] ? 1 : 0;
    for (const k of Object.keys(model.STRATEGIC_NUMBERS)) out[k] = d[k];
    out.targets = d.targets;
    for (const k of model.STRATEGIC_LISTS) out[k] = d[k];
    return out;
  };
  return {
    playerStrikes: st.playerStrikes && s.playerSide !== 'rebels' ? 1 : 0,
    playerStrikeRadius: st.playerStrikeRadius, interceptNative: st.interceptNative ? 1 : 0,
    strikeTick: st.strikeTick, strikeDelay: st.strikeDelay,
    radarClasses: [...new Set([...model.radarClasses(), ...st.extraRadarClasses])],
    Occupants: side(st.occupants), Invaders: side(st.invaders),
  };
}

// class Build (doc §5c): player-as-faction only; flags as 1/0, enabled types and per-type numbers.
function buildConfig(s) {
  const b = s.build || model.buildDefaults();
  if (s.playerSide === 'rebels') return { enabled: 0 };
  const out = { enabled: b.enabled ? 1 : 0, pool: b.pool };
  for (const k of Object.keys(model.BUILD_FLAGS)) if (k !== 'enabled') out[k] = b[k] ? 1 : 0;
  for (const k of Object.keys(model.BUILD_NUMBERS)) out[k] = b[k];
  out.Types = Object.fromEntries(Object.entries(b.types).map(([k, t]) => [k, { enabled: t.enabled ? 1 : 0, cost: t.cost, time: t.time, limit: t.limit }]));
  return out;
}

// class Missions (doc §5g): the officer NPC; player-as-faction only
function missionsConfig(s) {
  const m = s.missions || model.missionDefaults();
  if (s.playerSide === 'rebels') return { enabled: 0 };
  const out = { enabled: m.enabled ? 1 : 0, pool: m.pool };
  for (const k of Object.keys(model.MISSION_NUMBERS)) out[k] = m[k];
  out.Types = Object.fromEntries(Object.entries(m.types).map(([k, t]) => [k, { enabled: t.enabled ? 1 : 0, reward: t.reward }]));
  return out;
}

// class ThreeTier (doc §5g): AWX side of the three-tier command of the rebel AI
function threeTierConfig(s) {
  const c = s.threeTier || model.commandDefaults();
  if (s.playerSide === 'rebels' || !c.enabled) return { enabled: 0 };
  return { enabled: 1, overlord: c.overlord ? 1 : 0, maxObjectives: c.maxObjectives };
}

// class CfgJevLuna for the mod Jev-Luna Commander: STORY mode, only the rebels (GUER) are commanded,
// Overlord (tier 3) on or off. Empty text when the three-tier command is off.
function jevLunaConfig(s) {
  const c = s.threeTier || model.commandDefaults();
  if (s.playerSide === 'rebels' || !c.enabled) return '';
  return cls('CfgJevLuna', {
    enabled: 1, forceMode: 'STORY', sides: ['GUER'], strategySeconds: c.strategySeconds, tacticSeconds: c.tacticSeconds, maxPending: 8,
    announce: c.announce ? 1 : 0, debug: 0,
    overlordEnabled: c.overlord ? 1 : 0, overlordMode: c.overlordMode, overlordSeconds: c.overlordSeconds, overlordMinGap: 180,
    overlordFirstDelay: c.overlordFirstDelay, overlordAnnounce: c.announce ? 1 : 0,
  }, '');
}
function awxConfig(s, template) {
  const enabled = s.zones.filter(z => z.enabled);
  const enabledNames = new Set(enabled.map(z => z.marker));
  const zones = {};
  enabled.forEach((z, i) => { zones['z' + i] = { marker: z.marker, type: z.type, position: z.position, size: z.size, angle: z.angle, shape: z.shape, owner: z.owner, garrison: z.garrison, garrisonScale: z.garrisonScale, value: z.value, created: z.created ? 1 : 0 }; });
  const outcomes = {};
  s.conditions.outcomes.forEach((o, i) => { const { id, ...rest } = o; outcomes['o' + i] = { id, ...rest }; });
  const doctrine = side => Object.fromEntries(Object.entries(s.doctrine[side]).map(([k, v]) => [k, v]));
  const body = {
    version: 1, scenarioId: s.id, revision: s.revision, title: s.title, playerSide: s.playerSide,
    autoStart: 1, startMode: s.start.mode, saveName: `AWX ${s.id}`,
    removedMarkers: template.zones.map(z => z.marker).filter(m => !enabledNames.has(m)),
    Start: {
      factions: model.FACTION_SLOTS.map(k => s.start.factions[k]),
      params: Object.entries(s.start.params).map(([k, v]) => [k, v]),
      hr: s.start.hr, money: s.start.money, aggressionOcc: s.start.aggressionOcc, aggressionInv: s.start.aggressionInv,
      tierMode: s.start.tierMode, tierValue: s.start.tierValue, hq: s.start.hq || [],
    },
    Zones: zones,
    Doctrine: { Occupants: doctrine('occupants'), Invaders: doctrine('invaders') },
    Conditions: { nativeVictory: s.conditions.nativeVictory ? 1 : 0, nativeDefeat: s.conditions.nativeDefeat ? 1 : 0, timeLimit: s.conditions.timeLimit, timeLimitResult: s.conditions.timeLimitResult, Outcomes: outcomes },
    RebelAI: { enabled: s.playerSide === 'rebels' ? 0 : 1, ...s.rebelAI },
    PlayerFaction: { slots: s.playerSide === 'rebels' ? 0 : s.playerFaction.slots, baseMarker: s.playerFaction.baseMarker },
    Strategic: strategicConfig(s),
    Build: buildConfig(s),
    Missions: missionsConfig(s),
    ThreeTier: threeTierConfig(s),
  };
  return cls('CfgWarArchitectAWX', body, '').replace(/^class/, 'class');
}

function descriptionExt(s, template) {
  const enemy = s.playerSide === 'rebels' ? 'Повстанцы против оккупантов и захватчиков' : `Игрок за сторону: ${PLAYER_UNIT[s.playerSide].label}. Повстанцами и второй стороной командует ИИ`;
  return [
    '// Generated by War Architect — Antistasi Architect (AWX). Do not edit: regenerate from the scenario.',
    '#include "\\x\\A3A\\addons\\maps\\MissionDescription\\master.hpp"',
    '',
    `OnLoadName = ${q(s.title)};`,
    `OnLoadMission = ${q(enemy)};`,
    `briefingName = ${q(s.title)};`,
    `overviewText = ${q(`War Architect · ${template.worldId} · A3U ${template.a3uVersion}. ${enemy}.`)};`,
    'loadScreen = LOAD_SCREEN_IMAGE;',
    'overviewPicture = OVERVIEW_IMAGE;',
    '',
    'class CfgNotifications {',
    '    #include "\\x\\A3A\\addons\\maps\\MissionDescription\\CfgNotificationsContents.hpp"',
    '};',
    '',
    'class CfgDebriefing {',
    '    #include "\\x\\A3A\\addons\\maps\\MissionDescription\\CfgDebriefingContents.hpp"',
    '    class AWX_Win { title = "Победа"; subtitle = "Условия сценария выполнены"; description = "Сценарий War Architect завершён вашей победой."; picture = "b_inf"; pictureColor[] = {0.2,0.6,0.9,1}; };',
    '    class AWX_Lose { title = "Поражение"; subtitle = "Условия поражения сценария"; description = "Сценарий War Architect завершён поражением."; picture = "o_inf"; pictureColor[] = {0.9,0.3,0.3,1}; };',
    '};',
    '',
    awxConfig(s, template),
    '',
    jevLunaConfig(s),
    '',
  ].join('\r\n');
}

// ---- mission.sqm: playable slots for the player-as-faction variant --------
function matchBrace(text, open) {
  let depth = 0, inStr = false;
  for (let i = open; i < text.length; i++) {
    const ch = text[i];
    if (inStr) { if (ch === '"') { if (text[i + 1] === '"') i++; else inStr = false; } continue; }
    if (ch === '"') inStr = true;
    else if (ch === '{') depth++;
    else if (ch === '}') { depth--; if (depth === 0) return i; }
  }
  throw Error('mission.sqm: несбалансированные скобки.');
}

function addPlayableSlots(sqm, s) {
  if (s.playerSide === 'rebels') return sqm;
  const unit = PLAYER_UNIT[s.playerSide];
  const base = s.zones.find(z => z.marker === s.playerFaction.baseMarker);
  const mission = sqm.search(/^class Mission\s*$/m);
  if (mission < 0) throw Error('mission.sqm: нет class Mission.');
  const entRel = sqm.slice(mission).search(/\bclass Entities\b/);
  if (entRel < 0) throw Error('mission.sqm: нет Mission.Entities.');
  const entOpen = sqm.indexOf('{', mission + entRel);
  const entClose = matchBrace(sqm, entOpen);
  const inner = sqm.slice(entOpen + 1, entClose);
  const itemsMatch = inner.match(/^\s*items=(\d+);/m);
  if (!itemsMatch) throw Error('mission.sqm: нет items в Mission.Entities.');
  let items = Number(itemsMatch[1]);
  let id = Math.max(0, ...[...sqm.matchAll(/\bid=(\d+);/g)].map(m => Number(m[1]))) + 1;
  const blocks = [];
  for (let n = 1; n <= s.playerFaction.slots; n++) {
    const unitId = id++, groupId = id++;
    const x = Math.round((base.position[0] + (n % 4) * 3) * 10) / 10, y = Math.round((base.position[1] + Math.floor(n / 4) * 3) * 10) / 10;
    blocks.push(`\t\tclass Item${items++}\n\t\t{\n\t\t\tdataType="Group";\n\t\t\tside="${unit.side}";\n\t\t\tclass Entities\n\t\t\t{\n\t\t\t\titems=1;\n\t\t\t\tclass Item0\n\t\t\t\t{\n\t\t\t\t\tdataType="Object";\n\t\t\t\t\tclass PositionInfo\n\t\t\t\t\t{\n\t\t\t\t\t\tposition[]={${x},0,${y}};\n\t\t\t\t\t};\n\t\t\t\t\tside="${unit.side}";\n\t\t\t\t\tflags=7;\n\t\t\t\t\tclass Attributes\n\t\t\t\t\t{\n\t\t\t\t\t\tname="awx_p_${n}";\n\t\t\t\t\t\tdescription="${unit.label} — боец ${n}";\n\t\t\t\t\t\tisPlayable=1;\n\t\t\t\t\t};\n\t\t\t\t\tid=${unitId};\n\t\t\t\t\ttype="${unit.type}";\n\t\t\t\t};\n\t\t\t};\n\t\t\tclass Attributes\n\t\t\t{\n\t\t\t};\n\t\t\tid=${groupId};\n\t\t};\n`);
  }
  const newInner = inner.replace(/^(\s*)items=\d+;/m, `$1items=${items};`) + blocks.join('');
  let out = sqm.slice(0, entOpen + 1) + newInner + sqm.slice(entClose);
  out = out.replace(/(class ItemIDProvider\s*\{\s*nextID=)(\d+)/, (m, a, b) => a + Math.max(Number(b), id));
  return out;
}

// ---- build ----------------------------------------------------------------
function missionName(s, template) { return `WA_AWX_${s.id}.${template.missionClass.split('.').pop()}`; }

function build(value, outRoot = path.join(__dirname, '..', 'missions')) {
  const s = model.validate(value);
  const template = tpl.template(s.worldId);
  const name = missionName(s, template);
  const out = path.join(outRoot, name);
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  const maps = tpl.mapsPbo(template).pbo;
  const copied = pbo.extractFolder(maps, template.missionClass, out);
  if (!copied) throw Error(`Шаблон ${template.missionClass} пуст.`);
  const sqmFile = path.join(out, 'mission.sqm');
  fs.writeFileSync(sqmFile, addPlayableSlots(rap.sqmText(fs.readFileSync(sqmFile)), s));
  fs.writeFileSync(path.join(out, 'description.ext'), descriptionExt(s, template));
  fs.writeFileSync(path.join(out, 'initServer.sqf'), 'if (!isNil "AWX_fnc_prelude") then { call AWX_fnc_prelude; };\r\ncall A3A_fnc_initServer;\r\n');
  fs.writeFileSync(path.join(out, 'awx-scenario.json'), JSON.stringify({ id: s.id, revision: s.revision, title: s.title, worldId: s.worldId, playerSide: s.playerSide, generatedAt: new Date().toISOString(), a3u: template.a3uVersion }, null, 2));
  const hash = crypto.createHash('sha256');
  for (const f of ['description.ext', 'initServer.sqf', 'mission.sqm']) hash.update(fs.readFileSync(path.join(out, f)));
  return { output: out, name, world: template.missionClass.split('.').pop(), title: s.title, files: copied, sha256: hash.digest('hex') };
}

module.exports = { build, descriptionExt, awxConfig, strategicConfig, buildConfig, missionsConfig, threeTierConfig, jevLunaConfig, addPlayableSlots, missionName };

if (require.main === module) {
  const file = process.argv[2];
  const scenario = file ? JSON.parse(fs.readFileSync(file, 'utf8')) : model.defaults(process.argv[3] || 'Altis');
  console.log(JSON.stringify(build(scenario), null, 2));
}
