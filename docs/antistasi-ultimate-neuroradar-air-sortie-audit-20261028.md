# Antistasi Ultimate: NeuroRadar and long-range air sortie

**Status:** source research / integration design. No A3U or Architect War runtime integration is active yet.

**Source inspected:** provisional Antistasi Ultimate v12.0.3 checkout at `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.0.3` (reported tag `v12.0.3`, commit `ac1d1a2`). The installed Workshop item `3020755032` has not been fingerprinted, so compatibility with the installed mission is not established.

## What “NeuroRadar” means here

“NeuroRadar” is the user's name for the system, not the literal code identifier. The implementation is split between the Architect War `NeroAD` generated air-defense addon and the campaign `NeroOP` networked radar cueing mechanic: a stationary SAM may use a fresh friendly radar track to engage beyond its own local range. It is not the BECTI artillery projectile tracker.

In `tools/campaign-assets/fn_campaignAirDefense.sqf`:

- Radar owners build a time-stamped frame containing side, configured radar range, and validated air tracks (`NeroOP_adRadarFrame`). The scan filters sensor source, IFF, range, alive state, and terrain line of sight.
- A stationary SAM considers linked radars on the same side within 3,000 m and accepts only frames no older than 2 seconds. Each track is rechecked for IFF and LOS through `fn_campaignADGate.sqf`.
- `localRange` remains the SAM's own engagement envelope. A radar-supported target can use the radar-frame range only for a stationary missile launcher with an authorized external track. An out-of-range launch without a matching fresh authorization is deleted and its paired magazine is restored.
- The generator `tools/build-air-defense-addon.js` emits paired `NeroAD_B_*` local and `NeroAD_R_*` remote missile ammunition. In the current network profile the source sets a 4,500 m local cap and 16,000 m radar frame; some generated remote ammunition uses a 50,000 m cap when the radar network option is off. These are Architect War campaign values, not verified A3U defaults or guarantees for every mod/faction.
- The related helpers separate concerns: `fn_campaignADMagazine.sqf` swaps paired local/remote ammunition while preserving remaining rounds; `fn_campaignSensors.sqf` gathers/handles sensor and missile events; `fn_campaignIFF.sqf` validates side; `fn_campaignMissileGate.sqf` and `fn_campaignMissileEngage.sqf` gate and execute missile engagement. These are useful design references, but the engage function is active campaign behavior and must not be loaded into A3U as a passive observer.

This is the reusable NeuroRadar principle. The functions depend on Architect War campaign variables, generated `CfgNeroAirDefense` data, its IFF/player-control helpers, and the local campaign loop. They must not be copied into A3U as though they were a public A3U API.

## Confirmed A3U extension points

- `A3A/addons/core/functions/Templates/fn_compileMissionAssets.sqf` compiles faction `vehicleRadar` and `vehicleSam` into `vehicleRadars` and `vehicleSams`. The active faction template and its dependencies determine usable classnames.
- `A3A/addons/core/functions/CREATE/fn_createAIMilbase.sqf` and `fn_createAIAirplane.sqf` spawn a radar/SAM pair with a location, crew them, call `A3A_fnc_AIVEHinit`, enable radar reporting, track SAM destruction cooldown, and remove location-owned objects on despawn. A3U currently owns this lifecycle.
- `A3A/addons/events/Events.hpp` declares `AIVehInit`, `locationSpawned`, and `markerChange` as local events. `AIVehInit` supplies vehicle and side, while `locationSpawned` supplies marker/type/spawned state rather than object references. In the SAM creation path, the marker variable is assigned after `AIVehInit`; an adapter cannot assume it exists inside that callback.
- A3U has a native `CRUISEMISSILE` support path, but it creates a temporary MRLS/VLS launcher at an airbase, not an aircraft launching a missile. The support routine creates laser/attachment objects, fires via the VLS weapon, then despawns its launcher and crew. It is not a reusable aircraft launch API.
- A3U has plane support routines such as `SUP_CASRoutine`, `SUP_ASFRoutine`, and `SUP_airstrikeRoutine` that demonstrate aircraft creation, faction loadouts, waypoints, return, and despawn. They do not implement this requested long-range missile sortie.
- The inspected v12.0.3 support registry contains `CRUISEMISSILE`, `ARTILLERY`, `MORTAR`, and `HOWITZER`; no registered ballistic support type/API was found. A ballistic capability must remain explicitly unsupported until a compatible weapon/addon and a real execution contract are identified.

## Separate mini-scenario: adversary long-range aircraft sortie

Treat this as an optional, bounded mission event implemented in a new A3U extender addon. Keep it disabled by default until the installed A3U version, faction assets, and weapon dependencies are matched.

1. **Eligibility:** server checks scenario enablement, mission phase, OCC/INV side policy, cooldown, remaining sortie budget, a valid enemy target record, and an active faction aircraft/loadout combination that has the required missile weapon and magazine.
2. **Origin:** choose an active side-owned airport from A3U's location/base state. Do not spawn at arbitrary off-map coordinates. Fail closed if there is no valid airbase or compatible aircraft.
3. **Plan:** produce a sortie record with a unique ID, side, target reference, airbase, route, expiry, and state. Keep coordinates and weapon choice in validated mission logic; an LLM may recommend a plan but cannot issue SQF or supply arbitrary target coordinates.
4. **Flight:** create the aircraft and crew on one authoritative executor, invoke A3U vehicle initialization, and preserve A3U/native pilot control for takeoff and waypoint navigation. Use terrain-aware route points, safe altitude/clearance, no-fly/protected zones, timeout, and return/abort waypoints.
5. **Launch:** at a validated release window, recheck target freshness/side/ROE, missile compatibility and loaded ammunition, aircraft locality, and whether the target remains engageable. Track each physical missile launch and outcome. Never turn a dry-run intent into a weapon command without a distinct approved dispatch implementation.
6. **Defence and counterplay:** enemy and player radars/SAMs retain their faction ownership. Integrate NeuroRadar only after passive tracks and locality are verified: linked sensor frames are short-lived, side-scoped, range/LOS/IFF checked, and invalidated on radar death, despawn, capture, ownership change, or expiry. A3U's native SAM behavior stays in control until target assignment is proven safe.
7. **Finish/recovery:** return, abort, target destruction, missile impact/interception, timeout, aircraft loss, locality change, and campaign save/load all end or invalidate the sortie exactly once. Persist mission policy and cooldown only; do not save stale object references or replay an in-flight strike after reload. Cleanup is bound to a sortie ID and must not delete assets that A3U or a player has taken over.

## Integration sequence and gates

| Stage | Deliverable | Gate |
|---|---|---|
| 0. Version lock | Fingerprint installed Workshop files; record A3U version, Arma version, active factions, world and required mods. | Installed package matches an audited source revision. |
| 1. NeuroRadar passive adapter | Observe location lifecycle and local sensor owners; publish diagnostic-only, short-lived tracks. No SAM retargeting or magazine edits. | Dedicated server/HC proves ownership, locality, freshness, side/IFF, LOS, capture and despawn behavior. |
| 2. Defense dry-run | Evaluate local versus radar-supported engagement envelopes and report allow/deny reason without firing. | Deterministic behavior under stale track, lost radar, wrong side, obstructed LOS, capture and reload. |
| 3. Mini-scenario dry-run | Build sortie candidates, route/target plan, resource estimate, cooldown and abort reasons; no aircraft or missiles spawned. | Exact faction aircraft and real weapon/magazine compatibility verified. |
| 4. Controlled sortie | Add opt-in server-side sortie execution using confirmed A3U hooks and physical ammo, with cancellation/cleanup. | Source test, extender build/PBO preflight, isolated dedicated-server run and fresh RPT review pass separately. |
| 5. Ballistic capability | Identify actual installed ballistic launcher/ammo API and implement a distinct bounded profile. | No support until class compatibility, target/flight model, costs, counterplay and runtime acceptance are demonstrated. |

## Risks and non-goals

- Existing A3U location creation, capture, save, cooldown, and cleanup must remain authoritative; do not patch the Workshop source as the initial integration strategy.
- Local A3U events are not a global sensor feed. Sensors must be sampled by their actual owner and any server snapshot must preserve provenance and freshness.
- A3U `CRUISEMISSILE` is a VLS support path and does not meet the aircraft-launch requirement.
- A3U ballistic execution is unconfirmed in this source checkout. Existing Architect War missile profiles or a `BALLISTIC_*` dry-run schema are not proof that A3U can launch those weapons.
- Current Architect War air/defense profiles are design inputs or reference data; they do not prove the selected A3U faction has a compatible plane, pylon, magazine, crew, or missile addon.
- The extender has a packaging integration risk: `addons/ai/config.cpp` declares `\A3UE\addons\ai\functions` while other modules use `\x\wa_a3ue\addons\...`; `ai` and `integration` currently lack `$PBOPREFIX$` files. Normalize CfgFunctions paths and PBO prefixes before claiming a loadable runtime addon, then verify them in the actual PBO/build pipeline.
- Antigravity proposed registering a custom `STANDOFFAIR` native support entry and applying a fixed high-altitude profile. Treat that as a design candidate only: A3U support maps are internal mutable state, a custom type may bypass or conflict with support filters/resources/cooldowns, and fixed altitude/pilot AI flags may conflict with native AI mods. Prefer an isolated dry-run mini-scenario first; decide on native support registration only after the exact A3U version and hook contract are proven.
- Source review is not build, installation, or gameplay acceptance. No tests, PBO build, Workshop mutation, or Arma runtime were run for this audit.
