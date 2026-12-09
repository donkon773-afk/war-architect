'use strict';

const fs = require('node:fs');
const path = require('node:path');

function readText(file) {
  try { return fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''); }
  catch { return ''; }
}

function assignment(text, key) {
  const expression = new RegExp('\\b' + key + '\\s*=\\s*"((?:""|[^"])*)"\\s*;', 'i');
  const match = text.match(expression);
  return match ? match[1].replaceAll('""', '"').trim() : '';
}

function publishedId(text) {
  const match = text.match(/\bpublishedid\s*=\s*"?(\d+)"?\s*;/i);
  return match && match[1] !== '0' ? match[1] : '';
}

function modName(directory, isAlias, metadata, numericId) {
  if (isAlias) return directory;
  const title = assignment(readText(path.join(metadata, 'meta.cpp')), 'name') ||
    assignment(readText(path.join(metadata, 'mod.cpp')), 'name');
  const label = title || numericId;
  return label.startsWith('@') ? label : '@' + label;
}

function discover(armaRoot) {
  const localRoot = path.join(armaRoot, '!Workshop');
  const steamApps = path.resolve(armaRoot, '..', '..');
  const workshopRoot = path.join(steamApps, 'workshop', 'content', '107410');
  const selected = [];
  const byPhysical = new Map();
  const byWorkshopId = new Map();
  const roots = [
    { root: localRoot, match: name => name.startsWith('@'), alias: true },
    { root: workshopRoot, match: name => /^\d{5,20}$/.test(name), alias: false }
  ];

  for (const source of roots) {
    if (!fs.existsSync(source.root)) continue;
    const entries = fs.readdirSync(source.root, { withFileTypes: true })
      .filter(entry => source.match(entry.name))
      .sort((a, b) => a.name.localeCompare(b.name));
    for (const entry of entries) {
      const folder = path.join(source.root, entry.name);
      let addonDir, pboNames, encryptedPboCount, physicalPath;
      try {
        if (!fs.statSync(folder).isDirectory()) continue;
        addonDir = path.join(folder, 'addons');
        if (!fs.statSync(addonDir).isDirectory()) continue;
        // .ebo files are encrypted PBOs: keep those mods launchable even though
        // their configs cannot be indexed by the local config reader.
        const addonFiles = fs.readdirSync(addonDir).filter(name => /\.(?:pbo|ebo)$/i.test(name));
        if (!addonFiles.length) continue;
        pboNames = addonFiles.filter(name => name.toLowerCase().endsWith('.pbo')).sort();
        encryptedPboCount = addonFiles.filter(name => name.toLowerCase().endsWith('.ebo')).length;
        physicalPath = fs.realpathSync.native(folder);
      } catch { continue; }

      const metadata = readText(path.join(folder, 'meta.cpp'));
      const numericId = source.alias ? '' : entry.name;
      const workshopId = publishedId(metadata) || numericId;
      const physicalKey = physicalPath.replace(/[\\/]+$/, '').toLowerCase();
      const idKey = workshopId.toLowerCase();
      const existing = byPhysical.get(physicalKey) || (idKey && byWorkshopId.get(idKey));
      const name = modName(entry.name, source.alias, folder, numericId);
      if (existing) {
        if (!existing.aliases.includes(folder)) existing.aliases.push(folder);
        for (const aliasName of [entry.name, name]) if (aliasName && !existing.aliasNames.includes(aliasName)) existing.aliasNames.push(aliasName);
        if (!existing.workshopId && workshopId) existing.workshopId = workshopId;
        continue;
      }

      const mod = {
        name,
        path: folder,
        workshopId,
        aliases: [folder],
        aliasNames: [entry.name, name].filter(Boolean),
        addonDir,
        pboNames,
        encryptedPboCount
      };
      selected.push(mod);
      byPhysical.set(physicalKey, mod);
      if (idKey) byWorkshopId.set(idKey, mod);
    }
  }
  return selected;
}

module.exports = { discover };
