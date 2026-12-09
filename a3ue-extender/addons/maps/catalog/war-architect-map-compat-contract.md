# War Architect Antistasi Map Compatibility Registry Contract v1

**Location:** `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json`  
**JSON Schema:** `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.schema.json`  
**Schema Version:** `1`  
**Manifest SHA-256:** `d2703a5a39cf47f2ec7828d5a9c1cc8ca256c578bda93c8aae375850fd2ff0b4`  
**Target Mod:** Antistasi Ultimate v12.0.3  
**Upstream Commit:** `ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90` (tag: `v12.0.3`)  
**Evidence Mode:** Source and local installed-scan grounded verification  

---

## 1. Overview and Contract Purpose

This contract establishes a typed, versioned, and deterministically sorted registry for all Antistasi Ultimate map definitions consumed by War Architect and Control Center (Stage 1 / A19 and Stage 2 / A20).

### Key Architectural Guardrails
1. **Additive & Isolated:** Lives strictly in `a3ue-extender/addons/maps/catalog/`. Does not modify `control-center`, `a3ue-extender/addons/air`, `a3ue-extender/addons/ai`, or `integration-manifest`.
2. **Zero Workshop Overwrite:** Does not alter installed Steam Workshop items (`3020755032`, `3667101730`) or game files.
3. **No Redundant Generation:** Native Antistasi Ultimate maps use their canonical upstream `missionClass`, `mapInfo.hpp`, and `navGrid.sqf`. No synthetic mapInfo is generated for maps already supported by A3U.
4. **Strict Grounding for Custom Terrains:** Custom maps (such as Farabad) require verifiable terrain/mod evidence. Missing mapInfo, NavGrid, or mission classes are explicitly flagged as `blocked` with detailed reasons. A blocked map is never presented as `ready` or launchable.

---

## 2. Full-Coverage Union Audit

The registry covers the strict union of:
1. All 67 `CfgMissions` registrations from pinned A3U v12.0.3 worlds catalog (`antistasi-ultimate-v12.0.3-worlds.json`).
2. All 67 worlds currently rendered in Control Center (`control-center/antistasi-world-catalog.js`).
3. The custom terrain `Farabad`.

| Metric | Measured Value | Verification Evidence |
| :--- | :--- | :--- |
| **Pinned A3U Worlds** | 67 | Verified in `catalog/antistasi-ultimate-v12.0.3-worlds.json` |
| **Control Center Worlds** | 67 | Rendered from `/api/antistasi-world-catalog` via pinned catalog |
| **Custom Worlds (Farabad)** | 1 | Verified in local workshop scan (`3667101730` / `@Walzton, USA Objects`) |
| **Total Union Size** | 68 | Unique `worldId` count (case-insensitive) |
| **Covered Native A3U** | 67 | Upstream source verified (`mission.sqm`, `mapInfo.hpp`, `navGrid.sqf`, `config.cpp`) |
| **Covered Custom Extension**| 0 | No completed extension map plans currently finalized |
| **Blocked Terrains** | 1 (`Farabad`) | Explicit blocker reasons recorded; not launchable |
| **Duplicate IDs** | 0 | Strict case-insensitive uniqueness across entire registry |
| **Mission / World Conflicts**| 0 | Every native `missionClass` matches `Antistasi_${worldId}` |
| **Missing Native Evidence** | 0 | All 67 native worlds have physical source files in A3U v12.0.3 checkout |

---

## 3. Data Schema and Field Semantics

### Root Object
```json
{
  "schemaVersion": 1,
  "source": {
    "mod": "Antistasi Ultimate",
    "version": "12.0.3",
    "gitTag": "v12.0.3",
    "gitCommit": "ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90"
  },
  "summary": {
    "totalWorlds": 68,
    "nativeA3uCount": 67,
    "extensionCount": 0,
    "blockedCount": 1,
    "farabadStatus": "blocked"
  },
  "worlds": [ ... ]
}
```

### World Entry Fields
Each object in `worlds[]` conforms to:
- `worldId` (`string`, required): Unique identifier (e.g., `"Altis"`, `"Chernarus_Winter"`, `"Farabad"`). Sorted in deterministic case-insensitive alphabetical order.
- `terrainId` (`string`, required): Concrete terrain name in Arma 3 / `CfgWorlds` / WRP (e.g., `"Altis"`, `"chernarus_winter"`, `"Farabad"`).
- `missionClass` (`string | null`, required): `Antistasi_${worldId}` for native A3U missions; `null` for custom terrains lacking an Antistasi mission template.
- `supportMode` (`"native-a3u" | "war-architect-extension" | "blocked"`, required):
  - `"native-a3u"`: Upstream A3U mission, static mapInfo, and NavGrid exist and are verified.
  - `"war-architect-extension"`: Complete War Architect map plan authored and exported.
  - `"blocked"`: Missing required mission, mapInfo, NavGrid, or dependencies. Cannot be launched.
- `requiredMods` (`Array<{ id?: string, workshopId: string | null, modName: string, name?: string, requiredPbos: string[] }>`, required): Minimum modline dependencies required to run the mission and load the terrain.
- `sourceEvidence` (`{ sourcePaths: string[], sourceCommit: string | null }`, required): Concrete file paths in upstream A3U checkout or inspected local Workshop PBOs.
- `mapInfoStatus` (`string`, required): Status of static `mapInfo` (e.g. `"native-a3u-source-verified"`, `"missing"`).
- `navGridStatus` (`string`, required): Status of `navGrid.sqf` (e.g. `"native-a3u-source-verified"`, `"missing"`).
- `reasons` (`string[]`, required): Empty `[]` for operational maps; populated with explicit blocker reasons when `supportMode === "blocked"`.

---

## 4. Farabad Status & Promotion Requirements

### Proven Local Evidence
- **Terrain PBO:** `H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo`
- **Data PBO:** `H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad_data.pbo`
- **Workshop Item:** `3667101730` (`MDE Walzton Objects`)
- **Terrain Asset:** `Farabad.wrp` (72,903,098 bytes)
- **Patch Class:** `GO_Map_Farabad`

### Unresolved Blocker Gates
1. **No Native A3U Mission:** Upstream Antistasi Ultimate v12.0.3 contains no `Antistasi_Farabad.Farabad` mission directory, no `mission.sqm`, and no `CfgMissions` registration (`missionClass: null`).
2. **Negative Evidence on Warlords Layout:** Existing local mission `missions/NeroAI_Designed_Farabad_Native.Farabad/mission.sqm` and `control-center/data/designs/Farabad.json` are BIS Warlords / NeroAI sector designs (`ModuleWLInit_F`, `ModuleWLBase_F`, `ModuleWLSector_F`) and cannot be converted into Antistasi zone markers or mapInfo.
3. **Missing Static MapInfo:** War Architect does not yet have an authored `mapInfo` plan for Farabad (cities, populations, antennas, banks, military administrations, garrison, climate).
4. **Missing NavGrid:** No road navigation graph (`navGrid.sqf`) exists for Farabad. Must be generated from terrain roads using StreetArtist or WRP extraction, not fabricated.
5. **Isolated Draft Plan:** An isolated non-game-ready draft skeleton is provided at `a3ue-extender/addons/maps/farabad-draft.js` and `catalog/farabad-draft-plan.json`. It is validated via `validateMapPlan` but remains strictly inactive with zero fabricated coordinates.
6. **Promotion Requirement:** Farabad cannot be set to `ready` or launched until all 4 blocker gates are resolved and verified in engine. Farabad remains `blocked` in the compatibility registry.

---

## 5. Guidance for Claude (A19 / Control Center Integration)

1. **Consume Without Modifying:** Claude in task A19 should read `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json` to resolve world selections, mission classes, and terrain dependencies.
2. **SupportMode Handling:**
   - When `supportMode === "native-a3u"`, link `worldId → missionClass → terrainId` directly to standard Antistasi launch parameters with mod `3020755032`.
   - When `supportMode === "blocked"` (Farabad), display the terrain with status "Blocked / Source Needed", disable mission launch, and display the reasons from `entry.reasons`.
3. **Immutability:** Do not edit `catalog/war-architect-map-compat-v1.json` or `catalog/antistasi-ultimate-v12.0.3-worlds.json` during UI/preset workflows.
