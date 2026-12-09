"use strict";
/* 02.11.2026: text config.cpp reader for mods that ship unbinarized configs (MBAF, Armée Française,
 * Chinese Armed Forces 2025, F-35C, part of Canadian Armed Forces). Returns the same tree as
 * read-world-config.decodeRap: {values, classes:{Name:{parent, values, classes}}}.
 * A small preprocessor: comments, #include (inside the same PBO), object-like and simple function-like
 * #define, #ifdef/#ifndef/#else/#endif. Expressions it cannot evaluate stay as raw text. */

function stripComments(text) {
  let out = "", i = 0, inStr = false;
  while (i < text.length) {
    const c = text[i], n = text[i + 1];
    if (inStr) { out += c; if (c === '"') { if (n === '"') { out += n; i += 2; continue; } inStr = false; } i++; continue; }
    if (c === '"') { inStr = true; out += c; i++; continue; }
    if (c === "/" && n === "/") { while (i < text.length && text[i] !== "\n") i++; continue; }
    if (c === "/" && n === "*") { const end = text.indexOf("*/", i + 2); i = end < 0 ? text.length : end + 2; out += " "; continue; }
    out += c; i++;
  }
  return out;
}

function expand(line, defines, depth = 0) {
  if (depth > 8 || !defines.size) return line;
  let changed = false;
  const out = line.replace(/"(?:[^"]|"")*"|\b([A-Za-z_]\w*)\b(\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\))?/g, (m, name, call, args) => {
    if (!name) return m;
    const d = defines.get(name);
    if (!d) return m;
    if (d.params) {
      if (!call) return m;
      const values = args.split(",").map(s => s.trim());
      let body = d.body;
      d.params.forEach((p, k) => { body = body.replace(new RegExp("#\\s*" + p + "\\b", "g"), '"' + (values[k] || "") + '"').replace(new RegExp("\\b" + p + "\\b", "g"), values[k] || ""); });
      changed = true; return body.replace(/\s*##\s*/g, "");
    }
    changed = true; return d.body + (call || "");
  });
  return changed ? expand(out, defines, depth + 1) : out;
}

function preprocess(text, include, defines = new Map(), depth = 0, budget = {size: 0, limit: Infinity}) {
  if (depth > 12) return "";
  budget.size += String(text).length;
  if (budget.size > budget.limit) throw Error("Config include expansion exceeds configured limit");
  const lines = stripComments(String(text).replace(/^\uFEFF/, "")).replace(/\\\r?\n/g, " ").split(/\r?\n/);
  const out = [], stack = [];
  const active = () => stack.every(Boolean);
  for (const raw of lines) {
    const line = raw.trim();
    let m;
    if ((m = line.match(/^#\s*(ifdef|ifndef)\s+(\w+)/))) { const has = defines.has(m[2]); stack.push(m[1] === "ifdef" ? has : !has); continue; }
    if (/^#\s*if\b/.test(line)) { stack.push(false); continue; }
    if (/^#\s*else\b/.test(line)) { if (stack.length) stack[stack.length - 1] = !stack[stack.length - 1]; continue; }
    if (/^#\s*endif\b/.test(line)) { stack.pop(); continue; }
    if (!active()) continue;
    if ((m = line.match(/^#\s*include\s+["<]([^">]+)[">]/))) { const sub = include(m[1]); if (sub != null) out.push(preprocess(sub, include, defines, depth + 1, budget)); continue; }
    if ((m = line.match(/^#\s*define\s+(\w+)(\(([^)]*)\))?\s*(.*)$/))) { defines.set(m[1], { params: m[2] ? m[3].split(",").map(s => s.trim()).filter(Boolean) : null, body: m[4] || "" }); continue; }
    if ((m = line.match(/^#\s*undef\s+(\w+)/))) { defines.delete(m[1]); continue; }
    if (line.startsWith("#")) continue;
    out.push(expand(raw, defines));
  }
  return out.join("\n");
}

function tokenize(src) {
  const tokens = [], re = /\s+|"((?:[^"]|"")*)"|([A-Za-z_][\w.]*)|(-?\d+(?:\.\d+)?(?:e[-+]?\d+)?)|(\+=|[{}\[\]:;=,])|(.)/gy;
  let m;
  while ((m = re.exec(src))) {
    if (m[1] !== undefined) tokens.push({ t: "s", v: m[1].replace(/""/g, '"') });
    else if (m[2] !== undefined) tokens.push({ t: "id", v: m[2] });
    else if (m[3] !== undefined) tokens.push({ t: "n", v: Number(m[3]) });
    else if (m[4] !== undefined) tokens.push({ t: m[4] });
    else if (m[5] !== undefined) tokens.push({ t: "x", v: m[5] });
  }
  return tokens;
}

function parse(src) {
  const tk = tokenize(src);
  let i = 0;
  const peek = () => tk[i], next = () => tk[i++];
  function value() {
    const tok = peek();
    if (!tok) return "";
    if (tok.t === "{") { next(); const arr = []; while (peek() && peek().t !== "}") { if (peek().t === ",") { next(); continue; } const before = i; arr.push(value()); if (i === before) throw Error("Invalid array value at token " + i); } next(); return arr; }
    // raw expression until , ; } (e.g. 1/2, __EVAL(...), macro leftovers)
    const parts = [];
    while (peek() && ![";", ",", "}"].includes(peek().t)) { const x = next(); parts.push(x.v !== undefined ? x.v : x.t); }
    if (parts.length === 1) return parts[0];
    return parts.join("");
  }
  function body(node, closing) {
    while (i < tk.length) {
      const tok = peek();
      if (closing && tok.t === "}") { next(); if (peek()?.t === ";") next(); return; }
      if (tok.t === ";") { next(); continue; }
      if (tok.t === "id" && tok.v === "class") {
        next(); const name = next()?.v; let parent = "";
        if (peek()?.t === ":") { next(); parent = next()?.v || ""; }
        if (peek()?.t === "{") { next(); const child = node.classes[name] || { parent, values: {}, classes: {} }; if (parent) child.parent = parent; node.classes[name] = child; body(child, true); }
        else { if (peek()?.t === ";") next(); }
        continue;
      }
      if (tok.t === "id" && tok.v === "delete") { next(); next(); if (peek()?.t === ";") next(); continue; }
      if (tok.t === "id") {
        const key = next().v; let isArray = false;
        if (peek()?.t === "[") { next(); if (peek()?.t === "]") next(); isArray = true; }
        const op = next();
        if (!op || (op.t !== "=" && op.t !== "+=")) { while (peek() && peek().t !== ";" && peek().t !== "}") next(); continue; }
        const v = value();
        node.values[key] = op.t === "+=" && Array.isArray(node.values[key]) && Array.isArray(v) ? [...node.values[key], ...v] : (isArray && !Array.isArray(v) ? [v] : v);
        continue;
      }
      next();
    }
  }
  const root = { values: {}, classes: {} };
  body(root, false);
  return root;
}

/* readEntry(name) returns a Buffer or throws; paths inside the PBO use backslashes */
function readConfigCpp(entryName, readEntry, {maxExpandedBytes = Infinity} = {}) {
  const dir = entryName.includes("\\") ? entryName.slice(0, entryName.lastIndexOf("\\") + 1) : "";
  const include = (file) => {
    const clean = file.replace(/\//g, "\\").replace(/^\\+/, "");
    for (const candidate of [dir + clean, clean, clean.split("\\").slice(-1)[0]]) {
      try { return readEntry(candidate).toString("utf8"); } catch { /* next candidate */ }
    }
    return null;
  };
  return parse(preprocess(readEntry(entryName).toString("utf8"), include, new Map(), 0, {size: 0, limit: maxExpandedBytes}));
}

module.exports = { readConfigCpp, parse, preprocess };
