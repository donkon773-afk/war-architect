'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {ProfileStore, MAX_PROFILES_PER_MODE} = require('../control-center/dedicated-profiles');

function tempStore() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-ded-'));
  return {dir, store: new ProfileStore(path.join(dir, 'data', 'dedicated-profiles.json'))};
}

test('one save call stores the profile, selects it and it survives a reload', () => {
  const {store} = tempStore();
  const result = store.save('becti', '  Вечер с друзьями ', {hcCount: 3, maxPlayers: 12});
  assert.equal(result.selected, 'Вечер с друзьями');
  const again = new ProfileStore(store.file).list('becti');
  assert.equal(again.selected, 'Вечер с друзьями');
  assert.equal(again.settings.hcCount, 3);
  assert.equal(again.settings.maxPlayers, 12);
  assert.equal(again.profiles.length, 1);
});

test('profiles of different modes never mix', () => {
  const {store} = tempStore();
  store.save('becti', 'Общий', {hcCount: 5});
  store.save('frontline', 'Общий', {hcCount: 1});
  assert.equal(store.list('becti').settings.hcCount, 5);
  assert.equal(store.list('frontline').settings.hcCount, 1);
  assert.equal(store.list('warlords').profiles.length, 0);
  store.remove('becti', 'Общий');
  assert.equal(store.list('becti').profiles.length, 0);
  assert.equal(store.list('frontline').profiles.length, 1, 'removing in one mode leaves the other alone');
});

test('saving under an existing name overwrites it instead of duplicating', () => {
  const {store} = tempStore();
  store.save('frontline', 'A', {hcCount: 1});
  const result = store.save('frontline', 'A', {hcCount: 4});
  assert.equal(result.profiles.length, 1);
  assert.equal(result.settings.hcCount, 4);
});

test('bad input is refused with a readable message', () => {
  const {store} = tempStore();
  assert.throws(() => store.save('becti', '   ', {}), /название/);
  assert.throws(() => store.save('nope', 'A', {}), /Неизвестный режим/);
  assert.throws(() => store.save('becti', '__proto__', {}), /занято/);
  assert.throws(() => store.select('becti', 'нет такого'), /не найден/);
  assert.equal(({}).polluted, undefined);
});

test('stored values are normalized: out-of-range numbers cannot be saved', () => {
  const {store} = tempStore();
  const result = store.save('custom', 'X', {hcCount: 50, junk: true});
  assert.equal(result.settings.hcCount, 5);
  assert.ok(!('junk' in result.settings));
});

test('a damaged file is set aside, not silently lost, and the store keeps working', () => {
  const {dir, store} = tempStore();
  fs.mkdirSync(path.dirname(store.file), {recursive: true});
  fs.writeFileSync(store.file, '{broken');
  assert.equal(store.list('becti').profiles.length, 0);
  assert.ok(fs.readdirSync(path.join(dir, 'data')).some(name => name.includes('.broken-')));
  store.save('becti', 'Новый', {});
  assert.equal(store.list('becti').selected, 'Новый');
});

test('profile count per mode is capped', () => {
  const {store} = tempStore();
  for (let i = 0; i < MAX_PROFILES_PER_MODE; i++) store.save('operations', 'p' + i, {});
  assert.throws(() => store.save('operations', 'one more', {}), /удалите/);
  store.save('operations', 'p0', {hcCount: 2});
});
