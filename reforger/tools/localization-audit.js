'use strict';
// Read installed text entries in-place. Never extracts or edits Workshop packages.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { scanInstalled, indexAddon } = require('./mod-inventory');
const { readPakEntry } = require('./asset-reader');
const { resolveMods, scanOfficial } = require('./compat-addons');
const ROOT = path.resolve(__dirname, '..');
const OR = '6AA282336705EED2';
function strings(text) {
  return [...text.matchAll(/"((?:\\.|[^"\\])*)"/g)].map(match => {
    try { return JSON.parse('"' + match[1] + '"'); } catch { return match[1]; }
  });
}
function table(text) {
  function block(name) {
    const match = new RegExp('\\b' + name + '\\s*\\{').exec(text);
    if (!match) return '';
    const start = match.index + match[0].length;
    let quoted = false, escaped = false;
    for (let i = start; i < text.length; i++) {
      const ch = text[i];
      if (quoted) { if (escaped) escaped = false; else if (ch === '\\') escaped = true; else if (ch === '"') quoted = false; }
      else if (ch === '"') quoted = true;
      else if (ch === '}') return text.slice(start, i);
    }
    throw new Error('Unterminated string table block');
  }
  const ids = strings(block('Ids'));
  const texts = strings(block('Texts').replace(/"\s*\\\r?\n\s*"/g, ''));
  if (ids.length !== texts.length) throw new Error('StringTable Ids/Texts length mismatch');
  return ids.map((id, index) => ({ id, text: texts[index] }));
}
function candidate(text) {
  return /[A-Za-z]{2,}/.test(text) && !/[а-яё]/iu.test(text) && !/^#|\{[A-F0-9]{16}\}|\$profile:|^https?:|\.(et|conf|json|edds|layout|c|txt)$|^\d/.test(text) && !/^\w+(?:[._-]\w+)+$/.test(text);
}
function audit({ output = path.join(ROOT, 'docs/localization/inventory.json') } = {}) {
  const inventory = scanInstalled();
  const closure = resolveMods(inventory, ['6AC718E283A70A5E'], { sourceRoot: ROOT, official: scanOfficial() });
  if (!closure.ok) throw new Error('Localization audit requires complete installed source closure');
  const sources = [], literals = new Map(), tables = [];
  for (const addon of closure.orderedAddons.filter(mod => !mod.sourceManaged && !mod.official)) {
    const index = indexAddon(addon);
    const languages = [...index.packages.keys()].filter(name => /^languages?\/.+\.(?:en_us|ru_ru)\.conf$/i.test(name));
    sources.push({ id: addon.id, name: addon.name, languageFiles: languages });
    for (const filename of languages.filter(name => /\.en_us\.conf$/i.test(name))) {
      const enEntry = index.packages.get(filename)[0];
      const ruName = filename.replace(/\.en_us\.conf$/i, '.ru_ru.conf');
      const ruEntry = index.packages.get(ruName)?.[0];
      const english = table(readPakEntry(enEntry.file, enEntry.path).toString('utf8'));
      let ruRows = [];
      if (ruEntry) {
        try { ruRows = table(readPakEntry(ruEntry.file, ruEntry.path).toString('utf8')); }
        catch (error) { throw new Error(`${addon.name}/${ruName}: ${error.message}`); }
      }
      const russian = new Map(ruRows.map(row => [row.id, row.text]));
      const resource = index.resources.find(entry => entry.name.toLowerCase() === ruName);
      const rows = english.map(row => ({ id: row.id, english: row.text, russian: russian.get(row.id) || '', untranslated: candidate(row.text) && (!russian.has(row.id) || russian.get(row.id) === row.text) }));
      tables.push({ addonId: addon.id, file: ruName, guid: resource?.guid || '', rows });
    }
    if (addon.id !== OR) continue;
    for (const [filename, entries] of index.packages) {
      if (!/^scripts\/game\/.+\.c$|^ui\/.+\.layout$|^configs\/.+\.conf$/i.test(filename)) continue;
      const source = readPakEntry(entries[0].file, entries[0].path).toString('utf8');
      const lines = source.split(/\r?\n/);
      for (let index = 0; index < lines.length; index++) {
        const line = lines[index];
        if (/^\s*\/\/|\bPrint\(|\bDebug\.|\b(?:Attribute|ComponentEditorProps)\(/.test(line)) continue;
        for (const text of strings(line)) {
          if (!candidate(text)) continue;
          if (!literals.has(text)) literals.set(text, { text, occurrences: [] });
          literals.get(text).occurrences.push({ file: filename, line: index + 1, context: line.trim().slice(0, 280) });
        }
      }
    }
  }
  const report = { schemaVersion: 1, scope: 'Installed Open Resistance / selected WCS-RHS-ACE closure; text-only inventory, not native display proof', sources, literals: [...literals.values()].sort((a, b) => a.text.localeCompare(b.text, 'en')), tables };
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, JSON.stringify(report, null, 2) + '\n');
  return { output, addons: sources.length, literals: report.literals.length, tables: tables.length, untranslatedTableRows: tables.flatMap(t => t.rows).filter(r => r.untranslated).length };
}
function dictionary() {
  const directory = path.join(ROOT, 'compat-core/Language');
  const result = new Map();
  for (const file of fs.readdirSync(directory).filter(name => /^open-resistance.*-ru\.tsv$/.test(name)).sort()) {
    for (const [index, line] of fs.readFileSync(path.join(directory, file), 'utf8').split(/\r?\n/).entries()) {
      if (!line.trim() || line.startsWith('#')) continue;
      const parts = line.split('\t').map(value => value.replaceAll('\\n', '\n'));
      if (parts.length !== 2 || !parts[0] || !parts[1]) throw new Error(`${file}:${index + 1}: expected English TAB Russian`);
      const [source, target] = parts;
      const slots = value => [...new Set(value.match(/%[1-9]/g) || [])].sort().join(',');
      if (slots(source) !== slots(target)) throw new Error(`${file}:${index + 1}: translated placeholders differ`);
      if (result.has(source) && result.get(source) !== target) throw new Error(`Conflicting translation: ${source}`);
      result.set(source, target);
    }
  }
  return result;
}
function buildDictionary() {
  const rows = [...dictionary()].sort((a, b) => b[0].replace(/%[1-9]/g, '').length - a[0].replace(/%[1-9]/g, '').length);
  const groups = [];
  for (let i = 0; i < rows.length; i += 80) groups.push(rows.slice(i, i + 80));
  const code = ['// Generated from reviewed compat-core/Language/open-resistance*-ru.tsv. Do not edit.', 'class AWC_RussianDictionary', '{', '\tstatic void Load()', '\t{', ...groups.map((_, index) => `\t\tLoad${index}();`), '\t}', ...groups.flatMap((group, index) => [`\tprotected static void Load${index}()`, '\t{', ...group.map(([source, target]) => `\t\tAWC_RussianText.Add(${JSON.stringify(source)}, ${JSON.stringify(target)});`), '\t}']), '}', ''].join('\n');
  const output = path.join(ROOT, 'compat-core/Scripts/Game/AWCompatLocalization/AWC_RussianDictionary.c');
  fs.writeFileSync(output, code);
  return { output, translations: rows.length };
}
function classifyLiteral(literal, translations, dispositions = new Map()) {
  if (translations.has(literal.text)) return { classification: 'reviewed-exact', translation: translations.get(literal.text) };
  const text = literal.text.trim();
  if (text !== literal.text && translations.has(text)) return { classification: 'reviewed-layout-composition', source: text, translation: translations.get(text), reason: 'Whitespace/newline or layout separator is assembled outside the translated phrase; native composition cases cover this rendering path.' };
  const reviewed = dispositions.get(literal.text);
  if (reviewed && reviewed.contextSha256 === crypto.createHash('sha256').update(JSON.stringify(literal.occurrences)).digest('hex')) return { classification: reviewed.classification, reason: reviewed.reason };
  // These are proven lookup/serialization identifiers, not an inference from
  // English-looking spelling. A literal appearing elsewhere stays reviewable.
  const identifierUse = context => /\b(?:FindAnyWidget|FindWidget|RegV|RegVArray|SetName|SetVariable|GetVariable|SetEventHandler|GetResource|GetComponentSource|Register|Unregister)\s*\(/.test(context)
    || /^\s*(?:Name|ID|Id|Class|Action|Callback|InputAction|WidgetName|TargetWidget|TextWidget|ImageWidget|m_sWidgetName)\s+"/.test(context)
    || /^\s*(?:if|else if)\s*\(.+\b(?:buttonName|action|actionId|name|widgetName)\b.+==/.test(context);
  if (literal.occurrences.length && literal.occurrences.every(item => identifierUse(item.context))) return { classification: 'technical-identifier' };
  if (text.length >= 4) {
    const normalized = text.replace(/%[1-9]/g, '%N');
    const templates = [...translations.keys()].filter(source => source.includes(text) || source.replace(/%[1-9]/g, '%N').includes(normalized));
    if (templates.length) return { classification: 'fragment-linked-to-reviewed-template', templates: templates.slice(0, 8) };
  }
  return { classification: 'needs-context-review' };
}
function coverage({ inventoryPath = path.join(ROOT, 'docs/localization/inventory.json'), output = path.join(ROOT, 'docs/localization/coverage.json') } = {}) {
  const inventory = JSON.parse(fs.readFileSync(inventoryPath, 'utf8'));
  const translations = dictionary();
  const reviewPath = path.join(ROOT, 'docs/localization/reviewed-exclusions.json');
  const dispositions = new Map((fs.existsSync(reviewPath) ? JSON.parse(fs.readFileSync(reviewPath, 'utf8')).rows : []).map(row => [row.source, row]));
  const rows = inventory.literals.map(row => ({ ...row, ...classifyLiteral(row, translations, dispositions) }));
  const counts = {};
  for (const row of rows) counts[row.classification] = (counts[row.classification] || 0) + 1;
  const report = {
    schemaVersion: 1,
    scope: 'Open Resistance source-string accounting only. Template links are review aids, not proof of native display coverage. Needs-context-review intentionally retains technical diagnostics and model/place names until reviewed.',
    dictionaryEntries: translations.size,
    counts,
    nativeProof: 'Separate AWC-localization-proof.json records compare actual engine-rendered values, including changed values, placeholders, map captions, bank widgets and loaded StringTables.',
    rows,
  };
  fs.writeFileSync(output, JSON.stringify(report, null, 2) + '\n');
  return { output, dictionaryEntries: translations.size, counts };
}
if (require.main === module) console.log(JSON.stringify(process.argv.includes('--build') ? buildDictionary() : process.argv.includes('--coverage') ? coverage() : audit()));
module.exports = { audit, strings, table, candidate, dictionary, buildDictionary, classifyLiteral, coverage };
