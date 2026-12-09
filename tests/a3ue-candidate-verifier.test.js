'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const verifier = require('../tools/verify-a3ue-candidate');

function cString(value) {
  return Buffer.concat([Buffer.from(value, 'ascii'), Buffer.from([0])]);
}

function makePbo(prefix, names, { corruptChecksum = false, mutateSourceFile = null } = {}) {
  const method = Buffer.alloc(4);
  method.writeUInt32LE(0x56657273, 0);
  const chunks = [cString(''), method, Buffer.alloc(16)];
  chunks.push(cString('prefix'), cString(prefix), cString(''));
  const payloads = [];
  const moduleName = Object.entries(verifier.REQUIRED).find(([fileName, required]) => required.prefix === prefix
    || required.files.every(entry => names.includes(entry)))?.[0]?.slice('wa_a3ue_'.length, -'.pbo'.length);
  const sourceNames = moduleName ? new Set(verifier.sourceFilesForAddon(`wa_a3ue_${moduleName}.pbo`)) : new Set();
  for (const name of names) {
    const sourcePath = moduleName && sourceNames.has(name)
      ? path.join(__dirname, '..', 'a3ue-extender', 'addons', moduleName, name.replaceAll('/', path.sep).replaceAll('\\', path.sep))
      : null;
    let payload = sourcePath && fs.existsSync(sourcePath) ? fs.readFileSync(sourcePath) : Buffer.from(`fixture:${name}`, 'utf8');
    if (name.replaceAll('\\', '/') === String(mutateSourceFile || '').replaceAll('\\', '/')) payload = Buffer.concat([payload, Buffer.from('\n// mismatched fixture\n')]);
    chunks.push(cString(name));
    const header = Buffer.alloc(20);
    header.writeUInt32LE(0, 0);
    header.writeUInt32LE(payload.length, 4);
    header.writeUInt32LE(0, 8);
    header.writeUInt32LE(0, 12);
    header.writeUInt32LE(payload.length, 16);
    chunks.push(header);
    payloads.push(payload);
  }
  chunks.push(cString(''), Buffer.alloc(20), ...payloads);
  const body = Buffer.concat(chunks);
  const checksum = crypto.createHash('sha1').update(body).digest();
  if (corruptChecksum) checksum[0] ^= 0xff;
  return Buffer.concat([body, Buffer.from([0]), checksum]);
}

function requiredEntries(fileName) {
  return verifier.expectedPboEntries(fileName);
}

test('candidate verifier requires the passive artillery observer in the fires PBO', () => {
  const fires = requiredEntries('wa_a3ue_fires.pbo');
  assert.ok(fires.includes('functions/fn_registerArtilleryObserver.sqf'));
  assert.ok(fires.includes('functions/fn_registerArtilleryObserver.sqfc'));
});

test('CLI usage points to the repository-root dist candidate path', () => {
  const script = path.resolve(__dirname, '..', 'tools', 'verify-a3ue-candidate.js');
  const result = spawnSync(process.execPath, [script], { encoding: 'utf8' });

  assert.equal(result.status, 2);
  assert.match(result.stderr, /<dist\/a3ue-extender-candidate-\.\.\.>/);
  assert.doesNotMatch(result.stderr, /a3ue-extender\/dist/);
});

test('PBO inspector reports checksum corruption without altering the PBO', () => {
  const name = 'wa_a3ue_ai.pbo';
  const bytes = makePbo(verifier.REQUIRED[name].prefix, requiredEntries(name), { corruptChecksum: true });
  const before = Buffer.from(bytes);
  const result = verifier.inspectPbo('fixture.pbo', name, bytes);

  assert.equal(result.verified, false);
  assert.ok(result.errors.some(error => /SHA-1 checksum/.test(error)));
  assert.equal(result.sizeBytes, bytes.length);
  assert.equal(result.sha256, crypto.createHash('sha256').update(bytes).digest('hex').toUpperCase());
  assert.deepEqual(bytes, before);
});

test('PBO inspector rejects an unexpected prefix and identifies it in the JSON result', () => {
  const name = 'wa_a3ue_air.pbo';
  const bytes = makePbo('x\\wrong\\prefix', requiredEntries(name));
  const result = verifier.inspectPbo('fixture.pbo', name, bytes);

  assert.equal(result.verified, false);
  assert.equal(result.actualPrefix, 'x\\wrong\\prefix');
  assert.ok(result.errors.some(error => /expected/.test(error)));
});

test('PBO inspector rejects any unexpected file entry, including an unregistered nested path', () => {
  const name = 'wa_a3ue_ai.pbo';
  const unexpected = 'functions/unregistered/fn_payload.sqf';
  const bytes = makePbo(verifier.REQUIRED[name].prefix, [...requiredEntries(name), unexpected]);
  const result = verifier.inspectPbo('fixture.pbo', name, bytes);

  assert.equal(result.verified, false);
  assert.deepEqual(result.unexpectedEntries, [unexpected]);
  assert.ok(result.errors.some(error => /Unexpected PBO entries/.test(error)));
});

test('candidate verifier refuses a candidate missing one of the four addon PBOs', () => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-test-'));
  try {
    const addons = path.join(candidate, 'addons');
    fs.mkdirSync(addons);
    const fileName = 'wa_a3ue_ai.pbo';
    fs.writeFileSync(path.join(addons, fileName), makePbo(verifier.REQUIRED[fileName].prefix, requiredEntries(fileName)));
    assert.throws(() => verifier.verifyCandidate(candidate), /exactly four expected PBOs/);
  } finally {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  }
});

test('candidate addons folder rejects extra files and directories', t => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-extra-addon-entry-test-'));
  t.after(() => {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  });
  const addons = path.join(candidate, 'addons');
  fs.mkdirSync(addons);
  for (const name of Object.keys(verifier.REQUIRED)) fs.writeFileSync(path.join(addons, name), Buffer.alloc(0));
  fs.mkdirSync(path.join(addons, 'unexpected-directory'));

  assert.throws(() => verifier.assertFreshCandidateDirectory(candidate), /no extra files or directories/);
});

test('verified candidate report provides exact hash map for isolated launch pinning', t => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-manifest-test-'));
  t.after(() => {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  });
  fs.mkdirSync(path.join(candidate, 'addons'));
  fs.writeFileSync(path.join(candidate, 'mod.cpp'), 'name = "fixture";');
  for (const [name, required] of Object.entries(verifier.REQUIRED)) {
    fs.writeFileSync(path.join(candidate, 'addons', name), makePbo(required.prefix, requiredEntries(name)));
  }
  const report = verifier.verifyCandidate(candidate);
  assert.equal(report.verified, true);
  assert.equal(report.sourceInputManifest.present, false);
  assert.deepEqual(Object.keys(report.candidateBuild.files).sort(), Object.keys(verifier.REQUIRED).sort());
  for (const addon of report.addons) {
    assert.equal(report.candidateBuild.files[path.basename(addon.path)].sha256.toLowerCase(), addon.sha256.toLowerCase());
    assert.equal(addon.sourceComparison.verified, true);
    assert.ok(addon.sourceComparison.comparedFileCount > 0);
    assert.equal(addon.sourceComparison.expectedFileCount, addon.sourceComparison.comparedFileCount);
    assert.match(addon.sourceComparison.sourceInputSha256, /^[A-F0-9]{64}$/);
  }
  const ai = report.addons.find(addon => path.basename(addon.path) === 'wa_a3ue_ai.pbo');
  const orderedInputs = ai.sourceComparison.files.map(file => [file.path, file.sourceSha256])
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  const stableDigest = crypto.createHash('sha256').update(JSON.stringify(orderedInputs)).digest('hex').toUpperCase();
  assert.equal(ai.sourceComparison.sourceInputSha256, stableDigest);
});

test('source-input manifest pins current input digest and candidate PBO hashes', t => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-source-manifest-test-'));
  t.after(() => {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  });
  const addons = path.join(candidate, 'addons');
  fs.mkdirSync(addons);
  for (const [name, required] of Object.entries(verifier.REQUIRED)) {
    fs.writeFileSync(path.join(addons, name), makePbo(required.prefix, requiredEntries(name)));
  }

  const initial = verifier.verifyCandidate(candidate);
  assert.equal(initial.verified, true);
  const manifest = verifier.buildSourceInputManifest(candidate, initial);
  fs.writeFileSync(verifier.sourceManifestPath(candidate), `${JSON.stringify(manifest, null, 2)}\n`);
  const verified = verifier.verifyCandidate(candidate);
  assert.equal(verified.verified, true);
  assert.equal(verified.sourceInputManifest.verified, true);

  manifest.pboSha256['wa_a3ue_ai.pbo'].sha256 = '0'.repeat(64);
  fs.writeFileSync(verifier.sourceManifestPath(candidate), `${JSON.stringify(manifest, null, 2)}\n`);
  const tampered = verifier.verifyCandidate(candidate);
  assert.equal(tampered.verified, false);
  assert.ok(tampered.sourceInputManifest.errors.some(error => /does not match/.test(error)));
});

test('source-input manifest failure still returns per-addon parse errors', t => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-invalid-pbo-manifest-test-'));
  t.after(() => {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  });
  const addons = path.join(candidate, 'addons');
  fs.mkdirSync(addons);
  for (const [name, required] of Object.entries(verifier.REQUIRED)) {
    fs.writeFileSync(path.join(addons, name), makePbo(required.prefix, requiredEntries(name)));
  }
  const initial = verifier.verifyCandidate(candidate);
  assert.equal(initial.verified, true);
  fs.writeFileSync(verifier.sourceManifestPath(candidate), `${JSON.stringify(verifier.buildSourceInputManifest(candidate, initial), null, 2)}\n`);

  fs.writeFileSync(path.join(addons, 'wa_a3ue_ai.pbo'), Buffer.from('invalid PBO'));
  const report = verifier.verifyCandidate(candidate);
  const ai = report.addons.find(addon => path.basename(addon.path) === 'wa_a3ue_ai.pbo');
  assert.equal(report.verified, false);
  assert.ok(ai.errors.some(error => /too small/.test(error)));
  assert.equal(report.sourceInputManifest.present, true);
  assert.equal(report.sourceInputManifest.verified, false);
  assert.ok(report.sourceInputManifest.errors.some(error => /addon inspection failed.*wa_a3ue_ai\.pbo/.test(error)));
});

test('candidate verifier detects an embedded SQF file that differs from current source', t => {
  const dist = path.resolve(__dirname, '..', 'dist');
  fs.mkdirSync(dist, { recursive: true });
  const candidate = fs.mkdtempSync(path.join(dist, 'a3ue-extender-candidate-source-drift-test-'));
  t.after(() => {
    const resolvedDist = path.resolve(dist) + path.sep;
    const resolvedCandidate = path.resolve(candidate);
    assert.ok(resolvedCandidate.startsWith(resolvedDist));
    fs.rmSync(resolvedCandidate, { recursive: true, force: true });
  });
  const addons = path.join(candidate, 'addons');
  fs.mkdirSync(addons);
  for (const [name, required] of Object.entries(verifier.REQUIRED)) {
    const options = name === 'wa_a3ue_ai.pbo'
      ? { mutateSourceFile: 'functions\\fn_aiRuntimeInit.sqf' }
      : {};
    fs.writeFileSync(path.join(addons, name), makePbo(required.prefix, required.files, options));
  }
  const report = verifier.verifyCandidate(candidate);
  assert.equal(report.verified, false);
  const ai = report.addons.find(addon => path.basename(addon.path) === 'wa_a3ue_ai.pbo');
  assert.ok(ai.errors.some(error => /Embedded SQF differs from source/.test(error)));
});

test('candidate directory freshness requires the designated dist child and candidate naming', () => {
  assert.throws(() => verifier.assertFreshCandidateDirectory(os.tmpdir()), /child directory/);
});
