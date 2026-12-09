'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { verifySet, installVerified } = require('../tools/verify-mod-download');
const { MODS } = require('../tools/preflight');

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'ff-mods-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const source = path.join(root, 'source');
  for (const mod of MODS) {
    const dir = path.join(source, mod.name);
    fs.mkdirSync(dir, { recursive: true });
    // The actual dedicated server writes UTF-8 BOM to ServerData.json.
    fs.writeFileSync(path.join(dir, 'ServerData.json'), '\uFEFF' + JSON.stringify({ id: mod.id, name: mod.name, revision: { version: '1.0.0', dependencies: [], scenarios: [] } }));
    for (const name of ['addon.gproj', 'resourceDatabase.rdb', 'data.pak']) {
      const data = Buffer.from(name === 'addon.gproj' ? `GameProject { GUID "${mod.id}" }` : 'verified content');
      fs.writeFileSync(path.join(dir, name), data);
      fs.writeFileSync(path.join(dir, name + '_1.0.0_manifest.json'), JSON.stringify({ size: data.length, sha512: createHash('sha512').update(data).digest('hex') }));
    }
  }
  return { source, dest: path.join(root, 'installed') };
}

test('all three official checksums are verified before copying and verified again after', async t => {
  const { source, dest } = fixture(t);
  const report = await verifySet(source);
  assert.equal(report.mods.length, 3);
  const installed = await installVerified(report, dest);
  assert.deepEqual(installed.mods.map(m => m.files), report.mods.map(m => m.files));
  await assert.rejects(() => installVerified(report, dest), /already installed/);
});

test('same-size corruption blocks installation', async t => {
  const { source } = fixture(t);
  fs.writeFileSync(path.join(source, MODS[0].name, 'data.pak'), 'corrupt! content');
  await assert.rejects(() => verifySet(source), /SHA512 mismatch/);
});

test('missing dependency and an unverified extra PAK cannot pass', async t => {
  const { source } = fixture(t);
  fs.writeFileSync(path.join(source, MODS[0].name, 'extra.pak'), 'unverified');
  await assert.rejects(() => verifySet(source), /Unverified PAK/);
  fs.unlinkSync(path.join(source, MODS[0].name, 'extra.pak'));
  fs.unlinkSync(path.join(source, MODS[1].name, 'addon.gproj'));
  await assert.rejects(() => verifySet(source), /Expected one installed/);
});

test('official dev.gproj is verified and installed under its original name without an unsigned alias', async t => {
  const { source, dest } = fixture(t);
  const folder = path.join(source, MODS[0].name);
  fs.renameSync(path.join(folder, 'addon.gproj'), path.join(folder, 'dev.gproj'));
  fs.renameSync(path.join(folder, 'addon.gproj_1.0.0_manifest.json'), path.join(folder, 'dev.gproj_1.0.0_manifest.json'));
  const report = await verifySet(source);
  assert.equal(report.mods[0].projectFile, 'dev.gproj');
  const installed = await installVerified(report, dest);
  assert.ok(installed.mods[0].files.some(file => file.name === 'dev.gproj'));
  assert.equal(fs.existsSync(path.join(dest, MODS[0].name, 'addon.gproj')), false);
  await assert.rejects(() => installVerified(report, dest), /already installed/);
});
