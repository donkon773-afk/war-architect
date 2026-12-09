/**
 * Antistasi Ultimate Map-Plan Adapter: Validator
 * Location: a3ue-extender/addons/maps/validator.js
 * 
 * Performs strict validation and structural integrity verification for Antistasi Ultimate map plans.
 * Verifies only source-confirmed static mapInfo properties and navGrid graph structures.
 * Quarantines arbitrary user editor placements into draftMetadata.
 */

'use strict';

const crypto = require('node:crypto');

const {
    SCHEMA_VERSION,
    SUPPORTED_CLIMATES,
    RECOGNIZED_MARKER_PREFIXES,
    STATIC_MAPINFO_FIELDS
} = require('./schema');

/**
 * Checks if a value is a valid 3D coordinate [x, y, z] of finite numbers.
 * @param {*} val
 * @returns {boolean}
 */
function isValid3DPosition(val) {
    return Array.isArray(val) &&
        val.length === 3 &&
        val.every(n => typeof n === 'number' && Number.isFinite(n));
}

/**
 * Validates an Antistasi Ultimate map plan against confirmed engine constraints.
 * 
 * @param {object} plan - The map plan object to validate
 * @param {object} [options={}] - Validation options
 * @param {boolean} [options.strictMarkers=false] - If true, warns on unrecognized marker prefixes
 * @returns {{ valid: boolean, errors: string[], warnings: string[], summary: object }}
 */
function validateMapPlan(plan, options = {}) {
    const errors = [];
    const warnings = [];

    if (!plan || typeof plan !== 'object') {
        return {
            valid: false,
            errors: ['Map plan must be a non-null object.'],
            warnings: [],
            summary: {}
        };
    }

    // 1. Schema version
    if (!plan.schemaVersion) {
        errors.push('Missing "schemaVersion" field.');
    } else if (plan.schemaVersion !== SCHEMA_VERSION && !plan.schemaVersion.startsWith('1.')) {
        errors.push(`Unsupported schemaVersion "${plan.schemaVersion}". Supported version is "${SCHEMA_VERSION}".`);
    }

    // 2. Target world
    if (!plan.targetWorld || typeof plan.targetWorld !== 'string') {
        errors.push('Field "targetWorld" must be a non-empty string.');
    } else {
        const cleanWorld = plan.targetWorld.trim();
        if (!/^[a-z0-9_]+$/i.test(cleanWorld)) {
            errors.push(`Field "targetWorld" ("${cleanWorld}") must be a valid C++ identifier (alphanumeric and underscore).`);
        }
    }

    // 3. Static mapInfo validation
    const mapInfo = plan.staticMapInfo;
    if (!mapInfo || typeof mapInfo !== 'object') {
        errors.push('Missing or invalid "staticMapInfo" container object.');
    } else {
        // 3.1. Population: array of [townName: string, populationCount: number]
        if (!Array.isArray(mapInfo.population)) {
            errors.push('staticMapInfo.population must be an array.');
        } else {
            mapInfo.population.forEach((entry, idx) => {
                if (Array.isArray(entry)) {
                    if (entry.length < 2 || typeof entry[0] !== 'string' || typeof entry[1] !== 'number' || entry[1] < 0) {
                        errors.push(`staticMapInfo.population[${idx}] must be a [townName: string, count: number] tuple with non-negative count.`);
                    }
                } else if (entry && typeof entry === 'object') {
                    const name = entry.name || entry.townName;
                    const count = entry.population !== undefined ? entry.population : entry.count;
                    if (typeof name !== 'string' || typeof count !== 'number' || count < 0) {
                        errors.push(`staticMapInfo.population[${idx}] object must contain valid name (string) and count (non-negative number).`);
                    }
                } else {
                    errors.push(`staticMapInfo.population[${idx}] must be a [name, count] tuple or {name, count} object.`);
                }
            });
        }

        // 3.2. Disabled Towns: array of string town names
        if (!Array.isArray(mapInfo.disabledTowns)) {
            errors.push('staticMapInfo.disabledTowns must be an array of town names.');
        } else {
            mapInfo.disabledTowns.forEach((town, idx) => {
                if (typeof town !== 'string' || town.trim().length === 0) {
                    errors.push(`staticMapInfo.disabledTowns[${idx}] must be a non-empty string.`);
                }
            });
        }

        // 3.3. Antennas: array of 3D positions [x, y, z]
        let antennaCount = 0;
        if (!Array.isArray(mapInfo.antennas)) {
            errors.push('staticMapInfo.antennas must be an array of 3D coordinates.');
        } else {
            antennaCount = mapInfo.antennas.length;
            mapInfo.antennas.forEach((pos, idx) => {
                if (!isValid3DPosition(pos)) {
                    errors.push(`staticMapInfo.antennas[${idx}] must be a valid 3D coordinate [x, y, z] of finite numbers.`);
                }
            });
        }

        // 3.4. Antennas Blacklist Index: array of integer indices into antennas[]
        if (!Array.isArray(mapInfo.antennasBlacklistIndex)) {
            errors.push('staticMapInfo.antennasBlacklistIndex must be an array of integer indices.');
        } else {
            mapInfo.antennasBlacklistIndex.forEach((bIndex, idx) => {
                if (!Number.isInteger(bIndex) || bIndex < 0) {
                    errors.push(`staticMapInfo.antennasBlacklistIndex[${idx}] must be a non-negative integer.`);
                } else if (bIndex >= antennaCount) {
                    errors.push(`staticMapInfo.antennasBlacklistIndex[${idx}] (value ${bIndex}) is out of bounds; antennas[] only has ${antennaCount} elements.`);
                }
            });
        }

        // 3.5. Banks: array of 3D positions [x, y, z]
        if (!Array.isArray(mapInfo.banks)) {
            errors.push('staticMapInfo.banks must be an array of 3D coordinates.');
        } else {
            mapInfo.banks.forEach((pos, idx) => {
                if (!isValid3DPosition(pos)) {
                    errors.push(`staticMapInfo.banks[${idx}] must be a valid 3D coordinate [x, y, z] of finite numbers.`);
                }
            });
        }

        // 3.6. Garrison: 4-element array [[], mrkCSAT, [], controlsCSAT]
        // Source evidence: A3A\addons\core\functions\init\fn_initBases.sqf:L66
        if (!Array.isArray(mapInfo.garrison) || mapInfo.garrison.length !== 4) {
            errors.push('staticMapInfo.garrison must be a 4-element array: [[], mrkCSAT, [], controlsCSAT].');
        } else {
            const [mrkNATO, mrkCSAT, controlsNATO, controlsCSAT] = mapInfo.garrison;
            if (!Array.isArray(mrkNATO)) errors.push('staticMapInfo.garrison[0] (mrkNATO) must be an array of marker strings.');
            if (!Array.isArray(mrkCSAT)) errors.push('staticMapInfo.garrison[1] (mrkCSAT) must be an array of marker strings.');
            if (!Array.isArray(controlsNATO)) errors.push('staticMapInfo.garrison[2] (controlsNATO) must be an array of marker strings.');
            if (!Array.isArray(controlsCSAT)) errors.push('staticMapInfo.garrison[3] (controlsCSAT) must be an array of marker strings.');

            if (options.strictMarkers && Array.isArray(mrkCSAT)) {
                mrkCSAT.forEach(marker => {
                    const prefix = marker.split('_')[0].toLowerCase();
                    if (!RECOGNIZED_MARKER_PREFIXES.includes(prefix)) {
                        warnings.push(`Garrison marker "${marker}" uses unrecognized prefix "${prefix}". Expected one of: ${RECOGNIZED_MARKER_PREFIXES.join(', ')}.`);
                    }
                });
            }
        }

        // 3.7. Fuel Station Types: array of classname strings
        if (!Array.isArray(mapInfo.fuelStationTypes)) {
            errors.push('staticMapInfo.fuelStationTypes must be an array of string classnames.');
        } else {
            mapInfo.fuelStationTypes.forEach((cls, idx) => {
                if (typeof cls !== 'string' || cls.trim().length === 0) {
                    errors.push(`staticMapInfo.fuelStationTypes[${idx}] must be a non-empty string classname.`);
                }
            });
        }

        // 3.8. Military Administrations: array of 3D coordinates [x, y, z]
        if (!Array.isArray(mapInfo.milAdministrations)) {
            errors.push('staticMapInfo.milAdministrations must be an array of 3D coordinates.');
        } else {
            mapInfo.milAdministrations.forEach((pos, idx) => {
                if (!isValid3DPosition(pos)) {
                    errors.push(`staticMapInfo.milAdministrations[${idx}] must be a valid 3D coordinate [x, y, z] of finite numbers.`);
                }
            });
        }

        // 3.9. Climate: string in SUPPORTED_CLIMATES
        if (!mapInfo.climate || typeof mapInfo.climate !== 'string') {
            errors.push('staticMapInfo.climate must be a string.');
        } else {
            const lowerClimate = mapInfo.climate.toLowerCase().trim();
            if (!SUPPORTED_CLIMATES.includes(lowerClimate)) {
                errors.push(`staticMapInfo.climate "${mapInfo.climate}" is invalid. Must be one of: ${SUPPORTED_CLIMATES.join(', ')}.`);
            }
        }

        // 3.10. Build Objects: array of classname strings
        if (!Array.isArray(mapInfo.buildObjects)) {
            errors.push('staticMapInfo.buildObjects must be an array of classname strings.');
        } else {
            mapInfo.buildObjects.forEach((cls, idx) => {
                if (typeof cls !== 'string' || cls.trim().length === 0) {
                    errors.push(`staticMapInfo.buildObjects[${idx}] must be a non-empty string classname.`);
                }
            });
        }

        // Check for unrecognized fields placed inside staticMapInfo
        Object.keys(mapInfo).forEach(key => {
            if (!STATIC_MAPINFO_FIELDS.includes(key)) {
                warnings.push(`Unrecognized field "${key}" inside staticMapInfo. It will NOT be emitted to mapInfo.hpp. Place non-static data in draftMetadata.`);
            }
        });
    }

    // 4. NavGrid validation
    let nodeCount = 0;
    if (plan.navGrid) {
        if (typeof plan.navGrid !== 'object') {
            errors.push('Field "navGrid" must be an object.');
        } else if (!Array.isArray(plan.navGrid.nodes)) {
            errors.push('Field "navGrid.nodes" must be an array.');
        } else {
            const gridWorld = plan.navGrid.metadata && plan.navGrid.metadata.worldName;
            if (typeof gridWorld !== 'string' || gridWorld.trim().toLowerCase() !== String(plan.targetWorld || '').trim().toLowerCase()) {
                errors.push('navGrid.metadata.worldName must match the explicit targetWorld.');
            }
            const nodes = plan.navGrid.nodes;
            nodeCount = nodes.length;
            let preserveNativeTopology = false;
            if (plan.navGrid.nativeSource !== undefined) {
                const evidence = plan.navGrid.nativeSource;
                const validEvidenceShape = evidence && typeof evidence === 'object' && !Array.isArray(evidence)
                    && Object.keys(evidence).every(key => ['format', 'sourceSha256', 'graphSha256'].includes(key))
                    && Object.keys(evidence).length === 3
                    && evidence.format === 'A3U-navGrid-sqf-literal'
                    && /^[a-f0-9]{64}$/.test(evidence.sourceSha256)
                    && /^[a-f0-9]{64}$/.test(evidence.graphSha256);
                const graphSha256 = crypto.createHash('sha256').update(JSON.stringify(nodes)).digest('hex');
                if (!validEvidenceShape || evidence.graphSha256 !== graphSha256) {
                    errors.push('navGrid.nativeSource evidence is malformed or does not match the current node graph.');
                } else {
                    preserveNativeTopology = true;
                }
            }
            const directedConnections = new Map();

            nodes.forEach((node, nodeIdx) => {
                // A3U format: [ [x, y, z], islandId (int), isJunction (bool), [ [neighborIdx, roadType, distance], ... ] ]
                let pos;
                let islandId;
                let isJunction;
                let connections;
                if (Array.isArray(node)) {
                    if (node.length !== 4) {
                        errors.push(`navGrid.nodes[${nodeIdx}] must be a 4-element array [pos, islandId, isJunction, connections].`);
                        return;
                    }
                    [pos, islandId, isJunction, connections] = node;
                } else if (node && typeof node === 'object') {
                    const unknownNodeKeys = Object.keys(node).filter(key => !['pos', 'islandId', 'isJunction', 'connections'].includes(key));
                    if (unknownNodeKeys.length) errors.push(`navGrid.nodes[${nodeIdx}] contains unsupported fields: ${unknownNodeKeys.join(', ')}.`);
                    pos = node.pos;
                    islandId = node.islandId;
                    isJunction = node.isJunction;
                    connections = node.connections;
                } else {
                    errors.push(`navGrid.nodes[${nodeIdx}] must be a node array or node object.`);
                    return;
                }

                if (!isValid3DPosition(pos)) errors.push(`navGrid.nodes[${nodeIdx}].pos must be a finite 3D coordinate [x, y, z].`);
                if (!Number.isInteger(islandId) || islandId < 0) errors.push(`navGrid.nodes[${nodeIdx}].islandId must be a non-negative integer.`);
                if (typeof isJunction !== 'boolean') errors.push(`navGrid.nodes[${nodeIdx}].isJunction must be a boolean.`);
                if (!Array.isArray(connections)) {
                    errors.push(`navGrid.nodes[${nodeIdx}].connections must be an array.`);
                    return;
                }
                connections.forEach((conn, connIdx) => {
                    let targetIdx;
                    let edgeType;
                    let dist;
                    if (Array.isArray(conn) && conn.length === 3) {
                        [targetIdx, edgeType, dist] = conn;
                    } else if (conn && typeof conn === 'object' && !Array.isArray(conn)) {
                        const unknownConnectionKeys = Object.keys(conn).filter(key => !['targetIdx', 'roadType', 'distance'].includes(key));
                        if (unknownConnectionKeys.length) errors.push(`navGrid.nodes[${nodeIdx}] connection[${connIdx}] contains unsupported fields: ${unknownConnectionKeys.join(', ')}.`);
                        ({ targetIdx, roadType: edgeType, distance: dist } = conn);
                    } else {
                        errors.push(`navGrid.nodes[${nodeIdx}] connection[${connIdx}] must be [targetIdx, roadType, distanceMeters] or a matching object.`);
                        return;
                    }
                    if (!Number.isInteger(targetIdx) || targetIdx < 0 || targetIdx >= nodeCount) {
                        errors.push(`navGrid.nodes[${nodeIdx}] connection[${connIdx}] targetIdx (${targetIdx}) is out of bounds (0..${nodeCount - 1}).`);
                    }
                    if (!Number.isInteger(edgeType) || ![0, 1, 2].includes(edgeType)) errors.push(`navGrid.nodes[${nodeIdx}] connection[${connIdx}] roadType must use the A3U enum 0..2.`);
                    if (typeof dist !== 'number' || dist < 0 || !Number.isFinite(dist)) {
                        errors.push(`navGrid.nodes[${nodeIdx}] connection[${connIdx}] distance must be a non-negative finite number.`);
                    }
                    if (Number.isInteger(targetIdx) && targetIdx >= 0 && targetIdx < nodeCount) {
                        if (targetIdx === nodeIdx && !preserveNativeTopology) errors.push(`navGrid.nodes[${nodeIdx}] cannot connect to itself.`);
                        const key = `${nodeIdx}:${targetIdx}`;
                        if (directedConnections.has(key) && !preserveNativeTopology) errors.push(`navGrid.nodes[${nodeIdx}] has duplicate connection to ${targetIdx}.`);
                        if (!directedConnections.has(key)) directedConnections.set(key, { edgeType, dist });
                    }
                });
            });
            const parent = nodes.map((_, index) => index);
            const findRoot = index => {
                let root = index;
                while (parent[root] !== root) root = parent[root];
                while (parent[index] !== index) {
                    const next = parent[index];
                    parent[index] = root;
                    index = next;
                }
                return root;
            };
            const union = (left, right) => {
                const leftRoot = findRoot(left);
                const rightRoot = findRoot(right);
                if (leftRoot !== rightRoot) parent[rightRoot] = leftRoot;
            };
            for (const [key, connection] of directedConnections) {
                const [from, to] = key.split(':').map(Number);
                if (preserveNativeTopology) {
                    if (from !== to) union(from, to);
                    continue;
                }
                const reverse = directedConnections.get(`${to}:${from}`);
                if (!reverse) {
                    errors.push(`navGrid edge ${from}->${to} has no reciprocal connection.`);
                } else if (reverse.edgeType !== connection.edgeType || reverse.dist !== connection.dist) {
                    errors.push(`navGrid edge ${from}<->${to} has inconsistent reciprocal type or distance.`);
                } else if (from < to) {
                    union(from, to);
                }
            }
            const islandByComponent = new Map();
            const componentByIsland = new Map();
            nodes.forEach((node, index) => {
                const islandId = Array.isArray(node) ? node[1] : node && node.islandId;
                if (!Number.isInteger(islandId) || islandId < 0) return;
                const component = findRoot(index);
                if (islandByComponent.has(component) && islandByComponent.get(component) !== islandId) {
                    errors.push(`navGrid connected component containing node ${index} has inconsistent island IDs.`);
                } else {
                    islandByComponent.set(component, islandId);
                }
                if (componentByIsland.has(islandId) && componentByIsland.get(islandId) !== component) {
                    errors.push(`navGrid island ID ${islandId} is reused by disconnected components.`);
                } else {
                    componentByIsland.set(islandId, component);
                }
            });
        }
    }

    // 5. Arbitrary Placement Isolation / Draft Quarantine Verification
    // Check root for unsupported runtime object fields
    const unsupportedRootKeys = ['objects', 'vehicles', 'units', 'spawns', 'placedObjects', 'entities'];
    unsupportedRootKeys.forEach(key => {
        if (plan[key] !== undefined) {
            errors.push(`Root property "${key}" is unsupported in Antistasi Ultimate map plans. Arbitrary placements must be kept strictly inside "draftMetadata.${key}" to prevent runtime config corruption.`);
        }
    });

    const draftPlacements = plan.draftMetadata && Array.isArray(plan.draftMetadata.customPlacements)
        ? plan.draftMetadata.customPlacements.length
        : 0;

    const summary = {
        targetWorld: plan.targetWorld || '',
        populationTownCount: (mapInfo && Array.isArray(mapInfo.population)) ? mapInfo.population.length : 0,
        disabledTownsCount: (mapInfo && Array.isArray(mapInfo.disabledTowns)) ? mapInfo.disabledTowns.length : 0,
        antennasCount: (mapInfo && Array.isArray(mapInfo.antennas)) ? mapInfo.antennas.length : 0,
        antennasBlacklistCount: (mapInfo && Array.isArray(mapInfo.antennasBlacklistIndex)) ? mapInfo.antennasBlacklistIndex.length : 0,
        banksCount: (mapInfo && Array.isArray(mapInfo.banks)) ? mapInfo.banks.length : 0,
        mrkCSATCount: (mapInfo && Array.isArray(mapInfo.garrison) && Array.isArray(mapInfo.garrison[1])) ? mapInfo.garrison[1].length : 0,
        controlsCSATCount: (mapInfo && Array.isArray(mapInfo.garrison) && Array.isArray(mapInfo.garrison[3])) ? mapInfo.garrison[3].length : 0,
        fuelStationTypesCount: (mapInfo && Array.isArray(mapInfo.fuelStationTypes)) ? mapInfo.fuelStationTypes.length : 0,
        milAdministrationsCount: (mapInfo && Array.isArray(mapInfo.milAdministrations)) ? mapInfo.milAdministrations.length : 0,
        climate: (mapInfo && mapInfo.climate) || '',
        buildObjectsCount: (mapInfo && Array.isArray(mapInfo.buildObjects)) ? mapInfo.buildObjects.length : 0,
        navGridNodesCount: nodeCount,
        draftPlacementsCount: draftPlacements
    };

    return {
        valid: errors.length === 0,
        errors,
        warnings,
        summary
    };
}

module.exports = {
    validateMapPlan,
    isValid3DPosition
};
