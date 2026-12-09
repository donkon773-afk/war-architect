'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { verifyPackage, installVerified } = require('./verify-mod-download');
const { scanInstalled } = require('./mod-inventory');

(async () => {
  const [source, ids, output, destination] = process.argv.slice(2);
  if (!source || !ids || !output || !/^[A-Fa-f0-9]{16}(,[A-Fa-f0-9]{16})*$/.test(ids)) {
    throw new Error('Usage: node verify-selected-mods.js SOURCE_ADDONS GUID[,GUID] REPORT_JSON [INSTALL_ADDONS]');
  }
  const inventory = scanInstalled(source);
  const mods = [];
  for (const id of new Set(ids.toUpperCase().split(','))) {
    const matches = inventory.addons.filter(mod => mod.id === id);
    if (matches.length !== 1) throw new Error(`Expected exactly one complete package for ${id}`);
    mods.push(await verifyPackage(matches[0].path, id));
  }
  const verified = { checkedAt: new Date().toISOString(), method: 'Official download manifests: sizes and whole-file SHA512', mods };
  const report = destination ? await installVerified(verified, destination) : verified;
  fs.mkdirSync(path.dirname(path.resolve(output)), { recursive: true });
  fs.writeFileSync(output, `${JSON.stringify(report, null, 2)}\n`);
  console.log(JSON.stringify({ report: path.resolve(output), installed: Boolean(destination), mods: report.mods.map(({ id, version, size, files }) => ({ id, version, size, verifiedFiles: files.length })) }, null, 2));
})().catch(error => { console.error(error.message); process.exitCode = 1; });
