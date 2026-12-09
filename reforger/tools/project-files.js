'use strict';

const fs = require('node:fs');

// Workshop projects are not necessarily named addon.gproj (ACE publishes
// dev.gproj). Keep their original names and let callers validate every GUID.
function projectFiles(directory) {
  return fs.readdirSync(directory, { withFileTypes: true })
    .filter(entry => entry.isFile() && /\.gproj$/i.test(entry.name))
    .map(entry => entry.name)
    .sort((a, b) => a.localeCompare(b, 'en'));
}

module.exports = { projectFiles };
