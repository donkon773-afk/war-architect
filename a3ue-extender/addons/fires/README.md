# A3UE indirect-fire contract (dry-run only)

This addon is isolated under `addons/fires`. Its typed planner and validator remain dry-run only. A postInit hook now registers a passive mission-level `ArtilleryShellFired` observer on the dedicated server and headless clients. The observer filters to locally owned A3U artillery carrying A3U's source-defined `shellType`, writes at most 128 shot records per machine, and does not issue fire commands, create projectiles, reserve resources, or mutate A3U state. No model request is dispatched.

## Existing War Architect systems inventoried

### Artillery

- `tools/becti-assets/artillery.sqf` is the BECTI server director. It chooses contacts from BECTI side intel, checks local control/ownership, player control, stationary state, actual loaded rounds, range/ETA, friendlies, cooldowns and mission budgets, then can call `doArtilleryFire`. It is mission- and BECTI-specific and is not copied here.
- `tools/becti-assets/artillery-gate.sqf` is a pure Boolean gate covering owner permission, salvo/stock, intel age, range, value, safety margin, per-piece interval, mission budget and per-target interval.
- `tools/becti-assets/artillery-safety.sqf` predicts closest friendly clearance from position and speed over shell flight plus salvo exposure.
- `tools/becti-assets/artillery-owner.sqf` fails closed when VCOM ownership is unsettled; `artillery-shot.sqf` classifies WA, strategic-profile and foreign shots. These are useful policy references, not Antistasi hooks.
- `tools/campaign-assets/fn_campaignArtillery.sqf` and `addons/NeroAI3/functions/tactical/fn_requestFireSupport.sqf` show additional server-side support controls, including fresh-target checks, danger-close, grid cooldown, real ammunition and ROE boundaries. They belong to different mission/runtime contracts.

### Cruise and ballistic missiles

- `control-center/data/realistic-missiles.json` is the profile source; `tools/build-missile-profiles-addon.js` emits profile config and ammo-class adjustments from the selected mod inventory.
- `addons/NeroMissileProfiles/functions/fn_fired.sqf`, `fn_guidance.sqf`, `fn_curve.sqf`, and `fn_kinzhal.sqf` handle profile dispatch and guidance. `nativeBallistic`/native artillery controllers and submunitions are intended to remain native. The Kinzhal trajectory is explicitly a short-map surrogate, not validated telemetry.
- `tools/campaign-assets/fn_campaignMissileGate.sqf` checks the launch envelope. `fn_campaignMissileEngage.sqf` performs owner-local target checks and launch effects. Those functions depend on NeroOP campaign services and cannot be called by this A3U scaffold.
- `tools/becti-assets/audit-missiles.sqf` is an engine audit harness that creates test targets and physically launches rounds. It was inspected only; it was not run for this task.

### Radar and air defense

- `tools/build-air-defense-addon.js` emits mod-derived radar/SAM candidate data and sensor ranges. These are config estimates, not measured effective detection envelopes.
- `tools/becti-assets/audit-air-defense.sqf` and `audit-integration.sqf` cover BECTI integration. No such audit was run.
- In the supplied Antistasi Ultimate v12.0.3 checkout, faction templates contain `vehicleRadar` and `vehicleSam`. `A3A_fnc_updateRebelStatics` handles UAV-like radar/SAM statics, while A3U `SUP_SAM` and cruise-missile support routines own their own support lifecycle. Do not override these loops or infer that a radar contact API exists.

## Antistasi Ultimate v12.0.3 source evidence

The read-only checkout is `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.0.3`.

`schema/source-capability-contract.v1.json` is the machine-readable Stage 8 boundary record. It distinguishes source-observed, mission-owned active APIs (artillery, cruise missile, aircraft, radar/SAM) from runtime-verified extender capabilities. Every family remains non-executable in War Architect. In particular, A3U's native cruise-missile support exists, but no generic extender callback or installed ammo-class compatibility is established; ballistic support remains unconfirmed in the audited A3U source.

- `A3A/addons/patcom/functions/Artillery/fn_artilleryFireMission.sqf` selects a PATCOM battery, checks danger-close and range, then schedules rounds. Its behavior and current game settings must be preserved if integration is later approved.
- `A3A/addons/core/functions/Supports/fn_requestArtillery.sqf` selects an available support type for Occupants/Invaders and calls the support factory. `Supports/fn_SUP_artillery.sqf` owns a native artillery asset, battery, ammunition, base, resource cost, and routine lifecycle. The `SUP_*` support pipeline is not an extender-safe public callback contract by itself.
- `A3A/addons/core/functions/Supports/fn_SUP_cruiseMissile.sqf` and `fn_SUP_cruiseMissileRoutine.sqf` establish an A3U cruise-missile support implementation. They create a laser target, direct a launcher, and consume/replace magazines. Do not call or copy that sequence from this dry-run module.
- `A3A/addons/core/functions/Supports/fn_SUP_SAM.sqf` and `fn_SUP_SAMRoutine.sqf` implement the native SAM support lifecycle. `A3A/addons/core/functions/AI/fn_artySupport.sqf` and `A3A/addons/patcom/functions/Artillery/fn_artilleryDangerClose.sqf` show additional policy paths.
- There is no confirmed generic A3U extender callback here for an arbitrary fire task covering all three weapon families. The module deliberately does not call `A3A_fnc_requestArtillery`, `A3A_fnc_createSupport`, PATCOM, cruise-missile, SAM, or CBA event functions.

## Typed task contract

`schema/fire-task.schema.json` defines schema v1. The SQF interface accepts the same data in a `HashMap` (`side` values are actual SQF `SIDE` values, not the JSON labels):

`schemaVersion`, `requestId`, `sessionId`, `missionEpoch`, `issuerSide`, `targetId`, `weaponFamily`, `ammoClass`, `shots`, `effectRadiusM`, `issuedAt`, `expiresAt`, `authority`, `roe`. The task deliberately contains no authoritative target side or coordinates and no caller-supplied target confidence/hostility claims.

Authority and ROE rules:

- `AUTONOMY` requires a fresh, known, hostile target, minimum confidence, and `KNOWN_HOSTILE` ROE.
- `PLAYER_ORDER` can designate an area without a spawned target only when the trusted policy explicitly enables `allowPlayerDesignatedArea` and the task uses `DESIGNATED_AREA`.
- Shooter and target sides must be combatant sides and must differ. The validator resolves `targetId` to exactly one record in trusted `snapshot.targetRecords`; side, ASL position, known/hostile flags, confidence and observation timestamp are read only from that record. Missing or duplicate IDs fail closed. Civilian-side fire tasks are rejected.

`functions/fn_validateFireTask.sqf` returns `[valid, reasonCode, auditRecord]`.
`functions/fn_planFireTask.sqf` returns `[wouldAccept, reasonCode, auditRecord, plan]`. A valid candidate is marked `mode=DRY_RUN`, `wouldFire=true`, `dispatchAuthorized=false`, `action=WOULD_FIRE`, and has `effects=[]`; there is no executor in this addon. `wouldFire` means only that a hypothetical task passes this pure planner; it grants no dispatch authority.

The planner expects an explicit read-only snapshot containing:

- `now`, `sessionId`, `missionEpoch`, `authoritativeServer`, `executorOwnerId`, `journalRecovered`, `seenRequestIds`, and `limits`;
- `targetRecords`: trusted unique records with `recordId`, `side`, `positionASL`, `known`, `hostile`, `confidence`, `observedAt`, and `kind` (`CONTACT` or `DESIGNATED_AREA`);
- `assets`: typed rows with `assetId`, `side`, `weaponFamily`, `positionASL`, `minimumRangeM`, `maximumRangeM`, `enabled`, `local`, `ownerId`, `playerControlled`, `busy`, `measuredAt`, `reloadingUntil`, `readyAt`, and `ammoByClass`. `limits.assetSnapshotMaxAgeSeconds` is mandatory; missing, malformed, future-dated, or stale launcher evidence is unavailable;
- `factionResources`: exactly one row per firing side with `side`, current `available`, already `reserved`, and `measuredAt`;
- `friendlySides`: server-verified allied sides (including the issuer); `friendlies`: typed side, position, speed, alive/player flags and sample time; missing/stale evidence fails closed;
- `noFireZones` and `recentFireLog` rows for protected areas and rate limits. No-fire-zone data is rejected unless the snapshot explicitly marks it complete, timestamps it within `noFireZoneSnapshotMaxAgeSeconds`, and supplies valid side/center/radius values for each row.

Required limits include allowed ammunition by weapon family, salvo/radius/range bounds, time/freshness bounds (including `assetSnapshotMaxAgeSeconds`), ROE flags, safety radii/exposure, side rate limit and side shot budget, target salvo budget and target window. Resource planning additionally requires `resourceSnapshotMaxAgeSeconds` and `resourceCostPerShotByFamily`; no-fire validation requires `noFireZoneSnapshotMaxAgeSeconds`. The dry-run compares the configured cost for the requested shot count against `available - reserved`, failing closed on absent, ambiguous, malformed or stale faction-resource data. Candidate assets are ranked deterministically; insufficient ammo, range, locality, ownership, player control, stale launcher state, reload/cooldown, faction resources and safety failures are returned as reason codes in `auditRecord.details`.

## Guarantees and limits

- The passive `ArtilleryShellFired` observer is registered by the postInit hook on server and HC. It only records qualifying local A3U shell events. No call to A3U is made by the planner, and no task can cause a projectile to spawn from this addon.
- Anti-replay across a process restart requires a durable journal provider. This contract requires `journalRecovered=true`, a matching `missionEpoch`, and `seenRequestIds`, but does not implement persistence. A missionNamespace-only cache is not restart-safe.
- Locality, ammo, ROE, target intel and friendlies are snapshot fields. Their freshness and trusted collection are not proven until a future host adapter is designed and tested.
- The faction-resource check is only a snapshot comparison. A dry-run decision is not an atomic reservation and concurrent tasks can race on the same balance. Reservation is an explicitly open integration gate: live execution needs a single authoritative owner, atomic durable/idempotent resource reservation and request journal, rollback/release semantics, revalidation immediately before dispatch, and confirmation from the real A3U support subsystem. This module reports `reservationMade=false` and changes no resource state.
- Cruise and ballistic candidates can only be evaluated when their server-supplied snapshot includes a fresh, family-matched launcher row and loaded test/profile ammunition. This proves the generic dry-run contract only; it does not prove a loaded A3U ballistic support type, native cruise callback, aircraft release geometry, or any live weapon launch.
- Radar/SAM coverage is not inferred from advertised sensor range. Target intel must carry observation source/time and remain subject to the same stale-contact checks.

## Integration gates

1. The installed Workshop item `3020755032` was fingerprinted and compared with the v12.0.3 source checkout; see `docs/INSTALLED-WORKSHOP-FINGERPRINT-2026-10-28.md`. This establishes source/package comparison, not runtime compatibility by itself.
2. The four extender addon directories are built as a separate candidate; `addons/maps` remains authoring tooling and is not a PBO.
3. Determine whether A3U already owns each request through PATCOM/support routines; avoid double dispatch and resource/ammunition duplication.
4. Define and validate a version-specific adapter with documented hook, locality, ownership, save/restart and resource contracts. No such adapter is implemented here. The adapter must solve the faction-resource reservation race atomically; the planner budget check alone is not sufficient for execution.
5. Focused SQF-VM/contract and candidate-build checks have been run, and candidate R9 completed isolated Arma startup. Authenticated campaign behavior, actual fire-task execution, resource reservation, and projectile behavior remain unverified and unimplemented.
