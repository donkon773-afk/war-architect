# A3UE AI to fires adapter — dry-run only

This isolated addon bridges a validated typed AI fire proposal to `WA_A3UE_Fires_fnc_planFireTask`. It does not execute or dispatch a fire task. It does not call Antistasi APIs, subscribe to events, use `remoteExec`, create projectiles, spawn assets, reserve ammunition/resources, or mutate mission state.

## Entry point

`WA_A3UE_Integration_fnc_planIntentFireDryRun` accepts:

```sqf
[intentEnvelope, trustedAIContext, trustedFireSnapshot, trustedWeaponPolicy]
```

The AI validator runs first. Only its sanitized fire-action rows are considered. Each action is mapped by fixed code to `ARTILLERY`, `CRUISE`, or `BALLISTIC`. The adapter sends the fires planner only the validator's schema v1 task fields: `schemaVersion`, `requestId`, `sessionId`, `missionEpoch`, `issuerSide`, `targetId`, `weaponFamily`, `ammoClass`, `shots`, `effectRadiusM`, `issuedAt`, `expiresAt`, `authority`, and `roe`. In particular, target side, target coordinates, known/hostile claims, confidence, and intel age are not placed in the task. The fires validator resolves `targetId` to exactly one trusted server `fireSnapshot.targetRecords` entry and derives those fields there. Before calling the planner, the adapter cross-checks that trusted record against the AI context's exact target ID, side, timestamp and safety booleans.

The server-owned weapon policy is a hashmap keyed by family. Each value contains exactly `ammoClass`, `shots`, `effectRadiusM`, `authority`, and `roe`; for model proposals this adapter permits only `authority == "AUTONOMY"` and `roe == "KNOWN_HOSTILE"`. Unknown keys or invalid values fail closed. The model cannot supply or override class names, coordinates, ammunition, salvo size, impact radius, or authority. Keep this policy in trusted addon/server configuration, never in model output or client requests.

The fire snapshot is passed to the fires planner as trusted input and must satisfy its existing contract, including authoritative-server and journal flags, matching mission/session epoch, fresh target records, assets/ammo, friendly positions/sides, no-fire zones, rate limits and safety policy. An additional trusted `aiSnapshotMaxAgeSeconds` value bounds snapshot skew relative to the validated AI snapshot. Request IDs are capped at 78 characters before appending the `-<action-index>` suffix so the resulting planner request ID stays within the fires validator's 80-character limit; IDs containing spaces are rejected.

`WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun` is the server-local entry point for an accepted model proposal. It accepts `[requestId, trustedFireSnapshot, trustedWeaponPolicy]`, retrieves the already validated intent and its original AI context from `A3UE_fnc_aiGetAcceptedIntent`, then calls the direct planner above. Callers cannot replace the intent or context. It rejects remote execution, missing/expired ledger entries, mismatched row IDs, malformed envelopes, and absent dependencies. It remains a planner-only path: no A3U action is dispatched.

## Result and execution boundary

Returns `[allAccepted, reasonCode, rows]`. Each row contains the original enum and target ID, planner acceptance/reason, audit record and dry-run plan. A planner result is accepted by the adapter only when its plan reports `mode == "DRY_RUN"` and an empty `effects` array. `wouldFire` is planning evidence only; nothing in this adapter acts on it. Native Antistasi AI remains the only execution owner.

## Unresolved integration prerequisites

- The AI, air, fires and integration folders are registered in the separate HEMTT build. Confirm the actual loaded PBO identity and required-addon resolution in the Arma engine; source registration and successful rapification are not runtime proof.
- No trusted server snapshot provider is implemented here. Its authority, locality, timestamps, target record identity, fire availability and policy provenance must be established by a future server adapter.
- Fires planner contract is currently offline/dry-run. Live execution requires a separately reviewed, version-specific A3U command API, explicit native-AI ownership arbitration, atomic resource reservation, revalidation at dispatch, cancellation, persistence/replay protection and human override.
- The ledger-backed adapter has SQF-VM checks for stored-row provenance, exact request binding, planner delegation and fail-closed missing IDs. The current R16 candidate includes it and passes HEMTT/package checks; isolated Arma load and campaign runtime are still pending.

## Safety and failure modes

Stale/forged target snapshots, duplicates, mistaken side classification, class misconfiguration, depleted or concurrently claimed stocks, and mismatched AI/fires epochs must produce rejection. Before any later executor exists, the game-side owner must independently protect friendlies, players, civilians, protected areas and resource/ammunition budgets. Planner acceptance is neither a reservation nor a firing authorization.
