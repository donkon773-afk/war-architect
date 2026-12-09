'use strict';
const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const {ROOT, SOURCE, OUT, filesUnder, sha256, stamp} = require('./build-acw-host');
const vm = path.join(ROOT, 'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const run = path.join(OUT, 'static', stamp());
fs.mkdirSync(run, {recursive: true});
const results = [];
function parse(args, label) {
  const r = cp.spawnSync(vm, ['-a', '--parse-only', '--suppress-welcome', '--no-work-print', '--command-dummy-binary', '4|ctrlActivate', ...args],
    {cwd: SOURCE, encoding: 'utf8', windowsHide: true, timeout: 30000, maxBuffer: 8 * 1024 * 1024});
  const log = (r.stdout || '') + (r.stderr || '');
  fs.writeFileSync(path.join(run, label + '.log'), log);
  const passed = !r.error && r.status === 0 && !/\[(ERR|FAT)\]/.test(log);
  results.push({label, passed, error: r.error?.message || null});
}
function expand(file, stack = []) {
  if (stack.includes(file)) throw Error('Recursive include: ' + file);
  return fs.readFileSync(file, 'utf8').replace(/^[ \t]*#include[ \t]+"([^"]+)"[^\r\n]*$/gm,
    (_, name) => expand(path.resolve(path.dirname(file), name.replaceAll('\\', '/')), [...stack, file]));
}
const sqf = filesUnder(SOURCE).filter(f => f.toLowerCase().endsWith('.sqf'));
for (let i = 0; i < sqf.length; i += 45) parse(sqf.slice(i, i + 45).flatMap(f => ['--input-sqf', path.join(SOURCE, f)]), 'sqf-' + i);
parse(['--input-sqf',path.join(ROOT,'addons/ACWBlackFoxBridge/fn_postInit.sqf'),'--input-sqf',path.join(ROOT,'addons/ACWBlackFoxBridge/runtime.sqf')], 'bridge-sqf');
const tests = fs.readdirSync(path.join(ROOT, 'tests')).filter(f => /^acw-.*\.sqf$/.test(f));
parse(tests.flatMap(f => ['--input-sqf', path.join(ROOT, 'tests', f)]), 'qa-sqf');
for (const file of ['description.ext', 'mission.sqm']) {
  const target = path.join(run, file + '.cpp');
  const text = expand(path.join(SOURCE, file)).replace(/\$STR_[A-Za-z0-9_]+/g, s => '"' + s + '"');
  fs.writeFileSync(target, 'class ACW_Static_Config {\n' + text + '\n};\n');
  parse(['--input-config', target], file);
}
const sourceFiles = filesUnder(SOURCE).map(f => ({path: f.replaceAll('\\', '/'), sha256: sha256(fs.readFileSync(path.join(SOURCE, f)))}));
const report = {at: new Date().toISOString(), run, sqfFiles: sqf.length, qaFiles: tests.length, results, sourceFiles,
  success: results.every(r => r.passed), scope: 'Parser only. Engine execution is recorded separately.'};
fs.writeFileSync(path.join(OUT, 'static-verification.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({run, sqfFiles: sqf.length, qaFiles: tests.length, results, success: report.success}, null, 2));
if (!report.success) process.exitCode = 1;
