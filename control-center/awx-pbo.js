'use strict';
// Minimal PBO reader: header properties, entry list and extraction of
// uncompressed entries. Used to take A3U mission templates and function
// sources straight from the installed mod, so AWX matches what actually runs.
const fs = require('node:fs');
const path = require('node:path');

const VERS = 0x56657273;

function read(file) {
  const buf = fs.readFileSync(file);
  let o = 0;
  const str = () => { const end = buf.indexOf(0, o); if (end < 0) throw Error(`PBO повреждён: ${file}`); const s = buf.toString('utf8', o, end); o = end + 1; return s; };
  const props = {};
  const entries = [];
  for (;;) {
    const name = str();
    if (o + 20 > buf.length) throw Error(`PBO повреждён: ${file}`);
    const method = buf.readUInt32LE(o), originalSize = buf.readUInt32LE(o + 4), size = buf.readUInt32LE(o + 16);
    o += 20;
    if (name === '' && method === VERS) { for (;;) { const k = str(); if (!k) break; props[k] = str(); } continue; }
    if (name === '') break;
    entries.push({ name, method, originalSize, size });
  }
  let data = o;
  for (const e of entries) { e.offset = data; data += e.size; }
  return { file, buf, props, entries };
}

function content(pbo, entry) {
  if (entry.method !== 0 && entry.originalSize && entry.originalSize !== entry.size) throw Error(`Сжатый файл в PBO не поддерживается: ${entry.name}`);
  return pbo.buf.subarray(entry.offset, entry.offset + entry.size);
}

function text(pbo, name) {
  const e = pbo.entries.find(x => x.name.toLowerCase() === name.toLowerCase());
  return e ? content(pbo, e).toString('utf8') : null;
}

// Extract every entry under `folder\` (PBO paths use backslashes) into `out`.
function extractFolder(pbo, folder, out) {
  const prefix = folder.replace(/\//g, '\\').replace(/\\?$/, '\\').toLowerCase();
  let count = 0;
  for (const e of pbo.entries) {
    if (!e.name.toLowerCase().startsWith(prefix)) continue;
    const rel = e.name.slice(prefix.length).split('\\');
    const target = path.join(out, ...rel);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, content(pbo, e));
    count++;
  }
  return count;
}

module.exports = { read, content, text, extractFolder };
