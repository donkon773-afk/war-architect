'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { inspect, MODS } = require('../tools/preflight');
test('Takistan requires the map and both complete dependency packages', t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'ff-preflight-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const options = { game: path.join(root, 'game'), addons: path.join(root, 'mods'), workbenchCandidates: [] };
  assert.equal(inspect(options).gates.takistanDependenciesPresent, false);
  for (const mod of MODS) {
    const dir = path.join(options.addons, mod.name);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'addon.gproj'), `GameProject { GUID "${mod.id}" TITLE "${mod.name}" }`);
    fs.writeFileSync(path.join(dir, 'data.pak'), 'fixture');
    fs.writeFileSync(path.join(dir, 'resourceDatabase.rdb'), 'fixture');
  }
  const result = inspect(options);
  assert.equal(result.gates.takistanDependenciesPresent, true);
  assert.equal(result.gates.inGameCampaignVerified, false);
  fs.unlinkSync(path.join(options.addons, MODS[1].name, 'resourceDatabase.rdb'));
  assert.equal(inspect(options).gates.takistanDependenciesPresent, false);
});
