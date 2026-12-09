'use strict';
// Reproducible Russian runtime tables. Original Workshop packages are read-only.
const fs = require('node:fs');
const path = require('node:path');
const { table } = require('./localization-audit');
const { buildResourceDatabase } = require('./asset-build-rdb');
const ROOT = path.resolve(__dirname, '..');
const DIR = path.join(ROOT, 'docs/localization');
function readOptional(name, fallback) { const p = path.join(DIR, name); return fs.existsSync(p) ? JSON.parse(fs.readFileSync(p, 'utf8')) : fallback; }
function placeholders(text) { return (text.match(/%\d+|%[sdf]|\{\d+\}/g) || []).sort().join('|'); }
function build() {
  const inventory = JSON.parse(fs.readFileSync(path.join(DIR, 'inventory.json'), 'utf8'));
  const explicit = Object.assign({}, readOptional('table-translations.json', {}), readOptional('rhs-table-translations.json', {}));
  const proper = new Set([...readOptional('table-proper-names.json', []), ...readOptional('rhs-table-proper-names.json', [])]);
  const known = new Map();
  for (const t of inventory.tables) for (const r of t.rows) if (/[а-яё]/iu.test(r.russian)) known.set(r.english, r.russian);
  const report = { schemaVersion: 1, scope: 'Russian runtime StringTable overrides; reviewed model/brand names remain unchanged', tables: [], translated: 0, reused: 0, properNames: 0, unresolved: [] };
  const seenGuid = new Set(), nativeCases = [];
  for (const t of inventory.tables) {
    if (!/^[A-F0-9]{16}$/.test(t.guid) || seenGuid.has(t.guid)) throw new Error('Missing/duplicate original Russian table GUID: ' + t.file);
    seenGuid.add(t.guid);
    let changed = 0;
    const rows = t.rows.map(r => {
      let text = r.russian || r.english;
      if (r.untranslated) {
        if (Object.hasOwn(explicit, r.english)) { text = explicit[r.english]; report.translated++; }
        else if (known.has(r.english)) { text = known.get(r.english); report.reused++; }
        else if (proper.has(r.english)) report.properNames++;
        else report.unresolved.push({ file: t.file, id: r.id, english: r.english });
      }
      if ((r.english && !text) || placeholders(r.english) !== placeholders(text)) throw new Error('Missing text or mismatched placeholders: ' + r.id);
      if (text !== (r.russian || r.english)) changed++;
      return { id: r.id, text };
    });
    if (!changed) continue;
    const filename = t.file.replace(/^languages?\//i, prefix => prefix.toLowerCase() === 'languages/' ? 'Languages/' : 'Language/');
    if (!/^Languages?\/[\w.-]+\.ru_ru\.conf$/.test(filename)) throw new Error('Unsafe table path: ' + filename);
    const target = path.join(ROOT, 'compat-wcs', filename);
    const quote = s => JSON.stringify(s).replaceAll('\\u2028', ' ');
    const content = `StringTableRuntime {\n Ids {\n${rows.map(r => '  ' + quote(r.id)).join('\n')}\n }\n Texts {\n${rows.map(r => '  ' + quote(r.text)).join('\n')}\n }\n}\n`;
    const parsed = table(content);
    if (JSON.stringify(parsed) !== JSON.stringify(rows)) throw new Error('Serialization round-trip changed table: ' + t.file);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, content, 'utf8');
    fs.writeFileSync(target + '.meta', `MetaFileClass {\n Name "{${t.guid}}${filename}"\n}\n`, 'utf8');
    report.tables.push({ file: filename, guid: t.guid, addonId: t.addonId, rows: rows.length, changed });
    const probe = rows.find((r, i) => r.text !== (t.rows[i].russian || t.rows[i].english));
    nativeCases.push({ source: '#' + probe.id, expected: probe.text });
  }
  buildResourceDatabase(path.join(ROOT, 'compat-wcs'));
  fs.writeFileSync(path.join(DIR, 'table-coverage.json'), JSON.stringify(report, null, 2) + '\n');
  fs.writeFileSync(path.join(DIR, 'native-table-cases.json'), JSON.stringify({ enabled: true, tables: nativeCases }, null, 2) + '\n');
  return report;
}
module.exports = { build, placeholders };
if (require.main === module) { const r = build(); console.log(JSON.stringify({ tables: r.tables.length, translated: r.translated, reused: r.reused, properNames: r.properNames, unresolved: r.unresolved.length })); if (process.argv.includes('--strict') && r.unresolved.length) process.exitCode = 1; }
