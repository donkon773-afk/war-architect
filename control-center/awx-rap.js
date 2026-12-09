'use strict';
// Rapified (binarized) config reader for mission.sqm, plus a text writer, so
// binarized A3U templates can be read and edited like text ones.
// Format: "\0raP", u32 0, u32 8, u32 enumOffset, then the root class body.

function isRap(buf) { return buf.length > 16 && buf[0] === 0 && buf.toString('latin1', 1, 4) === 'raP'; }

function parse(buf) {
  if (!isRap(buf)) throw Error('Не rapify-конфиг.');
  const cstr = o => { const e = buf.indexOf(0, o); return [buf.toString('utf8', o, e), e + 1]; };
  const cint = o => { let v = 0, shift = 0, b; do { b = buf[o++]; v |= (b & 0x7f) << shift; shift += 7; } while (b & 0x80); return [v >>> 0, o]; };
  function value(type, o) {
    if (type === 0) return cstr(o);
    if (type === 1) return [buf.readFloatLE(o), o + 4];
    if (type === 2) return [buf.readInt32LE(o), o + 4];
    if (type === 3) return array(o);
    if (type === 4) return cstr(o); // variable name
    if (type === 6) return [Number(buf.readBigInt64LE(o)), o + 8];
    throw Error(`rapify: неизвестный тип значения ${type}`);
  }
  function array(o) {
    let n; [n, o] = cint(o);
    const out = [];
    for (let i = 0; i < n; i++) { const t = buf[o++]; let v; [v, o] = value(t, o); out.push(v); }
    return [out, o];
  }
  function body(offset) {
    let o = offset, inherit, n;
    [inherit, o] = cstr(o);
    [n, o] = cint(o);
    const node = { inherit, entries: [] };
    for (let i = 0; i < n; i++) {
      const kind = buf[o++];
      if (kind === 0) { let name; [name, o] = cstr(o); const child = buf.readUInt32LE(o); o += 4; node.entries.push({ kind: 'class', name, body: body(child) }); }
      else if (kind === 1) { const sub = buf[o++]; let name, v; [name, o] = cstr(o); [v, o] = value(sub, o); node.entries.push({ kind: 'value', name, value: v, sub }); }
      else if (kind === 2) { let name, v; [name, o] = cstr(o); [v, o] = array(o); node.entries.push({ kind: 'array', name, value: v }); }
      else if (kind === 3 || kind === 4) { let name; [name, o] = cstr(o); node.entries.push({ kind: kind === 3 ? 'extern' : 'delete', name }); }
      else if (kind === 5) { o += 4; let name, v; [name, o] = cstr(o); [v, o] = array(o); node.entries.push({ kind: 'append', name, value: v }); }
      else throw Error(`rapify: неизвестная запись ${kind}`);
    }
    return node;
  }
  return body(16);
}

const q = s => `"${String(s).replace(/"/g, '""')}"`;
function scalar(v, sub) {
  if (typeof v === 'string') return q(v);
  if (sub === 1 || !Number.isInteger(v)) return String(Math.fround(v) === v ? Number(v.toPrecision(8)) : v);
  return String(v);
}
function arr(a) { return `{${a.map(x => (Array.isArray(x) ? arr(x) : scalar(x))).join(',')}}`; }

function toText(node, indent = '') {
  let s = '';
  for (const e of node.entries) {
    if (e.kind === 'class') s += `${indent}class ${e.name}${e.body.inherit ? ': ' + e.body.inherit : ''}\n${indent}{\n${toText(e.body, indent + '\t')}${indent}};\n`;
    else if (e.kind === 'value') s += `${indent}${e.name}=${scalar(e.value, e.sub)};\n`;
    else if (e.kind === 'array') s += `${indent}${e.name}[]=${arr(e.value)};\n`;
    else if (e.kind === 'append') s += `${indent}${e.name}[]+=${arr(e.value)};\n`;
    else if (e.kind === 'extern') s += `${indent}class ${e.name};\n`;
    else if (e.kind === 'delete') s += `${indent}delete ${e.name};\n`;
  }
  return s;
}

// Text of a mission.sqm buffer whether it is binarized or not.
function sqmText(buf) { return isRap(buf) ? toText(parse(buf)) : buf.toString('utf8'); }

module.exports = { isRap, parse, toText, sqmText };
