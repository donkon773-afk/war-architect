# ADR 0003: Fire control is a fail-closed consumer of trusted snapshots

- Status: Accepted
- Date: 2026-10-29
- Scope: AI-to-fires planning and any later fire-control integration

## Context

The planner consumes target, asset/ammunition, resource, friendly/civilian,
protected-area, no-fire-zone and policy evidence. A3U's active support functions
can mutate mission state and are not read-only snapshot APIs. A narrow server-
only diagnostic provider now exposes accepted contact observations and a
momentary defence-resource reading. It does not provide planner target records,
live assets, friendly/civilian coverage, no-fire zones, fire history, atomic
resource reservation, or a confirmed ballistic support type; it is intentionally
rejected by the complete fire planner contract.

## Decision

The fire planner is a consumer only. It must fail closed if a trusted provider
does not supply every required field with valid provenance, freshness, matching
mission/session epoch, authority, and completeness semantics. Missing data is
never treated as an empty risk set, zero cost, safe target, or available asset.
The current planner result is dry-run evidence with `dispatchAuthorized=false`;
it is not an order, reservation, or permission to fire. No caller may substitute
model-supplied target coordinates, hostility, asset readiness, ammunition, or
resource claims for trusted snapshot data.

## Closure criteria for a future provider

1. Implement one version-pinned, server-authoritative read-only provider with a
   documented schema for target provenance/coordinate frame/observation time,
   live asset owner/locality/ammunition/readiness, faction resources, friendlies,
   civilians, protected areas and an explicitly complete no-fire-zone set.
2. Give every domain an authoritative timestamp and maximum age. Bind each
   snapshot to session ID, mission epoch, request ID and provider version; reject
   future, stale, partial, mismatched, duplicate, or ambiguous rows.
3. Prove the provider does not call A3U mutating support/asset-creation APIs.
   Test missing provider, incomplete safety coverage, unknown coordinate frame,
   owner migration, depleted/contended resources, stale evidence, malformed
   input, replay and source timeout. No live execution until those pass.
4. For later execution, add a separately reviewed server broker with durable
   idempotent reservations, immediate pre-dispatch revalidation, A3U ownership
   arbitration, human override, cancellation/refusal/result acknowledgement,
   and save/load/restart recovery. The provider alone never authorizes firing.
5. Build and verify a separate candidate, then leave Arma mission acceptance to
   the operator. Do not mark runtime capability enabled before that acceptance.

## Consequences

The partial provider is useful for source diagnostics only. The integration
remains usable for hypothetical dry-run evaluation only when the caller
explicitly supplies trusted test snapshots. Production calls with incomplete
evidence must reject. Ballistic proposals remain unavailable until a
source-confirmed and runtime-confirmed A3U capability exists.

## Evidence

See `addons/fires/functions/fn_buildServerSnapshot.sqf` for the partial
fail-closed implementation, `docs/server-snapshot-contract.md` for the
remaining full-provider contract, `addons/fires/schema/source-capability-contract.v1.json`, and
`addons/integration/README.md`. Their schemas and code tests are not evidence of
a production snapshot source or live gameplay.
