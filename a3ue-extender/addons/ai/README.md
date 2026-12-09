# A3UE AI protocol module — guarded native counterattack adapter

This isolated addon folder defines a typed intent validator and a guarded server-side adapter for one strategic action: request a new A3U-native counterattack against a player-controlled location. It does not connect to a model or move, retask, or take ownership of existing groups. The counterattack adapter is disabled by default; it only hands a validated request to A3U's native attack lifecycle. Workshop ID 3020755032 is not modified.

## Checkout basis and API boundary

The inspected source is `AW_A3AU_v12.0.3` (Antistasi Ultimate 12.0.3). Its `A3A/addons/core/Includes/cba_events.hpp` exposes only server init-done and game-saved events in that CBA event set. The extensible event registry is under `A3A/addons/events/Events.hpp`, with listeners registered through `A3A_Events_fnc_addEventListener`. Relevant observations include `markerChange` (`[marker, winningSide]`), `locationSpawned` (`[marker, locationType, isSpawning]`), `RebelControlCreated` (`[marker, controlType]`), and `AIInit` / `AIVehInit` initialization events.

These events support lifecycle and state observation. They do not establish a stable command API for assigning attack/defence targets, changing garrison composition/ownership, controlling enemy strategy, or detecting every human/native command-owner transition. This module therefore accepts a caller-supplied trusted context and fails closed when freshness or ownership cannot be established. The caller must derive `humanOverride`, `commandOwner`, `commandEpoch`, `stateRevision`, `knownMarkers`, and current time from verified server-side state.

The source checkout reports Antistasi version 12.0 and required Arma version 2.20. The config declares those minimum dependencies; no compatibility is claimed for later A3U event APIs. A deployed Workshop build still needs its actual loaded version verified.

## Typed wire envelope

The model output must be decoded by a transport layer into this positional SQF value. It is data, never code:

```sqf
["A3UE_AI_INTENT", 1, requestId, missionEpoch, commandEpoch, side, tier,
 stateRevision, snapshotServerTime, expiresAtServerTime, actions, summary]
```

Each action is:

```sqf
[actionEnum, targetId, priority, ttlSeconds]
```

Allowed strategic proposals: PRIORITIZE_MARKER, AVOID_MARKER, CRUISE_MISSILE_REQUEST, AIR_SORTIE_REQUEST, BALLISTIC_MISSILE_REQUEST, COUNTERATTACK_REQUEST.

Allowed tactical proposals: PRIORITIZE_MARKER, AVOID_MARKER, PROPOSE_REINFORCEMENT, PROPOSE_HOLD, ARTILLERY_REQUEST, CRUISE_MISSILE_REQUEST, SAM_INTERCEPT_REQUEST.

Allowed reactive proposals: PROPOSE_REINFORCEMENT, PROPOSE_HOLD, ARTILLERY_REQUEST, SAM_INTERCEPT_REQUEST.

The trusted tactical context uses `knownTargets` rows shaped as `["WA_A3UE_CONTACT_V3", targetId, targetSide, perceivedClass, reportedPosition3D, positionErrorMeters, positionFrame, observationAgeSecondsAtSnapshot, friendlyRisk, civilianRisk, protectedArea]`. V3 retains the perceived Position3D, the engine-reported error radius in meters, and `positionFrame="UNKNOWN"` without converting coordinates or deriving probability/confidence. Contact age is an age, never a fabricated observation timestamp; validation adds server time elapsed since the snapshot. Fire proposals remain rejected by the dry-run adapter while the frame is UNKNOWN or trusted fire-safety/no-fire evidence is absent. `fireAvailability` rows retain the shape `[capability, assetAvailable, ammoAvailable, resourceAvailable]`. Capability is ARTILLERY, CRUISE_MISSILE, or BALLISTIC_MISSILE. The dispatch adapter additionally requires `controlledFaction` to be the trusted `OCCUPANTS` or `INVADERS` role so custom A3U faction-side mappings cannot be guessed from EAST/WEST alone.

Non-fire targets must be exact marker IDs in knownMarkers. Fire targets must exactly match knownTargets, belong to a known hostile Arma side different from the issuing side, and have an observation no older than 15 seconds at snapshot time. Friendly-risk, civilian-risk, and protected-area flags must all be false. The matching fire capability must exist in fireAvailability with asset, ammunition, and resource flags all explicitly true. Missing, stale, malformed, or unsafe evidence rejects the proposal. Positions, object handles, group names, function names, and SQF are not accepted by this schema.

The validator checks side, epoch, command epoch, state revision, snapshot age, request expiry, tier-specific action allowlists, TTL, numeric bounds, duplicate IDs, human override, and native AI execution ownership. Fire proposals remain advisory dry-run records; validation does not authorize or execute a shot.

## Runtime contract

1. `aiRuntimeInit` is called by server-side `postInit`. It creates a numeric per-runtime epoch and separate session ID, and leaves execution disabled by a hard dry-run flag.
2. `A3UE_fnc_aiBuildStrategicSnapshot` can collect a strategic snapshot containing only current `teamPlayer`-held A3U support locations. It does not enumerate hidden garrisons, unit positions or radar tracks. The server registers `A3UE_AI_modelProposalsEnabled` as a global CBA Addon Option, defaulting off. `A3UE_fnc_aiQueueBridgeRequest` validates primitive wire fields, target-ID closure, byte limit, server-side context metadata and per-side/tier pending limit; it writes only to `WA_A3UE_out` and stores the matching context after successful INIDBI2 write.
3. `aiPollBridgeResponses` consumes only `WA_A3UE_in`, deletes the exact response key and expires the matching request in `WA_A3UE_out`. `A3UE_fnc_aiAcceptBridgeResponse` checks every response field against the exact server-held pending request, maps only fixed bridge action names into validator tuples, and passes the result to `A3UE_fnc_aiAcceptIntent`. In dry-run mode, accepted proposals and their trusted context are retained in a server-only, expiry-bounded ledger capped at 128 rows. `A3UE_fnc_aiGetAcceptedIntent` returns a detached copy for local server code; it never dispatches model output. Invalid, expired, corrupt, duplicate, or over-capacity entries fail closed.
4. `A3UE_fnc_aiDispatchCounterAttack` accepts only a single `COUNTERATTACK_REQUEST` retained in the accepted-intent ledger, with exact trusted-context and bridge-capability binding. `fn_aiAcceptBridgeResponse.sqf` is the production caller when the separate CBA option `A3UE_AI_counterAttackDispatchEnabled` is enabled. Both CBA model proposals and native counterattack execution default off. Proposal validation remains in dry-run mode; the one counterattack adapter is the only action allowed to execute. The Node bridge creates a 32-byte cryptographic bearer capability only for a sole strategic counterattack response; it is not model-controlled, is held in the exact pending request context, and is excluded from logs.
5. The adapter resolves the A3U faction from the validated side, checks the faction is active, requires an exact snapshot marker that is a registered A3U support location currently held by `teamPlayer`, derives the A3U defense budget and radio reveal, applies native spend limits and cooldown/concurrency gates, and reserves campaign rows before calling `A3A_fnc_scheduler` with the extender runner function name. The runner accepts only server-initiated remote calls, validates a bounded payload and deadline, deduplicates locally, then spawns `A3A_fnc_singleAttack`. The server accepts only an exact pending request/token/payload ACK. It records `HANDLER_SPAWNED` separately from `NATIVE_RETURNED`; neither status means the attack completed. Authenticated pre-spawn refusals roll back only rows tagged with that request ID. Scheduler return values are not treated as delivery evidence, so every ambiguous handoff remains pending.
6. Native Antistasi AI keeps execution ownership for existing units; the adapter asks A3U's native routine to create a new attack. A3U scheduler and upstream `CfgRemoteExec` use a broad `Functions mode=2` remote surface in the pinned checkout; this addon adds function-level checks but does not narrow A3U's upstream global policy. The server reconciler marks overdue requests without releasing their reservations; exact token-bound late ACKs can update unresolved rows, while unknown outcomes stay reserved. HC ACKs with `remoteExecutedOwner=0` are recorded as unattributable, never as a verified HC identity; the bearer token and exact server-pending payload authorize the state transition. Remote execution semantics, scheduler behavior, resource accounting, cancellation, save/load, and native routine behavior still require a disposable-campaign Arma test.
7. Any human override, owner change, stale epoch/revision, timeout, invalid payload, unavailable resources/ammunition, or missing trusted context rejects the proposal. Native AI continues without waiting for or depending on the model.
8. `fireAvailability` is trusted input for dry-run validation only; it does not reserve an asset, ammunition, or campaign resources. A future fires dispatcher must independently recheck these immediately before action and enforce weapon ownership, resource consumption, friendly-fire, civilian, and protected-area policies against live state.
9. Do not enable dispatch in a live campaign until the selected Antistasi version's server-authoritative lifecycle and acceptance criteria for ownership, target freshness, cancellation, resource ledger, cooldown, and mission save/load pass the isolated engine test.

## Default freshness limits

The validator allows snapshot age of at most 15 seconds for tactical proposals and 180 seconds for strategic proposals. Fire target observations must be at most 15 seconds old at snapshot time. Proposal lifetimes are capped at 60 and 300 seconds respectively, and each action TTL cannot exceed the remaining request lifetime. These are conservative defaults, not measured latency or validated game-balance values.

## Fires-module handoff

The fires module can consume the validated dry-run envelope without changing this AI module. Fire action rows use the exact target ID from knownTargets; each V2 target record carries side, bounded observation age, and three fail-closed safety flags. The integration planner cross-checks that age against its timestamped target record at the AI snapshot time, allowing at most one second for whole-second snapshot rounding. fireAvailability carries separate capability, asset, ammo, and resource booleans. This AI module never calls a fires function. A future fires consumer must treat proposals as requests, revalidate live state, and retain native mission and weapon ownership.

Principal risks are stale target data, depleted or concurrently claimed assets, ammunition and campaign-resource races, friendly-fire, civilians inside blast or impact areas, and protected locations. Unknown risk is rejected by this contract. Positive dry-run validation never substitutes for final weapon-side checks.

## Integration limitation

The module is registered in the separate extender build and has a server-side strategic snapshot producer limited to player-held A3U support locations. A bounded server/HC tactical contact producer builds proposal snapshots when enabled. Accepted, validated proposals retain their trusted context in a bounded server-side ledger. A sole counterattack proposal can enter the native A3U scheduler through the explicitly disabled-by-default CBA execution option. Other proposal types remain advisory. The Node bridge has a disabled-by-default CLI/config loader and per-tier model routing. No external runtime config has been provisioned and no model-backed request/response has been exercised. Reactive contact collection, mission acceptance, ownership, scheduler timing, and gameplay behavior still require Arma verification.

The Node bridge protocol, runtime, and isolated tests exist in `bridge/a3ue-protocol.js`, `bridge/a3ue-server.js`, `bridge/a3ue-config.js`, `bridge/start-a3ue.js`, `tests/a3ue-bridge.test.js`, and `tests/a3ue-bridge-config.test.js`. The CLI is started with `npm run start:a3ue-bridge` and remains disabled unless `WA_A3UE_CONFIG` points to an external config with `enabled: true`. The server-owned CBA settings `A3UE_AI_modelProposalsEnabled` and `A3UE_AI_counterAttackDispatchEnabled` both default off; the second exposes only the counterattack adapter. INIDBI2 must also be present. SQF-VM tests cover bounded ledgers, token-bound ACKs, and pre-spawn rollback, but do not establish Arma remote-execution, A3U scheduler, or gameplay semantics. The source-only tests use temporary fixture files and have not created A3UE INIDBI2 databases.
