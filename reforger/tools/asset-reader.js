'use strict';
// Read-only PAC1 reader for local Enfusion packages. Never writes to installed addons.
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');

function readAt(fd, offset, length, fileSize) {
  if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(length) || offset < 0 || length < 0 || offset + length > fileSize) throw new Error('PAK read outside file bounds');
  const bytes = Buffer.alloc(length);
  if (fs.readSync(fd, bytes, 0, length, offset) !== length) throw new Error('Truncated PAK');
  return bytes;
}

function listPak(filename) {
  const fd = fs.openSync(filename, 'r');
  try {
    const size = fs.fstatSync(fd).size;
    const header = readAt(fd, 0, 12, size);
    if (header.toString('ascii', 0, 4) !== 'FORM' || header.toString('ascii', 8, 12) !== 'PAC1') throw new Error('Unsupported PAK format');
    let position = 12;
    let directory;
    while (position + 8 <= size) {
      const chunk = readAt(fd, position, 8, size);
      const length = chunk.readUInt32BE(4);
      if (position + 8 + length > size) throw new Error('PAK chunk outside file bounds');
      if (chunk.toString('ascii', 0, 4) === 'FILE') {
        if (length > 64 * 1024 * 1024) throw new Error('PAK directory exceeds reader limit');
        directory = readAt(fd, position + 8, length, size);
        break;
      }
      position += 8 + length;
    }
    if (!directory) throw new Error('PAK has no FILE directory');
    let cursor = 0;
    const entries = [];
    function take(length) {
      if (cursor + length > directory.length) throw new Error('Truncated PAK directory');
      const bytes = directory.subarray(cursor, cursor + length);
      cursor += length;
      return bytes;
    }
    function walk(parent, depth) {
      if (depth > 64) throw new Error('PAK directory nesting exceeds limit');
      const kind = take(1)[0];
      const name = take(take(1)[0]).toString('utf8');
      if (name.includes('/') || name.includes('\\') || name === '..') throw new Error('Invalid PAK entry name');
      const namePath = [parent, name].filter(Boolean).join('/');
      if (kind === 0) {
        const count = take(4).readUInt32LE(0);
        if (count > 1_000_000) throw new Error('PAK directory count exceeds limit');
        for (let index = 0; index < count; index++) walk(namePath, depth + 1);
      } else if (kind === 1) {
        const metadata = take(24);
        const offset = metadata.readUInt32LE(0);
        const packedSize = metadata.readUInt32LE(4);
        const unpackedSize = metadata.readUInt32LE(8);
        if (offset + packedSize > size) throw new Error('PAK entry outside file bounds');
        entries.push({path: namePath, offset, packedSize, unpackedSize, compression: metadata.subarray(16, 20).toString('hex')});
      } else throw new Error(`Unknown PAK entry type ${kind}`);
    }
    walk('', 0);
    if (cursor !== directory.length) throw new Error(`Unparsed PAK directory bytes: ${directory.length - cursor}`);
    return entries;
  } finally { fs.closeSync(fd); }
}

function readPakEntry(filename, resourcePath, {maximumBytes = 16 * 1024 * 1024} = {}) {
  const entry = listPak(filename).find(item => item.path.toLowerCase() === resourcePath.toLowerCase());
  if (!entry) return null;
  if (entry.packedSize > maximumBytes || entry.unpackedSize > maximumBytes) throw new Error('PAK entry exceeds read limit');
  const fd = fs.openSync(filename, 'r');
  try {
    const packed = readAt(fd, entry.offset, entry.packedSize, fs.fstatSync(fd).size);
    const bytes = entry.packedSize === entry.unpackedSize ? packed : zlib.inflateSync(packed, {maxOutputLength: maximumBytes});
    if (bytes.length !== entry.unpackedSize) throw new Error('Unpacked PAK size mismatch');
    return bytes;
  } finally { fs.closeSync(fd); }
}

function searchPackages(directory, expression) {
  const results = [];
  for (const name of fs.readdirSync(directory).filter(name => name.endsWith('.pak'))) {
    const filename = path.join(directory, name);
    for (const entry of listPak(filename)) if (expression.test(entry.path)) results.push({package: filename, ...entry});
  }
  return results;
}

function resourceGuid(rdbPath, resourcePath) {
  const data = fs.readFileSync(rdbPath);
  const needle = Buffer.from(`${resourcePath}\0`);
  let offset = data.indexOf(needle);
  while (offset >= 0) {
    if (offset >= 4 && data.readUInt32LE(offset - 4) === needle.length && offset + needle.length + 14 <= data.length) {
      // RDBC v7: resource name, uint32 flags, uint16 reserved, uint64 GUID (LE).
      return data.readBigUInt64LE(offset + needle.length + 6).toString(16).toUpperCase().padStart(16, '0');
    }
    offset = data.indexOf(needle, offset + 1);
  }
  return null;
}

module.exports = {listPak, readPakEntry, searchPackages, resourceGuid};
if (require.main === module) {
  const [command, filename, argument] = process.argv.slice(2);
  if (command === 'list') console.log(JSON.stringify(listPak(filename).filter(item => !argument || new RegExp(argument, 'i').test(item.path)), null, 2));
  else if (command === 'search') console.log(JSON.stringify(searchPackages(filename, new RegExp(argument, 'i')), null, 2));
  else if (command === 'read') {
    const bytes = readPakEntry(filename, argument);
    if (!bytes) throw new Error('Resource not found in PAK');
    process.stdout.write(bytes);
  } else if (command === 'guid') console.log(resourceGuid(filename, argument));
  else throw new Error('Usage: asset-reader.js list|search|read|guid <pak/directory/rdb> <resource/path/regex>');
}
