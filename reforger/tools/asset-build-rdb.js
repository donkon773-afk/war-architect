'use strict';
// Builds the small RDBC v7 index for this project's loose source addons.
// Format was read from installed Enfusion indexes; native loading remains the acceptance test.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const projectRoot = path.resolve(__dirname, '..');
const resourceExtensions = new Set(['.conf', '.ent', '.et', '.layer', '.layout', '.imageset', '.edds', '.emat', '.gamemat', '.strings']);

function generatedGuid(projectGuid, resourcePath, kind = 'resource') {
  return crypto.createHash('sha256').update(`FracturedFrontier2038:${kind}:${projectGuid}:${resourcePath.toLowerCase()}`).digest('hex').slice(0, 16).toUpperCase();
}

function decodeDatabase(bytes) {
  if (bytes.length < 32 || bytes.toString('ascii', 0, 4) !== 'FORM' || bytes.toString('ascii', 8, 12) !== 'RDBC' || bytes.readUInt32LE(12) !== 7) throw new Error('Not an RDBC v7 index');
  if (bytes.readUInt32BE(4) + 8 !== bytes.length || bytes.readUInt32LE(16) !== bytes.length) throw new Error('RDB length mismatch');
  const count = bytes.readUInt32LE(28);
  let offset = 32;
  const entries = [];
  for (let index = 0; index < count; index++) {
    if (offset + 4 > bytes.length) throw new Error('Truncated RDB name length');
    const nameLength = bytes.readUInt32LE(offset); offset += 4;
    if (nameLength < 1 || nameLength > 32768 || offset + nameLength + 14 > bytes.length || bytes[offset + nameLength - 1] !== 0) throw new Error('Invalid RDB name');
    const name = bytes.toString('utf8', offset, offset + nameLength - 1); offset += nameLength;
    const flags = bytes.readUInt32LE(offset); offset += 4;
    const reserved = bytes.readUInt16LE(offset); offset += 2;
    const guid = bytes.readBigUInt64LE(offset).toString(16).padStart(16, '0').toUpperCase(); offset += 8;
    const entry = {name, flags, reserved, guid};
    if (flags & 2) {
      if (offset + 8 > bytes.length) throw new Error('Truncated RDB metadata');
      entry.metaTimestamp = bytes.readUInt32LE(offset);
      entry.metaSize = bytes.readUInt32LE(offset + 4); offset += 8;
    }
    entries.push(entry);
  }
  if (offset !== bytes.length) throw new Error('Unparsed RDB bytes');
  return entries;
}

function encodeDatabase(entries) {
  const records = entries.map(entry => {
    const name = Buffer.from(`${entry.name}\0`, 'utf8');
    const bytes = Buffer.alloc(4 + name.length + 14 + ((entry.flags & 2) ? 8 : 0));
    bytes.writeUInt32LE(name.length, 0); name.copy(bytes, 4);
    let offset = 4 + name.length;
    bytes.writeUInt32LE(entry.flags, offset); offset += 4;
    bytes.writeUInt16LE(entry.reserved || 0, offset); offset += 2;
    bytes.writeBigUInt64LE(BigInt(`0x${entry.guid}`), offset); offset += 8;
    if (entry.flags & 2) {
      bytes.writeUInt32LE(entry.metaTimestamp || 0, offset);
      bytes.writeUInt32LE(entry.metaSize || 0, offset + 4);
    }
    return bytes;
  });
  const totalSize = 32 + records.reduce((sum, record) => sum + record.length, 0);
  const header = Buffer.alloc(32);
  header.write('FORM', 0); header.writeUInt32BE(totalSize - 8, 4); header.write('RDBC', 8);
  header.writeUInt32LE(7, 12); header.writeUInt32LE(totalSize, 16); header.writeUInt32LE(entries.length, 28);
  const result = Buffer.concat([header, ...records]);
  decodeDatabase(result);
  return result;
}

function buildResourceDatabase(requestedProject) {
  const addonDir = fs.realpathSync(path.resolve(requestedProject));
  const allowed = ['addon', 'takistan', 'compat-core', 'compat-wcs', 'compat-rhs'].map(name => fs.realpathSync(path.join(projectRoot, name)));
  if (!allowed.includes(addonDir)) throw new Error('RDB builder writes only to the four owned workspace source projects');
  const gproj = fs.readFileSync(path.join(addonDir, 'addon.gproj'), 'utf8');
  const projectGuid = gproj.match(/\bGUID\s+"([0-9A-Fa-f]{16})"/)?.[1];
  if (!projectGuid) throw new Error('Missing addon project GUID');
  const entries = [{name: '', flags: 5, reserved: 0, guid: '0000000000000000'}];
  const seenGuids = new Map();
  function walk(relativePath) {
    const directory = path.join(addonDir, relativePath);
    for (const item of fs.readdirSync(directory, {withFileTypes: true}).sort((a, b) => a.name.localeCompare(b.name, 'en'))) {
      if (item.name.startsWith('.') || item.name.endsWith('.meta') || /\.(rdb|pak|tmp|bak|log)$/i.test(item.name)) continue;
      if (item.isSymbolicLink()) throw new Error(`Refusing source symlink: ${item.name}`);
      const name = [relativePath, item.name].filter(Boolean).join('/');
      if (item.isDirectory()) {
        entries.push({name, flags: 5, reserved: 0, guid: generatedGuid(projectGuid, name, 'directory')});
        walk(name);
      } else if (item.isFile()) {
        const sourcePath = path.join(addonDir, name);
        if (!resourceExtensions.has(path.extname(name).toLowerCase())) {
          entries.push({name, flags: 4, reserved: 0, guid: '0000000000000000'});
          continue;
        }
        const metaPath = `${sourcePath}.meta`;
        if (!fs.existsSync(metaPath)) {
          const guid = generatedGuid(projectGuid, name);
          fs.writeFileSync(metaPath, `MetaFileClass {\n Name "{${guid}}${name}"\n}\n`, {encoding: 'utf8', flag: 'wx'});
        }
        const meta = fs.readFileSync(metaPath, 'utf8');
        const match = meta.match(/\bName\s+"\{([A-Fa-f0-9]{16})\}([^"\r\n]+)"/);
        if (!match || match[2].toLowerCase() !== name.toLowerCase()) throw new Error(`Invalid metadata name: ${name}`);
        const guid = match[1].toUpperCase();
        if (seenGuids.has(guid)) throw new Error(`Duplicate own resource GUID: ${name} and ${seenGuids.get(guid)}`);
        seenGuids.set(guid, name);
        const metaStat = fs.statSync(metaPath);
        entries.push({name, flags: 6, reserved: 0, guid, metaTimestamp: Math.floor(metaStat.mtimeMs / 1000), metaSize: metaStat.size});
      }
    }
  }
  walk('');
  const bytes = encodeDatabase(entries);
  const output = path.join(addonDir, 'resourceDatabase.rdb');
  const temporary = `${output}.tmp`;
  fs.writeFileSync(temporary, bytes);
  fs.renameSync(temporary, output);
  const verified = decodeDatabase(fs.readFileSync(output));
  return {addonDir, entries: verified.length, resources: verified.filter(entry => entry.flags === 6).map(entry => ({path: entry.name, guid: entry.guid})), bytes: bytes.length};
}

module.exports = {generatedGuid, decodeDatabase, encodeDatabase, buildResourceDatabase};
if (require.main === module) {
  if (process.argv[2] === '--inspect') console.log(JSON.stringify(decodeDatabase(fs.readFileSync(process.argv[3])), null, 2));
  else if (process.argv[2] === '--guid') console.log(generatedGuid(process.argv[3], process.argv[4]));
  else console.log(JSON.stringify(buildResourceDatabase(path.resolve(projectRoot, process.argv[2] || 'addon')), null, 2));
}
