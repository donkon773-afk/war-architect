'use strict';
// PowerShell 7 for the launcher tests: the same candidates the Control Center uses
// (server.js), so the tests run on this PC even when `pwsh` is not on PATH.
const fs = require('node:fs');
const path = require('node:path');

function findPwsh() {
  const candidates = [
    process.env.PWSH_EXE,
    process.env.NEROAI_PWSH,
    'C:\\Program Files\\PowerShell\\7\\pwsh.exe',
    path.join(process.env.USERPROFILE || '', '.cache', 'codex-runtimes', 'codex-primary-runtime', 'dependencies', 'native', 'powershell', 'pwsh.exe'),
  ];
  return candidates.find((p) => p && fs.existsSync(p)) || 'powershell.exe';
}

module.exports = { findPwsh };
