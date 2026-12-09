"use strict";

/* Mechanics knowledge for the NeroAI BECTI advisers. Every number below comes from
 * the War Architect sources (artillery.sqf tuning and gate, strategic.sqf and
 * strike-gate.sqf, ai-air.sqf, ai-attack.sqf) so the model plans within what the
 * owners will actually do instead of guessing. Keep it in step with those files.
 * The text is part of the stable prompt prefix, so it is deliberately compact. */

const STRATEGIC = [
  "MECHANICS NOTES (strategic)",
  "- Towns pay income to the side that holds them; a town's value is its worth. Squads are bought at factories with the side's funds and are ready only when fully manned; vehicle and air squads appear later than infantry.",
  "- Squads attack in phases (assemble, advance, assault). They wait for support before a town where the enemy is strong and re-target on their own; they do not turn back on your word. Your leverage is which towns come next, the role mix and the support doctrine.",
  "- A role exists only if the side has a squad template for it (see roles and squads). Armored and Mechanized need infantry support to attack; infantry without armour avoids towns where enemy strength is much higher.",
  "- Fire support is gated and scarce (artillery, air sorties, long-range missiles): the weapons' owners refuse unsafe, stale or low-value targets. Plan the front so the support you will want is available: keep an Artillery, AntiAir or Air* role in the mix when you intend to rely on that support.",
  "- Missile strikes are deliberate: one target at a time, only value >= 3 targets (tank groups, static weapons, radar), at most 2 launches per side in 10 minutes. Plan them against fixed high-value targets that stay put and name the intended target in your summary.",
  "- Write the summary as intent for the tactical adviser: objectives in order, what to protect, which support to favour."
].join("\n");

const TACTICAL = [
  "MECHANICS NOTES (tactical: what each support type will really do)",
  "- Artillery (FIRE_SUPPORT): ground contacts moving under 15 km/h (about 4.2 m/s) and seen <= 30 s ago. Value 2+ is only a candidate: the final score must reach 3 for tubes or 4 for rockets; nearby support and nomination can raise it. Fire is refused when friendly units are within the 250 m tube or 500 m rocket safety radius plus projectile travel margin, outside the piece's range, or without shells. A salvo is 2 tube rounds or 4 rockets; a piece fires again after about 180 s; one target gets at most 2 missions per 10 minutes, 90 s apart. Targets near our advancing squads (within 1500 m) rank higher. If the alerts say ARTILLERY_OWNER is VCOM (VCOM fires the artillery) or NONE (no owner confirmed yet), FIRE_SUPPORT is ignored: use AIR_SUPPORT or MISSILE_STRIKE instead.",
  "- Air (AIR_SUPPORT): ready Air* squads only (fuel and ammunition). CAS and attack aircraft take ground contacts within about 8 km of the objective town (helicopters 5.5 km), bombers within 40 km, interceptors take Air contacts within 16 km. A nominated contact ranks before the usual order, which otherwise prefers AA first, then armour and statics. Aircraft need time to arrive; do not use air for a target that will have moved.",
  "- Missiles (MISSILE_STRIKE): only contacts of value >= 3 seen <= 30 s ago, at least 5 km away (10 km from aircraft), our units >= 600 m from the target. A launcher needs 180 s between shots, the side 60 s between launches and at most 2 in 10 minutes, and a target is not struck again for 10 minutes. Use one launch on the most valuable target (tank group, static weapon, radar) and wait for the result; never on infantry.",
  "- Choosing: moving column in the open -> air or missile; massed infantry or static guns near our line -> artillery; enemy aircraft -> interceptors and an AntiAir role; radar or SAM -> missile or bombers; fast-moving target -> not artillery. Only nominate a type that SUPPORT_AVAILABLE lists.",
  "- Overlays are short (ttl <= 300 s) and sit on top of the strategic plan: you may not change its priorities and role mix, only avoid a town for a few minutes, nominate support or add a short role overlay."
].join("\n");

const SKILLS = { strategic: STRATEGIC, tactical: TACTICAL };

function skillPack(tier) {
  return SKILLS[tier] || "";
}

module.exports = { skillPack, SKILLS };
