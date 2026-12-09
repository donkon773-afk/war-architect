'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { validate } = require('../control-center/antistasi-session-manifest-store');

const roles = new Set(['server', 'client', 'headlessClient', 'bridge']);
const logExtensions = new Set(['.rpt', '.log', '.txt']);
const isoUtc = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/;

function fail(message) { throw new Error(message); }

function parseUtc(value, field) {
  if (typeof value !== 'string' || !isoUtc.test(value) || !Number.isFinite(Date.parse(value))) fail(`${field}: ожидается корректное UTC-время ISO 8601.`);
  const canonical = new Date(value).toISOString();
  if ((value.includes('.') && canonical !== value) || (!value.includes('.') && canonical.replace('.000Z', 'Z') !== value)) fail(`${field}: дата некорректна.`);
  return canonical;
}

function canonicalRecord(record) {
  return JSON.stringify(record);
}

async function hashFile(file) {
  const absolute = path.resolve(file);
  const beforeLink = await fs.promises.lstat(absolute);
  if (beforeLink.isSymbolicLink() || !beforeLink.isFile()) fail('Лог должен быть обычным файлом, не ссылкой или каталогом.');
  if (!logExtensions.has(path.extname(absolute).toLowerCase())) fail('Разрешены только файлы .rpt, .log и .txt.');
  const before = await fs.promises.stat(absolute);
  if (!Number.isSafeInteger(before.size) || before.size <= 0) fail('Выбранный лог пуст.');
  const hash = crypto.createHash('sha256');
  await new Promise((resolve, reject) => {
    const stream = fs.createReadStream(absolute);
    stream.on('data', chunk => hash.update(chunk));
    stream.on('error', reject);
    stream.on('end', resolve);
  });
  const after = await fs.promises.stat(absolute);
  if (before.size !== after.size || before.mtimeMs !== after.mtimeMs || before.ino !== after.ino) fail('Лог изменился во время чтения; evidence bundle не создан.');
  return { sha256: hash.digest('hex').toUpperCase(), bytes: before.size, modifiedAt: before.mtime.toISOString() };
}

async function createEvidenceBundle({ manifest, logs, sessionEndedAt }) {
  const record = validate(manifest);
  if (!record.extender.sha256 || !record.extender.version || !record.extender.buildId) fail('Для bundle нужны version, buildId и SHA-256 extender из session-manifest.');
  if (!Array.isArray(logs) || logs.length === 0 || logs.length > 8) fail('Нужен список из 1–8 явных логов.');
  const endedAt = parseUtc(sessionEndedAt, 'sessionEndedAt');
  const seen = new Set();
  const evidence = [];
  for (const item of logs) {
    if (!item || typeof item !== 'object' || !roles.has(item.role) || typeof item.path !== 'string' || !item.path.trim()) fail('Для каждого лога задайте разрешённую роль и путь.');
    if (seen.has(item.role)) fail(`Роль ${item.role} указана более одного раза.`);
    seen.add(item.role);
    if (item.role !== 'bridge') {
      const expected = record.roles[item.role].logPath;
      if (!expected) fail(`В манифесте не записан logPath для роли ${item.role}.`);
      if (path.resolve(expected).toLowerCase() !== path.resolve(item.path).toLowerCase()) fail(`Выбранный файл не совпадает с logPath роли ${item.role} в манифесте.`);
    }
    const file = await hashFile(item.path);
    evidence.push({ role: item.role, ...file });
  }
  const manifestSha256 = crypto.createHash('sha256').update(canonicalRecord(record), 'utf8').digest('hex').toUpperCase();
  return {
    format: 'war-architect-antistasi-evidence-v1',
    evidenceOnly: true,
    session: { manifestId: record.id, manifestRevision: record.revision, manifestSha256, endedAt },
    extender: { buildId: record.extender.buildId, version: record.extender.version, sha256: record.extender.sha256 },
    logs: evidence,
    contentIncluded: false,
    note: 'Создано по явно выбранным файлам после сессии; хеши подтверждают прочитанные байты, но не истинность полей metadata-only manifest.'
  };
}

async function main(argv) {
  const [manifestPath, endedAt, ...logArgs] = argv;
  if (!manifestPath || !endedAt || logArgs.length === 0) {
    fail('Использование: node tools/antistasi-evidence-bundle.js <manifest.json> <endedAt-UTC> <server|client|headlessClient|bridge>=<log-path> [...]');
  }
  const manifest = JSON.parse(await fs.promises.readFile(path.resolve(manifestPath), 'utf8'));
  const logs = logArgs.map(value => {
    const separator = value.indexOf('=');
    if (separator < 1) fail('Каждый лог задаётся как role=path.');
    return { role: value.slice(0, separator), path: value.slice(separator + 1) };
  });
  const bundle = await createEvidenceBundle({ manifest, logs, sessionEndedAt: endedAt });
  process.stdout.write(JSON.stringify(bundle, null, 2) + '\n');
}

if (require.main === module) main(process.argv.slice(2)).catch(error => {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
});

module.exports = { createEvidenceBundle };
