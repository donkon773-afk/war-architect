/**
 * Antistasi Ultimate Map-Plan Adapter: Schema Definitions (Version 1.0.0)
 * Location: a3ue-extender/addons/maps/schema.js
 * 
 * Defines the versioned typed data contract for Antistasi Ultimate map plans.
 * Grounded in source checkout AW_A3AU_v12.0.3 (addons\maps\Antistasi_Altis.Altis\mapInfo.hpp,
 * addons\maps\Antistasi_Stratis.Stratis\navGrid.sqf, and addons\core\functions\init\fn_*.sqf).
 */

'use strict';

const SCHEMA_VERSION = '1.0.0';

/**
 * Verified climate types supported by Antistasi Ultimate core init
 * Source evidence: A3A\addons\core\functions\init\fn_initVarCommon.sqf lines 93-96
 *   if (_climate isEqualTo "arid") ...
 *   if (_climate isEqualTo "temperate") ...
 *   if (_climate isEqualTo "tropical") ...
 *   if (_climate isEqualTo "arctic") ...
 */
const SUPPORTED_CLIMATES = Object.freeze([
    'arid',
    'temperate',
    'tropical',
    'arctic'
]);

/**
 * Standard Antistasi map marker category prefixes.
 * Source evidence: A3A\addons\core\functions\init\fn_prepareMarkerArrays.sqf lines 21-36
 */
const RECOGNIZED_MARKER_PREFIXES = Object.freeze([
    'airport',
    'milbase',
    'outpost',
    'seaport',
    'resource',
    'factory',
    'control'
]);

/**
 * Source-confirmed static mapInfo fields parsed by Antistasi Ultimate core engine:
 * 1. population: fn_getCityData.sqf:L9
 * 2. disabledTowns: fn_getCityData.sqf:L10
 * 3. antennas: fn_initZones.sqf:L93
 * 4. antennasBlacklistIndex: fn_initZones.sqf:L94
 * 5. banks: fn_initZones.sqf:L97
 * 6. garrison: fn_initBases.sqf:L66
 * 7. fuelStationTypes: fn_initZones.sqf:L244
 * 8. milAdministrations: fn_initZones.sqf:L286
 * 9. climate: fn_initVarCommon.sqf:L93-96
 * 10. buildObjects: fn_initBuildableObjects.sqf:L45
 */
const STATIC_MAPINFO_FIELDS = Object.freeze([
    'population',
    'disabledTowns',
    'antennas',
    'antennasBlacklistIndex',
    'banks',
    'garrison',
    'fuelStationTypes',
    'milAdministrations',
    'climate',
    'buildObjects'
]);

/**
 * Default fuel station classnames used in standard maps (Altis/Stratis/Malden).
 * Source evidence: A3A\addons\maps\Antistasi_Altis.Altis\mapInfo.hpp line 50
 */
const DEFAULT_FUEL_STATION_TYPES = Object.freeze([
    'Land_FuelStation_Feed_F',
    'Land_fs_feed_F',
    'Land_FuelStation_01_pump_malevil_F',
    'Land_FuelStation_01_pump_F',
    'Land_FuelStation_02_pump_F'
]);

/**
 * Creates a clean, typed skeleton for a new Antistasi Ultimate map plan.
 * All verified static mapInfo fields are initialized with canonical types.
 * Arbitrary user placements and editor annotations are strictly segregated
 * into `draftMetadata` to prevent runtime crashes or save corruption.
 *
 * @param {string} targetWorld - The worldName in lowercase (e.g. "altis", "stratis", "tanoa")
 * @param {string} [displayName] - Human-readable name
 * @param {string} [climate='temperate'] - One of SUPPORTED_CLIMATES
 * @returns {object} Canonical map plan structure
 */
function createEmptyMapPlan(targetWorld, displayName = '', climate = 'temperate') {
    const sanitizedWorld = (targetWorld || 'unnamed_map').toLowerCase().trim().replace(/[^a-z0-9_]/g, '_');
    
    return {
        schemaVersion: SCHEMA_VERSION,
        targetWorld: sanitizedWorld,
        displayName: displayName || sanitizedWorld,
        description: '',
        author: '',
        createdAt: new Date().toISOString(),

        // Source-confirmed static fields emitted to mapInfo.hpp
        staticMapInfo: {
            // Array of [townName: string, populationCount: number]
            population: [],
            // Array of string town names to ignore
            disabledTowns: [],
            // Array of 3D coordinates [x, y, z] for radio towers
            antennas: [],
            // Array of integer indices into antennas[] that begin destroyed
            antennasBlacklistIndex: [],
            // Array of 3D coordinates [x, y, z] for robbery targets
            banks: [],
            // 4-element array: [[], mrkCSAT, [], controlsCSAT]
            garrison: [
                [], // mrkNATO (typically empty; default handled dynamically)
                [], // mrkCSAT (invader / initial held military bases and outposts)
                [], // controlsNATO (typically empty)
                []  // controlsCSAT (roadblock / checkpoint control markers)
            ],
            // Array of fuel pump classnames
            fuelStationTypes: [...DEFAULT_FUEL_STATION_TYPES],
            // Array of 3D coordinates [x, y, z] for military administration offices
            milAdministrations: [],
            // One of SUPPORTED_CLIMATES
            climate: SUPPORTED_CLIMATES.includes(climate.toLowerCase()) ? climate.toLowerCase() : 'temperate',
            // Array of buildable structure classnames (or inherited default)
            buildObjects: []
        },

        // Source-confirmed road navigation grid emitted to navGrid.sqf
        navGrid: {
            metadata: {
                systemTimeUCT_G: new Date().toISOString(),
                worldName: sanitizedWorld,
                generator: 'Architect War A3UE Maps Adapter',
                config: {
                    fileVersion: 1,
                    clearOld: true
                }
            },
            // A3U nodes: [ [x, y, z], islandId (int), isJunction (bool), [ [targetIdx, roadType, distanceMeters], ... ] ]
            nodes: []
        },

        // DRAFT-ONLY METADATA:
        // Antistasi Ultimate does not support arbitrary runtime object placement or
        // unverified entities inside mapInfo.hpp or navGrid.sqf.
        // All user-drawn markers, scenario editor objects, custom patrol paths,
        // and workspace annotations are stored here and NEVER emitted to C++ config or SQF.
        draftMetadata: {
            editorNotes: '',
            cameraPosition: [0, 0, 0],
            customPlacements: [],
            customWaypoints: [],
            unassignedMarkers: [],
            tags: []
        }
    };
}

module.exports = {
    SCHEMA_VERSION,
    SUPPORTED_CLIMATES,
    RECOGNIZED_MARKER_PREFIXES,
    STATIC_MAPINFO_FIELDS,
    DEFAULT_FUEL_STATION_TYPES,
    createEmptyMapPlan
};
