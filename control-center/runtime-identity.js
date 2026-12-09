'use strict';

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const ignoredDirectories = new Set(['.git', 'data', 'logs', 'node_modules']);
const sourceExtensions = new Set(['.cmd', '.css', '.html', '.js', '.ps1']);

function sourceFiles(directory = __dirname) {
  return fs.readdirSync(directory, { withFileTypes: true })
    .filter(entry => !entry.isDirectory() || !ignoredDirectories.has(entry.name))
    .flatMap(entry => {
      const absolute = path.join(directory, entry.name);
      if (entry.isDirectory()) return sourceFiles(absolute);
      return sourceExtensions.has(path.extname(entry.name).toLowerCase()) && !entry.name.endsWith('.test.js')
        ? [absolute]
        : [];
    })
    .sort((left, right) => left.localeCompare(right));
}

const build = crypto.createHash('sha256');
for (const file of sourceFiles()) {
  build.update(path.relative(__dirname, file).replace(/\\/g, '/'));
  build.update('\0');
  build.update(fs.readFileSync(file));
  build.update('\0');
}

const root = path.resolve(__dirname).toLowerCase();
const instanceId = crypto.createHash('sha256').update(root).digest('hex').slice(0, 16);
const buildId = build.digest('hex').slice(0, 16);
const identity = { application: 'War Architect Control Center', instanceId, buildId };

if (require.main === module) process.stdout.write(JSON.stringify(identity));
module.exports = identity;
