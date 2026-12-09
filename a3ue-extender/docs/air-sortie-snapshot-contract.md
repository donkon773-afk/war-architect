# Air sortie snapshot contract — dry-run only

**Status:** source contract for the candidate planner; no runtime producer is implemented. The planner consumes data in `addons/air/functions/fn_planEnemyLongRangeSortie.sqf`. The evidence currently comes from a temporary Antistasi Ultimate v12.0.3 source checkout and is not proof that installed Workshop item `3020755032` matches it.

## Authority and boundary

The snapshot is a server-authoritative, short-lived view assembled from trusted mission state. A model or UI request may select IDs and propose route points, but it cannot supply or override target hostility, alive/known state, airbase availability, faction ownership, class presence, loadout compatibility, range profile, or world bounds. The provider is not implemented. Until a trusted producer exists, the planner must be called only with controlled fixtures or explicitly marked synthetic data.

The function is a pure candidate validator. Even a successful result has `mode="DRY_RUN"`, `authorized=false`, `spawnAuthorized=false`, and an empty `effects` array. It does not create an aircraft, select an A3U support action, issue waypoints, launch a missile, or reserve campaign resources. This contract does not grant permission to add an active startup hook.

## Snapshot envelope

Required fields are:

```text
{
  missionEpoch: string,              // unique campaign/session epoch
  revision: integer,                 // monotonically increasing provider revision
  snapshotServerTime: number,         // mission/server time when data was sampled
  nowServerTime: number,              // same monotonic time base, captured for this call
  provenance: {                       // declared provenance; not authenticated until a producer exists
    producerId: "A3UE_SERVER_LOCAL_KNOWLEDGE",
    contractVersion: 1,
    authoritativeServer: true,
    publisherOwnerId: 2               // Arma server owner ID
  },
  worldBoundsASL: [minX,minY,maxX,maxY,minZ,maxZ],
  targetRecords: [TargetRecord...],
  airbases: [AirbaseRecord...]
}
```

The planner rejects a snapshot older than 15 seconds, a future snapshot, a mismatched mission epoch, malformed bounds, or coordinates outside the bounds. Every timestamp must use the same server mission-time base; wall-clock timestamps must not be mixed into these fields.

### Target record

```text
{
  id: string,                       // stable record key used by request.targetId
  side: "OCCUPANTS" | "INVADERS" | "REBELS",
  positionASL: [x,y,z],
  observedAtServerTime: number,
  alive: boolean,
  known: boolean,
  hostile: boolean,                   // explicit authoritative diplomacy/IFF result
  observationSource: "LOCAL_AI_GROUP_KNOWLEDGE",
  sourceGroupId: string,
  observedByOwnerId: 2                 // must equal provenance.publisherOwnerId
}
```

The selected target must have `alive=true`, `known=true`, and `hostile=true`; hostility is not inferred from unequal side names. The ID must resolve to exactly one target row. A3U's native aircraft and artillery support routines are not general intelligence feeds. Do not enumerate hidden enemy objects or treat a map marker, template entry, or support target as a fresh observed contact. Source v12.0.3 does not establish a side-wide contact registry or a universal IFF/LOS producer.

The dry-run planner rejects a missing or mismatched provenance envelope and any contact whose declared observer owner differs from the server publisher. These checks validate a narrow v1 data contract only: the identifiers and booleans are still supplied by the caller, so they do not authenticate a producer or prove that the publisher actually sampled locally owned AI-group knowledge. No runtime producer is implemented, and positive dry-run results remain unauthorized.

### Airbase record

```text
{
  id: string,                       // stable marker/base identity
  side: "OCCUPANTS" | "INVADERS",
  positionASL: [x,y,z],
  available: boolean,
  spawnReady: boolean
}
```

The planner requires exactly one matching airbase, same-side ownership, and both readiness flags. A marker or `availableBasesAir` result alone does not prove a particular aircraft, loadout, or weapon exists. The current planner only checks that the first route point is within 500 m of the base coordinate; that is not a runway, takeoff, or safe-flight-path validation.

## Verified aircraft and weapon allowlist

The allowlist is trusted build/runtime evidence for the exact active faction template and modset, not model output. Each row must include:

```text
{
  aircraftClass: string,
  side: "OCCUPANTS" | "INVADERS",
  loadoutId: string,
  weaponClass: string,
  magazineClass: string,
  weaponFamily: "CRUISE_MISSILE",
  trajectory: "nativeCruise",
  profileStatus: "verified",
  minRangeM: number,
  maxRangeM: number,
  classPresent: boolean,
  loadoutPresent: boolean,
  weaponPresent: boolean,
  magazinePresent: boolean,
  compatible: boolean,
  enabled: boolean
}
```

The planner requires one exact matching row; duplicate matches reject as ambiguous. `minRangeM` and `maxRangeM` must be finite and ordered. Presence and compatibility values must be verified against the installed class config and selected loadout. A profile name such as `nativeCruise` is not proof that the selected ammunition follows a cruise-missile controller. A3U v12.0.3 supports template-selected aircraft and configured `A3U >> planeLoadouts`, but this does not verify any specific class/weapon pair for the user's active modset.

## Request route semantics and known gaps

The request supplies 2–12 ASL points in order. The first point must be within 500 m of the selected airbase. The last point is treated as the release point, and its horizontal distance to the selected target must be within the profile's min/max envelope. Total route length is currently summed in 2D and capped at 1,000,000 m.

This validates only geometric bounds and declared range. It does not validate terrain clearance, obstacles, restricted zones, aircraft endurance/fuel, climb/descent limits, runway suitability, return-to-base feasibility, flight-controller behavior, or target movement after sampling. The returned candidate must not be described as flyable or operationally feasible until those checks are implemented against an identified aircraft/loadout and tested in the engine.

The air sortie schema is deliberately separate from [`server-snapshot-contract.md`](server-snapshot-contract.md), which describes the artillery/fires planner's different target fields (`recordId`, `observedAt`) and evidence requirements. A future shared provider may adapt one authoritative source into both versioned schemas, but consumers must not silently assume the two contracts are interchangeable.


## A3U producer constraints

In the inspected v12.0.3 source, aircraft pools and pylon loadouts are selected through faction templates and `A3U >> planeLoadouts`; airport eligibility includes native garrison, cooldown, and spawner rules. Native `SUP_cruiseMissile` is a separate support routine using a land-based launcher, not an aircraft sortie. The existing enemy-air candidate planner must not invoke that routine, `createAttackForceAir`, `createSupport`, or any other native action as a substitute for execution.

Before a producer is implemented, it must be bound to a verified Workshop fingerprint and selected A3UE build template. It must read actual server-authoritative target/base/profile evidence, define server/headless-client ownership, and publish timestamped immutable snapshots. A3U source alone does not prove safe runway state, aircraft weapon compatibility, target IFF, or terrain-safe route clearance. Missing or uncertain evidence rejects the candidate.

