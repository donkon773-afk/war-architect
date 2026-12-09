'use strict';

const path = require('node:path');
const { scanInstalled } = require('./mod-inventory');
const { scanOfficial, resolveMods, stageSourceFixes } = require('./compat-addons');

const [addonsRoot, roots, ...options] = process.argv.slice(2);
try {
  if (!addonsRoot || !roots) throw new Error('Usage: node resolve-mods.js ADDONS_DIRECTORY GUID[,GUID] [--compatibility Auto|None] [--source] [--stage-source DIRECTORY] [--game-addons DIRECTORY]');
  let compatibility = 'Auto', sourceRoot, stageDirectory, gameAddons;
  for (let index = 0; index < options.length; index++) {
    const name = options[index];
    if (name === '--source') sourceRoot = path.resolve(__dirname, '..');
    else if (['--compatibility', '--stage-source', '--game-addons'].includes(name)) {
      const value = options[++index];
      if (!value || value.startsWith('--')) throw new Error(`Missing value for ${name}`);
      if (name === '--compatibility') compatibility = value;
      if (name === '--stage-source') stageDirectory = value;
      if (name === '--game-addons') gameAddons = value;
    } else throw new Error(`Unknown resolver option: ${name}`);
  }
  if (stageDirectory && !sourceRoot) throw new Error('--stage-source requires --source');
  const inventory = scanInstalled(addonsRoot);
  const result = resolveMods(inventory, roots.split(','), { compatibility, sourceRoot, official: scanOfficial(gameAddons) });
  if (stageDirectory && result.ok) stageSourceFixes(result, stageDirectory);
  process.stdout.write(JSON.stringify(result));
  if (!result.ok) process.exitCode = 1;
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
