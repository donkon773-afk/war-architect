# War Architect A3UE extender integration

**Target:** Antistasi Ultimate Workshop item `3020755032`  
**Current source status (2026-10-30):** The startup diagnostic now reports the registered model-proposal and native-counterattack settings, while the fire planner remains `DRY_RUN_ONLY`. Use only the candidate path and hashes recorded in `integration-manifest.json` with its matching candidate preflight report; older builds may be stale after source changes. A verified candidate remains separate from Workshop and from the normal Arma mod directory until the operator installs it. Runtime and gameplay acceptance are separate gates. Prior R33/R34 captures are historical startup evidence only.

**Defaults versus opt-in capability:** with default settings, AI proposals and native counterattack dispatch are both OFF. The only AI action the code can execute is one validated strategic counterattack handed to the A3U-native scheduler, and only after the operator enables that separate setting (see below). Artillery, aircraft, radar/air-defence and missile features remain passive observation or fail-closed dry-run planning with no execution path; the radar observer reports only bounded native datalink overlap (no source attribution and no range extension).

The detailed Russian development timeline, architecture, fixes, package evidence and remaining mission gates is in [полный журнал разработки](docs/РАЗРАБОТКА_ANTISTASI_ПОЛНЫЙ_ЖУРНАЛ_RU.md). Treat the R17–R34 records further below and in the roadmap as dated historical captures, not proof for the current candidate.

## Verified inputs and compatibility limits

- Installed Workshop metadata identifies item `3020755032`. All 14 PBOs were hashed and unpacked for comparison against clean AU v12.0.3 source. 3,335 of 3,336 comparable source paths outside each module root `config.cpp` match; all 14 root configs match after normalizing the packaging include. The sole nested config difference is also that packaging include. The only differences are the packaging include in `config_fixes/3CBF/config.cpp` and a source-only `.psd` absent from the Workshop package. See [installed fingerprint](docs/INSTALLED-WORKSHOP-FINGERPRINT-2026-10-28.md).
- Arma client and dedicated server executable versions and hashes are recorded in the fingerprint report. A separate R9 Antistasi Altis startup smoke test is recorded in the roadmap and manifest; it did not pass the authenticated campaign gate.
- The source checkout is Antistasi Ultimate v12.0.3 at commit `ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90`.

## Modules

| Module | Purpose | Current behavior |
|---|---|---|
| `addons/ai` | Typed AI intent envelope | Validation and dry-run audit by default; one validated strategic counterattack can be handed to the A3U-native scheduler only when its separate setting is enabled (default OFF) |
| `addons/fires` | Typed artillery and missile task plans | Planning/validation only; no dispatch or firing |
| `addons/air` | Aircraft, radar and missile profile contracts | Passive radar/SAM lifecycle and bounded datalink-overlap observation plus dry-run validators; no source-attributed track relay or range change |
| `addons/integration` | AI-to-fire planning bridge | Returns dry-run plans only |
| `addons/maps` | Map schema and Node.js exporter | Authoring tooling; not included as an Arma addon PBO |

The radar relation, target snapshot freshness, locality, friendly/civilian safety coverage, real aircraft inventory, and weapon readiness still need engine-level evidence. Missing safety data must reject an action.

## Settings: configured default versus manual opt-in

Both settings are server-side CBA Addon Options under War Architect / Antistasi Ultimate. If CBA settings are unavailable, both are forced OFF.

| Setting | Default | What the code does when the operator enables it |
|---|---|---|
| `A3UE_AI_modelProposalsEnabled` | OFF | Collects bounded strategic/tactical snapshots, writes requests to the dedicated `WA_A3UE_out` INIDBI2 transport, and validates responses into the accepted-intent ledger. On its own it executes nothing. |
| `A3UE_AI_counterAttackDispatchEnabled` | OFF | A validated, request-bound response whose sole action is a strategic counterattack can enter the A3U-native scheduler through `A3UE_fnc_aiRunCounterAttack`, with A3U resource/radio-key accounting, capability-bound ACKs and rollback of authenticated pre-spawn refusals. Requests exist only while proposals are ON, and a response must come from the external model bridge, so this path needs both settings plus the bridge. |
| (none) | — | Fire planner, artillery, aircraft, radar/air-defence and missile code has no execution switch: observers stay passive and planners return dry-run results only. |

The startup RPT line reports the values read from these settings after registration: `[A3UE AI] runtime initialized ... modelProposals=ON|OFF nativeCounterattackDispatch=ON|OFF firePlannerMode=DRY_RUN_ONLY`. The transport poller line reports `fire planner=DRY_RUN_ONLY; native counterattack dispatch=ON|OFF (separate opt-in)`. RPTs from earlier candidates contain `mode=DRY_RUN_ONLY counterAttackDispatch=OFF` and `hard execution gate=DRY_RUN_ONLY`; that dispatch value was a fixed string, not a reading of the setting. For those captures, use the separate `CBA native counterattack setting registered; enabled=...` line where it is present.

Source-level SQF-VM and Node tests cover the counterattack protocol and state handling. No Arma session has exercised an enabled counterattack dispatch, so its live behavior is unaccepted.

## Build a separate candidate

The project pins HEMTT 1.23.1 in `.hemtt/project.toml`. Use the staging wrapper because `addons/maps` is authoring tooling, not an Arma addon directory. Supply a trusted local HEMTT executable path and a new output directory:

```powershell
$hemtt = 'C:\path\to\hemtt.exe'
$out = Join-Path (Get-Location) 'dist\a3ue-extender-candidate-YYYY-MM-DD'
& .\tools\build-a3ue-extender.ps1 -Mode Check -HemttExe $hemtt
& .\tools\build-a3ue-extender.ps1 -Mode Build -HemttExe $hemtt -OutputDirectory $out
```

The wrapper stages only the four Arma addons in a unique temporary project, runs HEMTT check/build, refuses to overwrite an existing candidate directory, and removes only its validated temporary staging directory. It never copies files to Steam Workshop or an Arma mod folder.

Build outputs are immutable, versioned candidates. The current candidate path, four PBO hashes, source-input digest manifest, HEMTT version and verifier report are recorded in `integration-manifest.json` and the Russian development journal. Historical candidates remain in `dist/` for audit; they must not be selected as current when their source-input manifest is stale.

## Test status

The current full-repository `npm test` result is recorded in the Russian development journal. It includes the A3UE and Antistasi source gates plus unrelated Warlords/legacy tests; two Warlords-native comparisons are skipped when their upstream research files are absent. Focused A3UE/Antistasi results are listed separately from Arma mission acceptance.

- R28 counterattack handoff: **30/30 focused tests passed**, including SQF-VM tests for capability-bound ACK/refusal, refusal rollback, dispatch-history trimming across 600 terminal requests, pending/active retention, and fail-closed handling when all 256 entries are unresolved. HEMTT 1.23.1 built four PBOs; all **38 embedded SQF files** byte-match current sources. Preflight: `docs/CANDIDATE-PREFLIGHT-2026-10-29-counterattack-handoff-r28.json`; SHA-256 `67DB1245A7DE7483DB598CB82051A496FADA618F833A6229DCF172CC2D67EBBF`. Logs: `runtime-evidence/2026-10-29-r28-hemtt-build.log` and `runtime-evidence/2026-10-29-r28-focused-tests.log`. Full `npm test`: **195 passed, 3 failed, 2 skipped (200 total)**. Failures are two absent native Warlords purchase fixtures and the existing `gpt-oss reasoning needs token room` assertion; log: `runtime-evidence/2026-10-29-r28-full-npm-test.log`. R28 remains uninstalled/unloaded; Arma execution semantics are unverified and dispatch remains disabled by default.

- Accepted-intent ledger, candidate verifier, extender contract, and tactical-contact checks: 17/17 passed, including SQF-VM behavior for context retention, detached copies, expiry, duplicates and capacity. This is not full Arma mission semantics.
- R17 accepted-intent to fire-planner integration checks plus candidate/preflight contracts: 21/21 passed, including SQF-VM behavior for exact ledger request binding and stopping before the planner on a missing ID.
- Focused accepted-intent, candidate, extender-contract, launch-preflight, and session-manifest checks: 24/24 passed.
- Isolated MP network validator/evidence collector checks: 24/24 passed, including external TCP egress logging, bounded output, hash-only evidence, and malformed-entry rejection.
- R22 A3UE/Antistasi focused suite before tooling updates: **130/130 passed**, including SQF-VM tests for rate-limited telemetry persistence and explicit no-fire-zone completeness/freshness. Log: `runtime-evidence/2026-10-29-r22-a3ue-antistasi-tests.log`.
- Latest A3UE/Antistasi suite after endpoint-capture and candidate-status updates: **132/132 passed**. Log: `runtime-evidence/2026-10-29-r22-tooling-a3ue-antistasi-tests.log`. Latest full `npm test`: **190 passed, 3 failed, 2 skipped (195 total)**. The failures are two missing Warlords purchase-source fixtures and `gpt-oss reasoning needs token room` in `tests/warlords-dual.test.js`; log: `runtime-evidence/2026-10-29-r22-tooling-full-npm-test.log`.
- R24 V3 contact-evidence change: **133/133 A3UE/Antistasi tests passed**, including SQF-VM tests for the perceived 3D position, error radius, unknown frame, detached ledger binding, tampering rejection and the fail-closed fire adapter. Log: `runtime-evidence/2026-10-29-r24-a3ue-antistasi-tests.log`. HEMTT 1.23.1 rebuilt four PBOs; structural verification passed and all 33 embedded SQF files match current sources. Report: `docs/CANDIDATE-PREFLIGHT-2026-10-29-fire-contact-v3-r24.json`; SHA-256 `7ccfb93d06be6a6b4be905ae45b1935dadc111267f0aaa6ad69424074c78327f`. This proves package/source integrity, not engine behavior.
- R25 SAM classification fix: **135/135 A3UE/Antistasi tests passed**, including SQF-VM confirmation that accepted SAM proposals enter request-bound evidence validation, bind request/target IDs exactly, and fail closed on unknown position frame instead of returning `NO_FIRE_PROPOSALS`. A contract test also keeps the AI validator and integration fire-action lists aligned. HEMTT 1.23.1 built the separate candidate; all four PBOs verified and all 33 embedded SQF files byte-match source. Preflight `docs/CANDIDATE-PREFLIGHT-2026-10-29-fire-contact-v3-sam-r25.json`, SHA-256 `68edb53e198299ce4e19501e819791d6c81b84120695a40fa25431dd3903a9aa`; logs `runtime-evidence/2026-10-29-r25-hemtt-build.log` and `runtime-evidence/2026-10-29-r25-a3ue-antistasi-tests.log`. R25 is not installed or loaded. This fix does not connect the linked-radar predicate to a trusted accepted-intent SAM snapshot.
- R27 Tropical radar/SAM role correction: the resolver now rejects ambiguity before applying class overrides, and `OBJECT_OBSERVED` records the role source so the compatibility override is visible in RPT logs. A3UE/Antistasi profile: **136/136 passed**, including SQF-VM ambiguity checks for both Tropical classes. HEMTT 1.23.1 built a separate four-PBO candidate; all **34 embedded SQF files** byte-match source. Preflight `docs/CANDIDATE-PREFLIGHT-2026-10-29-aegis-tropical-role-r27.json`, SHA-256 `cb780fadd25f7e98a072882b1ebf4a8395cea0293958d107b76cc3e5228a6fa9`; logs `runtime-evidence/2026-10-29-r27-hemtt-build.log` and `runtime-evidence/2026-10-29-r27-a3ue-antistasi-tests.log`. Full `npm test`: **193 passed, 3 failed, 2 skipped (198 total)**; failures are the two missing Warlords source fixtures and the existing `gpt-oss reasoning needs token room` assertion (`runtime-evidence/2026-10-29-r27-full-npm-test.log`). R27 remains uninstalled/unloaded; it corrects extender diagnostics only and does not repair A3U Tropical runtime radar behavior.
- Full `npm test` on R25: **192 passed, 3 failed, 2 skipped (197 total)**. The three failures are the two missing native Warlords purchase SQF fixtures and the existing `gpt-oss reasoning needs token room` assertion. Log: `runtime-evidence/2026-10-29-r25-full-npm-test.log`.
- Full `npm test` on R24: **191 passed, 3 failed, 2 skipped (196 total)**. The failures remain two absent Warlords purchase-source fixtures and `gpt-oss reasoning needs token room` in `tests/warlords-dual.test.js`; log: `runtime-evidence/2026-10-29-r24-full-npm-test.log`.
- Earlier focused launcher, extender contract, candidate verifier, session manifest, and Antistasi preflight set: 38/38 passed. This includes SQF-VM helper coverage and parse-only checks, not full Arma mission semantics.
- Earlier `npm test` re-run on 2026-10-29 after the preflight fix: 167 passed, 3 failed, 2 skipped (172 total). That run referenced absent Warlords sources and the Warlords dual-mode gpt-oss reasoning-token-room assertion; it is superseded by the latest result above.

## Control Center session record

The Antistasi page stores campaign and world drafts. A versioned mission-preset API joins exact saved revisions, validates source-allowed values and conflicts, and leaves the result `not-delivered`; it does not apply a campaign setting. Map preview can emit a NavGrid only from explicit passable cells and edges for the matching Arma world; draft notes remain metadata. UI controls are source-integrated, but visual QA and engine delivery/ACK remain user runtime gates.

## Next acceptance gates

The source, architecture and package gates are documented as complete only where their checks are green. User-owned mission acceptance remains: select the verified candidate and full intended mod line in the ordinary Arma client, create a disposable campaign, confirm the Control Center preset reaches native A3U setup and receives its ACK, and exercise each feature with RPT capture. Default settings keep AI proposals and native counterattack dispatch OFF, and no code path fires weapons. Enabling the counterattack setting for a manual test is the operator's decision; that path has no runtime acceptance yet. Never replace Workshop item `3020755032` or reuse the user's campaign save as a test fixture.


### R22 candidate and closed R17 evidence (2026-10-29)

- R22 rebuild was required because a SQF-VM refinement changed the no-fire-zone validator after the R21 package. HEMTT 1.23.1 check/build succeeded; the verifier confirms four PBOs and all 33 embedded SQF source files byte-match. Preflight: `docs/CANDIDATE-PREFLIGHT-2026-10-29-fire-safety-radar-telemetry-r22.json`; report SHA-256: `8008a1c15ab5003a870f2032f4b53d5cbc04df5e3717bfac3b13b5c5813bc6f2`.
- Focused A3UE/Antistasi suite: **130/130 passed**. Full `npm test`: **188 passed, 3 failed, 2 skipped (193 total)**. Failures: missing `research/native/Warlords/fn_WLSubroutine_purchaseMenuSetItemsList.sqf`, missing `research/native/Warlords/fn_WLSubroutine_purchaseMenuAssetAvailability.sqf`, and `gpt-oss reasoning needs token room` in `tests/warlords-dual.test.js`. Logs are in `runtime-evidence/2026-10-29-r22-*`.
- R17 session `417db40001a34e4081fec23acb5bc904` exited; the evidence collector recorded three RPT hashes and 12 external TCP/443 connection observations. Server confirms extender startup registrations and AI runtime initialization, but zero tactical contact batches, radar vehicle observations, or artillery shots. Player reached `Antistasi_Altis` and commander client initialization; administrator login and feature acceptance are not proven.
- R17 RPT includes an `a3_characters_f` missing dependency warning, engine HC `_leader` undefined-variable error, four A3U Altis bad population count errors, and an A3U outpost spawn-marker length error. Correlate with installed files/map source before attribution; these are not currently proven R22 or extender defects.
- R22 has not yet been started in Arma. The next gate is an isolated R22 loopback run with unique profiles, followed by evidence collection after process exit. Do not install into the normal Arma mod directory or automate administrator authentication.


### R22 isolated Arma attempt (aborted by network guard)

- R22 server and HC RPTs confirm candidate PBO load, CBA PostInit, server AI runtime in `DRY_RUN_ONLY`, transport poller and server/HC passive observer registration. The player RPT has no mission file marker; Antistasi campaign initialization did not occur.
- The launcher rejected the session after detecting owned UDP wildcard sockets on `0.0.0.0:52867-52891` and 21 outbound TCP observations to external endpoints. It stopped the exact three R22 processes. No attempt was made to weaken the guard. Evidence and role RPTs: `runtime-evidence/2026-10-29-r22-network-gate-failed/`.
- Focused package/source tests remain 130/130. Engine gameplay acceptance is unverified. A further R22 Arma run requires a network environment that truly prevents wildcard external binds and outbound egress.


- Network-gate detail: launcher validation inspects every UDP endpoint owned by the three exact Arma PIDs, not only the configured game port. Any non-loopback local bind, including `0.0.0.0` auxiliary UDP ports, fails the gate. External TCP is recorded separately and is not itself the `Valid` failure condition. Use an OS/VM network boundary; do not weaken the UDP check.



- The isolated launcher now saves bounded non-loopback TCP/UDP listener failure snapshots to `endpoint-validation-failures.jsonl`. The collector validates exact session PIDs and port range, then records only count, byte length, and SHA-256 in `evidence.json`. Focused endpoint validation/collection tests pass 26/26.
- The Antistasi launch preflight distinguishes historical engine load from current activity using `candidateBuild.activeRuntimeStatus` and `runtimeStatusBuildId`; R22 was loaded during a prior aborted server/HC attempt, but no Arma process remains active. The launcher still checks processes before starting another run.


See [engine findings and rollback](runtime-evidence/2026-10-29-engine-findings-and-rollback.md) for the R17/R22 defects, attribution status, evidence paths, and current recovery state.

