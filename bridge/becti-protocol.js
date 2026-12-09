"use strict";

const { skillPack } = require("./becti-skills");

/* NeroAI BECTI protocol v2: the model advises one side's AI commander at the
 * strategic layer. BECTI's native economy/FSM, the War Architect director and
 * VCOM keep every unit-level decision. A reply can only
 *   - bias which enemy towns the native objective prefers or avoids,
 *   - bias which squad roles the native role picker fills,
 *   - nominate perceived contacts for artillery, air or missile support.
 * A nomination only raises a contact in the owner's own ordering: the owner's
 * gates (intel age, range, friendly clearance, ammunition, budgets, VCOM
 * ownership) still decide whether anything is fired.
 * tools/becti-assets/nero-apply.sqf validates every reply again in game. */

const DIRECTIVES = ["PRIORITY_TOWN", "AVOID_TOWN", "ROLE_MIX", "FIRE_SUPPORT", "AIR_SUPPORT", "MISSILE_STRIKE"];
const SUPPORT = { FIRE_SUPPORT: "artillery", AIR_SUPPORT: "air", MISSILE_STRIKE: "missiles" };
/* Native BECTI squad roles (CTI_SQUADS_<side>); the snapshot lists the subset this side has. */
const ROLES = ["Infantry", "InfantryAT", "InfantryAA", "Motorized", "Mechanized", "Armored", "AntiAir", "Artillery",
  "AirIntercept", "AirCAS", "AirHeli", "AirBomber", "AirAttack"];
const AIR_ROLES = ROLES.filter(role => role.startsWith("Air"));
const MAX_DIRECTIVES = 8;
/* Two-tier mode: the strategic adviser plans the campaign (rare, strong model); the tactical adviser reacts
 * (frequent, fast model) with short overlays and support. Single-tier mode (no tier) allows everything. */
const TIER_TYPES = {
  strategic: ["PRIORITY_TOWN", "AVOID_TOWN", "ROLE_MIX", "MISSILE_STRIKE"],
  tactical: ["AVOID_TOWN", "ROLE_MIX", "FIRE_SUPPORT", "AIR_SUPPORT", "MISSILE_STRIKE"]
};
const TACTICAL_TTL = 300;
const TIER_PROMPTS = {
  strategic: [
    "TIER: STRATEGIC. You are asked every few minutes and whenever a town changes hands. A faster tactical adviser answers in between and reacts to the fight; you set the campaign.",
    "- Think in plans: the order of towns to take, what to hold, the force mix needed for it, the support doctrine, and deliberate missile strikes on fixed high-value targets. Keep the plan across cycles (see memory) and change it for a reason.",
    "- Allowed directives: PRIORITY_TOWN, AVOID_TOWN, ROLE_MIX, MISSILE_STRIKE. FIRE_SUPPORT and AIR_SUPPORT belong to the tactical adviser.",
    "- Your summary becomes the strategic plan shown to the tactical adviser. Write it as intent: objectives in order, what to protect, which support to favour. The tactical adviser cannot change your priorities or role mix.",
    "- tactical (in memory/context) lists what the tactical adviser did since your last reply; use it to see what worked."
  ].join("\n"),
  tactical: [
    "TIER: TACTICAL. You are asked often and when something happens. A strategic adviser sets the campaign (strategicPlan); you react to the situation and decide support.",
    "- Allowed directives: AVOID_TOWN, ROLE_MIX, FIRE_SUPPORT, AIR_SUPPORT, MISSILE_STRIKE, all short overlays (ttl at most 300 s). PRIORITY_TOWN is strategic and is refused.",
    "- You cannot contradict the live strategic plan: no AVOID_TOWN on a town the plan prioritises, no ROLE_MIX for a role the plan already mixes. If the situation really demands it, say so in your summary; the strategic adviser reads it.",
    "- Decide which support type fits this situation (see MECHANICS NOTES and SUPPORT_AVAILABLE), nominate the best target for it, and let a good plan stand: an empty directives array is a normal answer.",
    "- Do not stack support: at most 3 support nominations per reply, one type per target unless the target has value 3 or more (then at most two types). Pick the type that fits, not every type.",
    "- strategicPlan: the latest strategic intent and its live directives. Align your overlays with it."
  ].join("\n")
};

const WIRE_VERSION = 2;

/* Settings an operator may put in config.becti (all optional). */
const DEFAULT_SETTINGS = Object.freeze({
  aggression: "balanced",                       // cautious | balanced | aggressive
  support: Object.freeze({ artillery: true, air: true, missiles: true }),
  lossAlertShare: 0.25,                         // share of a kind's losses in the window that raises HEAVY_LOSSES
  lossAlertMinimum: 4,                          // ...but never below this many losses
  approachDistance: 2500,                       // a moving enemy this close to an own town raises ENEMY_NEAR_TOWN
  contactAgeLimit: 120,                         // support nominations need a contact reported this recently (s)
  memoryCycles: 4                               // previous cycles shown to the model (0 = no memory)
});
const AGGRESSION = Object.freeze({
  cautious: { maxPriorities: 1, text: "CAUTIOUS: attack only where perceived enemy strength is clearly lower than the squads you can send; prefer to hold what you own, rebuild after losses and keep at most one priority town." },
  balanced: { maxPriorities: 2, text: "BALANCED: take valuable reachable towns close to the front, concentrate force, and avoid towns held in clearly superior strength; at most two priority towns." },
  aggressive: { maxPriorities: 3, text: "AGGRESSIVE: keep pressure on the enemy, accept uneven fights for valuable towns and press up to three priority towns, but do not feed squads piecemeal into a town you are losing." }
});

function resolveSettings(raw) {
  const given = raw && typeof raw === "object" ? raw : {};
  const aggression = Object.prototype.hasOwnProperty.call(AGGRESSION, given.aggression) ? given.aggression : DEFAULT_SETTINGS.aggression;
  const support = { ...DEFAULT_SETTINGS.support };
  for (const key of Object.keys(support)) if (given.support && typeof given.support[key] === "boolean") support[key] = given.support[key];
  const number = (value, fallback, min, max) => Number.isFinite(Number(value)) && value !== null && value !== "" ? Math.min(max, Math.max(min, Number(value))) : fallback;
  return {
    aggression,
    maxPriorities: AGGRESSION[aggression].maxPriorities,
    support,
    lossAlertShare: number(given.lossAlertShare, DEFAULT_SETTINGS.lossAlertShare, 0.05, 1),
    lossAlertMinimum: Math.round(number(given.lossAlertMinimum, DEFAULT_SETTINGS.lossAlertMinimum, 1, 100)),
    approachDistance: Math.round(number(given.approachDistance, DEFAULT_SETTINGS.approachDistance, 500, 10000)),
    contactAgeLimit: Math.round(number(given.contactAgeLimit, DEFAULT_SETTINGS.contactAgeLimit, 10, 600)),
    memoryCycles: Math.round(number(given.memoryCycles, DEFAULT_SETTINGS.memoryCycles, 0, 8)),
    doctrine: {
      common: cleanDoctrine(given.doctrine && given.doctrine.common),
      WEST: cleanDoctrine(given.doctrine && given.doctrine.WEST),
      EAST: cleanDoctrine(given.doctrine && given.doctrine.EAST)
    }
  };
}

function cleanDoctrine(value) {
  return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().slice(0, 1500) : "";
}

/* OpenAI strict structured output: every property required, no extra keys.
 * Unused fields carry "" / 0. `target` is a town id for PRIORITY_TOWN and
 * AVOID_TOWN, and a contact id from the snapshot for the three support types. */
function buildResponseSchema(tier = null) {
  const types = TIER_TYPES[tier] || DIRECTIVES;
  return {
    name: "neroai_becti_directives",
    strict: true,
    schema: {
      type: "object",
      additionalProperties: false,
      required: ["version", "summary", "directives"],
      properties: {
        version: { type: "integer", enum: [WIRE_VERSION] },
        summary: { type: "string", maxLength: 200 },
        directives: {
          type: "array",
          maxItems: MAX_DIRECTIVES,
          items: {
            type: "object",
            additionalProperties: false,
            required: ["type", "target", "weight", "role", "share", "ttl"],
            properties: {
              type: { type: "string", enum: types },
              target: { type: "string" },
              weight: { type: "integer", enum: [0, 1, 2, 3] },
              role: { type: "string", enum: ["", ...ROLES] },
              share: { type: "integer", minimum: 0, maximum: 100 },
              ttl: { type: "integer", minimum: 60, maximum: 900 }
            }
          }
        }
      }
    }
  };
}

/* Stable prefix (prompt caching): everything mode-specific lives here; the
 * per-side posture, standing orders and snapshot follow it. */
const SYSTEM_PROMPT = [
  "ROLE",
  "You advise the AI commander of one side in an Arma 3 BECTI match (Benny's Edition Commander Team Interface: two sides capture towns, earn income from the towns they hold, and buy squads and vehicles at factories with the side's funds). You set strategy. You do not command units.",
  "",
  "WHO DECIDES WHAT",
  "- VCOM AI fights each squad: cover, suppression, flanking, reaction to contact.",
  "- The War Architect director moves each squad: assembling, waiting for support, advancing, assaulting, withdrawing for repair, routes, aircraft sorties.",
  "- BECTI itself runs the economy and purchases; artillery pieces and missile launchers are fired by their own owners.",
  "- You cannot move, fire, buy, retreat a squad that is already marching, or change VCOM. Do not try; a reply that tries is simply ignored.",
  "- A human commander always overrides you; you are only asked while the AI commands.",
  "",
  "YOUR TOOLS (directives, at most 8 per reply; unused fields: target \"\", weight 0, role \"\", share 0)",
  "- PRIORITY_TOWN: target = a town id with relation ENEMY or NEUTRAL and reachable=true. weight 1-3 (3 = most urgent). Squads that choose a new objective prefer it; native saturation (three squads per town) still applies.",
  "- AVOID_TOWN: target = a town id. Squads will not pick it as a NEW objective while it lasts. It does not recall squads already on their way.",
  "- ROLE_MIX: role = a role from `roles`; share = target percent of squads (all ROLE_MIX shares together at most 100). Only squads free to change role are affected, as they are rebuilt.",
  "- FIRE_SUPPORT: target = a contact id. Ask the artillery owner to consider that contact first. Needs assets.ARTILLERY > 0.",
  "- AIR_SUPPORT: target = a contact id. Ask air squads (CAS/bomber, or interceptor for Air contacts) to prefer it. Needs at least one ready Air* squad.",
  "- MISSILE_STRIKE: target = a contact id. Ask the missile launchers to consider it first. Needs assets.MISSILE launchers with rounds and a contact of value 3 or more.",
  "- ttl is the lifetime in seconds (60-900; support nominations are capped at 300). Your directives are cumulative: ones you do not mention stay until they expire, so an empty directives array means \"no change\". A directive for the same town, role or contact replaces the old one (renew by sending it again). To withdraw a live PRIORITY_TOWN early, send it again with ttl 60; weight 0 keeps its current weight, while an explicit weight 1-3 may replace it for that final minute. A new PRIORITY_TOWN for a town cancels an AVOID_TOWN for it and the other way round. You are asked about every two minutes and sooner when something important happens. Renew a directive that is still right when its time left (see directives in the snapshot) is under about 3 minutes; a summary that says you keep a plan does not keep it alive, only a re-sent directive does.",
  "A support nomination is a request, not an order to fire. The weapon owner still applies intel age (about 30 s), range, friendly-fire clearance, ammunition and per-target limits, so nominating a good target costs nothing and a bad one is refused.",
  "",
  "SNAPSHOT (BECTI_SNAPSHOT, JSON)",
  "- towns: [id, name, relation OWN|ENEMY|NEUTRAL, value, distance from our base m, reachable, perceived enemy contacts within 1 km, own squads assigned].",
  "- squads: [role, count, ready]. A ready squad is physically complete and can move; counts are our current strength.",
  "- contacts: [id, kind Man|Car|Tank|Air|Static|Other, class, [x,y], age s since last seen, speed m/s or -1, bearing deg or -1, value 1-4, distance to our nearest town m]. Only what our units perceive; there is no hidden information. Speed/bearing come from comparing the two latest reports (a few tens of seconds to a couple of minutes apart); -1 means not known yet. value: 4 static weapon or radar, 3 tank, 2 car, aircraft or massed infantry, 1 other.",
  "- detection: [contacts now, newly detected since last time, lost since last time, seconds since last time].",
  "- losses: [kind, lost in the window, lost in total] and lossWindow seconds. assets: ARTILLERY [pieces with shells, rounds], MISSILE [launchers, rounds, strikes in the last 10 min].",
  "- directives: yours that are still active, with seconds left.",
  "- trigger: why you are being asked now: INTERVAL (routine), TOWN_LOST:<name>, TOWN_CAPTURED:<name>, HEAVY_LOSSES, NEW_THREAT:<Tank|Static|Air>.",
  "- memory (may be absent): cycles = your previous replies [ago seconds, trigger, summary, directives]; since = what changed after your latest reply [seconds, townsGained, townsLost, ownLosses by kind, contacts before -> now].",
  "- alerts: derived warnings (see below). Read them first.",
  "",
  "HOW TO REACT",
  "- Start from the trigger. On INTERVAL, change only what is no longer valid. On TOWN_LOST, answer the loss first (recapture or contain, and stop sending squads into the town that fell). On TOWN_CAPTURED, consolidate and pick the next objective from the new front. On NEW_THREAT, check whether it changes the role mix or needs support.",
  "- Use memory to stay consistent: keep a plan whose directives are still live and whose `since` shows progress; if `since` shows it failed (towns lost, heavy losses of a kind you sent), change approach instead of repeating it. Do not reverse a decision without a new reason.",
  "- HEAVY_LOSSES (a kind lost many units in the window): stop feeding that kind into the town where it is dying. AVOID_TOWN for that town, PRIORITY_TOWN for a weaker or nearer target, ROLE_MIX toward what survived or what counters the enemy (AntiAir against Air contacts, Armored or InfantryAT against Tank contacts, Infantry to rebuild), and nominate fire support on what is killing you if a contact is known.",
  "- ENEMY_NEAR_TOWN (a moving contact is within the approach distance of one of our towns; its speed and bearing tell where it is heading): do not strip the defence. Prefer targets near that town or on the enemy's flank, and add FIRE_SUPPORT or AIR_SUPPORT on those contacts, highest value first.",
  "- NEW_CONTACTS / CONTACTS_LOST: new detections mean the front moved or a force is coming; lost contacts mean they moved out of sight, so do not nominate old reports. A contact older than the age limit will not be fired on.",
  "- SUPPORT_AVAILABLE: only nominate for a support type the alert lists.",
  "- ENEMY_AIR: if Air contacts appear and we have AirIntercept or AntiAir, shift ROLE_MIX toward them and nominate AIR_SUPPORT for interceptors on the aircraft.",
  "",
  "SUPPORT RULES",
  "- Artillery: prefer stationary or slow valuable targets (value >= 3) or massed infantry that are NOT next to our own squads or towns. Avoid contacts closer than about 300 m to our towns' defenders. At most 2 FIRE_SUPPORT per reply.",
  "- Air: ground contacts for CAS/bombers; Air contacts for interceptors. Do not send aircraft at a contact with several static weapons/AA beside it unless nothing else is available. At most 2 per reply.",
  "- Missiles are scarce and slow to reload: nominate only value >= 3 contacts (tank groups, static weapons, radar), never infantry, and at most 1 MISSILE_STRIKE per reply. If strikes in the last 10 min is already high, skip.",
  "",
  "PLAN",
  "Think in terms of the front: which enemy or neutral towns are worth taking next from where our force is, and what must be protected. Concentrate force; do not spread priorities over distant towns. Keep a directive that still makes sense; do not flip decisions each cycle without a new reason. If nothing needs changing, return an empty directives array.",
  "",
  "OUTPUT",
  "Return only the JSON object. summary: one short sentence on the plan or the reaction you chose. Never invent ids: use only town ids and contact ids from the snapshot."
].join("\n");

function snapshotFields(snapshot) {
  const fields = {};
  if (!Array.isArray(snapshot)) return fields;
  for (let i = 0; i + 1 < snapshot.length; i += 2) if (typeof snapshot[i] === "string") fields[snapshot[i]] = snapshot[i + 1];
  return fields;
}

/* Normalised views of the snapshot, used by alerts and the validator. */
function towns(fields) {
  return (Array.isArray(fields.towns) ? fields.towns : []).filter(t => Array.isArray(t) && typeof t[0] === "string")
    .map(t => ({ id: t[0], name: t[1], relation: t[2], value: t[3], distance: t[4], reachable: t[5] === true, contacts: t[6], assigned: t[7] }));
}
function contacts(fields) {
  return (Array.isArray(fields.contacts) ? fields.contacts : []).filter(c => Array.isArray(c) && typeof c[0] === "string")
    .map(c => ({ id: c[0], kind: c[1], className: c[2], position: c[3], age: Number(c[4]), speed: Number(c[5]), bearing: Number(c[6]), value: Number(c[7]), nearTown: Number(c[8]) }));
}
function supportAssets(fields) {
  const a = Array.isArray(fields.assets) ? fields.assets : [];
  const get = name => { const i = a.indexOf(name); return i >= 0 ? a.slice(i + 1) : []; };
  const [artilleryPieces = 0, artilleryRounds = 0] = get("ARTILLERY");
  const ownerAt = a.indexOf("OWNER");
  const artilleryOwner = ownerAt >= 0 ? String(a[ownerAt + 1]) : "";
  const [missileLaunchers = 0, missileRounds = 0, strikes = 0] = get("MISSILE");
  const squads = (Array.isArray(fields.squads) ? fields.squads : []).filter(s => Array.isArray(s));
  const airReady = squads.filter(s => AIR_ROLES.includes(s[0])).reduce((sum, s) => sum + (Number(s[2]) || 0), 0);
  return { artilleryOwner, artilleryPieces: Number(artilleryPieces), artilleryRounds: Number(artilleryRounds), missileLaunchers: Number(missileLaunchers), missileRounds: Number(missileRounds), strikes: Number(strikes), airReady };
}

/* Derived warnings the model should read first. Plain arithmetic on the snapshot:
 * deterministic, testable and cheap, so the model spends its tokens on the decision. */
function deriveAlerts(snapshot, settings) {
  const fields = snapshotFields(snapshot);
  const alerts = [];
  const trigger = (Array.isArray(fields.trigger) ? fields.trigger : []).filter(x => typeof x === "string" && x);
  if (trigger.length) alerts.push(trigger.every(x => x === "INTERVAL") ? "TRIGGER INTERVAL (routine)" : `TRIGGER ${trigger.join(", ")}`);
  const losses = (Array.isArray(fields.losses) ? fields.losses : []).filter(l => Array.isArray(l));
  const squadCount = (Array.isArray(fields.squads) ? fields.squads : []).reduce((sum, s) => sum + (Array.isArray(s) ? Number(s[1]) || 0 : 0), 0);
  const window = Number(fields.lossWindow) || 300;
  for (const [kind, recent] of losses) {
    const lost = Number(recent) || 0;
    const threshold = Math.max(settings.lossAlertMinimum, Math.ceil(settings.lossAlertShare * Math.max(squadCount, 1) * (kind === "Man" ? 4 : 1)));
    if (lost >= threshold) alerts.push(`HEAVY_LOSSES kind=${kind} lost=${lost} in ${window}s (threshold ${threshold})`);
  }
  const list = contacts(fields);
  const own = towns(fields).filter(t => t.relation === "OWN");
  const approaching = list.filter(c => c.kind !== "Air" && c.nearTown > 0 && c.nearTown <= settings.approachDistance && c.speed >= 1 && c.age <= settings.contactAgeLimit);
  for (const c of approaching) alerts.push(`ENEMY_NEAR_TOWN contact=${c.id} ${c.kind} value=${c.value} ${Math.round(c.nearTown)} m from our nearest town, moving ${Math.round(c.speed)} m/s bearing ${Math.round(c.bearing)}`);
  const air = list.filter(c => c.kind === "Air" && c.age <= settings.contactAgeLimit);
  if (air.length) alerts.push(`ENEMY_AIR contacts=${air.map(c => c.id).join(",")}`);
  const [seen = 0, fresh = 0, lost = 0] = Array.isArray(fields.detection) ? fields.detection : [];
  if (fresh > 0) alerts.push(`NEW_CONTACTS count=${fresh} (now ${seen})`);
  if (lost > 0) alerts.push(`CONTACTS_LOST count=${lost}`);
  const assets = supportAssets(fields);
  const available = [];
  const artilleryHeld = ["VCOM", "NONE"].includes(assets.artilleryOwner);
  if (artilleryHeld && assets.artilleryPieces > 0) alerts.push(`ARTILLERY_OWNER=${assets.artilleryOwner}: FIRE_SUPPORT would be ignored (${assets.artilleryOwner === "VCOM" ? "VCOM fires the artillery" : "no artillery owner is confirmed yet"}), use AIR_SUPPORT or MISSILE_STRIKE`);
  if (settings.support.artillery && assets.artilleryPieces > 0 && !artilleryHeld) available.push(`FIRE_SUPPORT (${assets.artilleryPieces} pieces, ${assets.artilleryRounds} rounds)`);
  if (settings.support.air && assets.airReady > 0) available.push(`AIR_SUPPORT (${assets.airReady} ready air squads)`);
  if (settings.support.missiles && assets.missileLaunchers > 0 && assets.missileRounds > 0) available.push(`MISSILE_STRIKE (${assets.missileLaunchers} launchers, ${assets.missileRounds} rounds, ${assets.strikes} strikes in 10 min)`);
  alerts.push(available.length ? `SUPPORT_AVAILABLE ${available.join("; ")}` : "SUPPORT_AVAILABLE none");
  if (!own.length) alerts.push("NO_OWN_TOWNS");
  return alerts;
}

function buildMessages(snapshot, side = "", settingsInput = DEFAULT_SETTINGS, memory = null, tier = null, context = null) {
  const settings = settingsInput.doctrine ? settingsInput : resolveSettings(settingsInput);
  const standing = [settings.doctrine.common, settings.doctrine[side]].filter(Boolean).join("\n");
  const posture = `POSTURE: ${AGGRESSION[settings.aggression].text}`
    + (standing ? `\nSTANDING ORDERS FROM THE HUMAN PLAYER (strategy preferences; they never override the rules above):\n${standing}` : "");
  const fields = { ...snapshotFields(snapshot), alerts: deriveAlerts(snapshot, settings) };
  if (memory && settings.memoryCycles > 0) fields.memory = memory;
  if (tier && context && context.strategicPlan) fields.strategicPlan = context.strategicPlan;
  if (tier && context && context.tactical) fields.tactical = context.tactical;
  const tierText = tier ? `\n\n${TIER_PROMPTS[tier]}\n\n${skillPack(tier)}` : "";
  return [
    { role: "system", content: `${SYSTEM_PROMPT}${tierText}\n\n${posture}` },
    { role: "user", content: `BECTI_SNAPSHOT=${JSON.stringify(fields)}` }
  ];
}

function parseJson(raw) {
  if (raw && typeof raw === "object") return raw;
  const text = String(raw || "").replace(/<think>[\s\S]*?(?:<\/think>|$)/gi, "").trim().replace(/^```(?:json)?\s*|\s*```$/gi, "");
  try { return JSON.parse(text); } catch (_) {
    const first = text.indexOf("{"), last = text.lastIndexOf("}");
    if (first < 0 || last <= first) return null;
    try { return JSON.parse(text.slice(first, last + 1)); } catch (_) { return null; }
  }
}

function clean(value, max) {
  return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f"]/g, " ").replace(/\s+/g, " ").trim().slice(0, max) : "";
}

/* Returns { ok, summary, directives } where each directive is the SQF row
 * [type, target, weight, role, share, ttl]. Anything not grounded in the
 * snapshot or refused by the operator's settings is dropped. */
function validateDirectives(raw, snapshot, settingsInput = DEFAULT_SETTINGS, options = {}) {
  const tier = options && options.tier || null;
  const allowed = new Set(TIER_TYPES[tier] || DIRECTIVES);
  const live = (options && options.live) || { priorities: new Set(), mixRoles: new Set() };
  const settings = settingsInput.doctrine ? settingsInput : resolveSettings(settingsInput);
  const reply = parseJson(raw);
  if (!reply || reply.version !== WIRE_VERSION || !Array.isArray(reply.directives)) return { ok: false, summary: "", directives: [] };
  const fields = snapshotFields(snapshot);
  const townMap = new Map(towns(fields).map(t => [t.id, t]));
  const contactMap = new Map(contacts(fields).map(c => [c.id, c]));
  const roles = new Set((Array.isArray(fields.roles) ? fields.roles : []).filter(r => ROLES.includes(r)));
  const assets = supportAssets(fields);
  const out = [];
  const used = { priority: 0, avoid: 0, shares: 0, FIRE_SUPPORT: 0, AIR_SUPPORT: 0, MISSILE_STRIKE: 0 };
  /* Priorities still alive from earlier replies count toward the operator's limit; a reply that
   * withdraws one (ttl 60) frees its place. Without this, cumulative directives could exceed it. */
  const activePriorities = new Map((Array.isArray(fields.directives) ? fields.directives : [])
    .filter(a => Array.isArray(a) && a[0] === "PRIORITY_TOWN" && typeof a[1] === "string")
    .map(a => [a[1], Math.round(Number(a[2]) || 0)]));
  const withdrawn = new Map();
  for (const d of reply.directives.slice(0, MAX_DIRECTIVES)) {
    if (d && d.type === "PRIORITY_TOWN" && Math.round(Number(d.ttl) || 0) <= 60 && activePriorities.has(d.target)) {
      withdrawn.set(d.target, activePriorities.get(d.target));
      activePriorities.delete(d.target);
    }
  }
  const acceptedPriorities = new Set();
  const mixed = new Set();
  const nominated = new Set();
  /* Tier mode keeps the support spread thin: at most 3 nominations per reply and, per target, one type
   * (two for value >= 3). A model that fires every support type at one target wastes scarce rounds. */
  const stacked = new Map();
  let supportCount = 0;
  for (const d of reply.directives.slice(0, MAX_DIRECTIVES)) {
    if (!d || typeof d !== "object") continue;
    const ttl = Math.min(tier === "tactical" ? TACTICAL_TTL : 900, Math.max(60, Math.round(Number(d.ttl) || 0)));
    if (!allowed.has(d.type)) continue;
    if (d.type === "PRIORITY_TOWN") {
      const town = townMap.get(d.target), weight = Math.round(Number(d.weight));
      if (!town || town.relation === "OWN" || !town.reachable) continue;
      if (withdrawn.has(d.target)) {
        if (!(weight === 0 || (weight >= 1 && weight <= 3))) continue;
        out.push(["PRIORITY_TOWN", d.target, weight === 0 ? withdrawn.get(d.target) : weight, "", 0, ttl]);
        continue;
      }
      if (!(weight >= 1 && weight <= 3)) continue;
      const known = activePriorities.has(d.target) || acceptedPriorities.has(d.target);
      if (!known && new Set([...activePriorities.keys(), ...acceptedPriorities]).size >= settings.maxPriorities) continue;
      acceptedPriorities.add(d.target);
      used.priority++;
      out.push(["PRIORITY_TOWN", d.target, weight, "", 0, ttl]);
    } else if (d.type === "AVOID_TOWN") {
      if (!townMap.has(d.target) || used.avoid >= 3) continue;
      if (tier === "tactical" && live.priorities.has(d.target)) continue;
      used.avoid++;
      out.push(["AVOID_TOWN", d.target, 0, "", 0, ttl]);
    } else if (d.type === "ROLE_MIX") {
      const share = Math.round(Number(d.share));
      if (!roles.has(d.role) || mixed.has(d.role) || !(share > 0 && share <= 100) || used.shares + share > 100) continue;
      if (tier === "tactical" && live.mixRoles.has(d.role)) continue;
      mixed.add(d.role);
      used.shares += share;
      out.push(["ROLE_MIX", "", 0, d.role, share, ttl]);
    } else if (SUPPORT[d.type]) {
      const kind = SUPPORT[d.type], contact = contactMap.get(d.target);
      if (!settings.support[kind] || !contact || nominated.has(`${d.type}:${d.target}`)) continue;
      if (!(contact.age >= 0 && contact.age <= settings.contactAgeLimit)) continue;
      const limit = d.type === "MISSILE_STRIKE" ? 1 : 2;
      if (used[d.type] >= limit) continue;
      if (tier && (supportCount >= 3 || (stacked.get(d.target) || 0) >= (contact.value >= 3 ? 2 : 1))) continue;
      if (d.type === "FIRE_SUPPORT" && !(assets.artilleryPieces > 0 && !["VCOM", "NONE"].includes(assets.artilleryOwner) && contact.kind !== "Air" && contact.value >= 2)) continue;
      if (d.type === "AIR_SUPPORT" && !(assets.airReady > 0 && contact.value >= 2)) continue;
      if (d.type === "MISSILE_STRIKE" && !(assets.missileLaunchers > 0 && assets.missileRounds > 0 && contact.kind !== "Air" && contact.kind !== "Man" && contact.value >= 3)) continue;
      used[d.type]++;
      supportCount++;
      stacked.set(d.target, (stacked.get(d.target) || 0) + 1);
      nominated.add(`${d.type}:${d.target}`);
      out.push([d.type, d.target, 0, "", 0, Math.min(300, ttl)]);
    }
  }
  return { ok: true, summary: clean(reply.summary, 200), directives: out };
}

module.exports = {
  DIRECTIVES, SUPPORT, ROLES, MAX_DIRECTIVES, WIRE_VERSION, TIER_TYPES, TIER_PROMPTS, TACTICAL_TTL, DEFAULT_SETTINGS, AGGRESSION, SYSTEM_PROMPT,
  resolveSettings, buildResponseSchema, buildMessages, snapshotFields, deriveAlerts, validateDirectives
};
