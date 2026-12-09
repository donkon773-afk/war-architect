'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

function fail(message) { throw new Error(message); }

function readLatestRuntimeDefaults(tempDir = os.tmpdir()) {
  const root = path.resolve(tempDir);
  if (!fs.existsSync(root) || !fs.statSync(root).isDirectory()) fail('Папка временных файлов недоступна.');

  const candidates = fs.readdirSync(root, { withFileTypes: true })
    .filter(entry => entry.isDirectory() && /^WA-A3UE-.+-SESSION-[A-Za-z0-9._-]{8,}$/i.test(entry.name))
    .map(entry => path.join(root, entry.name))
    .map(directory => ({ directory, mtime: fs.statSync(directory).mtimeMs }))
    .sort((a, b) => b.mtime - a.mtime);

  for (const { directory } of candidates) {
    try {
      const sessionFile = path.join(directory, 'session.json');
      if (fs.lstatSync(directory).isSymbolicLink() || fs.lstatSync(sessionFile).isSymbolicLink()) continue;
      const record = JSON.parse(fs.readFileSync(sessionFile, 'utf8').replace(/^\uFEFF/, ''));
      if (record.format !== 'war-architect-a3ue-isolated-mp-session-v1'
          || record.mode !== 'dedicated-server-headless-client-player'
          || record.launchRequested !== true
          || !Array.isArray(record.spawnedProcesses)
          || record.spawnedProcesses.length !== 3
          || new Set(record.spawnedProcesses.map(processRecord => processRecord?.role)).size !== 3
          || !['server', 'headless-client', 'player-client'].every(role => record.spawnedProcesses.some(processRecord => processRecord?.role === role))
          || !/^[a-f0-9]{32}$/i.test(record.sessionId || '')
          || path.resolve(record.sessionDirectory || '') !== path.resolve(directory)
          || record.workshopPublishedId !== '3020755032') continue;

      const armaClientExe = path.resolve(record.armaClientExe || '');
      const armaServerExe = path.resolve(record.armaServerExe || '');
      const workshopModDirectory = path.resolve(record.workshopModDirectory || '');
      const dependencyModDirectories = record.dependencyModDirectories;
      if (path.basename(armaClientExe).toLowerCase() !== 'arma3_x64.exe'
          || path.basename(armaServerExe).toLowerCase() !== 'arma3server_x64.exe'
          || path.dirname(armaClientExe).toLowerCase() !== path.dirname(armaServerExe).toLowerCase()
          || !fs.existsSync(armaClientExe) || !fs.existsSync(armaServerExe)
          || !fs.existsSync(path.join(workshopModDirectory, 'meta.cpp'))
          || !Array.isArray(dependencyModDirectories)
          || dependencyModDirectories.some(mod => typeof mod !== 'string' || !fs.existsSync(mod))) continue;

      const meta = fs.readFileSync(path.join(workshopModDirectory, 'meta.cpp'), 'utf8');
      if (!/^\s*publishedid\s*=\s*3020755032\s*;/m.test(meta)) continue;

      return {
        armaClientExe,
        armaServerExe,
        workshopModDirectory,
        dependencyModDirectories: dependencyModDirectories.map(mod => path.resolve(mod)),
        sourceSession: path.basename(directory)
      };
    } catch {
      // Ignore incomplete or malformed prior session records; keep searching.
    }
  }

  fail('Не нашёл проверенную локальную конфигурацию Arma/A3U. Заполните пути запуска один раз через настройки Antistasi.');
}

module.exports = { readLatestRuntimeDefaults };
