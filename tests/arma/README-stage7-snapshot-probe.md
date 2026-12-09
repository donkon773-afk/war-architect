# Stage 7 Antistasi snapshot probe (disposable / manual)

## Purpose and boundary

`stage7-snapshot-probe.sqf` is an unregistered, read-only diagnostic for a separate disposable Antistasi Ultimate session. It samples native AI perception (`nearTargets`, `targets`, and `targetKnowledge`), locality/owner metadata, the shape of vehicle magazine inventory, resource pool values, base marker state, and candidate safety markers. It writes bounded text records to the local RPT only.

This is not a production snapshot provider and its output must not be passed to an LLM, fire planner, mission module, or live campaign. `allUnits` / `allVehicles` and AI perception can be locality-dependent and are not proof of a complete world feed. The `targets` friendly/civilian comparison is diagnostic only. Marker text/name heuristics do not establish no-fire or protected-zone policy. Ammo inventory does not prove an asset is available, supplied, loaded for a particular weapon, or authorized to fire. Resource pools are not ammunition or reservations.

The harness is not referenced by `CfgFunctions`, an addon config, PBO, campaign mission, or startup hook. Do not copy it into a Workshop PBO. It performs no fire, spawn, move/order, remote execution, event registration, or object/mission state write. It does not call A3U support functions. `targetKnowledge` and `targets` are queried only for a local observer group. It uses `serverTime`, `time`, and `diag_tickTime` together to record clock domains; it does not assert they are interchangeable.

## Opt-in and invocation

Use only an isolated, disposable mission with a copied test profile and no valued save. Review the script first. The workspace path is not an Arma mission-relative path: before a future probe, manually copy only `stage7-snapshot-probe.sqf` from this workspace into a new disposable test mission folder, for example `MyDocuments\\Arma 3 - Other Profiles\\<TestProfile>\\missions\\<DisposableMission>.<World>\\tests\\arma\\stage7-snapshot-probe.sqf`. Create that disposable mission/profile separately; do not copy the harness into an existing campaign, valued save, Workshop PBO, or production mission. Keep an archive copy of the disposable mission folder and its test profile/configuration before the run so the exact probe setup can be reviewed or discarded. If no dedicated disposable mission exists, do not run the probe and leave this gate **not run**.

After opening that disposable mission, the operator must explicitly arm the local namespace in the debug console and run the mission-relative script manually on the machine being sampled:

```sqf
missionNamespace setVariable ["WA_A3UE_PROBE_SESSION_LABEL", "disposable-2026-10-28"];
missionNamespace setVariable ["WA_A3UE_PROBE_CONFIRMATION", "READ_ONLY_STAGE7"];
missionNamespace setVariable ["WA_A3UE_PROBE_OPT_IN", true];
execVM "tests\arma\stage7-snapshot-probe.sqf";
```

The first three commands set only diagnostic namespace values. The harness itself does not call `setVariable`. Omit/clear the opt-in after the probe. Missing opt-in or confirmation, non-server/non-registered-HC execution, absent Antistasi state, or uninitialized core arrays cause a logged `[SKIP]` and immediate exit. It is not safe to use a remote-exec shortcut to run this on an HC. If the HC has no direct local debug-console/script execution path in the chosen disposable setup, mark that locality leg **not run**; do not add a runtime hook for this probe.

When finished, save the RPT and the archived disposable mission/profile snapshot to the review location, remove the opt-in values if the session remains open, then close the disposable session and delete its working mission/profile copy only after confirming the archive is readable. Never delete or replace the source campaign or Workshop content as cleanup.

Sampling caps are clamped by the script: 12 groups, 24 contacts per group, 240 units, 120 vehicles, 96 bases, and 48 candidate markers. The target range is clamped to 100–5000 m. A result that hits a cap is incomplete by design.

## RPT tags

Every line starts with `[WA_A3UE_SNAPSHOT_PROBE]`.

- `[BEGIN]`, `[END]`, `[SKIP]`, `[PATCH_CHECK]`: opt-in, caller role, clock samples, terminal status, and whether `A3_Characters_F` is visible through effective `CfgPatches`.
- `[RESOURCES]`, `[BASES]`, `[BASE]`: current defense-pool values, support-call flag, raw base state and template garrison counts. These do not prove reserves, current air assets, or operational readiness.
- `[GROUP]`, `[GROUP_SKIP]`, `[GROUP_SUMMARY]`: group owner, leader owner/locality, and skipped remote groups.
- `[CONTACT_COUNTS]`, `[NEAR_CONTACT]`, `[TARGETS_*]`: native contact shapes, perceived `nearTargets` position, subjective cost, reported `positionAccuracy`, `targetKnowledge` raw value plus its `errorMargin` and `position`, and age/range comparison results. Field 3 is subjective cost, not distance. `currentPositionProbeOnly` is the true object position for disposable diagnostic comparison only; the perceived fields are AI-reported data. Never treat these diagnostic rows as validated targeting input without a separate source and safety review.
- `[UNIT_CENSUS]`, `[UNIT]`, `[VEHICLE_CENSUS]`, `[VEHICLE]`: visible entity counts, `owner`/`local`, positions, and bounded `magazinesAllTurrets` result shape.
- `[ZONE_CANDIDATE]`, `[ZONE_CANDIDATES]`: textual marker candidates only; explicitly not a trusted protected-area feed.

## Review criteria

1. Run the same manual probe on server and, only if safely possible, on a registered HC in the same disposable scenario. Compare `role`, `clientOwner`, group-owner/locality rows, and entity visibility. Missing remote group perception is an expected locality boundary, not a reason to remote-execute the query.
2. Compare `nearTargets` record lengths/fields and `targetKnowledge` shapes for known disposable contacts. Compare the perceived 3D position and both error measures to the controlled fixture, and confirm whether field 0 is ATL/ASL/another representation using known terrain-height fixtures; this harness logs both the perceived candidate and true ATL/ASL position for diagnostics but cannot decide the engine contract itself.
3. Compare `targets` with age limits 15 and 120 seconds and both queried side sets. Presence/absence of friendlies and civilians must be checked against independently visible disposable fixtures. Do not infer global completeness from any one machine's list.
4. Inspect `owner`, `local`, vehicle class, `canFire`, driver group owner, and returned magazine rows. These fields are observational only; no ammo subtraction/reservation occurs.
5. Treat any cap/truncation, absent source fields, inconsistent clocks, unknown coordinate frame, locality gap, or unverified protected-zone semantics as a failed gate for provider use. Keep the runtime provider fail-closed until each gate has separate evidence.

## Static check

From the workspace root, run only:

```powershell
node --test tests/stage7-snapshot-probe-static.test.js
```

This checks the harness source for bounded/manual opt-in and disallowed mutating/dispatch commands. It is not an SQF engine test and does not prove Arma runtime behavior. No Arma run, PBO build, mission modification, or Workshop modification is part of this preparation step.
