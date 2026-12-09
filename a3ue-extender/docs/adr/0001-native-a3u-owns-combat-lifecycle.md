# ADR 0001: Keep native A3U ownership of air-defense and aircraft lifecycles

- Status: Accepted
- Date: 2026-10-29
- Scope: Antistasi Ultimate 12.0.3 compatibility target, Workshop item `3020755032`

## Context

A3U creates and manages faction radar, SAM, aircraft, and support assets through
mission-owned faction templates and spawn, garrison, capture, persistence, and
cleanup paths. The inspected source exposes local lifecycle hints such as
`AIVehInit` and `locationSpawned`; neither is a global, authoritative track or
sortie feed. The installed-package audit and the current Arma feature evidence
do not establish extender-controlled engagement or spawn semantics.

## Decision

1. A3U remains the sole owner of radar/SAM target assignment and firing, and of
   aircraft, cruise-missile, and other support-asset spawning and lifecycle.
2. The extender may observe verified, owner-local state and produce bounded
   diagnostics or dry-run plans. It must not change A3U radar settings, issue
   target/crew/flight commands, create or delete assets, launch weapons, or
   replace A3U persistence/cleanup handlers under this decision.
3. A candidate class, faction template entry, or pure eligibility result is
   not proof of a live asset, track, loaded weapon, engagement range, or launch.
4. Any future transfer of authority is a separate ADR and requires a named,
   version-pinned native callback; an ownership/arbitration contract; live
   safety, resource, cancellation, save/load and cleanup handling; automated
   fault tests; and operator acceptance in Arma before activation.

## Consequences

Radar observations must identify their provenance and limits. Existing sensors
may receive native data-link tracks from another source; overlap does not prove
that the observed radar originated a track. Dry-run sortie and fire proposals
must return explicit non-authorization fields. Ballistic capability remains
unsupported until the exact A3U integration and loaded runtime asset are proven.

## Evidence and verification boundary

The source-audit contract is
`addons/fires/schema/source-capability-contract.v1.json`; observer and predicate
limits are documented in `addons/air/README.md`. These establish source-level
boundaries only. They do not certify the installed Workshop package or mission
behavior. Gameplay acceptance is reserved for the operator's Arma checks.
