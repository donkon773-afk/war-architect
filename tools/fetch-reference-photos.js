'use strict';
const fs = require('node:fs');
const path = require('node:path');
const common = require('./photo-common');
const infantry = require('../control-center/infantry-photos');
const { realworldJobs } = require('./reference-photo-jobs');
const subject = require('./photo-subject');
const { infantrySteps, categoryUrl, findInfantryPhoto } = require('./photo-infantry');
const ROOT = path.join(__dirname, '..', 'data');
const INFANTRY_OUT = path.join(ROOT, 'infantry-photos');
const REALWORLD_OUT = path.join(ROOT, 'realworld-photos');

async function runReference(options) {
  if (!['infantry', 'realworld'].includes(options.mode)) throw Error('Неизвестный режим фото');
  const isInfantry = options.mode === 'infantry';
  const units = isInfantry && !options.jobs ? require('../control-center/armies-catalog').load().units : null;
  const jobs = options.jobs || (isInfantry ? infantry.infantryJobs(units) : realworldJobs());
  const selected = jobs.filter(j => !options.only || options.only.has(j.id)).slice(0, options.limit ?? Infinity);
  const directory = options.outDir || (isInfantry ? INFANTRY_OUT : REALWORLD_OUT), log = options.log || console.log;
  const stats = { saved: 0, skipped: 0, reused: 0, notFound: 0, errors: 0 };
  const keyParts = id => id.split('|');
  const validJob = job => {
    const parts = keyParts(job.id);
    return parts.length === 2 && parts.every(p => /^[A-Za-z0-9_-]{1,128}$/.test(p)) && (!isInfantry || (Object.hasOwn(infantry.ARMIES, parts[0]) && Object.hasOwn(infantry.ROLES, parts[1])));
  };
  if (selected.some(j => !validJob(j))) throw Error('Некорректный ключ фото');
  if (options.verify) {
    if (!isInfantry) return subject.verify(directory, jobs, log, options.only);
    const index = common.readPhotoIndex(directory);
    const suspicious = Object.keys(index).filter(id => (!options.only || options.only.has(id)) && !common.indexedPhoto(index, id, directory)).map(id => ({ id, file: index[id]?.file || null, reasons: ['файл или атрибуция недействительны'] }));
    for (const row of suspicious) log(row.id + ': подозрительно: ' + row.reasons.join('; '));
    log('Проверено: ' + Object.keys(index).length + '; подозрительных: ' + suspicious.length);
    return { checked: Object.keys(index).length, suspicious };
  }
  if (options.dryRun) {
    common.estimate(log, selected.length, isInfantry ? new Set(selected.map(j => j.country)).size : 0);
    if (units) {
      const unknown = new Map();
      for (const unit of units) if (unit.section === 'infantry' && !unit.photoKey) unknown.set(unit.faction || '(без фракции)', (unknown.get(unit.faction || '(без фракции)') || 0) + 1);
      log('Без достоверной привязки армии: ' + [...unknown.values()].reduce((sum, n) => sum + n, 0) + ' бойцов. Фото не подставляются.');
      for (const [faction, count] of [...unknown].sort()) log('  пропуск фракции ' + faction + ': ' + count);
    }
    for (const job of selected) {
      if (isInfantry) for (const step of infantrySteps(job)) log(job.id + (step.role === 'general' ? ' общий при отсутствии роли: ' : ': ') + (step.category ? categoryUrl(step.category) : common.commonsSearchUrl(step.query)));
      else log(job.id + ': ' + subject.wikipediaUrl(job));
    }
    return stats;
  }
  let index = {};
  try { index = JSON.parse(fs.readFileSync(path.join(directory, 'index.json'), 'utf8')); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  if (!index || Array.isArray(index) || typeof index !== 'object') throw Error('Некорректный index.json');
  fs.mkdirSync(directory, { recursive: true });
  const client = common.createClient(options), general = new Map(), searchCache = new Map();
  const invalid = new Set(isInfantry ? [] : subject.inspectIndex(index, jobs, directory).suspicious.map(r => r.id));
  if (isInfantry && !options.force) for (const [id, row] of Object.entries(index)) {
    if (id.endsWith('|general') && common.indexedPhoto(index, id, directory)) general.set(id, row);
  }
  const persist = () => common.savePhotoIndex(directory, index);
  async function fetchPhoto(job) {
    const found = isInfantry ? await findInfantryPhoto(client, job, searchCache) : await subject.findSubjectPhoto(client, job);
    if (!found) return null;
    const fallback = isInfantry && found.role === 'general', id = fallback ? job.country + '|general' : job.id;
    const reused = fallback && general.get(id);
    if (reused && reused.commonsUrl === found.commonsUrl && reused.quality === found.quality) { stats.reused++; return reused; }
    const image = await client.request(found.thumbnail, true);
    if (isInfantry && image.ext !== 'jpg') throw Error('Пехота: ожидается JPEG');
    const [folder, role] = keyParts(id), relative = folder + '/' + role + '.' + image.ext;
    common.savePhoto(directory, relative, image.bytes);
    const { license, artist, commonsUrl, width, height } = found;
    const row = { file: relative, commonsUrl, license, artist, query: found.query || job.query, width, height, role: fallback ? 'general' : keyParts(id)[1],
      photoOwner: id, matchedBy: found.matchedBy, ...(found.quality ? { quality: found.quality } : {}), ...(found.thematic ? { thematic: true } : {}),
      ...(!isInfantry ? { article: found.article, articleUrl: found.articleUrl, subject: subject.subjectKey(job) } : {}) };
    if (fallback) { general.set(id, row); stats.reused++; }
    index[id] = row; persist(); return row;
  }
  let processed = 0;
  for (const job of selected) {
    try {
      // --retry-general: роль, которой досталось лишь общее фото армии, ищется снова.
      const placeholder = isInfantry && options.retryGeneral && index[job.id]?.role === 'general';
      if (!options.force && !placeholder && !invalid.has(job.id) && common.indexedPhoto(index, job.id, directory)) { stats.skipped++; continue; }
      if (invalid.has(job.id)) { delete index[job.id]; persist(); }
      if (isInfantry) job.exclude = new Set(Object.entries(index).filter(([id, row]) => id !== job.id && id.startsWith(job.country + '|') && row?.role !== 'general').map(([, row]) => row.commonsUrl));
      let row = await fetchPhoto(job);
      // Сохранённое общее фото также доступно при пустом каскаде нового запуска.
      if (!row && isInfantry && !options.force) { row = general.get(job.country + '|general'); if (row) stats.reused++; }
      if (row) { index[job.id] = { ...row, requestedQuery: job.query }; persist(); stats.saved++; log(job.id + ' → ' + row.file); }
      else { stats.notFound++; log(job.id + ': подходящее свободное фото не найдено'); }
    } catch (error) {
      stats.errors++; log(job.id + ': ' + error.message);
      if (error.code === 'DEADLINE') break;
    } finally {
      if (++processed % 25 === 0) log('Прогресс: ' + processed + '/' + selected.length + '; сохранено: ' + stats.saved + '; уже есть: ' + stats.skipped + '; не найдено: ' + stats.notFound + '; ошибок: ' + stats.errors);
    }
  }
  log(JSON.stringify(stats)); return stats;
}
module.exports = { runReference, INFANTRY_OUT, REALWORLD_OUT };
