# War Architect Antistasi Map Compatibility (Stage 2 / A20) - Antigravity Sync Report

**Date:** 2026-10-30  
**Zone:** `a3ue-extender/addons/maps/**` (isolated, strictly additive)  
**External Zone Protection:** `control-center/**` untouched  

---

## 1. Executive Summary: Stage 2 Full-Coverage Map Registry & Farabad Audit

1. **Full-Coverage Union Audit (Dynamic, Zero Hardcoded Counts):**
   - Registry `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json` covers the strict union of:
     - All 67 native Antistasi Ultimate v12.0.3 worlds (from `catalog/antistasi-ultimate-v12.0.3-worlds.json`).
     - 1 custom terrain (`Farabad`, confirmed installed from Steam Workshop `3667101730`).
   - Dynamic union size: `67 + 1 = 68` unique worlds.
   - All tests in `war-architect-map-compat.test.js` verify union membership and counts dynamically against the pinned catalog without hardcoding integer counts in test logic.
   - Cross-validated against Control Center's `antistasi-map-compat-manifest.js`: `manifestCoverage` reports `status: 'complete'`, `missingPinnedWorlds: []`, `downgradedNative: []`.

2. **Farabad Terrain & Negative Evidence Analysis:**
   - **Local Physical Evidence:** Terrain PBO `go_map_farabad.pbo` (with `Farabad.wrp`, 72,903,098 bytes) and data PBO `go_map_farabad_data.pbo` exist in Steam Workshop item `3667101730` (`MDE Walzton Objects`).
   - **Negative Evidence (Warlords Layout is NOT A3U):** The existing local mission `missions/NeroAI_Designed_Farabad_Native.Farabad/mission.sqm` and design file `control-center/data/designs/Farabad.json` are BIS Warlords / NeroAI sector designs (`ModuleWLInit_F`, `ModuleWLBase_F`, `ModuleWLSector_F`) with RHS/UK3CB vehicle arrays. They cannot be adapted or passed off as A3U compatibility.
   - **Missing Core Assets:** Farabad has NO native Antistasi mission template (`Antistasi_Farabad.Farabad` is absent from A3U v12.0.3), NO NavGrid road navigation graph (`navGrid.sqf` absent), and NO static `mapInfo.hpp` coordinates (`antennas[]`, `banks[]`, `milAdministrations[]`, `population[]`).
   - **Strict Status:** Farabad remains `supportMode: 'blocked'` with 4 explicit blocker gate specifications. It is never marked `ready` or launchable.

3. **Isolated Farabad Draft Map Plan Artifact:**
   - Authored in `a3ue-extender/addons/maps/farabad-draft.js` and serialized to `a3ue-extender/addons/maps/catalog/farabad-draft-plan.json`.
   - Built strictly via standard `createEmptyMapPlan('Farabad', 'Farabad', 'arid')`.
   - Contains zero fabricated coordinates or dummy navigation nodes.
   - Quarantines all provenance, Warlords incompatibility notices, and blocker gates inside `plan.draftMetadata`.
   - Validated cleanly by `validateMapPlan(plan)` against standard schema `v1.0.0` (`valid: true`).
   - Export preview verified via `exportMapPlan` (emits clean C++ config and empty SQF header without emitting `draftMetadata`). Inactive: no PBO packed or registered.

4. **Engine & API Compatibility (`compatibility.js`):**
   - Enhanced `assessWorldCompatibility` in `a3ue-extender/addons/maps/compatibility.js` to cross-reference `war-architect-map-compat-v1.json`.
   - For native worlds (Altis), returns source-verified status.
   - For custom blocked manifest worlds (Farabad), safely returns `status: 'blocked'` with blocker reasons and limitations, preventing unhandled `RangeError` in Control Center API `/api/antistasi-world-compatibility?worldId=Farabad`.
   - Truly non-existent worlds continue to throw `RangeError`, preserving backward compatibility with existing test suites.

---

## 2. Artifact Hashes (SHA-256)

| Artifact Path | SHA-256 | Size (Bytes) | Role |
| :--- | :--- | :--- | :--- |
| `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json` | `d2703a5a39cf47f2ec7828d5a9c1cc8ca256c578bda93c8aae375850fd2ff0b4` | 66,766 | Master Map Compat Registry v1 |
| `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.schema.json` | `88f4d0e45f0f9b4f38277e7f59215fd1c13069e99179e07f0686478cdd3524a9` | 4,284 | JSON Schema for Registry v1 |
| `a3ue-extender/addons/maps/catalog/antistasi-ultimate-v12.0.3-worlds.json` | `5e6080eeab7598bdc747e344fb95467829156d0efb819732892dc0244a941e95` | 439,230 | Pinned A3U Source Worlds Catalog (67 worlds) |
| `a3ue-extender/addons/maps/catalog/farabad-draft-plan.json` | `cf11d795d08dc5cea57bfbe4fab52c67ca88366a3d31ab4935af30810666dcce` | 4,098 | Isolated Draft Plan JSON Artifact |
| `a3ue-extender/addons/maps/farabad-draft.js` | `e4d21c05b873f1d1b757097d124ef206ffdbb9e374804094f0e4fa19f188af1b` | 5,333 | Farabad Draft Plan Module & Blocker Gates |
| `a3ue-extender/addons/maps/compatibility.js` | `2b253e213b8ce81d8bee766b61205b6fd76383945ec5143840e8e713aacccfc2` | 3,015 | World Compatibility Assessor (Safe Blocked Resolving) |
| `a3ue-extender/addons/maps/index.js` | `51d30e924733d4e71b89ad40c1d3052eb25c396ddd607c2459a0a4ad2cbb4541` | 1,992 | Public API of Maps Extender |
| `a3ue-extender/addons/maps/map-compat-validator.js` | `7a4bd16ced064f78b556457d427730dc3105cc19a555ff517ca9901fa907802d` | 13,847 | Manifest Validator |
| `a3ue-extender/addons/maps/war-architect-map-compat.test.js` | `615cab718745770b880089d59395b44e6dfab7f623bf15e8eeeb494665cc26c0` | 15,228 | 15 Node.js Dynamic Tests (Zero Hardcoded Counts) |

---

## 3. Test Verification Results

All 15 suite tests in `a3ue-extender/addons/maps/war-architect-map-compat.test.js` pass cleanly:
- Manifest and schema JSON validity.
- Dynamic full validation with physical source checkout check.
- Exact dynamic union of pinned A3U worlds and custom registered worlds.
- Control Center `manifestCoverage` dynamic confirmation.
- Deterministic case-insensitive sorting.
- Farabad terrain and Workshop item `3667101730` verification.
- Farabad draft plan schema compliance and metadata quarantine.
- `assessWorldCompatibility` safe resolution for native, blocked manifest, and non-existent worlds.
- Duplicate ID detection.
- Unsorted manifest detection.
- Tampered source commit detection.
- Blocked entry ready rejection.
- Mission-world mismatch rejection.
- Arbitrary sub-catalog dynamic validation.
- SHA-256 contract digest match.

Cross-suite regression check: 29/29 tests pass across map compatibility, Control Center manifest loading, world mod-locking, and compatibility assessment.
