# Antistasi Ultimate Map-Plan Adapter

**Location:** `a3ue-extender/addons/maps`  
**Schema Version:** `1.0.0`  
**Target Mod:** Antistasi Ultimate (Steam Workshop Item `3020755032`)  
**Reference Source:** `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.0.3` (read-only reference checkout)

---

## 1. Overview and Design Principles

The Map-Plan Adapter provides a versioned, typed schema, validator, and deterministic exporter for integrating custom maps into Antistasi Ultimate.

### Key Constraints & Architectural Guardrails:
1. **Strictly Isolated:** Operates entirely within `a3ue-extender/addons/maps`. Does not touch `addons/air`, `addons/ai`, or `control-center`.
2. **Zero Workshop Overwrite:** Produces additive extension configurations (`CfgPatches >> A3UE_Maps_<world>`) extending `class A3A >> mapInfo` and `class A3A >> NavGrid` without modifying or overwriting files in Workshop item `3020755032`.
3. **Draft-Only Placements:** User editor placements, custom spawn coordinates, and annotations are strictly retained as `draftMetadata` in the plan and **never** emitted into game-ready `mapInfo.hpp` or `navGrid.sqf`.
4. **Source-Grounded:** Every exported property is confirmed by inspection of Antistasi Ultimate core SQF loaders.

---

## 2. Source Evidence for Exported Static Fields

All static `mapInfo` properties exported by this adapter correspond directly to core engine loaders in Antistasi Ultimate v12.0.3:

| Config Property | Target Type | Source Loader / Consumer File | Line Reference | Purpose & Engine Usage |
| :--- | :--- | :--- | :--- | :--- |
| `population[]` | `Array<[string, number]>` | `A3A\addons\core\functions\init\fn_getCityData.sqf` | Line 9 | Assigns initial city population count; drives civilian support calculations and insurgent recruitment limits. |
| `disabledTowns[]` | `Array<string>` | `A3A\addons\core\functions\init\fn_getCityData.sqf` | Line 10 | Blacklists specific engine-detected settlements from zone processing (e.g., military compounds or unpopulated ruins). |
| `antennas[]` | `Array<[x,y,z]>` | `A3A\addons\core\functions\init\fn_initZones.sqf` | Line 93 | 3D coordinates of radio communication towers used for radio disruption, propaganda, and interception missions. |
| `antennasBlacklistIndex[]` | `Array<int>` | `A3A\addons\core\functions\init\fn_initZones.sqf` | Line 94 | 0-based indices referencing `antennas[]` that start destroyed/inactive at campaign start. |
| `banks[]` | `Array<[x,y,z]>` | `A3A\addons\core\functions\init\fn_initZones.sqf` | Line 97 | 3D coordinates of bank buildings used as objectives for rebel bank robbery missions. |
| `garrison[]` | `[[], mrkCSAT, [], controlsCSAT]` | `A3A\addons\core\functions\init\fn_initBases.sqf` | Line 66 | Initial ownership of military bases, outposts, airports, and road controls assigned to Invaders (CSAT) vs Occupants (NATO). |
| `fuelStationTypes[]` | `Array<string>` | `A3A\addons\core\functions\init\fn_initZones.sqf` | Line 244 | Vehicle refuel pump object classnames dynamically scanned across the terrain. |
| `milAdministrations[]` | `Array<[x,y,z]>` | `A3A\addons\core\functions\init\fn_initZones.sqf` | Line 286 | Headquarters coordinates for military administration and intelligence gathering missions. |
| `climate` | `string` (`"arid"`, `"temperate"`, `"tropical"`, `"arctic"`) | `A3A\addons\core\functions\init\fn_initVarCommon.sqf` | Lines 93–96 | Drives environmental conditions, camouflage selections, and thermal simulation. |
| `buildObjects[]` | `Array<string>` | `A3A\addons\core\functions\Builder\fn_initBuildableObjects.sqf` | Line 45 | Terrain-specific fortifications and barricades available in the rebel construction menu. |

### NavGrid Graph Format
- **Consumer:** `A3A\addons\maps\NavGrid.hpp` and `A3A\addons\core\functions\Nav\fn_getNearestNavPoint.sqf`.
- **Reference Example:** `A3A\addons\maps\Antistasi_Stratis.Stratis\navGrid.sqf`.
- **Structure:**
  ```sqf
  /*{"systemTimeUCT_G":"...","worldName":"...","StreetArtist_Config":{...}}*/
  navGrid = [
      [ [x, y, z], islandId (int), isJunction (bool), [ [neighborIdx, roadType, drivingDistanceMeters], ... ] ],
      ...
  ];
  ```

### Explicit passable-cell graph generation

The adapter can generate and validate the A3U `navGrid.sqf` structure from an
operator-supplied graph. This is a graph authoring helper, not terrain analysis
and not a road extractor. The caller supplies the exact Arma `worldId`, cells
in a stable order, and explicit undirected edges with their A3U road type and
driving distance:

```javascript
const navGrid = generateNavGrid({
  worldId: 'altis',
  passableCells: [
    { id: 'junction-west', position: [100, 200, 0] },
    { id: 'junction-east', position: [250, 200, 0] }
  ],
  passableEdges: [
    { from: 'junction-west', to: 'junction-east', roadType: 1, distanceMeters: 150 }
  ]
});
plan.navGrid = navGrid;
const result = validateMapPlan(plan);
```

The generator derives `islandId` from connected components in the undirected
graph, assigning IDs deterministically in first-cell order. It adds reciprocal
connections and derives `isJunction` from degree greater than two. A3U's edge
road enum is `TRACK=0`, `ROAD=1`, `MAIN ROAD=2`; the node's second field is the
island ID, never the road type. This matches StreetArtist's
`Tools/StreetArtist/functions/NavGridGen/formats.md` and A3U's
`A3A_fnc_findNavDistance`, which rejects endpoints with different island IDs.
The validator rejects duplicate cells/edges, unknown endpoints, self-edges,
invalid coordinates, non-positive distances, cross-island edges and island IDs
reused by disconnected components. The Control Center preview accepts the
graph separately as its second argument (`{ worldId, passableCells,
passableEdges }`). It never derives graph nodes or edges from editor markers,
notes, or arbitrary coordinates.

The result is only a structurally valid, explicitly authored road graph. A3U's
NavGrid represents road topology and per-edge driving distance. It is not a
complete terrain-height raster or obstacle map and cannot by itself route
vehicles safely across hills, forests, buildings, or water. The graph does not
prove that any cell or edge is passable, that distances match the terrain, that
the map's road topology is represented correctly, or that Arma/A3U will load or
use it as intended. Those are operator/runtime acceptance checks.

### Importing an existing A3U `navGrid.sqf`

`importNavGridSqf(sourceSqf, expectedWorldId)` accepts only a bounded JSON
header comment followed by `navGrid = <literal array>;`. The body parser does
not evaluate SQF and permits only nested arrays, finite numeric literals,
booleans, commas, whitespace, and the final semicolon. It checks the header
`worldName` against the explicitly selected Arma world ID, then validates the
A3U node and edge fields and island components. For native-source graphs only,
the importer preserves source self-edges, duplicate directed edges, and
missing or mismatched reverse edges exactly, in original order. This avoids
changing the source graph: A3U's `fn_findNavDistance.sqf` iterates each node's
connection list, uses its first field as the target index and its third field
as distance, and does not require reciprocal edges. Self-edges are ignored
after the current node enters the touched set; duplicate edges may be
order-sensitive. Explicit hand-authored graphs still require unique,
reciprocal edges with matching type and distance. An integrity marker binds
the native-source validation mode to the exact graph array and is omitted from
the exported SQF. Legacy header metadata is retained only under the host-side
`draftMetadata.navGridImport.sourceMetadata`; export emits a fresh canonical
A3U header and the validated graph, preserving node island IDs, edge road
types, and number precision.

Importer safety bounds are independent of the smaller hand-authored graph
limits: 2,000,000 UTF-8 source bytes, 65,536 header bytes, 1,000,000 parsed
value tokens, 50,000 nodes, 200,000 directed connections, and nesting depth 8.
They admit the pinned v12.0.3 Altis source grid (398,209 bytes, 5,773 nodes,
12,834 directed connections). A source audit of all 68 pinned native grids
imports and roundtrips 62 with matching header/world identity. Six files fail
closed because their header `worldName` points to another world:
`gm_weferlingen_winter` claims `gm_weferlingen_summer`, `NapfWinter` claims
`Napf`, `StaszowWinter` claims `Staszow`, `tem_chernarusw` claims
`tem_chernarus`, `VTF_Korsac_Winter` claims `VTF_Korsac`, and `Winthera3`
claims `panthera3`. These files need corrected source headers or explicit
operator review; the importer does not infer identity from the file path. The
audit found 1,842 self-edges across 12 maps, 3,916 duplicate directed neighbor
entries across 13 maps, and 12 directed reverse pairs with differing road
type/distance across `Gulfcoast`, `isladuala3`, `SPE_Normandy`, and `yulakia`;
these records are retained rather than normalized. `tem_chernarus` and
`tem_chernarusw` contain repeated JSON headers; all headers must agree with
the selected world. These
bounds protect parsing; they do not make
NavGrid a terrain-height or general obstacle map. The graph contains roads and
their connectivity/distance, not a full terrain/obstacle representation.
Control Center passes an import as `{ worldId, sourceSqf }` in `navGridInput`;
the world ID must match the selected plan map exactly (case-insensitive).
`sourceSqf` and hand-authored `{ passableCells, passableEdges }` are mutually
exclusive input modes.

---

## 3. The Draft-Only Placement Guarantee

### Why Arbitrary Placements Must Never Enter `mapInfo.hpp`:
1. **No C++ Object Loader:** Antistasi Ultimate does not have a generic entity/object spawner reading from `mapInfo.hpp`. Placing arbitrary arrays or classes inside `class mapInfo` causes C++ engine parser errors when Arma 3 initializes the addon.
2. **Simulation Lifecycle Conflict:** Antistasi manages world entities dynamically via distance-based simulation spheres (`fn_spawnZone.sqf`). Raw world objects placed in global config bypass this lifecycle, resulting in persistent server lag, memory leaks, and savegame corruption.
3. **Safe Storage in `draftMetadata`:** All custom waypoints, vehicle spawn coordinates, user editor annotations, and proposed markers are stored strictly in `plan.draftMetadata`. The exporter guarantees that `draftMetadata` is stripped from emitted game files.

---

## 4. Module API & Usage

```javascript
const {
    createEmptyMapPlan,
    validateMapPlan,
    generateNavGrid,
    exportMapPlan
} = require('./index');

// 1. Create a canonical typed plan
const plan = createEmptyMapPlan('kunduz', 'Kunduz River Valley', 'arid');

// 2. Populate static mapInfo fields
plan.staticMapInfo.population.push(['Kunduz', 420]);
plan.staticMapInfo.antennas.push([1234.5, 5678.9, 15.2]);
plan.staticMapInfo.banks.push([1240.0, 5680.0, 1.0]);
plan.staticMapInfo.garrison[1].push('outpost_1', 'airport_1');
plan.staticMapInfo.garrison[3].push('control_1', 'control_2');

// 3. User editor placements remain in draftMetadata
plan.draftMetadata.customPlacements.push({
    type: 'B_Heli_Light_01_F',
    pos: [1200, 5600, 0],
    note: 'Draft extraction helicopter'
});

// 4. Validate
const validation = validateMapPlan(plan);
if (!validation.valid) {
    console.error('Validation errors:', validation.errors);
}

// 5. Export clean game files (draftMetadata is safely omitted)
const exported = exportMapPlan(plan);
// exported.mapInfoHpp    -> C++ class definition for mapInfo.hpp
// exported.navGridSqf    -> Formatted SQF script for navGrid.sqf
// exported.addonConfigCpp -> Isolated CfgPatches config.cpp
```

---

## 5. Antistasi Ultimate v12.0.3 World Catalog

[`catalog/antistasi-ultimate-v12.0.3-worlds.json`](./catalog/antistasi-ultimate-v12.0.3-worlds.json) records all 67 `CfgMissions` registrations from the pinned v12.0.3 source checkout and their matching `mission.sqm` entries in the inspected installed `maps.pbo`.

The catalog captures `missionClass`, source `worldId`, display title, `A3A_core` config dependency, mission `addons[]`/`addonsAuto[]`, the installed mission-file SHA-256, and static file-presence status. Source `config.cpp` SHA-256 is `FC6C1B0C1CF5B59949B289206FDECCDEB547DCF9599BDBC87D5134540E2E23E1`; source `Params.hpp` SHA-256 is `FEFF16BF4E1D76FFE9BD6641F4317CB538D979E900D937E6FB98123A719336E1`; installed `maps.pbo` SHA-256 is `D1235C73181E5BBC194C205CEDD667B1191FE46C4A63DB9BF1B1BADE2BC0BF57`. The installed map config matches the source after removing its packaging-only `BIS_AddonInfo.hpp` include and normalizing line endings; the parameter file is byte-identical.

**Availability is scan-evidence-only.** Presence of a mission file in `maps.pbo` does not prove that the world exists in runtime `CfgWorlds`, that its WRP terrain is installed, that Arma enumerates the class in `CfgMissions`, or that the mission launches.

[`catalog/local-pbo-scan-2026-10-28.json`](./catalog/local-pbo-scan-2026-10-28.json) records a separate installed-file patch inventory scan with the exact PBO paths and per-world `missingFromLocalPboScan` lists. The reproduced scope contains 161 non-sentinel directories under the Arma install's `!Workshop` folder plus the Arma base and expansion addon directories. It scanned 2,787 PBOs, decoded 4,806 `config.bin` entries and indexed 5,519 unique `CfgPatches` classes; 21 of 67 missions reference 69 unique patch IDs absent from this scan. The scan is not the active client/server/headless-client modline, does not inspect EBO contents, and an absent patch ID is not proof that a mission cannot load.

An earlier audit stated 46/67 missions and 124 unique absent patch IDs, but its per-world result artifact was not retained and that aggregate was not reproduced by this scan. The report preserves the current measured mapping separately rather than substituting those historical counts. Runtime `CfgWorlds`, WRP, active modline, Arma `CfgMissions` enumeration and actual launch remain unverified.

## 6. Unresolved Gates

Before an exported map plan can be loaded into an active game session, the following external gates must be resolved:

1. **Runtime world and dependency validation Gate:**
   - The inspected installed Workshop `maps.pbo` and v12.0.3 source establish static mission-file evidence only.
   - *Resolution Required:* Resolve mission patch dependencies against the actual client/server/headless-client modline, inspect runtime `CfgWorlds` and terrain WRP availability, then verify `CfgMissions` enumeration and launch behavior in Arma.

2. **NavGrid Source Authoring / Runtime Gate:**
   - Source authoring is available from explicit passable-cell and edge data; the validator checks graph structure and the exporter emits the A3U format.
   - No roads.wrp extractor or terrain-aware authoring tool is included. The graph's topology and passability must be supplied and confirmed by the operator.
   - *Resolution Required:* For a runtime-ready map, compare the authored graph with the selected world/roads.wrp and validate actual A3U loading/behavior in Arma.

3. **Mission SQM Marker Overlay Gate:**
   - Markers specified in `garrison[]` (`outpost_1`, `airport_1`, `control_1`) must exist as physical markers in the mission's `mission.sqm`.
   - *Resolution Required:* Implement a mission-file synchronizer that verifies and injects marker definitions into the mission template.
