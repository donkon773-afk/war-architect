'use strict';

const { isValid3DPosition, validateMapPlan } = require('./validator');
const { createEmptyMapPlan } = require('./schema');

const WORLD_ID = /^[a-z_][a-z0-9_]*$/i;
const MAX_CELLS = 5000;
const MAX_EDGES = 10000;
const MAX_COORDINATE_ABS = 10_000_000;
const MAX_EDGE_DISTANCE = 10_000_000;
const A3U_ROAD_TYPES = new Set([0, 1, 2]);

function isCanonicalIsoTimestamp(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value)) return false;
  try { return new Date(value).toISOString() === value; } catch { return false; }
}

function requireWorldId(worldId) {
  if (typeof worldId !== 'string' || !WORLD_ID.test(worldId.trim())) {
    throw new TypeError('worldId must be an explicit Arma world ID.');
  }
  return worldId.trim().toLowerCase();
}

/**
 * Build an A3U-compatible NavGrid from explicitly supplied passable cells and
 * edges. This does not inspect terrain or infer roads from editor notes.
 *
 * cells: [{ id, position: [x,y,z] }]
 * edges: [{ from, to, roadType, distanceMeters }]
 */
function generateNavGrid({ worldId, passableCells, passableEdges, generatedAt = new Date().toISOString() } = {}) {
  const targetWorld = requireWorldId(worldId);
  if (!Array.isArray(passableCells) || passableCells.length === 0) {
    throw new TypeError('passableCells must contain at least one explicit cell.');
  }
  if (!Array.isArray(passableEdges)) {
    throw new TypeError('passableEdges must be an array; use [] for isolated cells.');
  }
  if (!isCanonicalIsoTimestamp(generatedAt)) {
    throw new TypeError('generatedAt must be a canonical UTC ISO timestamp.');
  }
  if (passableCells.length > MAX_CELLS) {
    throw new RangeError(`passableCells cannot exceed ${MAX_CELLS} entries.`);
  }
  if (passableEdges.length > MAX_EDGES) {
    throw new RangeError(`passableEdges cannot exceed ${MAX_EDGES} entries.`);
  }

  const ids = new Map();
  const normalizedCells = passableCells.map((cell, index) => {
    if (!cell || typeof cell !== 'object' || Array.isArray(cell)) throw new TypeError(`passableCells[${index}] must be an object.`);
    const { id, position } = cell;
    const unknownKeys = Object.keys(cell).filter(key => !['id', 'position'].includes(key));
    if (unknownKeys.length) throw new TypeError(`passableCells[${index}] contains unsupported fields: ${unknownKeys.join(', ')}.`);
    if (typeof id !== 'string' || !id.trim()) throw new TypeError(`passableCells[${index}].id must be a non-empty string.`);
    if (ids.has(id)) throw new TypeError(`Duplicate passable cell id "${id}".`);
    if (!isValid3DPosition(position) || position.some(value => Math.abs(value) > MAX_COORDINATE_ABS)) throw new TypeError(`passableCells[${index}].position must be finite [x,y,z] within the coordinate bound.`);
    ids.set(id, index);
    return { id, position: [...position] };
  });

  const adjacency = normalizedCells.map(() => []);
  const edgeKeys = new Set();
  for (let i = 0; i < passableEdges.length; i++) {
    const edge = passableEdges[i];
    if (!edge || typeof edge !== 'object' || Array.isArray(edge)) throw new TypeError(`passableEdges[${i}] must be an object.`);
    const { from, to, roadType, distanceMeters } = edge;
    const unknownKeys = Object.keys(edge).filter(key => !['from', 'to', 'roadType', 'distanceMeters'].includes(key));
    if (unknownKeys.length) throw new TypeError(`passableEdges[${i}] contains unsupported fields: ${unknownKeys.join(', ')}.`);
    const fromIndex = ids.get(from);
    const toIndex = ids.get(to);
    if (fromIndex === undefined || toIndex === undefined) throw new TypeError(`passableEdges[${i}] references an unknown cell.`);
    if (fromIndex === toIndex) throw new TypeError(`passableEdges[${i}] cannot connect a cell to itself.`);
    if (!Number.isInteger(roadType) || !A3U_ROAD_TYPES.has(roadType)) throw new TypeError(`passableEdges[${i}].roadType must be an A3U enum: 0 (TRACK), 1 (ROAD), or 2 (MAIN ROAD).`);
    if (typeof distanceMeters !== 'number' || !Number.isFinite(distanceMeters) || distanceMeters <= 0 || distanceMeters > MAX_EDGE_DISTANCE) {
      throw new TypeError(`passableEdges[${i}].distanceMeters must be a positive finite number within the distance bound.`);
    }
    const key = fromIndex < toIndex ? `${fromIndex}:${toIndex}` : `${toIndex}:${fromIndex}`;
    if (edgeKeys.has(key)) throw new TypeError(`Duplicate undirected passable edge between "${from}" and "${to}".`);
    edgeKeys.add(key);
    adjacency[fromIndex].push([toIndex, roadType, distanceMeters]);
    adjacency[toIndex].push([fromIndex, roadType, distanceMeters]);
  }

  // Assign stable A3U island IDs by connected component. Component IDs follow
  // the first cell index in each component, independent of edge input order.
  const islandIds = Array(normalizedCells.length).fill(-1);
  let nextIslandId = 0;
  for (let start = 0; start < normalizedCells.length; start++) {
    if (islandIds[start] !== -1) continue;
    islandIds[start] = nextIslandId;
    const pending = [start];
    while (pending.length) {
      const current = pending.pop();
      const neighbors = adjacency[current].map(connection => connection[0]).sort((a, b) => a - b);
      for (const neighbor of neighbors) {
        if (islandIds[neighbor] !== -1) continue;
        islandIds[neighbor] = nextIslandId;
        pending.push(neighbor);
      }
    }
    nextIslandId++;
  }

  const nodes = normalizedCells.map((cell, index) => {
    const connections = adjacency[index].sort((a, b) => a[0] - b[0]);
    return [cell.position, islandIds[index], connections.length > 2, connections];
  });

  const navGrid = {
    metadata: {
      systemTimeUCT_G: generatedAt,
      worldName: targetWorld,
      generator: 'Architect War explicit passable-cell graph v2',
      inputKind: 'explicit-passable-cells-edges',
      config: { fileVersion: 1, clearOld: true }
    },
    nodes
  };

  const validation = validateNavGrid(targetWorld, navGrid);
  if (!validation.valid) {
    const error = new Error(`Generated NavGrid failed validation: ${validation.errors.join('; ')}`);
    error.validation = validation;
    throw error;
  }
  return navGrid;
}

function validateNavGrid(worldId, navGrid) {
  const targetWorld = requireWorldId(worldId);
  const plan = createEmptyMapPlan(targetWorld);
  plan.navGrid = navGrid;
  return validateMapPlan(plan);
}

module.exports = { generateNavGrid, validateNavGrid };
