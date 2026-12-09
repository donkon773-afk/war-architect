'use strict';
/*
  Static verification of the AWX addon (awx/addons/awx_core).

  1. config.cpp: CfgPatches awx_core, CfgFunctions entries <-> files on disk, no orphan .sqf,
     overrides under class A3A only for functions that exist in the same A3U core category,
     no new functions under the A3A tag.
  2. Every .sqf is preprocessed and parsed by SQF-VM (--parse-only). Non-zero exit on [ERR]/[FAT].
  3. config.cpp is parsed by SQF-VM (--input-config).
  4. The pure functions of functions/strategic (PURE) are executed by SQF-VM against the
     assertions in tests/awx-strategic-logic.sqf (must print AWX_TESTS_OK <n>); the pure
     functions of functions/build (PURE_BUILD) against tests/awx-build-logic.sqf
     (must print AWX_BUILD_TESTS_OK <n>).

  Pre-step for the A3U include (documented, done in a temp folder, sources untouched):
  the overrides include "\x\A3A\addons\core\script_component.hpp". The real A3U headers use
  "#if" and CBA's script_macros_common.hpp, which SQF-VM's preprocessor cannot evaluate.
  The verifier therefore maps the virtual path \x\A3A\addons\core to a generated shim
  script_component.hpp that defines the A3U macros used here (Info*, Debug*, Error*,
  InfoArray, DebugArray, Trace_1, FIX_LINE_NUMBERS, Faction*, assert, ...) as plain SQF, and
  rewrites "#if __A3_DEBUG__" to "#ifdef __A3_DEBUG__" in the temp copies.
  Separately it checks that the real header exists in the A3U source tree and in the
  installed core.pbo, so the absolute include resolves in game.

  Usage: node tools/verify-awx-sqf.js [--json]
  Env:   NEROAI_SQFVM (sqfvm.exe), AWX_A3U_SOURCE (A3U addons folder), AWX_A3U_PBO (core.pbo)
*/
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const addonDir = path.join(root, 'awx', 'addons', 'awx_core');
const vm = process.env.NEROAI_SQFVM || path.join(__dirname, 'vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const a3uSource = process.env.AWX_A3U_SOURCE || path.join(process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local'), 'Temp', 'AW_A3AU_v12.0.3', 'A3A', 'addons');
const corePbo = process.env.AWX_A3U_PBO || 'H:/SteamLibrary/steamapps/workshop/content/107410/3020755032/addons/core.pbo';
const A3U_HEADER = '\\x\\A3A\\addons\\core\\script_component.hpp';
const PREFIX = 'x\\wa_awx\\addons\\awx_core';
// Pure functions of functions/strategic, executed (not only parsed) with tests/awx-strategic-logic.sqf
const PURE = ['adGate', 'missileRange', 'adFuse', 'cmChance', 'missileCompatible', 'missileGate', 'stratGate', 'artyGate'];
// Pure functions of functions/build, executed with tests/awx-build-logic.sqf
const PURE_BUILD = ['buildTypes', 'buildGate', 'produceGate', 'dropGate', 'captureGate'];
// Pure functions of functions/missions and functions/command, executed with tests/awx-missions-logic.sqf
const PURE_MISSIONS = [['missions', 'missionTypes'], ['missions', 'missionReward'], ['missions', 'missionGate'], ['missions', 'missionCheck'], ['missions', 'missionKey'], ['command', 'cmdScore']];

function listSqf(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listSqf(full));
    else if (entry.name.toLowerCase().endsWith('.sqf')) out.push(full);
  }
  return out.sort();
}

// Minimal config.cpp class parser: returns {name, props, children}
function parseConfig(text) {
  const src = text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
  let i = 0;
  const rootNode = { name: '', props: {}, children: [] };
  const stack = [rootNode];
  const re = /\s*(?:class\s+(\w+)\s*(?::\s*\w+)?\s*\{|(\w+)(\[\])?\s*=\s*(\{[^;]*\}|"(?:[^"]|"")*"|[^;]*);|\}\s*;|#\w+[^\n]*)/y;
  while (i < src.length) {
    re.lastIndex = i;
    const m = re.exec(src);
    if (!m) {
      if (/^\s*$/.test(src.slice(i))) break;
      throw new Error(`config.cpp parse error near: ${src.slice(i, i + 60)}`);
    }
    i = re.lastIndex;
    if (m[1]) {
      const node = { name: m[1], props: {}, children: [] };
      stack[stack.length - 1].children.push(node);
      stack.push(node);
    } else if (m[2]) {
      let v = m[4].trim();
      if (v.startsWith('"')) v = v.slice(1, -1).replace(/""/g, '"');
      stack[stack.length - 1].props[m[2].toLowerCase()] = v;
    } else if (m[0].trim().startsWith('}')) {
      stack.pop();
      if (!stack.length) throw new Error('config.cpp: unbalanced braces');
    }
  }
  if (stack.length !== 1) throw new Error('config.cpp: unclosed class');
  return rootNode;
}
const child = (node, name) => node && node.children.find(c => c.name.toLowerCase() === name.toLowerCase());

// A3U core CfgFunctions: category -> Set(function)
function a3uCategories() {
  const file = path.join(a3uSource, 'core', 'CfgFunctions.hpp');
  if (!fs.existsSync(file)) return null;
  const map = new Map();
  let category = null;
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const cat = line.match(/^ {8}class (\w+)\s*\{/);
    if (cat) { category = cat[1].toLowerCase(); map.set(category, new Set()); continue; }
    const fn = line.match(/^ {12}class (\w+)\s*\{/);
    if (fn && category) map.get(category).add(fn[1].toLowerCase());
  }
  return map;
}

function virtualToDisk(file) {
  const norm = file.replace(/^\\+/, '').replace(/\\/g, '/');
  const prefix = PREFIX.replace(/\\/g, '/') + '/';
  if (!norm.toLowerCase().startsWith(prefix.toLowerCase())) return null;
  return path.join(addonDir, ...norm.slice(prefix.length).split('/'));
}

function checkConfig(errors) {
  const cfgFile = path.join(addonDir, 'config.cpp');
  const cfg = parseConfig(fs.readFileSync(cfgFile, 'utf8'));
  const patches = child(child(cfg, 'CfgPatches'), 'awx_core');
  if (!patches) errors.push('CfgPatches >> awx_core missing');
  const required = (patches && patches.props.requiredaddons || '').match(/"([^"]+)"/g) || [];
  for (const need of ['A3A_core', 'A3A_maps', 'A3A_ultimate', 'A3A_events', 'A3A_gui', 'cba_main']) {
    if (!required.includes(`"${need}"`)) errors.push(`requiredAddons lacks ${need}`);
  }
  const funcs = child(cfg, 'CfgFunctions');
  const declared = new Map(); // disk path(lower) -> function name
  const awx = child(funcs, 'AWX');
  if (!awx || awx.props.tag !== 'AWX') errors.push('CfgFunctions >> AWX with tag "AWX" missing');
  const awxNames = [];
  for (const cat of (awx ? awx.children : [])) {
    const folder = cat.props.file;
    for (const fn of cat.children) {
      const file = fn.props.file || (folder && `${folder}\\fn_${fn.name}.sqf`);
      const disk = file && virtualToDisk(file);
      if (!disk) { errors.push(`AWX_fnc_${fn.name}: file outside ${PREFIX}`); continue; }
      if (!fs.existsSync(disk)) errors.push(`AWX_fnc_${fn.name}: missing ${path.relative(root, disk)}`);
      declared.set(disk.toLowerCase(), `AWX_fnc_${fn.name}`);
      awxNames.push(fn.name);
    }
  }
  const categories = a3uCategories();
  const overrides = [];
  const a3a = child(funcs, 'A3A');
  for (const cat of (a3a ? a3a.children : [])) {
    if (cat.props.file) errors.push(`A3A >> ${cat.name}: category "file" must not be redefined`);
    for (const fn of cat.children) {
      const file = fn.props.file;
      if (!file) { errors.push(`A3A >> ${cat.name} >> ${fn.name}: override without explicit file`); continue; }
      const disk = virtualToDisk(file);
      if (!disk || !fs.existsSync(disk)) errors.push(`A3A_fnc_${fn.name}: missing ${file}`);
      else declared.set(disk.toLowerCase(), `A3A_fnc_${fn.name}`);
      if (categories) {
        const set = categories.get(cat.name.toLowerCase());
        if (!set) errors.push(`A3A >> ${cat.name}: no such category in A3U core CfgFunctions`);
        else if (!set.has(fn.name.toLowerCase())) errors.push(`A3A >> ${cat.name} >> ${fn.name}: not an A3U function of that category (new functions must use the AWX tag)`);
      }
      if (!/^fn_\w+\.sqf$/i.test(path.basename(file)) || path.basename(file).toLowerCase() !== `fn_${fn.name}.sqf`.toLowerCase()) {
        errors.push(`A3A_fnc_${fn.name}: file name must be fn_${fn.name}.sqf`);
      }
      overrides.push({ category: cat.name, name: fn.name, file: disk });
    }
  }
  for (const other of (funcs ? funcs.children : [])) {
    if (!['awx', 'a3a'].includes(other.name.toLowerCase())) errors.push(`CfgFunctions >> ${other.name}: unexpected tag`);
  }
  for (const file of listSqf(path.join(addonDir, 'functions'))) {
    if (!declared.has(file.toLowerCase())) errors.push(`orphan file not in CfgFunctions: ${path.relative(root, file)}`);
  }
  return { awxFunctions: awxNames.length, overrides, a3uCategoriesChecked: !!categories };
}

function shimHeader() {
  const lines = [
    '// AWX verifier shim for \\x\\A3A\\addons\\core\\script_component.hpp (SQF-VM cannot evaluate the real one)',
    '#define FIX_LINE_NUMBERS()',
    '#define QUOTE(A) #A',
    '#define assert(A) (A)',
    '#define RETNIL(A) (A)',
    '#define Faction(SIDE) (missionNamespace getVariable ["A3A_faction_occ", createHashMap])',
    '#define FactionGet(FAC,VAR) ((missionNamespace getVariable ["A3A_faction_##FAC", createHashMap]) get VAR)',
    '#define FactionGetOrDefault(FAC,VAR,DEF) ((missionNamespace getVariable ["A3A_faction_##FAC", createHashMap]) getOrDefault [VAR, DEF])',
    '#define FactionGetTiered(FAC,VAR) (((missionNamespace getVariable ["A3A_faction_##FAC", createHashMap]) get VAR) select 0)',
    '#define InfoArray(M,A) diag_log [M, A]',
    '#define DebugArray(M,A) diag_log [M, A]',
    '#define Trace_1(M,A) diag_log [M, A]',
  ];
  for (const level of ['Info', 'Debug', 'Error', 'Verbose', 'Warning']) {
    lines.push(`#define ${level}(M) diag_log (M)`);
    for (let n = 1; n <= 9; n++) {
      const args = Array.from({ length: n }, (_, k) => `A${k}`);
      lines.push(`#define ${level}_${n}(M,${args.join(',')}) diag_log format [M,${args.join(',')}]`);
    }
  }
  return lines.join('\n') + '\n';
}

function runVm(args, cwd) {
  const r = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--no-execute-print', '--no-work-print', '--max-runtime', '10000', ...args],
    { cwd, encoding: 'utf8', windowsHide: true, timeout: 60000, maxBuffer: 16 * 1024 * 1024 });
  const output = (r.stdout || '') + (r.stderr || '');
  return { ok: !r.error && !/\[(?:ERR|FAT)\]/.test(output) && !/Failed to/.test(output), output: r.error ? String(r.error.message) : output };
}

function checkHeaderInstalled(warnings, errors) {
  const src = path.join(a3uSource, 'core', 'script_component.hpp');
  const result = { a3uSource: fs.existsSync(src), corePbo: null };
  if (!result.a3uSource) warnings.push(`A3U source not found (${src}); include target not checked there`);
  if (fs.existsSync(corePbo)) {
    try {
      const { indexEntries } = require('./read-pbo-entry.js');
      const entries = indexEntries(corePbo);
      const prefix = (entries[0] && entries[0].prefix || '').toLowerCase();
      const names = new Set(entries.map(e => e.name.toLowerCase()));
      result.corePbo = prefix === 'x\\a3a\\addons\\core' && names.has('script_component.hpp') && names.has('includes\\script_mod.hpp');
      if (!result.corePbo) errors.push(`installed core.pbo lacks ${A3U_HEADER} (prefix ${prefix})`);
    } catch (e) { warnings.push(`core.pbo not readable: ${e.message}`); }
  } else warnings.push(`installed core.pbo not found (${corePbo})`);
  return result;
}

function verify() {
  const errors = [];
  const warnings = [];
  if (!fs.existsSync(vm)) throw new Error(`SQF-VM not found: ${vm}`);
  const config = checkConfig(errors);
  const header = checkHeaderInstalled(warnings, errors);

  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'awx-sqf-'));
  try {
    const shimDir = path.join(tmp, 'shim', 'core');
    fs.mkdirSync(shimDir, { recursive: true });
    fs.writeFileSync(path.join(shimDir, 'script_component.hpp'), shimHeader());
    const srcDir = path.join(tmp, 'src');
    fs.mkdirSync(srcDir);
    const files = listSqf(path.join(addonDir, 'functions'));
    const inputs = [];
    for (const file of files) {
      const rel = path.relative(addonDir, file);
      const flat = rel.replace(/[\\/]/g, '__');
      let text = fs.readFileSync(file, 'utf8');
      for (const m of text.matchAll(/#include\s+"([^"]+)"/g)) {
        if (m[1] !== A3U_HEADER) errors.push(`${rel}: unexpected #include "${m[1]}" (only ${A3U_HEADER} is allowed)`);
      }
      text = text.replace(/^(\s*)#if\s+__A3_DEBUG__/gm, '$1#ifdef __A3_DEBUG__');
      fs.writeFileSync(path.join(srcDir, flat), text);
      inputs.push({ rel, flat });
    }
    const mapping = ['-v', `${path.join(tmp, 'shim', 'core')}|x/A3A/addons/core`];
    const parsed = [];
    for (const { rel, flat } of inputs) {
      const r = runVm(['--parse-only', ...mapping, '--input-sqf', flat], srcDir);
      if (!r.ok) errors.push(`SQF-VM ${rel}:\n${r.output.trim()}`);
      else parsed.push(rel);
    }
    fs.copyFileSync(path.join(addonDir, 'config.cpp'), path.join(tmp, 'config.cpp'));
    const rc = runVm(['--parse-only', '--input-config', 'config.cpp'], tmp);
    if (!rc.ok) errors.push(`SQF-VM config.cpp:\n${rc.output.trim()}`);
    // 4. Pure strategic functions are executed by SQF-VM against tests/awx-strategic-logic.sqf
    const strategic = path.join(addonDir, 'functions', 'strategic');
    const logic = path.join(root, 'tests', 'awx-strategic-logic.sqf');
    let assertions = 0;
    if (fs.existsSync(logic)) {
      const program = PURE.map(fn => `AWX_fnc_${fn} = {\n${fs.readFileSync(path.join(strategic, `fn_${fn}.sqf`), 'utf8')}\n};`).join('\n') + '\n' + fs.readFileSync(logic, 'utf8');
      fs.writeFileSync(path.join(tmp, 'awx-logic.sqf'), program);
      const rl = runVm(['--input-sqf', 'awx-logic.sqf'], tmp);
      const match = rl.output.match(/AWX_TESTS_OK (\d+)/);
      if (!rl.ok || !match) errors.push(`SQF-VM strategic assertions:\n${rl.output.trim()}`);
      else assertions = Number(match[1]);
    } else errors.push('tests/awx-strategic-logic.sqf missing');
    // 5. Pure build, mission and command functions are executed by SQF-VM against their test files
    const runPure = (label, fns, testFile, marker) => {
      const logicFile = path.join(root, 'tests', testFile);
      if (!fs.existsSync(logicFile)) { errors.push(`tests/${testFile} missing`); return 0; }
      const program = fns.map(([dir, fn]) => `AWX_fnc_${fn} = {\n${fs.readFileSync(path.join(addonDir, 'functions', dir, `fn_${fn}.sqf`), 'utf8')}\n};`).join('\n') + '\n' + fs.readFileSync(logicFile, 'utf8');
      const out = `awx-${testFile}`;
      fs.writeFileSync(path.join(tmp, out), program);
      const r = runVm(['--input-sqf', out], tmp);
      const match = r.output.match(new RegExp(`${marker} (\\d+)`));
      if (!r.ok || !match) { errors.push(`SQF-VM ${label} assertions:\n${r.output.trim()}`); return 0; }
      return Number(match[1]);
    };
    const buildAssertions = runPure('build', PURE_BUILD.map(fn => ['build', fn]), 'awx-build-logic.sqf', 'AWX_BUILD_TESTS_OK');
    const missionAssertions = runPure('missions', PURE_MISSIONS, 'awx-missions-logic.sqf', 'AWX_MISSION_TESTS_OK');
    return {
      parser: 'SQF-VM v2026.04.03 (--parse-only, A3U header shim)',
      parsedFiles: parsed.length,
      totalFiles: inputs.length,
      configParsed: rc.ok,
      pureFunctions: [...PURE, ...PURE_BUILD, ...PURE_MISSIONS.map(([, fn]) => fn)].map(fn => `AWX_fnc_${fn}`),
      assertions,
      buildAssertions,
      missionAssertions,
      awxFunctions: config.awxFunctions,
      overrides: config.overrides.map(o => `A3A >> ${o.category} >> ${o.name}`),
      a3uCategoriesChecked: config.a3uCategoriesChecked,
      headerInstalled: header,
      warnings,
      errors,
      engineExecuted: false,
    };
  } finally {
    if (path.dirname(tmp) === path.resolve(os.tmpdir()) && path.basename(tmp).startsWith('awx-sqf-')) fs.rmSync(tmp, { recursive: true, force: true });
  }
}

if (require.main === module) {
  try {
    const result = verify();
    console.log(JSON.stringify(result, null, 2));
    if (result.errors.length) process.exitCode = 1;
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  }
}
module.exports = { verify, parseConfig };
