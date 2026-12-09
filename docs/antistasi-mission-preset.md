# Antistasi mission preset: source-only model

The Control Center can combine one saved campaign draft and one saved world-selection draft into a single versioned record (`war-architect.antistasi-mission-preset`, schema version 1). The record pins each input by UUID, saved revision, and SHA-256, and adds a stable source fingerprint over both validated source catalog references.

Creation is fail-closed. It requires the exact saved revisions, revalidates faction templates and parameter values against the pinned A3U source catalog, checks the selected world against the pinned world catalog, rejects factions whose source-declared map restrictions exclude that world, and rejects worlds whose mission addon requirements are absent from the local PBO scan. The merged result records the A3U `missionFields` produced by the existing campaign package builder.

The Antistasi Control Center page provides two selectors for the saved campaign and world drafts, a **Собрать пресет** action, a saved-preset list, and a result preview. Select the two source revisions and build once. A 409/422 response appears in the status area with the source conflict codes; the selected drafts are not modified. The page has no apply, publish, or launch action for this preset.

The record is a Control Center draft only. `runtimeAvailability` remains `unknown`; `delivery.status` remains `not-delivered`; and `delivery.gate` requires user runtime acceptance. This API does not apply settings to an Antistasi mission, write campaign save state, launch Arma, or claim engine acknowledgement. Runtime delivery and ACK remain a user runtime gate.

## API

- `GET /api/antistasi-mission-presets` lists saved merged presets.
- `GET /api/antistasi-mission-preset?id=<uuid>` reads one saved preset.
- `POST /api/antistasi-mission-preset` accepts exactly two references:

```json
{
  "campaignDraft": { "id": "<uuid>", "revision": 1 },
  "worldSelectionDraft": { "id": "<uuid>", "revision": 1 }
}
```

The POST checks both revisions again, merges the validated source-only content, and saves the new preset at revision 1. `409` means an input reference went stale; `422` reports source eligibility conflicts. The preset store uses optimistic revision checks and verifies its content SHA-256 on read.

## Verification boundary

Focused Node tests cover source allowlists, map eligibility, source revision refs, fingerprint integrity, persistence conflicts, and the page's POST/list/conflict behavior. They do not prove active modline availability, A3U runtime map eligibility, mission setup behavior, engine delivery, or gameplay. No browser or Arma runtime integration is performed by this UI/model slice.
