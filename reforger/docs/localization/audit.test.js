'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { table, classifyLiteral, dictionary } = require('../../tools/localization-audit');
test('compiled StringTable supports continued descriptions and literal closing braces', () => {
  const source = 'StringTableRuntime { Ids { "LONG" "BRACE" } Texts { "first " \\\n "second" "Keep } inside text" } }';
  assert.deepEqual(table(source), [{ id: 'LONG', text: 'first second' }, { id: 'BRACE', text: 'Keep } inside text' }]);
});
test('malformed table alignment fails rather than associating wrong strings', () => {
  assert.throws(() => table('Ids { "A" "B" } Texts { "only one" }'), /length mismatch/);
});
test('coverage does not hide a user-facing literal also used as a widget ID', () => {
  const mixed = { text: 'Command', occurrences: [{ context: 'FindAnyWidget("Command")' }, { context: 'Text(0, "Command")' }] };
  assert.equal(classifyLiteral(mixed, new Map()).classification, 'needs-context-review');
  assert.equal(classifyLiteral({ ...mixed, occurrences: mixed.occurrences.slice(0, 1) }, new Map()).classification, 'technical-identifier');
});
test('dynamic concat links are distinguished from exact rendered-string coverage', () => {
  const translations = new Map([['Head to %1 and find the officer', 'Направляйтесь в %1 и найдите офицера']]);
  assert.equal(classifyLiteral({ text: 'Head to ', occurrences: [{ context: 'return "Head to " + name;' }] }, translations).classification, 'fragment-linked-to-reviewed-template');
  assert.equal(classifyLiteral({ text: 'officer', occurrences: [{ context: 'return name;' }] }, new Map()).classification, 'needs-context-review');
});
test('reviewed source dictionaries retain placeholders and proper-number models', () => {
  const rows = dictionary();
  assert.ok(rows.size >= 853);
  assert.equal(rows.get('PAGE %1 OF %2'), 'СТРАНИЦА %1 ИЗ %2');
  assert.equal(rows.has('M1A1 TUSK / 120 mm / 7.62'), false);
  assert.ok(rows.get('Head to %1 and find the officer').includes('%1'));
});
test('an exclusion becomes stale when the same token gains a user-facing context', () => {
  const literal = { text: 'ActionToken', occurrences: [{ file: 'menu.c', line: 7, context: 'action = "ActionToken";' }] };
  const contextSha256 = crypto.createHash('sha256').update(JSON.stringify(literal.occurrences)).digest('hex');
  const decisions = new Map([['ActionToken', { classification: 'reviewed-internal', reason: 'Exact action route', contextSha256 }]]);
  assert.equal(classifyLiteral(literal, new Map(), decisions).classification, 'reviewed-internal');
  const changed = { ...literal, occurrences: [...literal.occurrences, { file: 'menu.c', line: 8, context: 'label.SetText("ActionToken");' }] };
  assert.equal(classifyLiteral(changed, new Map(), decisions).classification, 'needs-context-review');
});
