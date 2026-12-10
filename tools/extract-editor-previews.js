'use strict';
/* Картинки предпросмотра редактора (editorPreview) для конструктора армий.
 *
 * Берёт из конфигов установленных модов и самой Arma 3 значение CfgVehicles >> <класс> >> editorPreview
 * (с учётом наследования), находит этот файл в PBO и кладёт копию в
 * control-center/data/previews/<Класс>.jpg. Ничего не скачивается из сети и ничего не пишется в
 * папку игры: PBO только читаются.
 *
 * Одинаковые картинки не дублируются: файл называется по первому классу, который на него
 * ссылается, остальные классы записаны в index.json ({classes: {"класс в нижнем регистре": "Файл.jpg"}}).
 *
 * Запуск:
 *   node tools/extract-editor-previews.js            — классы из сетапов сторон, пресетов фракций и сохранённых армий
 *   node tools/extract-editor-previews.js --all      — все классы каталога dist/mod-assets.json
 *   node tools/extract-editor-previews.js --dry      — только посчитать, ничего не записывать
 *
 * Ограничения: берутся только несжатые записи PBO с настоящим JPEG (сжатые и .paa пропускаются
 * и попадают в отчёт), файл не больше 1,5 МБ. */
const fs = require('node:fs');
const path = require('node:path');
const { readEntry, indexEntries } = require('./read-pbo-entry');
const { decodeRap } = require('./read-world-config');
const { readConfigCpp } = require('./read-config-cpp');

const root = path.resolve(__dirname, '..');
const OUT = path.join(root, 'control-center', 'data', 'previews');
const VANILLA_DIRS = ['Addons', 'Expansion', 'Heli', 'Jets', 'Kart', 'Mark', 'Orange', 'Tank', 'Tacops', 'Enoch', 'Argo', 'AoW', 'Curator', 'Contact'];
const MAX_BYTES = 1536 * 1024;
const CLASS_NAME = /^[A-Za-z0-9_]{1,128}$/;

const child = (node, name) => {
  if (!node || !node.classes) return null;
  const want = name.toLowerCase();
  for (const [key, value] of Object.entries(node.classes)) if (key.toLowerCase() === want) return value;
  return null;
};
const virtualPath = value => String(value || '').replaceAll('\\', '/').replace(/^\/+/, '').toLowerCase();

// Все конфиги одного PBO (config.bin важнее config.cpp в той же папке) — как в scan-mod-assets.js.
function configsOf(pbo, entries) {
  const names = entries.map(entry => entry.name), byDir = new Map(), lower = new Map(names.map(name => [name.toLowerCase(), name]));
  for (const name of names) {
    const found = name.match(/^(.*?)(config\.(bin|cpp))$/i);
    if (!found) continue;
    const dir = found[1].toLowerCase(), old = byDir.get(dir);
    if (!old || /\.bin$/i.test(name)) byDir.set(dir, name);
  }
  const out = [];
  for (const name of byDir.values()) {
    if (/\.bin$/i.test(name)) out.push(decodeRap(readEntry(pbo, name)));
    else out.push(readConfigCpp(name, entry => { const real = lower.get(entry.toLowerCase()); if (!real) throw Error('Entry missing'); return readEntry(pbo, real); }, { maxExpandedBytes: 8 * 1024 * 1024 }));
  }
  return out;
}

function pboFiles(armaRoot) {
  const files = [];
  for (const dir of VANILLA_DIRS) {
    const addons = dir === 'Addons' ? path.join(armaRoot, 'Addons') : path.join(armaRoot, dir, 'Addons');
    if (!fs.existsSync(addons)) continue;
    for (const name of fs.readdirSync(addons).filter(file => /\.pbo$/i.test(file)).sort()) files.push(path.join(addons, name));
  }
  for (const source of require('./arma3-mod-sources').discover(armaRoot)) for (const name of source.pboNames) files.push(path.join(source.addonDir, name));
  return files;
}

// Какие классы нужны: по умолчанию — всё, что встречается в сетапах, пресетах и сохранённых армиях.
function wantedClasses(all) {
  const wanted = new Set();
  const add = id => { if (typeof id === 'string' && CLASS_NAME.test(id)) wanted.add(id.toLowerCase()); };
  if (all) {
    for (const asset of require('../control-center/armies-catalog').load().units) add(asset.class);
    return wanted;
  }
  const data = path.join(root, 'control-center', 'data');
  const readJson = file => { try { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, '')); } catch { return null; } };
  const setup = value => { if (!value) return; for (const id of value.assets || []) add(id); for (const id of value.infantry || []) add(id); };
  for (const dir of ['side-setups']) {
    const folder = path.join(data, dir);
    if (fs.existsSync(folder)) for (const file of fs.readdirSync(folder).filter(name => name.endsWith('.json'))) setup((readJson(path.join(folder, file)) || {}).setup);
  }
  for (const preset of (readJson(path.join(data, 'faction-presets', 'builtin.json')) || {}).presets || []) setup(preset.setup);
  const armies = path.join(root, 'data', 'armies');
  if (fs.existsSync(armies)) for (const file of fs.readdirSync(armies).filter(name => name.endsWith('.json'))) {
    const army = readJson(path.join(armies, file)) || {};
    for (const id of [...(army.vehicles || []), ...(army.statics || []), ...(army.infantry || [])]) add(id);
  }
  return wanted;
}

function run(options = {}) {
  const armaRoot = options.armaRoot || JSON.parse(fs.readFileSync(path.join(__dirname, 'warlords-launch.json'), 'utf8').replace(/^﻿/, '')).armaRoot;
  const outDir = options.outDir || OUT;
  const wanted = options.classes || wantedClasses(options.all);
  const classes = new Map();   // lower class -> {id, parent, preview}
  const images = new Map();    // virtual path -> {pbo, offset, size, packing}
  const errors = [];
  const files = pboFiles(armaRoot);
  let done = 0;
  for (const pbo of files) {
    done++;
    if (options.progress && done % 200 === 0) process.stderr.write(`PBO ${done}/${files.length}\n`);
    let entries;
    try { entries = indexEntries(pbo); } catch (error) { errors.push({ pbo, error: error.message }); continue; }
    for (const entry of entries) if (/\.(jpe?g|paa)$/i.test(entry.name)) images.set(entry.virtual, { pbo, offset: entry.offset, size: entry.size, packing: entry.packing });
    if (!entries.some(entry => /config\.(bin|cpp)$/i.test(entry.name))) continue;
    let configs;
    try { configs = configsOf(pbo, entries); } catch (error) { if (!/Entry missing/.test(error.message)) errors.push({ pbo, error: error.message }); continue; }
    for (const config of configs) {
      for (const [id, node] of Object.entries((child(config, 'CfgVehicles') || {}).classes || {})) {
        const key = id.toLowerCase(), old = classes.get(key);
        const preview = typeof node.values.editorPreview === 'string' && node.values.editorPreview ? node.values.editorPreview : old ? old.preview : '';
        classes.set(key, { id: old ? old.id : id, parent: node.parent || (old ? old.parent : ''), preview });
      }
    }
  }
  function previewOf(key) {
    const seen = new Set();
    for (let node = classes.get(key); node && !seen.has(node.id.toLowerCase()); node = classes.get(String(node.parent).toLowerCase())) {
      seen.add(node.id.toLowerCase());
      if (node.preview) return node.preview;
    }
    return '';
  }
  const stats = { wanted: wanted.size, knownClasses: 0, withPreviewPath: 0, extracted: 0, files: 0, bytes: 0, noPath: 0, notFound: 0, compressed: 0, notJpeg: 0, tooBig: 0, pbo: files.length, errors: errors.length };
  const index = Object.create(null), byImage = new Map(), missing = [];
  if (!options.dry) fs.mkdirSync(outDir, { recursive: true });
  for (const key of [...wanted].sort()) {
    const node = classes.get(key);
    if (!node) continue;
    stats.knownClasses++;
    const value = previewOf(key);
    if (!value) { stats.noPath++; continue; }
    stats.withPreviewPath++;
    const virtual = virtualPath(value);
    if (byImage.has(virtual)) { if (byImage.get(virtual)) { index[key] = byImage.get(virtual); stats.extracted++; } continue; }
    byImage.set(virtual, '');
    const image = images.get(virtual);
    if (!image) { stats.notFound++; if (missing.length < 40) missing.push(value); continue; }
    if (!/\.jpe?g$/i.test(virtual)) { stats.notJpeg++; continue; }
    if (image.packing !== 0) { stats.compressed++; continue; }
    if (image.size > MAX_BYTES || image.size < 4) { stats.tooBig++; continue; }
    const bytes = Buffer.alloc(image.size), fd = fs.openSync(image.pbo, 'r');
    try { if (fs.readSync(fd, bytes, 0, image.size, image.offset) !== image.size) continue; } finally { fs.closeSync(fd); }
    if (bytes[0] !== 0xff || bytes[1] !== 0xd8) { stats.notJpeg++; continue; }
    const name = node.id + '.jpg';
    if (!options.dry) {
      const target = path.join(outDir, name), temp = target + '.tmp-' + process.pid;
      fs.writeFileSync(temp, bytes);
      fs.renameSync(temp, target);
    }
    byImage.set(virtual, name);
    index[key] = name;
    stats.extracted++; stats.files++; stats.bytes += image.size;
  }
  if (!options.dry) {
    // Индекс дополняется, а не затирается: повторный запуск по другому набору классов ничего не теряет.
    const file = path.join(outDir, 'index.json');
    let previous = {};
    try { previous = JSON.parse(fs.readFileSync(file, 'utf8')).classes || {}; } catch {}
    const merged = Object.create(null);
    for (const [key, name] of Object.entries(previous)) if (CLASS_NAME.test(key) && /^[A-Za-z0-9_]+\.jpg$/.test(String(name)) && fs.existsSync(path.join(outDir, name))) merged[key] = name;
    Object.assign(merged, index);
    const temp = file + '.tmp-' + process.pid;
    fs.writeFileSync(temp, JSON.stringify({ version: 1, generatedAt: new Date().toISOString(), classes: merged }, null, 1));
    fs.renameSync(temp, file);
    stats.indexed = Object.keys(merged).length;
  }
  return { stats, missing, errors: errors.slice(0, 20) };
}

if (require.main === module) {
  const args = new Set(process.argv.slice(2));
  const result = run({ all: args.has('--all'), dry: args.has('--dry'), progress: true });
  console.log(JSON.stringify(result, null, 1));
}
module.exports = { run, wantedClasses, virtualPath };
