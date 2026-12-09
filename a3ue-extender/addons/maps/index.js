/**
 * Antistasi Ultimate Map-Plan Adapter: Public API
 * Location: a3ue-extender/addons/maps/index.js
 * 
 * Provides an isolated, versioned, typed schema, validator, and exporter
 * for Antistasi Ultimate map plans (static mapInfo and navGrid).
 * 
 * Grounded in read-only source checkout AW_A3AU_v12.0.3.
 * Preserves arbitrary user editor placements as draft-only metadata.
 * Does not overwrite or edit installed Workshop item 3020755032.
 */

'use strict';

const {
    SCHEMA_VERSION,
    SUPPORTED_CLIMATES,
    RECOGNIZED_MARKER_PREFIXES,
    STATIC_MAPINFO_FIELDS,
    DEFAULT_FUEL_STATION_TYPES,
    createEmptyMapPlan
} = require('./schema');

const {
    validateMapPlan,
    isValid3DPosition
} = require('./validator');

const {
    exportMapInfoHpp,
    exportNavGridSqf,
    exportA3ueAddonConfig,
    exportMapPlan
} = require('./exporter');

const { assessWorldCompatibility } = require('./compatibility');
const { generateNavGrid, validateNavGrid } = require('./navgrid-generator');
const { importNavGridSqf, NAVGRID_SQF_IMPORT_LIMITS } = require('./navgrid-sqf-importer');
const {
    loadMapCompatManifest,
    validateMapCompatManifest,
    isWorldUsable
} = require('./map-compat-validator');
const {
    FARABAD_PROVENANCE,
    FARABAD_BLOCKER_GATES,
    createFarabadDraftPlan,
    getValidatedFarabadDraft
} = require('./farabad-draft');

module.exports = {
    assessWorldCompatibility,
    SCHEMA_VERSION,
    SUPPORTED_CLIMATES,
    RECOGNIZED_MARKER_PREFIXES,
    STATIC_MAPINFO_FIELDS,
    DEFAULT_FUEL_STATION_TYPES,
    createEmptyMapPlan,
    validateMapPlan,
    isValid3DPosition,
    exportMapInfoHpp,
    exportNavGridSqf,
    exportA3ueAddonConfig,
    exportMapPlan,
    generateNavGrid,
    validateNavGrid,
    importNavGridSqf,
    NAVGRID_SQF_IMPORT_LIMITS,
    loadMapCompatManifest,
    validateMapCompatManifest,
    isWorldUsable,
    FARABAD_PROVENANCE,
    FARABAD_BLOCKER_GATES,
    createFarabadDraftPlan,
    getValidatedFarabadDraft
};
