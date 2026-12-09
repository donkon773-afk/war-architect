'use strict';

const { validateNavGrid } = require('./navgrid-generator');
const crypto = require('node:crypto');

// Native Altis v12.0.3 is ~400 KB and has more than 5,000 nodes. These limits
// are deliberately independent of the smaller explicit-graph authoring API.
const LIMITS = Object.freeze({ rawBytes: 2_000_000, headerBytes: 65_536, tokens: 1_000_000, nodes: 50_000, directedEdges: 200_000, depth: 8 });
const WORLD_ID = /^[a-z_][a-z0-9_]*$/i;
const NUMBER = /-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?/y;

function fail(message) {
  throw new TypeError(`Invalid A3U NavGrid SQF: ${message}`);
}

function parseLiteralArray(source, limits = LIMITS) {
  let offset = 0;
  let tokenCount = 0;
  const skipWhitespace = () => { while (/\s/.test(source[offset] || '') && offset < source.length) offset++; };
  const countToken = () => {
    tokenCount++;
    if (tokenCount > limits.tokens) fail(`token count exceeds ${limits.tokens}.`);
  };
  const parseValue = depth => {
    if (depth > limits.depth) fail(`nesting depth exceeds ${limits.depth}.`);
    skipWhitespace();
    countToken();
    const char = source[offset];
    if (char === '[') {
      offset++;
      const array = [];
      skipWhitespace();
      if (source[offset] === ']') { offset++; return array; }
      while (offset < source.length) {
        array.push(parseValue(depth + 1));
        skipWhitespace();
        if (source[offset] === ']') { offset++; return array; }
        if (source[offset] !== ',') fail(`expected ',' or ']' at byte ${offset}.`);
        offset++;
        skipWhitespace();
        if (source[offset] === ']') fail(`trailing commas are not supported at byte ${offset}.`);
      }
      fail('unterminated array.');
    }
    if (source.startsWith('true', offset) && !/[A-Za-z0-9_]/.test(source[offset + 4] || '')) { offset += 4; return true; }
    if (source.startsWith('false', offset) && !/[A-Za-z0-9_]/.test(source[offset + 5] || '')) { offset += 5; return false; }
    NUMBER.lastIndex = offset;
    const match = NUMBER.exec(source);
    if (match) {
      offset = NUMBER.lastIndex;
      const value = Number(match[0]);
      if (!Number.isFinite(value)) fail(`non-finite number at byte ${match.index}.`);
      return value;
    }
    fail(`unsupported token at byte ${offset}; only arrays, finite numbers, and booleans are allowed.`);
  };

  const value = parseValue(0);
  skipWhitespace();
  if (offset !== source.length) fail(`unexpected content after navGrid literal at byte ${offset}.`);
  return { value, tokenCount };
}

function importNavGridSqf(sourceSqf, expectedWorldId, { generatedAt = new Date().toISOString() } = {}) {
  if (typeof sourceSqf !== 'string') fail('sourceSqf must be a string.');
  if (Buffer.byteLength(sourceSqf, 'utf8') > LIMITS.rawBytes) fail(`raw source exceeds ${LIMITS.rawBytes} bytes.`);
  if (typeof expectedWorldId !== 'string' || !WORLD_ID.test(expectedWorldId.trim())) fail('expected worldId must be an explicit Arma world ID.');
  const worldId = expectedWorldId.trim().toLowerCase();

  let prefixOffset = 0;
  const sourceMetadataHeaders = [];
  let headerBytes = 0;
  while (true) {
    const headerMatch = /^\s*\/\*([\s\S]*?)\*\/\s*/.exec(sourceSqf.slice(prefixOffset));
    if (!headerMatch) break;
    headerBytes += Buffer.byteLength(headerMatch[1], 'utf8');
    if (headerBytes > LIMITS.headerBytes) fail(`metadata headers exceed ${LIMITS.headerBytes} bytes.`);
    let sourceMetadata;
    try { sourceMetadata = JSON.parse(headerMatch[1]); } catch { fail('metadata header is not valid JSON.'); }
    if (!sourceMetadata || Array.isArray(sourceMetadata) || typeof sourceMetadata !== 'object') fail('metadata header must be a JSON object.');
    if (typeof sourceMetadata.worldName !== 'string' || sourceMetadata.worldName.trim().toLowerCase() !== worldId) {
      fail(`header worldName must match expected worldId "${worldId}".`);
    }
    sourceMetadataHeaders.push(sourceMetadata);
    prefixOffset += headerMatch[0].length;
  }
  if (sourceMetadataHeaders.length === 0) fail('at least one bounded JSON metadata header comment is required.');
  const sourceMetadata = sourceMetadataHeaders[sourceMetadataHeaders.length - 1];

  const assignment = /^navGrid\s*=\s*/.exec(sourceSqf.slice(prefixOffset));
  if (!assignment) fail('expected one navGrid assignment after the metadata header.');
  const bodyStart = prefixOffset + assignment[0].length;
  const remainder = sourceSqf.slice(bodyStart);
  const semicolon = /;\s*$/.exec(remainder);
  if (!semicolon) fail('expected a single trailing semicolon.');
  const literal = remainder.slice(0, semicolon.index);
  const { value: nodes, tokenCount } = parseLiteralArray(literal);
  if (tokenCount > LIMITS.tokens) fail(`token count exceeds ${LIMITS.tokens}.`);
  if (!Array.isArray(nodes)) fail('navGrid assignment must contain an array.');
  if (nodes.length > LIMITS.nodes) fail(`node count exceeds ${LIMITS.nodes}.`);
  let directedEdges = 0;
  for (const node of nodes) {
    if (Array.isArray(node) && Array.isArray(node[3])) directedEdges += node[3].length;
    if (directedEdges > LIMITS.directedEdges) fail(`directed edge count exceeds ${LIMITS.directedEdges}.`);
  }

  const importedAt = generatedAt;
  if (typeof importedAt !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(importedAt) || new Date(importedAt).toISOString() !== importedAt) {
    fail('generatedAt must be a canonical UTC ISO timestamp.');
  }
  const navGrid = {
    metadata: {
      systemTimeUCT_G: importedAt,
      worldName: worldId,
      generator: 'Architect War A3U NavGrid importer',
      StreetArtist_Config: {
        fileVersion: Number.isInteger(sourceMetadata.StreetArtist_Config?.fileVersion) ? sourceMetadata.StreetArtist_Config.fileVersion : 1,
        clearOld: typeof sourceMetadata.StreetArtist_Config?.clearOld === 'boolean' ? sourceMetadata.StreetArtist_Config.clearOld : true,
        generator: 'Architect War A3U NavGrid literal importer'
      }
    },
    nodes,
    nativeSource: {
      format: 'A3U-navGrid-sqf-literal',
      sourceSha256: crypto.createHash('sha256').update(sourceSqf, 'utf8').digest('hex'),
      graphSha256: crypto.createHash('sha256').update(JSON.stringify(nodes)).digest('hex')
    }
  };
  const validation = validateNavGrid(worldId, navGrid);
  if (!validation.valid) fail(`graph validation failed: ${validation.errors.join('; ')}`);
  return {
    navGrid,
    provenance: {
      format: 'A3U-navGrid-sqf-literal',
      sourceMetadata,
      sourceMetadataHeaders,
      importedAt,
      counts: { nodes: nodes.length, directedEdges }
    }
  };
}

module.exports = { importNavGridSqf, NAVGRID_SQF_IMPORT_LIMITS: LIMITS };
