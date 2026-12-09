'use strict';

// Identity of the bridge code on disk. A running bridge reports the value it
// computed at startup; the launcher compares it with the current files so a
// bridge started before an update is never silently reused (stale schemas
// reject requests from the updated game module).
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');

function bridgeBuildId(directory = __dirname) {
  const hash = createHash('sha256');
  for (const name of fs.readdirSync(directory).filter(file => file.endsWith('.js')).sort()) {
    hash.update(name).update('\0').update(fs.readFileSync(path.join(directory, name))).update('\0');
  }
  return hash.digest('hex').slice(0, 16);
}

module.exports = { bridgeBuildId };
if (require.main === module) process.stdout.write(bridgeBuildId());
