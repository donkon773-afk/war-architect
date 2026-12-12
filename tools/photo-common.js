'use strict';
const fs = require('node:fs');
const path = require('node:path');
const USER_AGENT = 'ArchitectWar-vehicle-photos/1.0 (local game tool)';
const MAX_BYTES = 3 * 1024 * 1024;
const PHOTO_RELATIVE = /^[A-Za-z0-9_-]{1,128}(?:\/[A-Za-z0-9_-]{1,128})?\.(?:jpg|png)$/;
function allowedFile(name) {
  return typeof name === 'string' && !/flag|coat|map|logo|emblem|insignia|\.svg/i.test(name) && /\.(jpe?g|png)$/i.test(name) && !require('./photo-blocklist').blockedFile(name);
}
function safeUrl(value, host) {
  try { const u = new URL(value); return u.protocol === 'https:' && u.hostname === host && !u.username && !u.password && !u.port ? u.href : null; } catch { return null; }
}
/* 12.12.2026: Wikimedia отдаёт превью с thumb.wikimedia.org (оригиналы — по-прежнему upload.wikimedia.org).
 * Проверка только upload.* отбрасывала все найденные фото, поэтому карточки оставались пустыми. */
const IMAGE_HOSTS = ['upload.wikimedia.org', 'thumb.wikimedia.org'];
function imageUrl(value) { for (const host of IMAGE_HOSTS) { const u = safeUrl(value, host); if (u) return u; } return null; }
function pages(json) { return Object.values(json?.query?.pages || {}); }
function parseWikipedia(json) {
  const page = pages(json).find(p => !Object.hasOwn(p, 'missing') && !Object.hasOwn(p, 'invalid') && !p.pageprops?.disambiguation && allowedFile(p.pageimage) && imageUrl(p.thumbnail?.source));
  if (!page) return null;
  return { article: page.title, articleUrl: safeUrl(page.fullurl, 'en.wikipedia.org'), name: page.pageimage, thumbnail: page.thumbnail.source };
}
function plainText(value) {
  const entities = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', copy: '©' };
  return String(value || '').replace(/<script\b[^>]*>[\s\S]*?<\/script>|<style\b[^>]*>[\s\S]*?<\/style>/gi, '')
    .replace(/<[^>]*>/g, ' ').replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos|nbsp|copy);/gi, (_, code) => {
      if (!code.startsWith('#')) return entities[code.toLowerCase()];
      const n = code[1].toLowerCase() === 'x' ? parseInt(code.slice(2), 16) : Number(code.slice(1));
      return n > 0 && n <= 0x10ffff && !(n >= 0xd800 && n <= 0xdfff) ? String.fromCodePoint(n) : '';
    }).replace(/\s+/g, ' ').trim();
}
// Fail closed: только явные свободные лицензии. NC / ND / fair use запрещены.
function freeLicense(value) {
  // OGL — британская Open Government Licence (снимки Минобороны Великобритании: Jackal, Warrior, L118);
  // «Attribution», «Copyrighted free use», «No restrictions» — свободные шаблоны Commons.
  return /^(?:CC BY(?:-SA)? \d\.\d(?: [A-Z]{2,3})?|CC0(?: 1\.0)?|Public domain|PDM(?: 1\.0)?|GFDL(?:[ -]\d\.\d)?(?:\+)?|FAL|Free Art License(?: \d\.\d)?|OGL(?: v?\d(?:\.\d)?)?|Attribution|Copyrighted free use|No restrictions)$/i.test(value);
}
function parseCommons(json) {
  const info = pages(json).find(p => !Object.hasOwn(p, 'missing'))?.imageinfo?.[0];
  const meta = info?.extmetadata;
  const license = plainText(meta?.LicenseShortName?.value);
  const url = safeUrl(info?.descriptionurl, 'commons.wikimedia.org');
  if (!freeLicense(license) || !url) return null;
  if (/non.free|fair.use|non.?commercial|no.?derivatives|copyrighted/i.test(meta?.Restrictions?.value || '')) return null;
  return { license, artist: plainText(meta?.Artist?.value) || null, commonsUrl: url };
}
function commonsSearchUrl(query, titles = null, limit = 5) {
  const params = { action: 'query', format: 'json', prop: 'imageinfo', iiprop: 'extmetadata|url|size', iiurlwidth: '1024' };
  Object.assign(params, titles ? { titles: titles.map(n => 'File:' + n.replace(/^File:/i, '')).join('|') }
    : { generator: 'search', gsrsearch: query, gsrnamespace: '6', gsrlimit: String(limit) });
  return 'https://commons.wikimedia.org/w/api.php?' + new URLSearchParams(params);
}
function allowedInfantryFile(name) {
  return allowedFile(name) && /\.jpe?g$/i.test(name) && !/parade|ceremon|museum|reenact|airsoft|cosplay|wwii|world.war.(?:ii|2)|194\d|diagram|drawing|scheme|\btoy\b|render|colou?r.guard|honou?r.guard|day.of.the|army.day|marching|inspectors|receiving.uniforms/i.test(name);
}
function candidateScore(name, info, minimum = 800) {
  if (!allowedFile(name) || !Number.isFinite(info?.width) || info.width < minimum || !Number.isFinite(info.height) || info.height <= 0) return null;
  const ratio = info.width / info.height;
  // Ширина не должна перевешивать фото вместо рисунка; баллы — эвристика, не ТТХ.
  return Math.min(info.width, 6000) / 1000 + (ratio >= 1.2 && ratio <= 2.2 ? 10 : 0)
    - (/diagram|drawing|scheme|model|toy|render|museum/i.test(name) ? 25 : 0);
}
function commonsCandidates(json, infantry = false, lowQuality = false) {
  const candidates = [];
  for (const page of pages(json)) {
    if (Object.hasOwn(page, 'missing') || Object.hasOwn(page, 'invalid')) continue;
    const info = page.imageinfo?.[0], name = page.title || '';
    if (infantry && !allowedInfantryFile(name)) continue;
    const score = candidateScore(name, info, lowQuality ? 640 : 800);
    const credit = parseCommons({ query: { pages: { candidate: page } } });
    const thumbnail = imageUrl(info?.thumburl)
      || (lowQuality && info?.width >= 640 && info.width < 800 ? imageUrl(info.url) : null);
    if (score === null || !credit || !thumbnail) continue;
    const taken = Number(plainText(info?.extmetadata?.DateTimeOriginal?.value).match(/\b(1[6-9]\d\d|20\d\d)\b/)?.[1]) || null;
    candidates.push({ ...credit, name, thumbnail, width: info.width, height: info.height, score, ...(taken ? { year: taken } : {}), ...(info.width < 800 ? { quality: 'low' } : {}) });
  }
  return candidates.sort((a, b) => b.score - a.score || a.name.localeCompare(b.name));
}
// Одна проверка пути для загрузчика и обоих HTTP API. Windows-разделители,
// абсолютные пути, dot-segments и симлинки за пределы корня не допускаются.
function photoFile(directory, relative) {
  if (typeof relative !== 'string' || !PHOTO_RELATIVE.test(relative)) return null;
  try {
    const root = fs.realpathSync(directory), file = fs.realpathSync(path.join(directory, relative));
    const within = path.relative(root, file);
    return within && !within.startsWith('..') && !path.isAbsolute(within) && fs.statSync(file).isFile() ? path.join(directory, relative) : null;
  } catch { return null; }
}
function readPhotoIndex(directory) {
  try {
    const value = JSON.parse(fs.readFileSync(path.join(directory, 'index.json'), 'utf8'));
    return value && !Array.isArray(value) && typeof value === 'object' ? value : {};
  } catch { return {}; }
}
function indexedPhoto(index, id, directory) {
  const row = index && Object.hasOwn(index, id) ? index[id] : null;
  if (!row || !freeLicense(row.license) || !safeUrl(row.commonsUrl, 'commons.wikimedia.org')) return null;
  const file = photoFile(directory, row.file);
  return file ? { row, file } : null;
}
function atomicWrite(file, bytes) {
  const temp = file + '.tmp';
  // wx не следует существующей ссылке .tmp и не затирает параллельную запись.
  const fd = fs.openSync(temp, 'wx');
  try {
    try { fs.writeFileSync(fd, bytes); } finally { fs.closeSync(fd); }
    fs.renameSync(temp, file);
  } catch (error) {
    try { fs.unlinkSync(temp); } catch {}
    throw error;
  }
}
function savePhoto(directory, relative, bytes) {
  if (typeof relative !== 'string' || !PHOTO_RELATIVE.test(relative)) throw Error('Небезопасный путь фото');
  const file = path.join(directory, relative), parent = path.dirname(file);
  fs.mkdirSync(parent, { recursive: true });
  const within = path.relative(fs.realpathSync(directory), fs.realpathSync(parent));
  if (within.startsWith('..') || path.isAbsolute(within)) throw Error('Небезопасный каталог фото');
  atomicWrite(file, bytes);
}
function savePhotoIndex(directory, index) {
  atomicWrite(path.join(directory, 'index.json'), JSON.stringify(index, null, 2) + '\n');
}
function estimate(log, files, extra = 0) {
  const max = files + extra;
  log('Оценка: до ' + max + ' файлов (основных ' + files + ', общих резервных ' + extra + '), ~' + (max * 150 / 1024).toFixed(2) + ' МиБ при средней 150 КБ/файл. Фактический объём неизвестен.');
}
function imageExtension(bytes, type) {
  type = String(type || '').split(';')[0].trim().toLowerCase();
  if (type === 'image/jpeg' && bytes.length >= 4 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'jpg';
  if (type === 'image/png' && bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return 'png';
  return null;
}
// Общая очередь: пауза ≥400 мс относится к API, скачиванию и повторам.
function createClient(options = {}) {
  const fetchImpl = options.fetchImpl || globalThis.fetch;
  const sleep = options.sleep || (ms => new Promise(resolve => setTimeout(resolve, ms)));
  const now = options.now || Date.now;
  const deadline = now() + (options.maxTimeMs ?? Infinity);
  const backoff = [2000, 5000, 15000, 30000];
  let last = -Infinity;
  function check() { if (now() >= deadline) throw Object.assign(Error('Исчерпан общий лимит времени'), { code: 'DEADLINE' }); }
  async function wait(ms) { check(); if (now() + ms >= deadline) throw Object.assign(Error('Исчерпан общий лимит времени'), { code: 'DEADLINE' }); await sleep(ms); check(); }
  async function request(url, binary = false) {
    for (let attempt = 0; attempt < 5; attempt++) {
      check();
      await wait(Math.max(0, 400 - (now() - last)));
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), Math.min(25000, deadline - now()));
      let retry = null;
      try {
        const res = await fetchImpl(url, { headers: { 'User-Agent': USER_AGENT }, redirect: 'error', signal: controller.signal });
        if (res.status === 429 || res.status >= 500) {
          const header = res.headers.get('retry-after');
          const seconds = header === null ? NaN : Number(header);
          const requested = Number.isFinite(seconds) ? seconds * 1000 : Date.parse(header) - now();
          retry = Math.max(backoff[attempt] || 0, Number.isFinite(requested) ? requested : 0);
          await res.body?.cancel();
          if (attempt === 4) throw Error('HTTP ' + res.status);
        } else {
          if (!res.ok) { await res.body?.cancel(); throw Error('HTTP ' + res.status); }
          if (!binary) {
            const json = await res.json();
            if (json.error) {
              if (json.error.code !== 'cirrussearch-too-busy-error' || attempt === 4) throw Error('Wikimedia API: ' + (json.error.code || 'error'));
              retry = backoff[attempt];
            } else { check(); return json; }
          } else {
            if (Number(res.headers.get('content-length')) > MAX_BYTES) { await res.body?.cancel(); throw Error('Фото превышает 3 МБ'); }
            const chunks = []; let size = 0;
            for await (const chunk of res.body) {
              size += chunk.length;
              if (size > MAX_BYTES) throw Error('Фото превышает 3 МБ');
              chunks.push(Buffer.from(chunk));
            }
            check();
            const bytes = Buffer.concat(chunks), ext = imageExtension(bytes, res.headers.get('content-type'));
            if (!ext) throw Error('Ответ не JPEG/PNG');
            return { bytes, ext };
          }
        }
      } finally { last = now(); clearTimeout(timer); }
      if (retry !== null) await wait(retry);
    }
  }
  return { request, check };
}

module.exports = { USER_AGENT, IMAGE_HOSTS, imageUrl, allowedFile, safeUrl, pages, parseWikipedia, plainText, freeLicense, parseCommons, imageExtension, createClient,
  commonsSearchUrl, allowedInfantryFile, candidateScore, commonsCandidates, photoFile, readPhotoIndex, indexedPhoto, savePhoto, savePhotoIndex, estimate };
