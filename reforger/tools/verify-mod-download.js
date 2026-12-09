'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { scanAddons, MODS } = require('./preflight');
const { projectFiles } = require('./project-files');
const readJson = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));

async function digest(file, algorithm = 'sha512') {
  const hash = createHash(algorithm);
  for await (const chunk of fs.createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}

async function verifyPackage(folder, expectedId) {
  const info = readJson(path.join(folder, 'ServerData.json'));
  if (info.id?.toUpperCase() !== expectedId) throw new Error(`Unexpected mod ID in ${folder}`);
  const version = info.revision?.version;
  if (!version || info.revision.corrupted) throw new Error(`Invalid revision for ${expectedId}`);
  const projects = projectFiles(folder);
  const matchingProjects = projects.filter(name => {
    const file = path.join(folder, name);
    if (fs.statSync(file).size > 1024 * 1024) throw new Error('Project header exceeds size limit');
    const id = fs.readFileSync(file, 'utf8').match(/\bGUID\s+"([A-Fa-f0-9]{16})"/)?.[1]?.toUpperCase();
    return id === expectedId;
  });
  if (matchingProjects.length !== 1) throw new Error(`Expected one matching project file: ${expectedId}`);
  const projectFile = matchingProjects[0];
  const suffix = `_${version}_manifest.json`;
  const manifests = fs.readdirSync(folder).filter(name => name.endsWith(suffix));
  const files = [];
  for (const manifestFile of manifests) {
    const name = manifestFile.slice(0, -suffix.length);
    if (path.basename(name) !== name || !name) throw new Error('Unsafe file name');
    const manifest = readJson(path.join(folder, manifestFile));
    const file = path.join(folder, name);
    const stat = fs.lstatSync(file);
    if (!stat.isFile() || stat.isSymbolicLink()) throw new Error(`Not a regular file: ${name}`);
    if (stat.size !== manifest.size) throw new Error(`Size mismatch: ${expectedId}/${name}`);
    if (typeof manifest.sha512 !== 'string' || !/^[0-9a-f]{128}$/i.test(manifest.sha512)) throw new Error(`Missing whole-file checksum: ${name}`);
    const sha512 = await digest(file);
    if (sha512 !== manifest.sha512.toLowerCase()) throw new Error(`SHA512 mismatch: ${expectedId}/${name}`);
    files.push({ name, size: stat.size, sha512 });
  }
  for (const required of [projectFile, 'resourceDatabase.rdb', 'data.pak']) {
    if (!files.some(file => file.name === required)) throw new Error(`Missing verified ${required}: ${expectedId}`);
  }
  const pakNames = fs.readdirSync(folder).filter(name => name.endsWith('.pak'));
  if (pakNames.some(name => !files.some(file => file.name === name))) throw new Error(`Unverified PAK: ${expectedId}`);
  if (projects.some(name => !files.some(file => file.name === name))) throw new Error(`Unverified project file: ${expectedId}`);
  return { id: expectedId, name: info.name, version, gameVersion: info.revision.gameVersion, folder, projectFile,
    size: files.reduce((sum, file) => sum + file.size, 0), files,
    dependencies: info.revision.dependencies || [], scenarios: (info.revision.scenarios || []).map(s => ({ name: s.name, gameId: s.gameId })) };
}

async function verifySet(addonsRoot) {
  const local = scanAddons(addonsRoot);
  const result = [];
  for (const mod of MODS) {
    const found = local.filter(x => x.id === mod.id);
    if (found.length !== 1) throw new Error(`Expected one installed ${mod.name}, found ${found.length}`);
    result.push(await verifyPackage(found[0].path, mod.id));
  }
  return { checkedAt: new Date().toISOString(), method: 'Official download manifest size and whole-file SHA512', mods: result };
}

// Installation is deliberately a separate operation from download verification.
// This function never overwrites a previously installed package.
async function installVerified(report, destination) {
  const dest = path.resolve(destination);
  const existing = scanAddons(dest);
  if (report.mods.some(mod => existing.some(x => x.id === mod.id))) throw new Error('A requested mod is already installed; verify it instead of overwriting it');
  const targets = report.mods.map(mod => ({ mod, target: path.join(dest, path.basename(mod.folder)) }));
  for (const { target } of targets) {
    if (path.dirname(target) !== dest || fs.existsSync(target)) throw new Error(`Unsafe or occupied destination: ${target}`);
  }
  fs.mkdirSync(dest, { recursive: true });
  for (const { mod, target } of targets) {
    fs.mkdirSync(target);
    for (const entry of fs.readdirSync(mod.folder, { withFileTypes: true })) {
      // Temporary/partial downloads are never installed.
      if (!entry.isFile() || entry.name.endsWith('.part') || entry.name.endsWith('.tmp')) continue;
      fs.copyFileSync(path.join(mod.folder, entry.name), path.join(target, entry.name), fs.constants.COPYFILE_EXCL);
    }
    const metaPath = path.join(target, 'meta');
    if (fs.existsSync(metaPath)) {
      const metadata = readJson(metaPath);
      for (const revision of metadata.meta?.versions || []) {
        for (const file of revision.package?.files || []) {
          if (path.basename(file.name) !== file.name) throw new Error('Invalid metadata filename');
          file.filePath = `$profile:../addons/${path.basename(target)}/${file.name}`;
        }
      }
      fs.writeFileSync(metaPath, JSON.stringify(metadata));
    }
  }
  const verified = await Promise.all(targets.map(({ mod, target }) => verifyPackage(target, mod.id)));
  return { checkedAt: new Date().toISOString(), method: report.method, mods: verified };
}

if (require.main === module) {
  (async () => {
    const [source, destination] = process.argv.slice(2);
    if (!source) throw new Error('Usage: node tools/verify-mod-download.js ADDONS_DIR [INSTALL_DESTINATION]');
    const report = await verifySet(path.resolve(source));
    const final = destination ? await installVerified(report, destination) : report;
    const output = path.resolve(__dirname, '..', 'runtime', destination ? 'takistan-installed.json' : 'takistan-download-verified.json');
    fs.mkdirSync(path.dirname(output), { recursive: true });
    fs.writeFileSync(output, JSON.stringify(final, null, 2) + '\n');
    console.log(JSON.stringify({ report: output, mods: final.mods.map(({ id, version, size, files }) => ({ id, version, size, verifiedFiles: files.length })) }, null, 2));
  })().catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = { verifyPackage, verifySet, installVerified };
