'use strict';

/**
 * Farabad Draft Map Plan Adapter
 * Location: a3ue-extender/addons/maps/farabad-draft.js
 *
 * Isolated draft-only map plan for the custom Farabad terrain.
 *
 * ARCHITECTURAL CONSTRAINTS & EVIDENCE GROUNDING:
 * 1. Zero Invention:
 *    - Does NOT fabricate road network nodes or edges for NavGrid (navGrid.nodes is empty).
 *    - Does NOT invent coordinates for radio towers, banks, military administrations, or populations.
 *    - Does NOT pass off BIS Warlords sectors (from missions/NeroAI_Designed_Farabad_Native.Farabad
 *      or control-center/data/designs/Farabad.json) as Antistasi Ultimate map data.
 *
 * 2. Grounded Local Evidence:
 *    - Terrain PBO: H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo
 *    - Data PBO: H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad_data.pbo
 *    - Steam Workshop ID: 3667101730 (MDE Walzton Objects)
 *    - Terrain Binary Asset: Farabad.wrp (72,903,098 bytes)
 *    - CfgPatches Entry: GO_Map_Farabad
 *
 * 3. Status:
 *    - Draft-only, strictly inactive. Not packaged into PBO, not registered as native-a3u.
 *    - Fully validated against the standard War Architect A3UE Map Plan Schema (v1.0.0).
 */

const { createEmptyMapPlan } = require('./schema');
const { validateMapPlan } = require('./validator');
const { exportMapPlan } = require('./exporter');

const FARABAD_PROVENANCE = Object.freeze({
  worldId: 'Farabad',
  terrainId: 'Farabad',
  displayName: 'Farabad',
  climate: 'arid',
  workshopItem: {
    id: '3667101730',
    workshopId: '3667101730',
    modName: 'MDE Walzton Objects',
    requiredPbos: [
      'go_map_farabad.pbo',
      'go_map_farabad_data.pbo'
    ]
  },
  terrainAsset: {
    wrpName: 'Farabad.wrp',
    wrpBytes: 72903098,
    patchClass: 'GO_Map_Farabad'
  },
  localPboPaths: [
    'H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad.pbo',
    'H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@Walzton, USA Objects/addons/go_map_farabad_data.pbo'
  ]
});

const FARABAD_BLOCKER_GATES = Object.freeze({
  GATE_1_MISSION_TEMPLATE: {
    id: 'GATE_1_MISSION_TEMPLATE',
    status: 'unresolved',
    description: 'No native Antistasi mission template exists in Antistasi Ultimate v12.0.3 (missing missionClass Antistasi_Farabad, mission.sqm, and mission directory).',
    negativeEvidence: 'Existing missions/NeroAI_Designed_Farabad_Native.Farabad/mission.sqm is a BIS Warlords mission (ModuleWLInit_F, ModuleWLBase_F, ModuleWLSector_F) and is incompatible with Antistasi marker and zone lifecycles.'
  },
  GATE_2_NAVGRID: {
    id: 'GATE_2_NAVGRID',
    status: 'unresolved',
    description: 'Missing NavGrid road navigation graph (navGrid.sqf).',
    requirement: 'Must be generated from actual road segments on Farabad terrain via StreetArtist in-engine or binary WRP road extraction, with verified islandId components and roadType values (0..2).'
  },
  GATE_3_STATIC_MAPINFO: {
    id: 'GATE_3_STATIC_MAPINFO',
    status: 'unresolved',
    description: 'Missing verified static mapInfo coordinates (antennas[], banks[], milAdministrations[], population[]).',
    requirement: 'Requires grounded terrain object survey or map data extraction.'
  },
  GATE_4_RUNTIME_VERIFICATION: {
    id: 'GATE_4_RUNTIME_VERIFICATION',
    status: 'unresolved',
    description: 'Farabad terrain requires active CfgWorlds registration and launch preflight in Arma 3 before any campaign can load.',
    requirement: 'Extender addon A3UE_Maps_farabad must remain draft-only and unbuilt until gates 1-3 are satisfied.'
  }
});

function createFarabadDraftPlan() {
  const plan = createEmptyMapPlan('Farabad', 'Farabad', 'arid');

  // Author and description metadata
  plan.author = 'Architect War (Draft Extender)';
  plan.description = 'Isolated draft map plan for Farabad terrain. Incomplete: missing mission template, navGrid, and static mapInfo coordinates.';

  // Fuel station defaults for arid climate
  plan.staticMapInfo.fuelStationTypes = [
    'Land_FuelStation_Feed_F',
    'Land_fs_feed_F',
    'Land_FuelStation_01_pump_malevil_F',
    'Land_FuelStation_01_pump_F',
    'Land_FuelStation_02_pump_F'
  ];

  // Strictly segregated draftMetadata - 0 fabricated coordinates
  plan.draftMetadata = {
    status: 'draft-only',
    isLaunchable: false,
    provenance: FARABAD_PROVENANCE,
    blockerGates: FARABAD_BLOCKER_GATES,
    editorNotes: 'Farabad terrain detected locally in workshop item 3667101730. Mission template and NavGrid are absent from upstream A3U v12.0.3. Warlords layout in NeroAI_Designed_Farabad_Native is not compatible with Antistasi Ultimate.',
    cameraPosition: [454, 6335, 100],
    customPlacements: [],
    customWaypoints: [],
    unassignedMarkers: [],
    tags: ['custom-terrain', 'draft', 'blocked', 'mde-walzton']
  };

  return plan;
}

function getValidatedFarabadDraft() {
  const plan = createFarabadDraftPlan();
  const validation = validateMapPlan(plan);
  if (!validation.valid) {
    throw new Error(`Farabad draft plan failed schema validation: ${validation.errors.join('; ')}`);
  }
  return { plan, validation };
}

module.exports = {
  FARABAD_PROVENANCE,
  FARABAD_BLOCKER_GATES,
  createFarabadDraftPlan,
  getValidatedFarabadDraft
};
