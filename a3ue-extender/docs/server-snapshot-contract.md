# Server snapshot provider contract — draft, dry-run only

**Status:** full trusted fire snapshot remains unimplemented. A partial server-only diagnostic source provider is implemented in `addons/fires/functions/fn_buildServerSnapshot.sqf`; it is not planner-eligible and does not authorize any action. Evidence below is from the pinned Antistasi Ultimate v12.0.3 checkout; it does not establish compatibility with the installed Workshop PBO (Workshop ID 3020755032).

## Purpose and authority

The provider supplies bounded, read-only evidence to `WA_A3UE_Fires_fnc_planFireTask`. It runs on the authoritative server and returns one immutable snapshot for one planning call. It does not issue support requests, create vehicles, alter resource pools, reserve ammunition/resources, install hooks, or send network commands. If a required value is missing, stale, ambiguous, or cannot be derived without omniscient state, the provider fails closed and the planner must reject the request.

## Implemented partial source provider

`WA_A3UE_Fires_fnc_buildServerSnapshot` is a read-only, server-only diagnostic API. It reads only the accepted A3UE tactical-contact ledger and A3U defence resource globals. Contact ages are recomputed against server time and capped at 15 seconds; every contact retains `positionFrame="UNKNOWN"` and is placed in `contactObservations`, never in `targetRecords`. The defence resource value is a momentary observation, not an ammunition count or reservation, and is marked unavailable for dispatch.

The returned schema is marked `PARTIAL_FAIL_CLOSED`; it leaves `targetRecords`, `assets`, `friendlies`, `friendlySides`, `noFireZones`, and `recentFireLog` empty, sets `noFireZonesComplete=false` and `recentFireLogComplete=false`, and sets both dispatch flags false. It does not call the planner, request A3U support, spawn objects, reserve resources, or issue remote commands. The existing planner continues to reject this result because required target, asset, and safety evidence is absent. Contract and source tests do not establish execution semantics in Arma.

The full planner consumes `targetRecords`, `factionResources`, `assets`, `friendlies`, `friendlySides`, `noFireZones`, `recentFireLog`, `limits`, and session/epoch/authority metadata. Resource pricing and weapon policy remain trusted server configuration; they are not inferred from LLM output. No-fire-zone evidence is rejected unless `noFireZonesComplete=true`, it has a `noFireZonesMeasuredAt` timestamp within `limits.noFireZoneSnapshotMaxAgeSeconds`, and every row has a valid protected side, ASL center, and radius. An empty but explicitly complete list is valid; a missing list is not interpreted as “no zones.” The partial provider does not set or prove completeness.

## `targetRecords`

The fires task carries only `targetId`. The fires validator resolves that ID to exactly one trusted row in `snapshot.targetRecords`; target side, position, knowledge flags, confidence, and observation time must not be supplied as task claims.

Draft row shape:

```text
{
  recordId: string,             // unique within the snapshot; exact task targetId
  side: SIDE,                   // perceived/known hostile combatant side
  positionASL: [x, y, z],       // validated conversion of the AI's perceived position
  known: boolean,
  hostile: boolean,
  confidence: number,           // [0,1], only if a calibrated server policy supplies it
  observedAt: number,           // server mission time associated with the observation
  kind: "CONTACT" | "DESIGNATED_AREA"
}
```

For autonomous model fire proposals, only a fresh `CONTACT` with `known=true`, `hostile=true`, and policy-approved confidence is eligible. This contract does not approve `DESIGNATED_AREA` for model autonomy.

The sole permitted discovery source is current knowledge owned by an AI group that is locally accessible to the server at sampling time. A provider may query that group's target knowledge with a strict maximum age, then cross-check the returned known side, expected position, observation age, and ignored/known state. Do not enumerate hidden enemy entities, read their true positions, combine contacts from groups the server cannot inspect, or treat map markers as observed contacts. A3U's existing `fn_callForSupport.sqf` and `fn_callForSupportInfantry.sqf` pass `group knowsAbout target` with a particular native support call; they are event-time evidence, not a general side-wide contact feed.

**Do not guess:** `targetsQuery`/`targetKnowledge` evidence does not by itself define this planner's statistical `confidence`, guarantee the coordinate frame needed for `positionASL`, or prove civilian/friendly/protected-area safety. The provider must validate the position conversion and an explicit, reviewed confidence policy. It must calculate risk flags against fresh trusted snapshots. If confidence, coordinate conversion, hostile relation, or any risk state is unknown, omit/reject the row; never substitute `1.0`, a marker center, a zero altitude, or `false` risks merely to satisfy the schema.

For compatibility with the current AI adapter, which cross-checks target risk fields, the provider's target evidence/context must also carry:

```text
friendlyRisk: boolean
civilianRisk: boolean
protectedArea: boolean
```

These must be computed from authoritative, fresh evidence and all be `false` before an autonomous fire proposal can proceed. Unknown risk is a rejection. The fires validator/planner still independently checks its friendly-unit geometry and protected zones; these flags do not replace those checks.

## `factionResources`

Draft row shape:

```text
{
  side: SIDE,          // A3U Occupants or Invaders side
  available: number,   // current server-side defence pool at sample time
  reserved: 0,         // read-only dry-run placeholder only; see below
  measuredAt: number   // server mission time
}
```

For v12.0.3, the source values are `A3A_resourcesDefenceOcc` and `A3A_resourcesDefenceInv` (`addons/core/functions/init/fn_initVarServer.sqf`). The server-only `A3A_fnc_addEnemyResources` updates these pools for the `defence` resource type (`addons/core/functions/Base/fn_addEnemyResources.sqf`). They are defence-resource pools, not generic ammunition counts or an A3U per-shot price schedule.

`A3A_supportSpends` is historical support-spend evidence used for A3U balancing; it is not an outstanding reservation ledger. Do not sum it into `reserved` or claim that it makes a planner decision atomic. `reserved=0` means only “this read-only dry-run has no independent reservation provider.” It is not valid for live execution. If `A3A_supportCallInProgress` is present, reject the resource sample as potentially in-flight. Even when absent, the result remains a momentary, non-reserving estimate.

Planner fields `limits.resourceSnapshotMaxAgeSeconds` and `limits.resourceCostPerShotByFamily` require separate trusted policy. The checkout's support creation functions can return support-call costs, but calling those creators is forbidden here because they may spawn assets and start support routines. Do not derive a per-shot cost from an entire support cost without an independently approved mapping.

## `assets`

Each asset row must describe a real, currently existing server-observed object, not a possible template or a support category:

```text
{
  assetId: string,
  side: SIDE,
  weaponFamily: "ARTILLERY" | "CRUISE" | "BALLISTIC",
  positionASL: [x, y, z],
  minimumRangeM: number,
  maximumRangeM: number,
  enabled: boolean,
  local: boolean,
  playerControlled: boolean,
  busy: boolean,
  ownerId: number,
  reloadingUntil: number,
  readyAt: number,
  ammoByClass: hashmap<string, number>
}
```

Populate status only from the actual object and server-observed owner/locality/ammunition state. If a class, owner, locality, readiness, range, or live ammo count cannot be verified, mark it unavailable or omit it so the planner fails closed. Config presence, faction-template membership, `A3A_supportTypesOcc/Inv`, or an airport/base marker does not prove a live asset or loaded ammunition.

A3U's `SUP_artillery`, `SUP_mortar`, and `SUP_howitzer` create vehicles and crews for native routines and set `shellType`; the routines can keep those assets under A3U control, manage `FireOrder`, and fire independently. Such native support assets must be marked `busy=true` for model planning. They must never be presented as model-owned/free assets merely because `canFire` is true. The cruise support routine likewise owns its launcher and support lifecycle. An object without a verified native-to-provider ownership handoff is not available for model execution.

`A3A_fnc_getArtilleryRanges` is not an allowed class/range probe for this read-only provider: in v12.0.3 it creates a local vehicle to inspect geometry and deletes it afterward (`addons/core/functions/Supports/fn_getArtilleryRanges.sqf`). A class-only preflight may inspect loaded config and faction templates without creating objects, but it must be reported separately from live `assets`.

The examined v12.0.3 support registry/functions do not confirm a ballistic-missile support type. Emit no `BALLISTIC` asset and reject that capability unless a separately reviewed provider/API is found for the actual loaded addon set.

## Snapshot rejection conditions

Reject the whole snapshot or the affected proposal when any of these applies:

- The server is not authoritative, the mission/session epoch differs, the journal is not recovered, or the snapshot exceeds its configured freshness window.
- A target is not from a server-accessible AI group's current knowledge, is stale/ambiguous, has unknown hostile side, uncertain position frame, uncalibrated confidence, or unknown safety risks.
- A resource row has no valid defence pool, a support call is in progress, or its timestamp is stale. The dry-run `reserved=0` placeholder must never be interpreted as an execution reservation.
- An asset is a template-only candidate, belongs to native support lifecycle, is not local to the designated executor, has unknown owner/ammo/readiness/range, or cannot be uniquely identified.
- A weapon family is unsupported by the current loaded A3U integration. In particular, ballistic missile capability is not confirmed by the inspected v12.0.3 source.

## Evidence limits and integration gates

The inspected checkout demonstrates relevant source variables and code paths, but does not prove the installed Workshop PBO version, enabled mod classes, multiplayer group locality, target-position frame, any calibrated confidence mapping, or a real in-mission asset inventory. The partial provider and source tests do not close these gates. Runtime behavior remains unverified; the mission-level check is reserved for the operator.
