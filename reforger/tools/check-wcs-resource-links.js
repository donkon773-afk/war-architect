'use strict';

// A fast, repeatable preflight for the exact resources that failed in the
// original engine log. Native gameplay checks are a separate acceptance gate.
const fs = require('node:fs');
const path = require('node:path');
const { scanInstalled, indexAddon } = require('./mod-inventory');
const { scanOfficial, resolveMods } = require('./compat-addons');

const root = path.resolve(__dirname, '..');
const mode = process.argv[2] || 'Auto';
const output = path.resolve(process.argv[3] || path.join(root, 'runtime', `wcs-resource-links-${mode.toLowerCase()}.json`));
const fixture = JSON.parse(fs.readFileSync(path.join(root, 'docs/wcs-resource-regression.json'), 'utf8'));
const closure = resolveMods(scanInstalled(), ['6AC718E283A70A5E'], {
  compatibility: mode, sourceRoot: root, official: scanOfficial()
});
if (!closure.ok) throw new Error(`Incomplete dependency closure: ${JSON.stringify(closure.missing)}`);
const resources = fixture.resources.map(({ resource }) => {
  const [, guid, name] = resource.match(/^\{([A-F0-9]{16})\}(.+)$/);
  return { resource, guid, name, providers: [] };
});
for (const addon of closure.orderedAddons) {
  // These two authored dependency/override projects do not supply the original
  // third-party content being tested; the original PAK payload must exist.
  if (addon.sourceManaged || /^AAF0382038/.test(addon.id)) continue;
  const index = indexAddon(addon);
  for (const item of resources) {
    const entry = index.resources.find(entry => entry.guid === item.guid && entry.name.toLowerCase() === item.name.toLowerCase());
    if (!entry) continue;
    const payloads = index.packages.get(entry.name.toLowerCase()) || [];
    if (payloads.length === 1) item.providers.push({ addonId: addon.id, addonName: addon.name, package: payloads[0].file });
  }
}
const missing = resources.filter(item => !item.providers.length).map(item => item.resource);
const report = { checkedAt: new Date().toISOString(), compatibility: mode, passed: !missing.length, scope: 'exact GUID/path and original PAK payload in the selected dependency closure; not a gameplay test', resources, missing };
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({ mode, passed: report.passed, total: resources.length, resolved: resources.length - missing.length, missing, report: output }));
if (!report.passed) process.exitCode = 1;
