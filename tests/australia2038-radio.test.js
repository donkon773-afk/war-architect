'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { appendEntry, dbPath } = require('../bridge/server');
const { parseIniEntries } = require('../bridge/protocol');
const { createRadioAdvisor, validateRadioRequest, parseRadioReply } = require('../bridge/a38-radio');

const now = Date.UTC(2026, 10, 3, 15, 0, 0, 12);
const clock = [2026, 11, 3, 15, 0, 0, 12];
const id = 'a38r_2026_11_3_15_0_0_12_1';
const command = 'Сведите огонь к нулю, пока нас не засекли.';
const envelope = ['request', [2, id, command, clock]];

test('radio only accepts a current request and one allowlisted intent', () => {
  assert.equal(validateRadioRequest(id, envelope, now).command, command);
  assert.equal(validateRadioRequest(id, envelope, now + 31000), null);
  assert.equal(validateRadioRequest(id + '_2', envelope, now), null);
  assert.equal(parseRadioReply('{"intent":"CEASE"}'), 'CEASE');
  assert.equal(parseRadioReply('{"intent":"MOVE","pos":[800,900]}'), 'NONE');
  assert.equal(parseRadioReply('{"intent":"call compile"}'), 'NONE');
  assert.equal(parseRadioReply('{"intent":["HOLD","MOVE"]}'), 'NONE');
});

test('radio bridge round trips Cyrillic in an isolated INI and deduplicates requests', async () => {
  const folder = await fs.mkdtemp(path.join(os.tmpdir(), 'a38-radio-test-'));
  const config = { transport: { iniFolder: folder } };
  const out = dbPath(config, 'A38_radio_out'), input = dbPath(config, 'A38_radio_in');
  let calls = 0;
  try {
    await appendEntry(out, 'A38_radio_out', id, envelope);
    const advisor = createRadioAdvisor({
      config,
      now: () => now,
      completion: async (_, request) => {
        calls++;
        assert.equal(request.command, command);
        return '{"intent":"CEASE"}';
      },
    });
    assert.equal(await advisor.poll(), 1);
    assert.equal(await advisor.poll(), 0);
    const until = Date.now() + 2000;
    let response;
    while (!response && Date.now() < until) {
      try { response = parseIniEntries(await fs.readFile(input, 'utf8'), 'A38_radio_in').get(id); }
      catch (error) { if (error.code !== 'ENOENT') throw error; }
      if (!response) await new Promise(resolve => setTimeout(resolve, 20));
    }
    assert.deepEqual(response, ['response', [2, id, 'CEASE', '']]);
    assert.equal(calls, 1);
  } finally {
    await Promise.all([out, input].map(file => fs.rm(file, { force: true })));
    await fs.rmdir(folder);
  }
});
