"use strict";

/* Short-term memory of the NeroAI BECTI adviser, kept in the bridge process.
 * Each accepted reply is recorded with the situation it was given in; the next
 * request carries the last few cycles and what changed since the latest one, so
 * the model can keep a plan, see whether it worked and not repeat a failure.
 * Nothing here reaches the game: the memory only enriches the prompt. A new
 * match (the in-game clock goes backwards) or a restart starts empty. */

const { snapshotFields } = require("./becti-protocol");

const KINDS = ["Man", "Car", "Tank", "Air", "Static"];

function stats(fields) {
  const towns = (Array.isArray(fields.towns) ? fields.towns : []).filter(t => Array.isArray(t));
  const lossTotals = {};
  for (const l of Array.isArray(fields.losses) ? fields.losses : []) if (Array.isArray(l) && KINDS.includes(l[0])) lossTotals[l[0]] = Number(l[2]) || 0;
  const detection = Array.isArray(fields.detection) ? fields.detection : [];
  return {
    time: Number(fields.time) || 0,
    ownTowns: towns.filter(t => t[2] === "OWN").map(t => t[1]),
    lossTotals,
    contacts: Number(detection[0]) || 0
  };
}

function describe(directive, fields) {
  const [type, target, weight, role, share] = directive;
  const townName = id => ((Array.isArray(fields.towns) ? fields.towns : []).find(t => Array.isArray(t) && t[0] === id) || [])[1] || id;
  const contact = id => { const c = (Array.isArray(fields.contacts) ? fields.contacts : []).find(c => Array.isArray(c) && c[0] === id); return c ? `${c[1]} ${id}` : id; };
  if (type === "PRIORITY_TOWN") return `PRIORITY_TOWN ${townName(target)} w${weight}`;
  if (type === "AVOID_TOWN") return `AVOID_TOWN ${townName(target)}`;
  if (type === "ROLE_MIX") return `ROLE_MIX ${role} ${share}%`;
  return `${type} ${contact(target)}`;
}

function createMemory({ cycles = 4 } = {}) {
  const limit = Math.max(0, Math.min(8, Math.round(Number(cycles) || 0)));
  const bySide = new Map();

  function stateFor(side) {
    let state = bySide.get(side);
    if (!state) { state = { entries: [], latestTime: null, generation: 0 }; bySide.set(side, state); }
    return state;
  }

  function remember(state, entry) {
    state.entries.push(entry);
    if (state.entries.length <= limit) return;
    // Keep the newest strategic plan addressable even after many tactical
    // replies. The remaining slots are the most recent general/tactical cycles.
    const latestStrategic = [...state.entries].reverse().find(e => e.tier === "strategic");
    const remaining = Math.max(0, limit - (latestStrategic ? 1 : 0));
    const candidates = latestStrategic
      ? state.entries.slice(state.entries.lastIndexOf(latestStrategic) + 1)
      : state.entries;
    const recent = remaining ? candidates.slice(-remaining) : [];
    state.entries = latestStrategic ? [latestStrategic, ...recent] : recent;
  }

  /* Returns the memory block for the request, or null when there is nothing to
   * remember (disabled, first request, or a new match). */
  function forRequest(side, snapshot) {
    if (limit === 0) return null;
    const fields = snapshotFields(snapshot);
    const now = stats(fields);
    const state = stateFor(side);
    if (state.latestTime !== null && now.time < state.latestTime) {
      state.entries = [];
      state.generation++;
    }
    state.latestTime = now.time;
    const entries = state.entries;
    if (!entries.length) return null;
    const last = entries[entries.length - 1];
    const gained = now.ownTowns.filter(name => !last.stats.ownTowns.includes(name));
    const lost = last.stats.ownTowns.filter(name => !now.ownTowns.includes(name));
    const losses = {};
    for (const kind of KINDS) {
      const delta = (now.lossTotals[kind] || 0) - (last.stats.lossTotals[kind] || 0);
      if (delta > 0) losses[kind] = delta;
    }
    return {
      cycles: entries.map(e => ({ ago: Math.max(0, now.time - e.stats.time), ...(e.tier !== "single" ? { tier: e.tier } : {}), trigger: e.trigger, summary: e.summary, directives: e.directives })),
      since: { seconds: Math.max(0, now.time - last.stats.time), townsGained: gained, townsLost: lost, ownLosses: losses, contacts: `${last.stats.contacts} -> ${now.contacts}` }
    };
  }

  /* Records an accepted reply together with the situation it answered. */
  function record(side, snapshot, result, tier = "single") {
    return recordFor(side, snapshot, result, tier);
  }

  function recordFor(side, snapshot, result, tier = "single", token) {
    if (limit === 0 || !result || !result.ok) return;
    const fields = snapshotFields(snapshot);
    const state = stateFor(side);
    if (token && token.generation !== state.generation) return;
    const entryStats = stats(fields);
    // A reply to an older same-match snapshot must not roll memory backwards.
    if (state.latestTime !== null && entryStats.time < state.latestTime) return;
    const entry = {
      stats: entryStats,
      tier,
      trigger: (Array.isArray(fields.trigger) ? fields.trigger : ["INTERVAL"]).filter(x => typeof x === "string").join(", ").slice(0, 120),
      summary: String(result.summary || "").slice(0, 200),
      directives: result.directives.map(d => describe(d, fields))
    };
    state.latestTime = Math.max(state.latestTime ?? entry.stats.time, entry.stats.time);
    remember(state, entry);
  }

  function begin(side, snapshot) {
    const memory = forRequest(side, snapshot);
    const state = stateFor(side);
    return { memory, token: { generation: state.generation, time: stats(snapshotFields(snapshot)).time } };
  }

/* The latest reply of one tier, with its age against the given snapshot. */
  function lastOf(side, tier, snapshot) {
    const entries = (bySide.get(side) || { entries: [] }).entries;
    const entry = [...entries].reverse().find(e => e.tier === tier);
    if (!entry) return null;
    const now = stats(snapshotFields(snapshot)).time;
    return { ago: Math.max(0, now - entry.stats.time), summary: entry.summary, directives: entry.directives };
  }

  /* What the tactical adviser did after the latest strategic reply (newest last, at most 4). */
  function tacticalSince(side, snapshot) {
    const entries = (bySide.get(side) || { entries: [] }).entries;
    const lastStrategic = entries.map(e => e.tier).lastIndexOf("strategic");
    const now = stats(snapshotFields(snapshot)).time;
    return entries.slice(lastStrategic + 1).filter(e => e.tier === "tactical").slice(-4)
      .map(e => ({ ago: Math.max(0, now - e.stats.time), trigger: e.trigger, summary: e.summary, directives: e.directives }));
  }

  return { forRequest, begin, record, recordFor, lastOf, tacticalSince, size: side => (bySide.get(side) || { entries: [] }).entries.length };
}

module.exports = { createMemory, stats, describe };
