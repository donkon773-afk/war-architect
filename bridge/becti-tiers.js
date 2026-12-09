"use strict";

/* Two-tier routing for the NeroAI BECTI bridge.
 *
 *   strategic - a strong model, asked rarely: the campaign (town order, role mix, deliberate missile strikes).
 *   tactical  - a fast model, asked often: short overlays and support (artillery, air, missiles).
 *
 * A request goes to the strategic tier when the side has not had a strategic reply yet, a town changed
 * hands (config triggers), or the strategic interval has elapsed; everything else is tactical. The tier
 * decides the task (prompt, allowed directives, ttl); the profile decides the model, so when a tier's
 * model fails the other tier's model does the same task (fallback). Config (all under becti.tiers):
 *   { "strategic": { "lm": {...} }, "tactical": { "lm": {...} },
 *     "everySeconds": 300, "triggers": ["TOWN_LOST","TOWN_CAPTURED"], "fallback": true }
 * Optional third profile "urgent": a fast model for the tactical task when something needs a quick answer
 * (config "urgent": { "lm": [ {...}, {...} ], "triggers": ["HEAVY_LOSSES","NEW_THREAT"], "alerts": ["ENEMY_NEAR_TOWN"] }).
 * "lm" of any tier may be one profile or a list; the list is tried in order before leaving the tier.
 * Without becti.tiers the bridge runs in single-tier mode exactly as before. */

const DEFAULTS = Object.freeze({ everySeconds: 300, strategicRetrySeconds: 60, triggers: ["TOWN_LOST", "TOWN_CAPTURED"], fallback: true, urgentTriggers: ["HEAVY_LOSSES", "NEW_THREAT"], urgentAlerts: ["ENEMY_NEAR_TOWN"] });

function tiersConfig(config) {
  const raw = config && config.becti && config.becti.tiers;
  if (!raw || typeof raw !== "object" || !raw.strategic || !raw.tactical) return null;
  const every = Number(raw.everySeconds);
  return {
    strategic: typeof raw.strategic === "object" ? raw.strategic : {},
    tactical: typeof raw.tactical === "object" ? raw.tactical : {},
    everySeconds: Number.isFinite(every) && raw.everySeconds !== null && raw.everySeconds !== "" ? Math.min(3600, Math.max(60, every)) : DEFAULTS.everySeconds,
    strategicRetrySeconds: Number.isFinite(Number(raw.strategicRetrySeconds)) && raw.strategicRetrySeconds !== null && raw.strategicRetrySeconds !== "" ? Math.min(900, Math.max(10, Number(raw.strategicRetrySeconds))) : DEFAULTS.strategicRetrySeconds,
    triggers: Array.isArray(raw.triggers) ? raw.triggers.filter(x => typeof x === "string" && x) : [...DEFAULTS.triggers],
    fallback: raw.fallback !== false,
    urgent: raw.urgent && typeof raw.urgent === "object" && raw.urgent.lm ? {
      lm: raw.urgent.lm,
      triggers: Array.isArray(raw.urgent.triggers) ? raw.urgent.triggers.filter(x => typeof x === "string" && x) : [...DEFAULTS.urgentTriggers],
      alerts: Array.isArray(raw.urgent.alerts) ? raw.urgent.alerts.filter(x => typeof x === "string" && x) : [...DEFAULTS.urgentAlerts]
    } : null
  };
}

/* An lm entry may be one profile or a list of profiles. */
function lmList(entry) {
  const lm = entry && entry.lm;
  if (Array.isArray(lm)) return lm.filter(x => x && typeof x === "object");
  return [lm && typeof lm === "object" ? lm : {}];
}

/* Pure routing decision. `reasons` are the snapshot's trigger strings ("TOWN_LOST:Nur", "INTERVAL", ...). */
function chooseTier({ tiers, reasons = [], now, lastStrategicAt, lastStrategicFailureAt }) {
  if (!tiers) return null;
  if (lastStrategicFailureAt !== null && lastStrategicFailureAt !== undefined && now - lastStrategicFailureAt < tiers.strategicRetrySeconds * 1000) return "tactical";
  if (lastStrategicAt === null || lastStrategicAt === undefined) return "strategic";
  const kinds = reasons.filter(r => typeof r === "string").map(r => r.split(":")[0]);
  if (kinds.some(kind => tiers.triggers.includes(kind))) return "strategic";
  if (now - lastStrategicAt >= tiers.everySeconds * 1000) return "strategic";
  return "tactical";
}

/* Which model profile answers: the urgent (fast) profile takes tactical requests whose trigger or alert says
 * it needs a quick answer; everything else uses the profile of its own tier. */
function chooseProfile({ task, tiers, reasons = [], alerts = [] }) {
  if (!tiers || !tiers.urgent || task !== "tactical") return task;
  const kinds = reasons.filter(r => typeof r === "string").map(r => r.split(":")[0]);
  if (kinds.some(kind => tiers.urgent.triggers.includes(kind))) return "urgent";
  const names = alerts.filter(a => typeof a === "string").map(a => a.split(/[ =:]/)[0]);
  if (names.some(name => tiers.urgent.alerts.includes(name))) return "urgent";
  return task;
}

/* Ordered model profiles to try for one request: the profile's own list first, then the neighbours.
 * urgent -> tactical; tactical -> urgent -> strategic; strategic -> tactical -> urgent.
 * Returns [{ tier, lm }]; with fallback disabled only the first entry. */
function profileChain(tiers, profile) {
  const order = { urgent: ["urgent", "tactical"], tactical: ["tactical", "urgent", "strategic"], strategic: ["strategic", "tactical", "urgent"] }[profile] || [profile];
  const chain = [], seen = new Set();
  for (const tier of order) {
    const entry = tiers[tier];
    if (!entry) continue;
    for (const lm of lmList(entry)) {
      const key = JSON.stringify([lm.provider || "", lm.baseUrl || "", lm.model || "", lm.cli || ""]);
      if (seen.has(key)) continue;
      seen.add(key);
      chain.push({ tier, lm });
    }
  }
  return tiers.fallback ? chain : chain.slice(0, 1);
}

/* The other tier's model, used when a tier's own model fails. */
function otherTier(tier) { return tier === "strategic" ? "tactical" : "strategic"; }

/* Per-side tier state in the bridge process: when the strategic adviser last spoke and which of its
 * priorities and role mixes are still alive (wall-clock), so the tactical adviser cannot contradict them. */
function createTierState() {
  const bySide = new Map();
  const get = side => { let s = bySide.get(side); if (!s) { s = { lastStrategicAt: null, lastStrategicFailureAt: null, lastTime: -1, live: new Map() }; bySide.set(side, s); } return s; };
  return {
    /* The in-game clock going backwards means a new match: forget everything about that side. */
    touch(side, gameTime) {
      const s = get(side);
      if (Number.isFinite(gameTime) && gameTime < s.lastTime) { s.lastStrategicAt = null; s.lastStrategicFailureAt = null; s.live.clear(); }
      if (Number.isFinite(gameTime)) s.lastTime = gameTime;
    },
    lastStrategicAt: side => get(side).lastStrategicAt,
    lastStrategicFailureAt: side => get(side).lastStrategicFailureAt,
    noteStrategicFailure(side, now) { get(side).lastStrategicFailureAt = now; },
    noteStrategic(side, now, directives) {
      const s = get(side);
      s.lastStrategicAt = now;
      s.lastStrategicFailureAt = null;
      for (const d of directives || []) {
        const [type, target, , role, , ttl] = d;
        const expires = now + (Number(ttl) || 0) * 1000;
        if (type === "PRIORITY_TOWN") s.live.set(`P:${target}`, expires);
        else if (type === "ROLE_MIX") s.live.set(`M:${role}`, expires);
      }
    },
    live(side, now) {
      const s = get(side), priorities = new Set(), mixRoles = new Set();
      for (const [key, expires] of s.live) {
        if (expires <= now) { s.live.delete(key); continue; }
        if (key.startsWith("P:")) priorities.add(key.slice(2)); else mixRoles.add(key.slice(2));
      }
      return { priorities, mixRoles };
    }
  };
}

module.exports = { DEFAULTS, tiersConfig, chooseTier, chooseProfile, profileChain, lmList, otherTier, createTierState };
