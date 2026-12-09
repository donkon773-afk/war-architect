'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { previewControlCenterPlan, previewControlCenterRequest } = require('../control-center/antistasi-a3ue-preview');
const { createEmptyMapPlan, exportMapPlan, generateNavGrid, importNavGridSqf, validateNavGrid } = require('../a3ue-extender/addons/maps');

const ALTIS_NAVGRID_FIXTURE = path.join(process.env.LOCALAPPDATA || 'C:/Users/Admin/AppData/Local', 'Temp', 'AW_A3AU_v12.0.3', 'A3A', 'addons', 'maps', 'Antistasi_Altis.Altis', 'navGrid.sqf');

function samplePlan(overrides = {}) {
  return {
    version: 1,
    id: '79cf46bc-7201-49dc-92ec-6472f38daa8b',
    revision: 3,
    status: 'draft',
    title: 'Altis <script>"quoted"</script>',
    map: 'Altis',
    mapWidth: 30000,
    mapHeight: 30000,
    layers: [{ id: '786b04c1-9036-4580-a005-4d38d2438d8b', name: 'Main', visible: true }],
    markers: [{
      id: 'f08e232a-8cb2-4b31-97a3-c1c7f550abca',
      layerId: '786b04c1-9036-4580-a005-4d38d2438d8b',
      name: 'Secret test point',
      category: 'objective-note',
      x: 12000,
      y: 15000,
      note: 'class CfgPatches { units[] = {"B_Heli_Light_01_F"}; };'
    }],
    ...overrides
  };
}

test('Control Center preview keeps arbitrary markers only in draft metadata', () => {
  const preview = previewControlCenterPlan(samplePlan());
  const emittedFiles = preview.files.map(file => file.content).join('\n');

  assert.equal(preview.targetWorld, 'altis');
  assert.equal(preview.source.id, '79cf46bc-7201-49dc-92ec-6472f38daa8b');
  assert.equal(preview.source.revision, 3);
  assert.equal(preview.validation.valid, true);
  assert.equal(preview.draftMetadata.unassignedMarkers.length, 1);
  assert.equal(preview.draftMetadata.unassignedMarkers[0].position2D[0], 12000);
  assert.match(preview.draftMetadata.unassignedMarkers[0].note, /CfgPatches/);

  assert.doesNotMatch(emittedFiles, /Secret test point|B_Heli_Light_01_F|12000|15000/);
  assert.match(emittedFiles, /class altis/);
  assert.match(emittedFiles, /navGrid = \[\];/);
  assert.ok(preview.warnings.some(warning => /не создают объекты или игровые точки/.test(warning)));
  assert.ok(preview.warnings.some(warning => /не подтверждает, что указанные клетки/.test(warning)));
});

test('NavGrid generation emits a reciprocal graph only from explicit passable cells and edges', () => {
  const navGrid = generateNavGrid({
    worldId: 'Altis',
    generatedAt: '2026-10-29T00:00:00.000Z',
    passableCells: [
      { id: 'west', position: [10, 20, 0] },
      { id: 'center', position: [100, 20, 0] },
      { id: 'north', position: [100, 120, 0] },
      { id: 'east', position: [200, 20, 0] }
    ],
    passableEdges: [
      { from: 'west', to: 'center', roadType: 1, distanceMeters: 90 },
      { from: 'center', to: 'north', roadType: 2, distanceMeters: 100 },
      { from: 'center', to: 'east', roadType: 1, distanceMeters: 100 }
    ]
  });

  assert.equal(navGrid.metadata.worldName, 'altis');
  assert.equal(navGrid.metadata.inputKind, 'explicit-passable-cells-edges');
  assert.equal(navGrid.nodes.length, 4);
  assert.deepEqual(navGrid.nodes[1], [[100, 20, 0], 0, true, [[0, 1, 90], [2, 2, 100], [3, 1, 100]]]);
  assert.deepEqual(navGrid.nodes[0][3], [[1, 1, 90]]);
  assert.equal(validateNavGrid('altis', navGrid).valid, true);
});

test('NavGrid rejects world mismatch, unknown cells, and duplicate undirected edges', () => {
  const base = {
    passableCells: [
      { id: 'a', position: [0, 0, 0] },
      { id: 'b', position: [10, 0, 0] }
    ],
    passableEdges: [{ from: 'a', to: 'b', roadType: 1, distanceMeters: 10 }]
  };
  assert.throws(() => generateNavGrid({ ...base, worldId: 'Altis', passableEdges: [{ ...base.passableEdges[0], to: 'missing' }] }), /unknown cell/);
  assert.throws(() => generateNavGrid({ ...base, worldId: 'Altis', passableEdges: [...base.passableEdges, { ...base.passableEdges[0], from: 'b', to: 'a' }] }), /Duplicate undirected/);
  const mismatch = validateNavGrid('Stratis', generateNavGrid({ ...base, worldId: 'Altis' }));
  assert.equal(mismatch.valid, false);
  assert.ok(mismatch.errors.some(error => /must match the explicit targetWorld/.test(error)));
  assert.throws(() => generateNavGrid({ ...base, worldId: 'Altis', generatedAt: '2026-02-30T00:00:00.000Z' }), /canonical UTC ISO timestamp/);
  assert.throws(() => generateNavGrid({ ...base, worldId: 'Altis', passableCells: Array.from({ length: 5001 }, (_, i) => ({ id: `cell-${i}`, position: [i, 0, 0] })) }), /cannot exceed 5000/);
  assert.throws(() => generateNavGrid({ ...base, worldId: 'Altis', passableEdges: [{ from: 'a', to: 'b', roadType: 3, distanceMeters: 10 }] }), /A3U enum/);
});

test('NavGrid generator assigns stable A3U island IDs to disconnected road components', () => {
  const input = {
    worldId: 'Altis',
    passableCells: [
      { id: 'a', position: [0, 0, 0] }, { id: 'b', position: [10, 0, 0] },
      { id: 'c', position: [20, 0, 0] }, { id: 'd', position: [100, 0, 0] },
      { id: 'e', position: [110, 0, 0] }
    ],
    passableEdges: [
      { from: 'b', to: 'c', roadType: 0, distanceMeters: 10 },
      { from: 'a', to: 'b', roadType: 1, distanceMeters: 10 },
      { from: 'd', to: 'e', roadType: 2, distanceMeters: 10 }
    ]
  };
  const grid = generateNavGrid(input);
  assert.deepEqual(grid.nodes.map(node => node[1]), [0, 0, 0, 1, 1]);
  assert.deepEqual(generateNavGrid({ ...input, passableEdges: [...input.passableEdges].reverse() }).nodes, grid.nodes);
  assert.equal(validateNavGrid('Altis', grid).valid, true);
  const sqf = exportMapPlan(Object.assign(createEmptyMapPlan('altis'), { navGrid: grid })).navGridSqf;
  assert.match(sqf, /\[\s*\[0,0,0\],\s*0,\s*false,\s*\[\[1,1,10\]\]/);
  assert.match(sqf, /\[1,0,10\]/);
  assert.match(sqf, /\[4,2,10\]/);
});

test('Control Center only emits a NavGrid for an explicit matching world graph; notes stay quarantined', () => {
  const passableCells = [
    { id: 'road-a', position: [1, 2, 0] },
    { id: 'road-b', position: [4, 6, 0] }
  ];
  const passableEdges = [{ from: 'road-a', to: 'road-b', roadType: 1, distanceMeters: 5 }];
  const preview = previewControlCenterPlan(samplePlan(), { navGridInput: { worldId: 'Altis', passableCells, passableEdges } });
  const navFile = preview.files.find(file => file.path === 'altis/navGrid.sqf').content;
  assert.match(navFile, /\[1,2,0\]/);
  assert.match(navFile, /\[4,6,0\]/);
  assert.doesNotMatch(navFile, /12000|15000|Secret test point|B_Heli_Light_01_F/);
  assert.equal(preview.draftMetadata.unassignedMarkers.length, 1);
  assert.throws(() => previewControlCenterPlan(samplePlan(), { navGridInput: { worldId: 'Stratis', passableCells, passableEdges } }), /должен точно совпадать/);
});

test('export rejects asymmetric hand-authored NavGrid edges', () => {
  const plan = createEmptyMapPlan('altis');
  plan.navGrid = {
    metadata: { worldName: 'altis' },
    nodes: [
      [[0, 0, 0], 1, false, [[1, 1, 10]]],
      [[10, 0, 0], 1, false, []]
    ]
  };
  assert.throws(() => exportMapPlan(plan), /no reciprocal connection/);
});

test('export rejects metadata comment breakout and unsupported NavGrid metadata', () => {
  const plan = createEmptyMapPlan('altis');
  plan.navGrid.metadata.generator = 'adapter */ navGrid = []; /*';
  assert.throws(() => exportMapPlan(plan), /bounded plain text/);

  const malformedTimestamp = createEmptyMapPlan('altis');
  malformedTimestamp.navGrid.metadata.systemTimeUCT_G = '2026-02-30T00:00:00.000Z';
  assert.throws(() => exportMapPlan(malformedTimestamp), /canonical UTC ISO timestamp/);

  const injectedMetadata = createEmptyMapPlan('altis');
  injectedMetadata.navGrid.metadata.payload = '*/ navGrid = []; /*';
  assert.throws(() => exportMapPlan(injectedMetadata), /Unsupported NavGrid metadata fields/);
});

test('preview HTTP request accepts a bounded explicit NavGrid input and defaults to empty without it', () => {
  const serverSource = require('node:fs').readFileSync(require('node:path').join(__dirname, '../control-center/server.js'), 'utf8');
  assert.match(serverSource, /url\.pathname===['"]\/api\/antistasi-plan-a3ue-preview['"][\s\S]{0,180}previewControlCenterRequest\(data\)/);
  const passableCells = [
    { id: 'a', position: [1, 2, 0] },
    { id: 'b', position: [4, 6, 0] }
  ];
  const passableEdges = [{ from: 'a', to: 'b', roadType: 1, distanceMeters: 5 }];
  const response = previewControlCenterRequest({
    ...samplePlan(),
    navGridInput: { worldId: 'Altis', passableCells, passableEdges, generatedAt: '2026-10-29T00:00:00.000Z' }
  });
  const navFile = response.files.find(file => file.path === 'altis/navGrid.sqf').content;
  assert.match(navFile, /\[1,2,0\]/);
  assert.match(navFile, /\[4,6,0\]/);
  assert.equal(previewControlCenterRequest(samplePlan()).files.find(file => file.path === 'altis/navGrid.sqf').content.match(/navGrid = \[\];/) !== null, true);
  assert.throws(() => previewControlCenterRequest({
    ...samplePlan(), navGridInput: { worldId: 'Altis', passableCells, passableEdges, arbitraryMetadata: '*/ injected' }
  }), /неподдерживаемые поля/);
  assert.throws(() => previewControlCenterRequest({
    ...samplePlan(), navGridInput: { worldId: 'Altis', passableCells, passableEdges, generatedAt: '2026-10-29T00:00:00Z' }
  }), /canonical UTC ISO timestamp/);
});

test('strict A3U NavGrid literal importer preserves the real pinned Altis graph and roundtrips it', { skip: !fs.existsSync(ALTIS_NAVGRID_FIXTURE) }, () => {
  const sourceSqf = fs.readFileSync(ALTIS_NAVGRID_FIXTURE, 'utf8');
  const imported = importNavGridSqf(sourceSqf, 'Altis', { generatedAt: '2026-10-29T00:00:00.000Z' });
  assert.equal(imported.provenance.counts.nodes, 5773);
  assert.equal(imported.navGrid.nodes.length, 5773);
  assert.equal(imported.navGrid.nodes[2][1], 0);
  assert.deepEqual(imported.navGrid.nodes[2][3], [[1926, 1, 21.9199], [777, 1, 7.21875], [5414, 1, 97.6955], [2166, 1, 73.2644]]);
  assert.deepEqual(imported.provenance.sourceMetadata, JSON.parse(sourceSqf.match(/^\s*\/\*([\s\S]*?)\*\//)[1]));

  const plan = createEmptyMapPlan('altis');
  plan.navGrid = imported.navGrid;
  plan.draftMetadata.navGridImport = imported.provenance;
  const exported = exportMapPlan(plan);
  const reimported = importNavGridSqf(exported.navGridSqf, 'Altis', { generatedAt: '2026-10-29T00:00:00.000Z' });
  assert.deepEqual(reimported.navGrid.nodes, imported.navGrid.nodes);
  assert.deepEqual(exported.draftMetadata.navGridImport.sourceMetadata, imported.provenance.sourceMetadata);
  assert.match(exported.navGridSqf, /"worldName":"altis"/);
  assert.match(exported.navGridSqf, /"systemTimeUCT_G":"2026-10-29T00:00:00.000Z"/);
});

test('all pinned A3U native NavGrid files import and roundtrip without graph normalization', {
  skip: !fs.existsSync(path.dirname(ALTIS_NAVGRID_FIXTURE))
}, () => {
  const mapRoot = path.dirname(path.dirname(ALTIS_NAVGRID_FIXTURE));
  const files = [];
  const visitedDirectories = new Set();
  const visit = directory => {
    const real = fs.realpathSync(directory);
    const key = real.toLowerCase();
    if (visitedDirectories.has(key)) return;
    visitedDirectories.add(key);
    for (const name of fs.readdirSync(directory)) {
      const entry = path.join(directory, name);
      const stat = fs.statSync(entry);
      if (stat.isDirectory()) visit(entry);
      else if (name.toLowerCase() === 'navgrid.sqf') files.push(entry);
    }
  };
  visit(mapRoot);
  assert.equal(files.length, 68, 'pinned v12.0.3 native NavGrid file inventory changed');

  // Exact-file exceptions: a header mismatch is tolerated only for these six v12.0.3 files, identified by SHA-256 of the raw bytes.
  const expectedWorldHeaderMismatches = new Map([
    ['gm_weferlingen_winter', ['gm_weferlingen_summer', '672329ad8db63f20c5cde836334bd6750f8b2d9812b71d39a420973cc3afb18f']],
    ['napfwinter', ['napf', '7726db31626540cea9f127558f843880b5caa26c8246c0ec1781b45bf39ce221']],
    ['staszowwinter', ['staszow', 'cb0320ecb3a1339a7462a87fdedec63069bd4e18af5d2685065e4563776b9c6c']],
    ['tem_chernarusw', ['tem_chernarus', '02f37bce7940bb6fa0a47cf02975c6a3f72a70b5cec14fbca3e0098752aa2456']],
    ['vtf_korsac_winter', ['vtf_korsac', '571ed2b283fc7babc525a4d6462388329babff787daecdc2c3b2f65c6f707a1d']],
    ['winthera3', ['panthera3', '03192dcc2df480ffc19d75d6f75d78fc5163cbd559888abb09048733b41b0cc5']]
  ]);
  let matchingWorldImports = 0;
  let headerMismatches = 0;
  let duplicateHeaderFiles = 0;
  let selfEdges = 0;
  let duplicateDirectedEdges = 0;
  let inconsistentReversePairs = 0;
  const mismatchesSeen = new Set();

  for (const file of files) {
    const rawBytes = fs.readFileSync(file);
    const sourceSqf = rawBytes.toString('utf8');
    const folderName = path.basename(path.dirname(file));
    const expectedWorld = folderName.slice(folderName.lastIndexOf('.') + 1);
    const firstHeader = JSON.parse(sourceSqf.match(/^\s*\/\*([\s\S]*?)\*\//)[1]);
    const sourceWorld = firstHeader.worldName;
    const headers = [...sourceSqf.matchAll(/^\s*\/\*([\s\S]*?)\*\/\s*/gm)];
    if (headers.length > 1) duplicateHeaderFiles++;
    if (sourceWorld.toLowerCase() !== expectedWorld.toLowerCase()) {
      headerMismatches++;
      mismatchesSeen.add(expectedWorld.toLowerCase());
      const pinned = expectedWorldHeaderMismatches.get(expectedWorld.toLowerCase());
      assert.ok(pinned, `${folderName} is not a pinned header-mismatch exception`);
      assert.equal(sourceWorld.toLowerCase(), pinned[0], `${folderName} header identity mismatch changed`);
      assert.equal(crypto.createHash('sha256').update(rawBytes).digest('hex'), pinned[1], `${folderName} bytes differ from the pinned file`);
      assert.throws(() => importNavGridSqf(sourceSqf, expectedWorld), /header worldName must match/);
    } else {
      matchingWorldImports++;
    }

    const imported = importNavGridSqf(sourceSqf, sourceWorld);
    const plan = createEmptyMapPlan(sourceWorld.toLowerCase());
    plan.navGrid = imported.navGrid;
    plan.draftMetadata.navGridImport = imported.provenance;
    const exported = exportMapPlan(plan);
    const reimported = importNavGridSqf(exported.navGridSqf, sourceWorld, { generatedAt: '2026-10-29T00:00:00.000Z' });
    assert.deepEqual(reimported.navGrid.nodes, imported.navGrid.nodes, `${folderName} graph changed during export/import`);

    const directed = new Map();
    imported.navGrid.nodes.forEach((node, index) => {
      const seenTargets = new Set();
      for (const [target, roadType, distance] of node[3]) {
        if (target === index) selfEdges++;
        if (seenTargets.has(target)) duplicateDirectedEdges++;
        seenTargets.add(target);
        const key = `${index}:${target}`;
        if (!directed.has(key)) directed.set(key, []);
        directed.get(key).push([roadType, distance]);
      }
    });
    for (const [key, values] of directed) {
      const [from, to] = key.split(':').map(Number);
      const reverse = directed.get(`${to}:${from}`);
      if (reverse && (values[0][0] !== reverse[0][0] || values[0][1] !== reverse[0][1])) inconsistentReversePairs++;
    }
  }

  assert.equal(matchingWorldImports, 62);
  assert.equal(headerMismatches, 6);
  assert.deepEqual([...mismatchesSeen].sort(), [...expectedWorldHeaderMismatches.keys()].sort());
  assert.equal(duplicateHeaderFiles, 2);
  assert.equal(selfEdges, 1842);
  assert.equal(duplicateDirectedEdges, 3916);
  assert.equal(inconsistentReversePairs, 12);
});

test('strict A3U NavGrid literal importer rejects mismatches, code, malformed input, and excessive size', () => {
  const valid = '/*{"worldName":"altis","legacy":{"tag":"kept as data"}}*/\nnavGrid = [[[1.23456789,2,0],0,false,[[1,1,1.23456789]]],[[3,4,0],0,false,[[0,1,1.23456789]]]];';
  const parsed = importNavGridSqf(valid, 'Altis', { generatedAt: '2026-10-29T00:00:00.000Z' });
  assert.deepEqual(parsed.navGrid.nodes[0][0], [1.23456789, 2, 0]);
  assert.equal(parsed.provenance.sourceMetadata.legacy.tag, 'kept as data');
  assert.throws(() => importNavGridSqf(valid, 'Stratis'), /worldName must match/);
  assert.throws(() => importNavGridSqf(valid.replace('/*{', '/*{ invalid'), 'Altis'), /not valid JSON/);
  assert.throws(() => importNavGridSqf(valid.replace(';', '; call compile "danger";'), 'Altis'), /unexpected content|unsupported token/);
  assert.throws(() => importNavGridSqf(valid.replace('navGrid = ', 'navGrid = [] ; execVM "x"; //\nnavGrid = '), 'Altis'), /unexpected content|unsupported token/);
  assert.throws(() => importNavGridSqf('/*{"worldName":"altis"}*/ navGrid = [[[0,0,0],0,false,[[1,3,1]]],[[1,0,0],0,false,[[0,3,1]]]];', 'Altis'), /roadType must use the A3U enum/);
  assert.throws(() => importNavGridSqf(valid + ' '.repeat(2_000_000), 'Altis'), /raw source exceeds/);
  assert.throws(() => importNavGridSqf('/*{"worldName":"altis"}*/ navGrid = ' + '['.repeat(10) + '0' + ']'.repeat(10) + ';', 'Altis'), /nesting depth exceeds/);
  const tooManyNodes = '/*{"worldName":"altis"}*/ navGrid = [' + Array.from({ length: 50_001 }, () => '[[0,0,0],0,false,[]]').join(',') + '];';
  assert.throws(() => importNavGridSqf(tooManyNodes, 'Altis'), /node count exceeds 50000/);
  const tooManyEdges = '/*{"worldName":"altis"}*/ navGrid = [[[0,0,0],0,false,[' + Array.from({ length: 200_001 }, () => '[0,0,0]').join(',') + ']]];';
  assert.throws(() => importNavGridSqf(tooManyEdges, 'Altis'), /directed edge count exceeds 200000/);
});

test('native-source topology exception is bound to an unchanged validated node graph', () => {
  const source = '/*{"worldName":"altis"}*/ navGrid = [[[0,0,0],0,false,[[0,1,1]]]];';
  const imported = importNavGridSqf(source, 'Altis', { generatedAt: '2026-10-29T00:00:00.000Z' });
  const plan = createEmptyMapPlan('altis');
  plan.navGrid = imported.navGrid;
  assert.equal(exportMapPlan(plan).valid, true);

  plan.navGrid.nodes[0][3][0][2] = 2;
  assert.throws(() => exportMapPlan(plan), /nativeSource evidence is malformed or does not match/);
});

test('Control Center preview imports only strict sourceSqf for the matching map and quarantines legacy metadata', () => {
  const sourceSqf = '/*{"worldName":"altis","oldGenerator":"StreetArtist old value"}*/ navGrid = [[[1,2,0],0,false,[[1,1,4.1256789]]],[[5,2,0],0,false,[[0,1,4.1256789]]]];';
  const response = previewControlCenterRequest({
    ...samplePlan(), navGridInput: { worldId: 'Altis', sourceSqf, generatedAt: '2026-10-29T00:00:00.000Z' }
  });
  const navFile = response.files.find(file => file.path === 'altis/navGrid.sqf').content;
  assert.match(navFile, /\[1,1,4\.1256789\]/);
  assert.doesNotMatch(navFile, /oldGenerator|StreetArtist old value/);
  assert.equal(response.draftMetadata.navGridImport.sourceMetadata.oldGenerator, 'StreetArtist old value');
  assert.throws(() => previewControlCenterRequest({
    ...samplePlan(), navGridInput: { worldId: 'Stratis', sourceSqf }
  }), /точно совпадать/);
});

test('Control Center can submit a selected native NavGrid file as inert data for preview', () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const html = fs.readFileSync(path.join(__dirname, '../control-center/antistasi.html'), 'utf8');
  const ui = fs.readFileSync(path.join(__dirname, '../control-center/antistasi-plan.js'), 'utf8');
  assert.match(html, /id="a3ueNavGridFile"[^>]*type="file"/);
  assert.match(ui, /file\.size > 2_000_000/);
  assert.match(ui, /не более 2 000 000 байт/);
  assert.match(ui, /request\.navGridInput = \{ worldId: plan\.map, sourceSqf: navGridSourceSqf \}/);
  assert.match(ui, /a3ueNavGridStatus/);
});

test('object-form NavGrid nodes validate connections and reciprocal graph edges', () => {
  const plan = createEmptyMapPlan('altis');
  plan.navGrid = {
    metadata: { ...plan.navGrid.metadata },
    nodes: [
      { pos: [0, 0, 0], islandId: 0, isJunction: false, connections: [{ targetIdx: 1, roadType: 1, distance: 10 }] },
      { pos: [10, 0, 0], islandId: 0, isJunction: false, connections: [{ targetIdx: 0, roadType: 1, distance: 10 }] }
    ]
  };
  assert.equal(exportMapPlan(plan).valid, true);

  plan.navGrid.nodes[0].connections[0].distance = Infinity;
  assert.throws(() => exportMapPlan(plan), /non-negative finite number/);
  plan.navGrid.nodes[0].connections[0].distance = 10;
  plan.navGrid.nodes[0].connections[0].payload = 'ignored field';
  assert.throws(() => exportMapPlan(plan), /unsupported fields/);
  delete plan.navGrid.nodes[0].connections[0].payload;
  plan.navGrid.nodes[0].payload = 'ignored node field';
  assert.throws(() => exportMapPlan(plan), /unsupported fields/);
  delete plan.navGrid.nodes[0].payload;
  plan.navGrid.nodes[0].connections[0].distance = 10;
  plan.navGrid.nodes[1].connections = [];
  assert.throws(() => exportMapPlan(plan), /no reciprocal connection/);

  plan.navGrid.nodes[1].connections = [{ targetIdx: 0, roadType: 2, distance: 10 }];
  assert.throws(() => exportMapPlan(plan), /inconsistent reciprocal/);
});

test('NavGrid validator rejects edge crossings and reused island IDs across components', () => {
  const crossIsland = createEmptyMapPlan('altis');
  crossIsland.navGrid.nodes = [
    [[0, 0, 0], 0, false, [[1, 1, 10]]],
    [[10, 0, 0], 1, false, [[0, 1, 10]]]
  ];
  assert.throws(() => exportMapPlan(crossIsland), /inconsistent island IDs/);

  const reusedIsland = createEmptyMapPlan('altis');
  reusedIsland.navGrid.nodes = [
    [[0, 0, 0], 0, false, []],
    [[10, 0, 0], 0, false, []]
  ];
  assert.throws(() => exportMapPlan(reusedIsland), /reused by disconnected components/);
});

test('Control Center preview rejects non-Arma world names instead of guessing an ID', () => {
  assert.throws(
    () => previewControlCenterPlan(samplePlan({ map: 'Алтис (карта)' })),
    /точный world ID карты/
  );
});

test('preview sanitizes display names before emitting config text', () => {
  const preview = previewControlCenterPlan(samplePlan({ title: '"; class injected {} // <img>' + 'x'.repeat(60) }));
  const config = preview.files.find(file => file.path === 'altis/config.cpp').content;

  assert.doesNotMatch(config, /\n\s*class injected|<img|";\s*class injected/);
  assert.ok(config.includes('x'.repeat(20)));
  assert.ok(!config.includes('x'.repeat(61)));
});
