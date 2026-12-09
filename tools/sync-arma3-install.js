'use strict';

const path = require('node:path');
const { spawnSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const jobs = [
  'scan-mod-assets.js',
  'scan-campaign-equipment.js',
  'scan-worlds.js',
  'resolve-asset-names.js',
  'faction-preset-config.js'
];

for (const job of jobs) {
  console.log(`\n=== Arma 3 inventory: ${job} ===`);
  const result = spawnSync(process.execPath, [path.join(__dirname, job)], {
    cwd: root,
    stdio: 'inherit',
    windowsHide: true
  });
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error(`${job} завершился с кодом ${result.status ?? 'без кода'}.`);
}

console.log('\nКаталог модов и связанные справочники Arma 3 обновлены. Новые моды добавлены в список установки, но не выбраны для запуска автоматически.');
