'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const settings = require('../control-center/dedicated-settings');
const cfg = require('../control-center/dedicated-config');

test('every setting has a section, a label and a plain-language help text', () => {
  const sections = new Set(settings.SECTIONS.map(s => s.id));
  const seen = new Set();
  for (const field of settings.FIELDS) {
    assert.ok(sections.has(field.section), field.id + ' section');
    assert.ok(field.label && field.help && field.help.length > 15, field.id + ' needs label and help');
    assert.ok(!seen.has(field.id), field.id + ' duplicated');
    seen.add(field.id);
    if (field.type === 'choice') assert.ok(field.options.some(o => o[0] === field.default), field.id + ' default must be an option');
  }
});

test('normalize clamps numbers, drops unknown keys and fills defaults', () => {
  const s = settings.normalize({hcCount: 99, maxPlayers: -5, limitFPS: 'abc', evil: 1, malloc: 'nope', hostname: 'A\u0000B'});
  assert.equal(s.hcCount, 5);
  assert.equal(s.maxPlayers, 1);
  assert.equal(s.limitFPS, 50);
  assert.equal(s.malloc, '');
  assert.equal(s.hostname, 'AB');
  assert.ok(!('evil' in s));
  assert.equal(Object.keys(s).length, settings.FIELDS.length);
});

test('server.cfg escapes quotes, counts HC slots and whitelists local headless clients', () => {
  const text = cfg.buildServerCfg({hostname: 'My "best" server', maxPlayers: 10, hcCount: 3, motd: 'привет\n\nвторая'}, 'Front_v1.Altis');
  assert.match(text, /hostname = "My ""best"" server";/);
  assert.match(text, /maxPlayers = 13;/);
  assert.match(text, /headlessClients\[\] = \{"127\.0\.0\.1"\};/);
  assert.match(text, /localClient\[\] = \{"127\.0\.0\.1"\};/);
  assert.match(text, /motd\[\] = \{"привет", "вторая"\};/);
  assert.match(text, /template = "Front_v1\.Altis";/);
});

test('remote HC addresses are added only when valid', () => {
  const text = cfg.buildServerCfg({hcCount: 1, hcLocalOnly: false, hcExtraIps: '192.168.1.20\nnot-an-ip\n999.1.1.1'});
  assert.match(text, /headlessClients\[\] = \{"127\.0\.0\.1", "192\.168\.1\.20"\};/);
});

test('mission name that could break out of the config is refused', () => {
  assert.throws(() => cfg.missionTemplate('a";evil="1.Altis'));
  assert.throws(() => cfg.missionTemplate('NoWorld'));
  assert.equal(cfg.missionTemplate('Napf_Front_v12.Napf.pbo'), 'Napf_Front_v12.Napf');
});

test('affinity follows the A3 Optimizer layout: 12 threads', () => {
  // documented examples from a3optimizer2/src/hc.rs
  let p = cfg.planAffinity(12, 1);
  assert.deepEqual([p.game, p.server, p.clients], [0x03Fn, 0x3C0n, [0xC00n]]);
  p = cfg.planAffinity(12, 2);
  assert.deepEqual([p.game, p.server, p.clients], [0x03Fn, 0x0F0n, [0x300n, 0xC00n]]);
  p = cfg.planAffinity(12, 3);
  assert.deepEqual([p.game, p.server, p.clients], [0x00Fn, 0x030n, [0x0C0n, 0x300n, 0xC00n]]);
  p = cfg.planAffinity(12, 4);
  assert.deepEqual([p.game, p.server, p.clients], [0x003n, 0x00Cn, [0x030n, 0x0C0n, 0x300n, 0xC00n]]);
  p = cfg.planAffinity(12, 5);
  assert.equal(p.clients.length, 5);
  assert.equal(p.clients[4], p.clients[0], 'the fifth client shares a core with the first');
  for (const m of [p.game, p.server].concat(p.clients)) assert.ok(m > 0n && m < (1n << 12n));
});

test('fewer than four cores: nobody is pinned', () => {
  const plan = cfg.planAffinity(6, 2);
  assert.equal(plan.pinned, false);
  assert.equal(plan.server, null);
  assert.deepEqual(plan.clients, [null, null]);
});

test('launch plan: server plus N staggered headless clients with the same mods', () => {
  const plan = cfg.buildLaunchPlan({hcCount: 5, password: 'secret', port: 2402, hcDelay: 10, hcWaitServer: 30}, {gameDir: 'H:\\Arma 3', runDir: 'G:\\run', mission: 'M.Altis', mods: ['@CBA_A3', 'H:\\ws\\450814997'], serverMods: ['@AW'], logicalCpus: 12});
  assert.equal(plan.clients.length, 5);
  assert.equal(plan.slots, 21);
  assert.ok(plan.server.args.includes('-port=2402'));
  assert.ok(plan.server.args.includes('-autoInit'));
  assert.ok(plan.server.args.includes('-mod=@CBA_A3;H:\\ws\\450814997'));
  assert.ok(plan.server.args.includes('-serverMod=@AW'));
  assert.deepEqual(plan.clients.map(c => c.delaySeconds), [30, 40, 50, 60, 70]);
  assert.deepEqual(plan.env, {SteamAppId: '233780', SteamGameId: '233780'});
  for (const client of plan.clients) {
    assert.ok(client.args.includes('-client'));
    assert.ok(client.args.includes('-connect=127.0.0.1'));
    assert.ok(client.args.includes('-port=2402'));
    assert.ok(client.args.includes('-password=secret'));
    assert.ok(client.args.includes('-mod=@CBA_A3;H:\\ws\\450814997'));
    assert.ok(!client.args.some(a => a.startsWith('-serverMod')));
  }
  assert.equal(new Set(plan.clients.map(c => c.args.find(a => a.startsWith('-profiles=')))).size, 5, 'each HC has its own profile folder');
  assert.equal(plan.files.length, 3);
});

test('describePlan never prints the password', () => {
  const plan = cfg.buildLaunchPlan({hcCount: 1, password: 'hunter2'}, {gameDir: 'H:\\A', runDir: 'G:\\r', logicalCpus: 8});
  const text = JSON.stringify(cfg.describePlan(plan));
  assert.ok(!text.includes('hunter2'));
  assert.ok(text.includes('-password=***'));
});

test('zero headless clients: no HC whitelist, plain server on its two cores', () => {
  const plan = cfg.buildLaunchPlan({hcCount: 0}, {gameDir: 'H:\\A', runDir: 'G:\\r', logicalCpus: 12});
  assert.equal(plan.clients.length, 0);
  assert.equal(plan.server.affinity, 0xF00n);
  assert.ok(!plan.files[0].text.includes('headlessClients'));
  assert.ok(!plan.server.args.some(a => a.startsWith('-cpuCount')));
});

test('server profile carries custom difficulty and AI level', () => {
  const text = cfg.buildServerProfile({aiSkill: 0.8, aiPrecision: 0.35, thirdPersonView: '0', mapContent: true});
  assert.match(text, /skillAI = 0\.8;/);
  assert.match(text, /precisionAI = 0\.35;/);
  assert.match(text, /thirdPersonView = 0;/);
  assert.match(text, /mapContent = 1;/);
  assert.match(text, /aiLevelPreset = 3;/);
});
