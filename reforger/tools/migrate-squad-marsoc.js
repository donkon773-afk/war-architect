'use strict';

// Copies the player's campaign into a NEW save slot and replaces only the nine
// original vanilla squad members with their RHS USMC MARSOC role equivalents.
// The source saves are never written. Migrated members keep id, name, position,
// health, orders and team; their old vanilla gear is not copied, so the game
// issues the native MARSOC loadout (and the sapper kit) on first load.
//
//   node tools/migrate-squad-marsoc.js [--slot marsoc] [--include-player] [--dry-run]
//   node tools/migrate-squad-marsoc.js --source-root <dir> --target-root <dir>   (tests)

const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { validateSnapshot, emptyEquipment, emptySnapshot, createWorldService } = require('../bridge/world-service');

const MARSOC = 'Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/';
const ROLE_MAP = new Map([
  ['{3726077BE60962FF}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_RTO.et', '{C0FF3E29DD8E8D51}' + MARSOC + 'Character_RHS_USMC_MARSOC_RTO.et'],
  ['{C9E4FEAF5AAC8D8C}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Medic.et', '{1CE48B40E06B1DEE}' + MARSOC + 'Character_RHS_USMC_MARSOC_Medic.et'],
  ['{AE63E4B79FB45DD1}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Sapper.et', '{1FA45046DA1FC409}' + MARSOC + 'Character_RHS_USMC_MARSOC_Rifleman.et'],
  ['{1623EA3AEFACA0E4}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_MG.et', '{6BC95A05D1783577}' + MARSOC + 'Character_RHS_USMC_MARSOC_MG.et'],
  ['{84029128FA6F6BB9}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_GL.et', '{340BFA3E488048BE}' + MARSOC + 'Character_RHS_USMC_MARSOC_GL.et'],
  ['{ADC2DE949F566202}Prefabs/Characters/Factions/BLUFOR/US_Army/GreenBerets/Character_US_SF_Sharpshooter.et', '{C5746D78F7E68FE6}' + MARSOC + 'Character_RHS_USMC_MARSOC_Spotter.et'],
  ['{27BF1FF235DD6036}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_LAT.et', '{7269658016EE9DCA}' + MARSOC + 'Character_RHS_USMC_MARSOC_LAT.et'],
  ['{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et', '{1FA45046DA1FC409}' + MARSOC + 'Character_RHS_USMC_MARSOC_Rifleman.et'],
  ['{371FD0F920B600DD}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Scout.et', '{E65AE41D857BDBC6}' + MARSOC + 'Character_RHS_USMC_MARSOC_Scout.et']
]);
const LEADER = '{EB4F847EEDFF4FCB}' + MARSOC + 'Character_RHS_USMC_MARSOC_SL.et';
const SLOT = /^[a-z0-9][a-z0-9-]{0,31}$/;

const sha = buffer => createHash('sha256').update(buffer).digest('hex');
function fail(message) { const error = new Error(message); error.code = 'MIGRATION_REFUSED'; throw error; }

function parseArgs(argv) {
  const options = { slot: 'marsoc', includePlayer: false, dryRun: false, sourceRoot: null, targetRoot: null };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--slot') options.slot = argv[++i];
    else if (arg === '--include-player') options.includePlayer = true;
    else if (arg === '--dry-run') options.dryRun = true;
    else if (arg === '--source-root') options.sourceRoot = argv[++i];
    else if (arg === '--target-root') options.targetRoot = argv[++i];
    else fail(`Unknown argument ${arg}`);
  }
  if (!SLOT.test(options.slot || '')) fail('Slot name must be 1-32 lowercase letters, digits or hyphens');
  return options;
}

// Pure transformation of one validated snapshot; returns the new snapshot and a change list.
function migrateSnapshot(snapshot, { includePlayer = false } = {}) {
  const source = validateSnapshot(snapshot);
  const changes = [];
  const entities = source.entities.map(entity => {
    const target = ROLE_MAP.get(entity.prefab);
    // Only the original squad: purchased infantry carries a reservation id.
    if (entity.kind !== 'squad' || entity.reservationId || !target) return entity;
    changes.push({ id: entity.id, name: entity.name, from: entity.prefab, to: target, droppedItems: entity.equipment.items.length });
    return { ...entity, prefab: target, equipment: emptyEquipment() };
  });
  const result = { ...source, entities };
  if (includePlayer) {
    changes.push({ id: 'PLAYER', from: source.playerPrefab || '(legacy sergeant)', to: LEADER, droppedItems: source.playerEquipment.items.length });
    result.playerPrefab = LEADER;
    result.playerEquipment = emptyEquipment();
  }
  return { snapshot: validateSnapshot(result), changes };
}

function listJson(directory) {
  if (!fs.existsSync(directory)) return [];
  return fs.readdirSync(directory).filter(name => name.endsWith('.json'));
}

async function migrate(options) {
  const root = path.resolve(__dirname, '..');
  const runtime = path.join(root, 'runtime');
  const sourceRoot = path.resolve(options.sourceRoot || runtime);
  const targetRoot = path.resolve(options.targetRoot || runtime);
  const sources = { world: path.join(sourceRoot, 'player-world-saves'), campaign: path.join(sourceRoot, 'player-saves') };
  const targets = { world: path.join(targetRoot, `player-world-saves-${options.slot}`), campaign: path.join(targetRoot, `player-saves-${options.slot}`) };
  for (const directory of Object.values(targets)) if (fs.existsSync(directory)) fail(`Target slot already exists and is never overwritten: ${directory}`);
  const worldFiles = listJson(sources.world);
  if (!worldFiles.length) fail(`No world save in ${sources.world}`);
  const before = new Map();
  for (const [kind, directory] of Object.entries(sources)) {
    for (const name of fs.readdirSync(directory)) {
      const file = path.join(directory, name);
      if (fs.statSync(file).isFile()) before.set(file, sha(fs.readFileSync(file)));
    }
    void kind;
  }
  const report = { createdAt: new Date().toISOString(), slot: options.slot, sources, targets, includePlayer: options.includePlayer, worlds: [], campaignFiles: [], sourceHashes: Object.fromEntries(before) };
  const staged = [];
  for (const name of worldFiles) {
    const raw = fs.readFileSync(path.join(sources.world, name));
    const document = JSON.parse(raw.toString('utf8'));
    if (document.schema !== 'reforger-world-service' || !document.snapshot) fail(`Unexpected world document ${name}`);
    const { snapshot, changes } = migrateSnapshot(document.snapshot, options);
    // A fresh ledger: retries of the original slot never apply to the copy.
    const migrated = { ...document, snapshot, requests: [] };
    report.worlds.push({ file: name, mapId: document.mapId, sessionId: document.sessionId, revision: document.revision, changes });
    staged.push({ name, migrated });
  }
  if (options.dryRun) return { ...report, dryRun: true };
  fs.mkdirSync(targets.world, { recursive: true });
  fs.mkdirSync(targets.campaign, { recursive: true });
  for (const { name, migrated } of staged) {
    const temporary = path.join(targets.world, `${name}.tmp`);
    fs.writeFileSync(temporary, JSON.stringify(migrated), { flag: 'wx' });
    fs.renameSync(temporary, path.join(targets.world, name));
  }
  for (const name of listJson(sources.campaign)) {
    const from = path.join(sources.campaign, name);
    const to = path.join(targets.campaign, name);
    fs.copyFileSync(from, to, fs.constants.COPYFILE_EXCL);
    if (sha(fs.readFileSync(from)) !== sha(fs.readFileSync(to))) fail(`Campaign copy differs: ${name}`);
    report.campaignFiles.push(name);
  }
  // Load the copy exactly as the bridge would.
  const service = createWorldService({ storageDir: targets.world });
  for (const world of report.worlds) {
    const loaded = await service.handle({ requestId: 'migration-verify', sessionId: world.sessionId, mapId: world.mapId, action: 'LOAD', expectedRevision: 0, snapshot: emptySnapshot() });
    if (!loaded.ok || !loaded.worldExists) fail(`Migrated world did not load: ${world.file}`);
    for (const change of world.changes) {
      if (change.id === 'PLAYER') { if (loaded.snapshot.playerPrefab !== change.to) fail('Migrated player body was not loaded'); continue; }
      const entity = loaded.snapshot.entities.find(item => item.id === change.id);
      if (!entity || entity.prefab !== change.to || entity.equipment.captured) fail(`Migrated member was not loaded: ${change.id}`);
    }
    world.verifiedLoad = true;
  }
  for (const [file, hash] of before) if (sha(fs.readFileSync(file)) !== hash) fail(`Source save changed during migration: ${file}`);
  report.sourcesUnchanged = true;
  fs.writeFileSync(path.join(targets.world, 'migration-report.json'), JSON.stringify(report, null, 2), { flag: 'wx' });
  return report;
}

module.exports = { migrateSnapshot, migrate, ROLE_MAP, LEADER };

if (require.main === module) {
  migrate(parseArgs(process.argv.slice(2)))
    .then(report => {
      for (const world of report.worlds) {
        console.log(`${world.mapId}: ${world.changes.length} change(s)${report.dryRun ? ' (dry run)' : ', copy verified by LOAD'}`);
        for (const change of world.changes) console.log(`  ${change.name || change.id}: ${change.from.split('/').pop()} -> ${change.to.split('/').pop()}; vanilla items not copied: ${change.droppedItems}`);
      }
      if (!report.dryRun) console.log(`Slot "${report.slot}" created; source saves unchanged (SHA-256 verified).`);
    })
    .catch(error => { console.error(error.message); process.exit(1); });
}
