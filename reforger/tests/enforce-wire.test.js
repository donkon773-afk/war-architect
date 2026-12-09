'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { validateRequest } = require('../bridge/protocol');

test('Enforce mapId DTO is accepted and normalized to the model context', () => {
  const wire = { protocolVersion: 1, requestId: 'AW-1-1', sessionId: 'AW-1', channel: 'NPC', text: 'Как прошёл день?', roster: [], targets: [], context: { mapId: 'takistan', phase: 'hold', location: 'Пост', speaker: 'AW_NPC', history: [] } };
  assert.equal(validateRequest(wire).context.map, 'takistan');
  assert.throws(() => validateRequest({ ...wire, context: { ...wire.context, map: 'everon' } }), /Conflicting/);
});

test('omitted native empty roster and targets normalize without weakening present-array validation', () => {
  for (const channel of ['NPC', 'SQUAD']) {
    const wire = { protocolVersion: 1, requestId: 'AW-2-1', sessionId: 'AW-2', channel, text: 'Как прошёл день?', context: { mapId: 'everon', speaker: 'AW_NPC' } };
    const normalized = validateRequest(wire);
    assert.deepEqual(normalized.roster, []);
    assert.deepEqual(normalized.targets, []);
    assert.deepEqual(normalized.context.history, []);
    for (const malformed of [null, {}, 'R0']) {
      assert.throws(() => validateRequest({ ...wire, roster: malformed }));
      assert.throws(() => validateRequest({ ...wire, targets: malformed }));
    }
  }
});
