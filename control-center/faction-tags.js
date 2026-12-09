"use strict";
/* 02.11.2026: short faction tag shown after every unit and vehicle name in the pickers,
 * e.g. «Стрелок (Брит. армия)», «M2A3 Bradley (США)», «БМП-3 (РФ)». The same soldier name exists in
 * dozens of factions, so the name alone did not tell them apart.
 * Tag = country or organisation from the faction's readable name (faction-names.js, the mod's own
 * CfgFactionClasses displayName, the class id); unknown factions keep a shortened readable name. */
const { factionLabel } = require("./faction-names");

const COUNTRIES = [
  [/великобритан|british|\bbaf\b|mbaf|ukaf|\buk\b|united kingdom|\btrf\b|gurkha|royal (?:navy|marines|air)|\bukrn\b|\bukun\b|_gb\b|\bgb_/i, "Брит. армия"],
  [/морск\w* пехот\w* сша|usmc|marine corps/i, "США, морпехи"],
  [/сша|\bus\b|u\.s\.|usaf|us army|american|\busa\b|_us_|rhsusf|\bus_/i, "США"],
  [/украин|ukrain|\bafu\b|всу|ссо украин|\bngu\b|afougf/i, "Украина"],
  [/росси|russia|\bvdv\b|\bmsv\b|\bvmf\b|\bvv\b|\bvvs\b|вдв|рф\b|\bafrf\b|rhs_faction_(?:msv|vdv|vmf|tv|vv|vpvo|rva)/i, "РФ"],
  [/китай|china|chinese|\bpla\b|нoak|ноак|\bvme\b/i, "Китай"],
  [/тайван|taiwan|republic of china|\broc\b/i, "Тайвань"],
  [/франц|french|armée|armee|\bamf\b|\bfr_/i, "Франция"],
  [/герман|german|bundeswehr|\bbw\b|_ger\b/i, "Германия"],
  [/канад|canad|\bcaf\b|cansof/i, "Канада"],
  [/австрал|australia|\bsasr\b|\badf\b/i, "Австралия"],
  [/турц|turk|\btmt\b|\btr_/i, "Турция"],
  [/грец|греч|hellenic|greek|\bhafm\b/i, "Греция"],
  [/израил|israel|\bidf\b/i, "Израиль"],
  [/иран|iran|irgc|\bcsat\b|opf_f\b/i, "Иран / CSAT"],
  [/чех|czech|_cz\b/i, "Чехия"],
  [/хорват|croat|_hil\b/i, "Хорватия"],
  [/польш|poland|polish/i, "Польша"],
  [/финлянд|finland|finnish/i, "Финляндия"],
  [/швец|sweden|swedish/i, "Швеция"],
  [/серб|serbia|rhssaf/i, "Сербия"],
  [/чернарус|chernarus|\bcdf\b|chdkz|napa/i, "Чернарусь"],
  [/такистан|takistan|_tk_|_tk\b/i, "Такистан"],
  [/сахрани|sahrani|\bsla\b|racs/i, "Сахрани"],
  [/ливон|livonia|\bldf\b/i, "Ливония"],
  [/альтис|altis|\baaf\b|ind_f\b/i, "AAF"],
  [/оон|\bun\b|united nations|peacekeep/i, "ООН"],
  [/нато|nato|blu_f\b/i, "НАТО"],
  [/\bfia\b|партизан|guerril|rebel|insurgen|повстан|ополчен|militia/i, "повстанцы"],
  [/чвк|pmc|\bion\b/i, "ЧВК"],
  [/civil|граждан|мирн/i, "мирные"]
];

function tag(id, configName) {
  const label = factionLabel(id), text = [label, configName || "", id || ""].join(" ");
  for (const [re, short] of COUNTRIES) if (re.test(text)) return short;
  const plain = label.replace(/\s*\([^)]*\)\s*$/, "").trim();
  return plain.length > 22 ? plain.slice(0, 21).trim() + "…" : plain || String(id || "");
}

/* «Name (tag)»; the tag is not repeated when the name already carries it */
function withTag(name, factionTag) {
  if (!factionTag) return name;
  return String(name).toLowerCase().includes(factionTag.toLowerCase()) ? name : `${name} (${factionTag})`;
}

module.exports = { tag, withTag, COUNTRIES };
