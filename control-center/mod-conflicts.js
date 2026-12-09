"use strict";
/* 02.11.2026: informational mod conflict report. Nothing is blocked here: every installed mod is
 * listed with what it conflicts with and why, so the user decides.
 * Sources:
 *  1. duplicate CfgPatches: two different mods declare the same addon — the engine keeps one of them;
 *  2. the confirmed pairs of operation-mod-conflicts.js (config scan of 24.10.2026);
 *  3. families of mods that do the same job (AI behaviour, AI commanders, radio, gore, weapon sway,
 *     several editions of one Pook pack, duplicate copies of one map or vehicle);
 *  4. requiredAddons that no installed mod provides (the mod will fail to load or warn).
 * CLI: node control-center/mod-conflicts.js  — prints the report and writes dist/mod-conflicts.json */
const fs = require("node:fs"), path = require("node:path");
const known = require("./operation-mod-conflicts");
const root = path.resolve(__dirname, "..");

const FAMILIES = [
  { id: "ai-behaviour", title: "Поведение ИИ", note: "Несколько модов поведения ИИ одновременно переписывают реакцию ботов (укрытия, подавление, манёвр): боты ведут себя непредсказуемо, растёт нагрузка на сервер. Оставьте один: VCOM или LAMBS.", match: /vcom|lambs|battle ai|vision guard|suppress(?!ion)|\bbcombat|asr ai/i, min: 2, ignore: /lambs_suppression|ctdl lambs/i },
  { id: "ai-commander", title: "ИИ-командиры", note: "Каждый из этих модов сам отдаёт приказы группам ботов. Вместе они перебивают друг друга. В одной миссии включайте только один (MACS, NeroAI, ALiVE, Commander Mod или DCO GPT).", match: /jevluna|@nai\b|neroai_antistasi|\balive\b|commander mod|dco gpt|hetman|high command/i, min: 2 },
  { id: "radio", title: "Радио", note: "Две версии Task Force Radio (стабильная 0.9.12 и бета 1.x) несовместимы между собой.", match: /task[_ ]?force[_ ]?(?:arrowhead[_ ]?)?radio|tfar/i, min: 2 },
  { id: "gore", title: "Ранения и смерть", note: "Оба мода меняют анимации попаданий и гибели: возможны двойные эффекты.", match: /dismemberment|death and hit reactions|ssd death screams/i, min: 2 },
  { id: "sway", title: "Качание оружия", note: "ACE управляет усталостью и качанием оружия сам; мод «No Weapon Sway» может перекрыть или сломать его настройки.", match: /no weapon sway|^@?ace$|^ace\b/i, min: 2, need: /no weapon sway/i },
  { id: "terrain-dup", title: "Копии одной карты", note: "Несколько копий одной карты конфликтуют по CfgWorlds и объектам. Оставьте одну (обычно исправленную).", match: /australia/i, min: 2, ignore: /\[a3ue\]/i },
  { id: "t80", title: "Копии одной техники", note: "Оба мода поставляют один и тот же T-80BVM.", match: /t-?80bvm/i, min: 2 }
];

// Pook packs come in base / CUP / FAP editions of the same addons: load only the edition that matches your unit mods.
function pookEdition(name) {
  const m = String(name).match(/^@?pook\s*(.+?)(?:\s*[-–]\s*|\s+)?(cup|fap(?: units)?|vme pla)?(?:\s*(?:edition|version))?\s*$/i);
  if (!m || !/pook/i.test(name)) return null;
  const base = m[1].replace(/\b(cup|fap units?|fap|vme pla|edition|version)\b/gi, "").replace(/[-–]/g, " ").replace(/\s+/g, " ").trim().toLowerCase();
  return base;
}

function load() {
  const file = path.join(root, "dist", "mod-assets.json");
  return JSON.parse(fs.readFileSync(file, "utf8").replace(/^﻿/, ""));
}

function report(catalog = load()) {
  const mods = catalog.mods || [], conflicts = [], seen = new Set();
  const push = (kind, severity, list, message) => {
    const names = [...new Set(list.map(m => m.name))].sort();
    if (names.length < 2 && kind !== "missing-dependency") return;
    const key = kind + "|" + names.join("|") + "|" + message;
    if (seen.has(key)) return;
    seen.add(key);
    conflicts.push({ kind, severity, mods: names, message });
  };
  // 1. duplicate CfgPatches across different mod folders (aliases of one mod are not a conflict)
  const providers = new Map();
  for (const m of mods) for (const p of m.patches || []) {
    const k = p.toLowerCase();
    if (!providers.has(k)) providers.set(k, []);
    providers.get(k).push(m);
  }
  const dupByPair = new Map();
  for (const [patch, list] of providers) {
    const unique = [...new Map(list.map(m => [m.workshopId || m.path, m])).values()];
    if (unique.length < 2) continue;
    const key = unique.map(m => m.name).sort().join("|");
    if (!dupByPair.has(key)) dupByPair.set(key, { mods: unique, patches: [] });
    dupByPair.get(key).patches.push(patch);
  }
  for (const { mods: list, patches } of dupByPair.values()) {
    // editions of one Pook pack are reported once below with a clearer text
    if (list.every(m => /pook/i.test(m.name))) continue;
    push("duplicate-addon", "warning", list, `Объявляют одни и те же аддоны (${patches.length}: ${patches.slice(0, 4).join(", ")}${patches.length > 4 ? "…" : ""}). Движок загрузит только одну версию, вторая будет перекрыта.`);
  }
  // 2. confirmed pairs
  const byId = new Map(mods.filter(m => m.workshopId).map(m => [String(m.workshopId), m]));
  for (const pair of known.pairs) {
    const list = pair.ids.map(id => byId.get(id)).filter(Boolean);
    if (list.length === 2) push("known", "warning", list, pair.reason);
  }
  // 3. families
  for (const f of FAMILIES) {
    const list = mods.filter(m => f.match.test(m.name) && !(f.ignore && f.ignore.test(m.name)));
    if (list.length >= f.min && (!f.need || list.some(m => f.need.test(m.name)))) push(f.id, "info", list, f.title + ": " + f.note);
  }
  const editions = new Map();
  for (const m of mods) { const base = pookEdition(m.name); if (base) { if (!editions.has(base)) editions.set(base, []); editions.get(base).push(m); } }
  for (const [base, list] of editions) if (list.length > 1) push("edition", "warning", list, `Разные издания одного пакета Pook (${base}): базовое, CUP и FAP объявляют одни и те же аддоны. Включайте одно — под тот мод пехоты, что используете.`);
  // 4. missing dependencies (vanilla A3_* and engine addons are always present)
  const all = new Set(providers.keys());
  for (const m of mods) {
    const missing = [...new Set((m.requires || []).filter(r => !/^(a3_|a3data|core$|cba_xeh$)/i.test(r) && !all.has(String(r).toLowerCase())))];
    if (missing.length) conflicts.push({ kind: "missing-dependency", severity: "warning", mods: [m.name], message: `Требует аддоны, которых нет среди установленных модов: ${missing.slice(0, 5).join(", ")}${missing.length > 5 ? ` и ещё ${missing.length - 5}` : ""}. Мод может не загрузиться или выдать ошибку при старте.` });
  }
  const byMod = {};
  for (const c of conflicts) for (const name of c.mods) (byMod[name] = byMod[name] || []).push({ kind: c.kind, severity: c.severity, with: c.mods.filter(n => n !== name), message: c.message });
  return { scannedAt: catalog.scannedAt, mods: mods.length, conflicts, byMod };
}

if (require.main === module) {
  const r = report();
  fs.writeFileSync(path.join(root, "dist", "mod-conflicts.json"), JSON.stringify(r, null, 1));
  for (const c of r.conflicts) console.log(`[${c.severity === "warning" ? "!" : "i"}] ${c.mods.join(" + ")}\n    ${c.message}`);
  console.log(`\nМодов: ${r.mods}, замечаний: ${r.conflicts.length}. Ничего не запрещено — это только подсказки.`);
}
module.exports = { report, FAMILIES };
