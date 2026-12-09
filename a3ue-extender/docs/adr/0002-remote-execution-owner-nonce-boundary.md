# ADR 0002: Treat A3U mode-2 remote execution as an untrusted transport

- Status: Accepted
- Date: 2026-10-29
- Scope: Server/headless-client tactical-contact sampling in A3U 12.0.3

## Context

The pinned mission config sets `CfgRemoteExec` function mode 2, which permits
remote function execution at mission scope and supersedes assumptions that an
addon-only whitelist can enforce a narrower global policy. The extender cannot
change that upstream mission policy here. Its `CfgRemoteExec` declarations are
not, by themselves, authentication.

## Decision

Every remote endpoint is treated as callable by an untrusted mission peer. The
server/HC contact protocol therefore uses layered checks:

1. The server creates a pending request and binds its one-shot nonce to the
   expected group, leader, owner ID, mission epoch, expiry, and current A3U HC
   registration (`hcArray`). The server sends a sample request only to that
   owner; server-owned groups are sampled locally.
2. The HC sampler accepts a remote invocation only when it originated from
   server owner 2. Its response contains bounded primitive contact fields and
   the reported owner, but those fields are claims until checked by the server.
3. The server receiver requires the nonce to be pending, binds
   `remoteExecutedOwner` to the expected owner and reported owner, consumes the
   nonce once, then rechecks epoch/expiry, current group owner and leader,
   faction/side, and continued HC registration before storing a snapshot.
4. Any missing, stale, malformed, replayed, ambiguous, or owner-mismatched
   request is rejected. A nonce is a short-lived correlation/bearer token; it
   is not cryptographic peer authentication and does not make mode 2 safe.

## Threats and limits

- An untrusted client can attempt to invoke a registered function directly,
  flood invalid requests, or exploit other functions exposed by A3U's broad
  mode-2 policy. Per-function checks protect only the extender endpoints; they
  do not repair or narrow the whole mission remote-execution surface.
- HC disconnect/reassignment and owner-ID reuse can invalidate in-flight
  responses. Current owner, group, leader, epoch, expiry and HC membership must
  be revalidated when the response arrives.
- `remoteExecutedOwner` identifies the transport sender in the engine; it does
  not establish that the sender's measurements are truthful. HC contact rows
  remain observations from that machine and need provenance/freshness checks.
- If the engine reports sender owner 0, the response is unattributable and must
  not be accepted as verified HC identity.
- The protocol does not defend against a compromised server, a malicious
  server-authorized mod, or broader vulnerabilities in A3U/Arma.

## Consequences and acceptance

Keep the nonce ledger server-local, bounded, expiring and single-use. Do not
make the endpoints public client APIs. Tests must cover valid server/local and
HC flows, wrong sender, forged reported owner, replay, expiry, owner change,
HC deregistration and malformed/oversized payloads. Engine-specific
`remoteExecCall`, scheduler and HC-owner behavior remains unverified until the
operator accepts it in Arma; SQF-VM tests do not close that gate.
