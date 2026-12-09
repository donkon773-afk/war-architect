"use strict";
/* 02.11.2026: one vehicle classifier for every catalog of the centre.
 * The old rules looked at the class name and the transport seats only, so IFVs (Warrior, Namer, ZBD,
 * BM-2T) became tanks and wheeled IFVs/APCs (Badger, Pandur, Marid, Rooikat) became cars.
 * Now, in this order: role names that are unambiguous (AA, artillery), the vehicle's own model names
 * checked against open sources (Wikipedia / Army Recognition / manufacturer pages), the editor
 * subcategory that the mod author set (EdSubcat_APCs, rhs_EdSubcat_ifv, …), then the engine
 * simulation and ancestors as the last resort.
 * category — the fine class shown in the pickers; kind — the old coarse value the mission builders
 * and saved scenarios use (TANK / APC / CAR / HELICOPTER / PLANE / SHIP / STATIC / INFANTRY). */

const CATEGORIES = {
  MBT: { label: "Танк", kind: "TANK", group: "armor" },
  LIGHT_TANK: { label: "Лёгкий танк / танкетка", kind: "TANK", group: "armor" },
  TD: { label: "Колёсный танк / истребитель танков", kind: "TANK", group: "armor" },
  IFV: { label: "БМП", kind: "APC", group: "armor" },
  APC: { label: "БТР", kind: "APC", group: "armor" },
  MRAP: { label: "Бронеавтомобиль (MRAP)", kind: "CAR", group: "wheeled" },
  CAR: { label: "Автомобиль", kind: "CAR", group: "wheeled" },
  TRUCK: { label: "Грузовик / снабжение", kind: "CAR", group: "wheeled" },
  ARTY: { label: "Артиллерия / РСЗО", kind: null, group: "support" },
  AA: { label: "ПВО", kind: null, group: "support" },
  HELI_ATTACK: { label: "Ударный вертолёт", kind: "HELICOPTER", group: "air" },
  HELI_TRANSPORT: { label: "Транспортный вертолёт", kind: "HELICOPTER", group: "air" },
  PLANE_FIGHTER: { label: "Истребитель", kind: "PLANE", group: "air" },
  PLANE_CAS: { label: "Штурмовик", kind: "PLANE", group: "air" },
  PLANE_BOMBER: { label: "Бомбардировщик", kind: "PLANE", group: "air" },
  PLANE_TRANSPORT: { label: "Транспортный самолёт", kind: "PLANE", group: "air" },
  PLANE: { label: "Самолёт", kind: "PLANE", group: "air" },
  UAV: { label: "Беспилотник", kind: null, group: "air" },
  BOAT: { label: "Катер / корабль", kind: "SHIP", group: "naval" },
  STATIC: { label: "Стационарное оружие", kind: "STATIC", group: "static" },
  INFANTRY: { label: "Пехота", kind: "INFANTRY", group: "infantry" }
};
const ORDER = Object.keys(CATEGORIES);

// Word edges: "_", "-", " ", digits are not letters, so ZBD04 / BMP_2 / T-72 match, Saab or AAV7 do not hit "aa".
const W = (body) => new RegExp("(?:^|[^a-z])(?:" + body + ")(?![a-z])", "i");
const RULES = [
  // Vanilla names that collide with real designations: M2A1 Slammer is a Merkava (not a Bradley M2A1),
  // IFV-6c Panther is a Namer heavy APC, CRV-6e Bobcat its engineering variant.
  ["MBT", W("slammer|varsuk|kuma|angara")],
  // Panther CLV (UK Command and Liaison Vehicle, Iveco LMV) is a protected patrol vehicle, not the vanilla Panther APC
  ["MRAP", W("clv")],
  ["APC", W("ifv[-_ ]?6c|panther(?![-_ ]?clv)|bobcat|namer(?![-_ ]?30)|m113\\w*|м113\\w*")],
  // Technicals: a pickup with a BMP-1 turret or a ZU-23 is still a car (3CB "Hilux (BMP-1)")
  ["CAR", W("hilux|technical|offroad|pickup|toyota|land[-_ ]?cruiser")],
  // Air defence: SPAAG and SAM systems (Gepard, Tunguska, Pantsir, Tor, Osa, Strela-10, Linebacker, Avenger, LAV-AD, NASAMS, Skynex …)
  ["AA", W("aa|spaag|sam|sa[-_ ]?\\d{1,2}[a-z]?|9s\\d+|1s\\d+|9a\\d+|s[-_ ]?75|s[-_ ]?125|s[-_ ]?200|2k\\d+|radar|рлс|zsu[-_ ]?\\d*|shilka|tunguska|pantsir|tor[-_ ]?m\\d|osa|strela|gepard|linebacker|m6[-_ ]?linebacker|avenger|lav[-_ ]?ad|cheetah|tigris|buk|s[-_ ]?300|s[-_ ]?400|patriot|nasams|skynex|ads[-_ ]?\\d|hq[-_ ]?\\d+|pgz[-_ ]?\\d*|rapier|starstreak|stormer|mantis|roland|crotale|igla|zu[-_ ]?23|vulcan|m163|9k\\d+|2k22|64n6e|96l6|anti[-_ ]?air|air[-_ ]?defen[cs]e|зрк|зсу|пво")],
  // Artillery and rocket launchers (M109, 2S1/2S3/2S19, AS90, CAESAR, PzH 2000, PLZ-05, BM-21, M270, HIMARS, TOS-1 …)
  ["ARTY", W("arty|artillery|mlrs|mrl|howitzer|grad|bm[-_ ]?(?:21|27|30)|smerch|uragan|tos[-_ ]?1a?|himars|m270|m142|m109|paladin|2s(?:1|3|5|7|19|35)|msta|gvozdika|akatsiya|pzh[-_ ]?2000|as[-_ ]?90|caesar|archer|krab|dana|zuzana|sochor|scorcher|sandstorm|plz[-_ ]?\\d+|phl[-_ ]?\\d+|m777|d[-_ ]?30|d[-_ ]?20|mortar|сау|рсзо|гаубиц")],
  // Infantry fighting vehicles (tracked and wheeled): Warrior FV510/MCV-80, Bradley M2/M3, CV90, Marder, Puma, Lynx KF41,
  // ASCOD/Ajax/Pizarro/Ulan, Redback, K21, BMP-1/2/3, BMD, BTR-K Kamysh, ZBD-03/04/05/08, ZBL-08 (VN1), Type 86/89,
  // Freccia, Dardo, VBCI, LAV-25/LAV III/LAV 6 and ASLAV, Patria AMV/Marshall, Pandur/Gorgon, Mora, Badger (K21 export name in TT),
  // T-15 Armata, Kurganets-25, Bumerang/BM-2T, Namer 30
  ["IFV", W("ifv|bmp[-_ ]?\\d*|bmd[-_ ]?\\d*|bmp[-_ ]?t|bradley|m2a\\d|m3a\\d|m2[-_ ]?bradley|warrior|fv[-_ ]?51\\d|mcv[-_ ]?80|cv[-_ ]?90\\d*|marder|puma[-_ ]?ifv|spz[-_ ]?puma|lynx|kf[-_ ]?41|ascod|ajax|pizarro|ulan|redback|k[-_ ]?21|badger|zbd[-_ ]?\\d*|zbl[-_ ]?\\d*|vn[-_ ]?1|type[-_ ]?(?:86|89)\\b|bvp[-_ ]?\\d*|dardo|freccia|vbci|lav[-_ ]?(?:25|iii|6|6\\.0|700)|aslav|lav25|patria[-_ ]?amv|amv|marshall|gorgon|mora|kamysh|t[-_ ]?15|kurganets|bumerang[-_ ]?bm|bm[-_ ]?2t|stalker|namer[-_ ]?30|m242|acv[-_ ]?15|бмп|бмд")],
  // Main battle tanks: M1 Abrams, Leopard 1/2, Challenger 1/2/3, Leclerc, Ariete, Merkava, K2, T-55/62/64/72/80/84/90/14, Oplot,
  // Yatagan, Type 59/69/96/99/15 (ZTZ/ZTQ), Al-Khalid, Arjun, Altay, M60/M48, Chieftain, vanilla Slammer/Varsuk/Kuma/Angara
  ["MBT", W("mbt|m1a\\d|m1[-_ ]?abrams|abrams|leopard[-_ ]?\\d?|leo[-_ ]?[12]\\w*|challenger[-_ ]?\\d?|chieftain|leclerc|ariete|merkava|k[-_ ]?2[-_ ]?(?:black|panther)|k2pl|t[-_ ]?(?:34|55|62|64|72|80|84|90|14)\\w*|oplot|yatagan|ztz[-_ ]?\\d*|type[-_ ]?(?:59|69|96|99)\\b|al[-_ ]?khalid|arjun|altay|m60\\w*|m48\\w*|centurion|varsuk|slammer|kuma|angara|tank|танк|оплот|ятаган|т[-_ ]?(?:34|55|62|64|72|80|84|90|14)")],
  // Light tanks and tankettes: Wiesel, AWC Nyx, Sprut-SD, ZTD-05, M551, Scorpion/Scimitar CVR(T), Stingray
  ["LIGHT_TANK", W("ztq[-_ ]?\\d*|type[-_ ]?15\\b|wiesel|nyx|lt[-_ ]?01|sprut|2s25|ztd[-_ ]?\\d*|m551|sheridan|scorpion|scimitar|stingray|m8[-_ ]?ags")],
  // Wheeled tanks and tank destroyers: Rooikat, Centauro, M1128 MGS, AMX-10RC, ZTL-11, LOSAT/ATGM carriers
  ["TD", W("rooikat|centauro|m1128|mgs|amx[-_ ]?10\\w*|ztl[-_ ]?\\d*|zts|st[-_ ]?1|losat|m901|itv|jagdpanzer|tank[-_ ]?destroyer|sturmtiger|kornet[-_ ]?d|9p\\d+|stug")],
  // Protected patrol vehicles and MRAPs: MaxxPro, M-ATV, Cougar, Mastiff, Ridgback, Wolfhound, Foxhound, Bushmaster, RG-31/33,
  // Typhoon-K, Tigr, LMV/Lince, Dingo, Eagle, JLTV, vanilla Hunter/Ifrit/Strider
  ["MRAP", W("mrap|maxxpro|m[-_ ]?atv|matv|cougar|mastiff|ridgback|wolfhound|foxhound|bushmaster|rg[-_ ]?3[13]|caiman|typhoon[-_ ]?k|тайфун|tigr|тигр|gaz[-_ ]?233\\d+|lmv|lince|dingo|eagle[-_ ]?iv|jltv|hunter|ifrit|strider|panther[-_ ]?clv|husky[-_ ]?tsv|bmc[-_ ]?kirpi|kirpi|cobra[-_ ]?ii")],
  // Armoured personnel carriers: BTR-60/70/80/82/90, MT-LB, M113, Stryker, Boxer, Piranha, BMR, VAB, FV432/Bulldog, Spartan,
  // Saxon, Warthog, Viking/BvS10, AAV7, ZSL-92, WZ-551, Type 63/85, Pandur, Marid, Namer, Panther (vanilla Namer), Bobcat, Kodiak, Eitan
  ["APC", W("apc|btr[-_ ]?\\d*|mtlb|mt[-_ ]?lb|m113\\w*|stryker|boxer|piranha|bmr|vab|fv[-_ ]?43\\d|bulldog|spartan|saxon|warthog|viking|bvs[-_ ]?10|bv[-_ ]?206|aav[-_ ]?\\d*|lvt\\w*|zsl[-_ ]?\\d*|wz[-_ ]?551|type[-_ ]?(?:63|85)\\b|pandur|marid|namer|panther|bobcat|kodiak|eitan|fuchs|tpz|bmo|btr|бтр|мт[-_ ]?лб")],
  // Trucks and support: HEMTT, Zamak, Tempest, Ural, KamAZ, GAZ-66, MAN HX/KAT/SV, MTVR, FMTV, Tatra, KrAZ, ZiL, Bedford, Unimog,
  // fuel / ammo / repair / medical carriers
  ["TRUCK", W("truck|hemtt|zamak|tempest|ural|kamaz|gaz[-_ ]?66|man[-_ ]?(?:hx|kat|sv|tgs)\\w*|hx[-_ ]?\\d+|mtvr|m939|fmtv|lmtv|oshkosh|tatra|kraz|zil[-_ ]?\\d*|bedford|unimog|drum|pls|tanker|fuel|refuel|ammo|repair|recovery|medevac|logistic|грузов")]
];
const AIR_RULES = {
  HELI_ATTACK: W("ah[-_ ]?\\d+\\w*|apache|cobra|viper|tiger|mangusta|ka[-_ ]?5[02]\\w*|mi[-_ ]?(?:24|28|35)\\w*|hind|havoc|z[-_ ]?(?:10|19)\\w*|blackfoot|kajman|attack|gunship|pawnee|rooivalk|ah1z"),
  PLANE_BOMBER: W("bomber|b[-_ ]?(?:1|2|52)\\w*|tu[-_ ]?(?:22|95|160)\\w*|su[-_ ]?24\\w*|h[-_ ]?6\\w*"),
  PLANE_TRANSPORT: W("c[-_ ]?(?:130|17|160|295)\\w*|an[-_ ]?(?:2|12|26|72|124)\\w*|il[-_ ]?76\\w*|y[-_ ]?(?:8|9|20)\\w*|blackfish|v[-_ ]?44|osprey|mv[-_ ]?22|cargo|transport|cessna|skymaster|caesar|dc[-_ ]?3|antonov"),
  PLANE_CAS: W("a[-_ ]?10\\w*|su[-_ ]?25\\w*|wipeout|neophron|buzzard|l[-_ ]?159|l[-_ ]?39\\w*|tucano|cas|il[-_ ]?2|yak[-_ ]?130|ov[-_ ]?10|am[-_ ]?x"),
  PLANE_FIGHTER: W("f[-_ ]?(?:4|5|14|15|16|18|22|35)\\w*|fa[-_ ]?18\\w*|su[-_ ]?(?:27|30|33|34|35|57)\\w*|mig[-_ ]?(?:21|23|29|31|35)\\w*|j[-_ ]?(?:7|8|10|11|15|16|20|31)\\w*|jf[-_ ]?17|ef[-_ ]?2000|eurofighter|typhoon|rafale|gripen|tornado|mirage|harrier|av[-_ ]?8\\w*|black[-_ ]?wasp|shikra|gryphon|fighter|interceptor|flanker|hornet|lightning|raptor|falcon")
};

function sub(value) { return String(value || "").toLowerCase(); }

/* info: {class, label, editorSubcategory, simulation, ancestors (lowercase names), transportSoldier, artilleryScanner, isUav, kind(optional old)} */
function classify(info) {
  const anc = new Set((info.ancestors || []).map(sub));
  const has = (...names) => names.some(n => anc.has(n.toLowerCase()));
  const sim = sub(info.simulation), es = sub(info.editorSubcategory), text = (info.class || "") + " " + (info.label || "");
  const plain = String(info.class || "");
  if (has("Man", "CAManBase") || sim === "soldier") return "INFANTRY";
  const air = has("Air", "Plane", "Helicopter") || /airplane|helicopter/.test(sim);
  if (air) {
    if (Number(info.isUav) === 1 || es.includes("drone") || es.includes("uav")) return "UAV";
    if (has("Helicopter") || sim.includes("helicopter")) return AIR_RULES.HELI_ATTACK.test(text) && !/transport|utility|medevac|cargo/i.test(text) ? "HELI_ATTACK" : "HELI_TRANSPORT";
    for (const k of ["PLANE_TRANSPORT", "PLANE_BOMBER", "PLANE_CAS", "PLANE_FIGHTER"]) if (AIR_RULES[k].test(text)) return k;
    return "PLANE";
  }
  if (has("Ship", "Boat_F", "Ship_F") || /ship|submarine/.test(sim)) return Number(info.isUav) === 1 ? "UAV" : "BOAT";
  if (has("StaticWeapon") || es.includes("turret") && !sim.includes("tank") && !sim.includes("car")) return "STATIC";
  if (Number(info.isUav) === 1) return "UAV";
  // Role names first: an AA or artillery variant of an IFV/tank chassis is AA/artillery, not IFV/tank.
  if (Number(info.artilleryScanner) === 1 && !/^(?:.*mortar)/i.test(plain) || es.includes("artiller")) return "ARTY";
  for (const [category, re] of RULES) {
    if (re.test(text)) {
      // "tank" alone also names fuel tankers: those are trucks
      if (category === "MBT" && /tanker|fuel/i.test(text)) continue;
      return category;
    }
  }
  // Author's editor subcategory (vanilla EdSubcat_*, RHS rhs_EdSubcat_*, CUP / 3CB keep the same words)
  if (/ifv/.test(es)) return "IFV";
  if (/apc/.test(es)) return Number(info.transportSoldier) >= 1 ? "APC" : "IFV";
  if (/tank/.test(es)) return "MBT";
  if (/mrap/.test(es)) return "MRAP";
  if (/truck|supply|logistic/.test(es)) return "TRUCK";
  if (/aa|antiair|air_?defen/.test(es)) return "AA";
  if (/car|edsubcat_cars/.test(es)) return Number(info.transportSoldier) > 6 ? "TRUCK" : "CAR";
  // Engine fallback
  if (sim.includes("tank") || has("Tank", "Tank_F", "Tracked_APC_F", "APC_Tracked_01_base_F")) {
    if (has("Tracked_APC_F", "APC_Tracked_01_base_F", "APC_Tracked_02_base_F", "APC_Tracked_03_base_F")) return Number(info.transportSoldier) >= 4 ? "APC" : "IFV";
    return Number(info.transportSoldier) >= 4 ? "APC" : "MBT";
  }
  if (has("Wheeled_APC_F", "Wheeled_APC")) return Number(info.transportSoldier) >= 4 ? "APC" : "IFV";
  if (has("MRAP_01_base_F", "MRAP_02_base_F", "MRAP_03_base_F")) return "MRAP";
  if (has("Truck_F", "Truck")) return "TRUCK";
  if (sim.includes("car") || has("Car", "Car_F", "LandVehicle")) return Number(info.transportSoldier) > 6 ? "TRUCK" : "CAR";
  return "";
}

/* kind kept for builders: by category, and for AA / artillery / UAV by the platform */
function coarseKind(category, info) {
  const c = CATEGORIES[category];
  if (!c) return "";
  if (c.kind) return c.kind;
  const anc = new Set((info.ancestors || []).map(sub)), sim = sub(info.simulation);
  if (category === "UAV") return anc.has("helicopter") || sim.includes("helicopter") ? "HELICOPTER" : anc.has("plane") || sim.includes("airplane") ? "PLANE" : anc.has("ship") ? "SHIP" : "CAR";
  if (anc.has("staticweapon")) return "STATIC";
  return sim.includes("tank") ? "TANK" : "CAR";
}

module.exports = { CATEGORIES, ORDER, classify, coarseKind };
