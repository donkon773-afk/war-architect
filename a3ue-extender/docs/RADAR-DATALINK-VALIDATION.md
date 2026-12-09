# A3U radar to SAM Data Link validation

**Status:** source-supported test design; no live campaign sample or interception has been observed.
**Target:** Antistasi Ultimate 12.0.3, Workshop item `3020755032`.
**Candidate:** R13, loaded in isolated Arma session `55d8c68e3ded48cdb2e31f7c55540a90` on loopback port `23711`.

## Source boundary

- A3U `addons/core/functions/CREATE/fn_createAIMilbase.sqf` creates radar and SAM objects from the faction template, enables radar reporting on the configured radar, and assigns both objects the same `A3A_samMarker`. This is a mission-side association; it does not make the engine Data Link channel addressable to that pair.
- A3U `addons/core/functions/CREATE/fn_AIVEHinit.sqf` sets remote target reporting and reception on locally initialized AI vehicles. In `fn_createAIMilbase.sqf`, the radar path enables `setVehicleRadar 1` and `setVehicleReportRemoteTargets true`.
- Arma's `getSensorTargets` is local to the sampled vehicle. It reports the target, contact type, relationship, and sensor names. A `datalink` sensor entry on the SAM is evidence that the SAM received a shared contact, but does not identify which radar supplied it.
- `setVehicleReportRemoteTargets`, `setVehicleReceiveRemoteTargets`, and `reportRemoteTarget` communicate through the side's Data Link. These interfaces do not target one selected radar/SAM pair.
- A3U's `fn_SUP_SAMRoutine.sqf` explicitly confirms and fires at a supplied target for a support sortie. That routine is not evidence that defensive base SAMs naturally engage remote radar tracks. Reusing it for base defense would add a new command/ownership path and needs separate design and acceptance.

## What R13 currently does

`addons/air/functions/fn_reconcileRadarPairs.sqf` finds candidate radar/SAM pairs by A3U template class, locality, and active base/airport lifecycle. `fn_sampleRadarPairSensors.sqf` reads each locally owned object's `getSensorTargets`; `fn_summarizeSensorContactRows.sqf` records bounded radar and SAM contact summaries. The label `radar` identifies the sampled object, not the source of any Data Link track.

The sensor summaries are diagnostic only. R13 has not produced a live sensor sample, a transferred track, or a SAM intercept. The dry-run range values in `addons/air/profiles/radar-network.json` are reference values from an earlier NeroAirDefense profile, not measured Arma ranges. The thresholds in `fn_validateLinkedRadarDryRun.sqf` are contract inputs, not engine evidence.

## Isolated campaign test

Run this only after a human enters the disposable campaign and an A3U-created radar/SAM pair exists. Preserve the current no-mutation observer and keep model dispatch disabled during this probe.

1. Record the exact radar and SAM class, owner, `A3A_samMarker`, faction template, configured sensor components, remote-target reporting/reception flags, radar enabled state, and ammunition before the test.
2. Use a controlled hostile air target at measured distances. Confirm that the radar's local sample contains the target and record its sensor type and relationship.
3. Confirm whether the SAM's local sample contains the same target `netId` and whether its sensor list contains `datalink`. Ensure no player, AWACS, other radar, or other Data Link source can explain the result.
4. Compare with the same setup after disabling only the source radar's reporting. Keep the scenario isolated because Data Link reports are side-wide.
5. Separately record radar detection distance, SAM receipt distance, native SAM target acquisition, missile launch, ammunition delta, impact, and outcome. Do not treat receipt of a contact as proof of an engagement or a successful intercept.
6. Repeat for each supported radar/SAM class and faction template. Include sensor disabled, destroyed source, locality migration, stale contact, and no-ammunition cases.

## Acceptance and implementation gate

The passive Data Link path is accepted only when fresh server/HC RPTs show the same target identity in the radar and SAM samples and the controlled-off comparison removes the SAM's Data Link contact. A range-extension claim additionally requires an observed native SAM acquisition and successful intercept beyond the same SAM's standalone detection/intercept distance. Track receipt, SAM engagement, and actual range extension are separate results.

If the SAM receives the Data Link contact but does not naturally acquire it, first inspect that exact vehicle's Data Link sensor/weapon configuration and local A3U AI ownership. Do not add `reportRemoteTarget`, `confirmSensorTarget`, or `fireAtTarget` relay code to defensive SAMs until the campaign test identifies a supported command boundary and the lifecycle, safety, locality, and ammunition contracts are defined.
