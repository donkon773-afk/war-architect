'use strict';
/* HTTP-часть вкладки «Армии» (конструктор армий).
 * server.js вызывает: page() — до проверки сессии (сама страница отдаётся сервером, здесь только
 * её скрипт силуэтов); raw() и api() — после проверки сессии.
 *
 * Картинки предпросмотра отдаёт raw() по адресу /api/armies/preview/<класс>. Маршрут лежит под
 * /api/, значит без заголовка x-nero-session сервер его не отдаст. Тег <img> заголовки слать
 * не умеет, поэтому страница получает картинку через fetch с заголовком и показывает её как
 * blob:-ссылку. Токен в адресную строку не попадает (в отличие от варианта «токен в query»),
 * а значит не остаётся в истории, журналах и заголовке Referer. */
const fs = require('node:fs');
const path = require('node:path');
const real = require('./real-vehicles');
const photoLibrary = require('./photo-library');
const photoCommon = require('../tools/photo-common');
const catalog = require('./armies-catalog');
const armiesStore = require('./armies-store');
const sideSetups = require('./side-setups');

const store = armiesStore.createStore(undefined, { sectionOf: id => catalog.sectionOf(id) });
const PREVIEW_DIR = path.join(__dirname, 'data', 'previews');
const PHOTO_DIR = path.resolve(__dirname, '..', 'data', 'vehicle-photos');
const CLASS_NAME = /^[A-Za-z0-9_]{1,128}$/;

// Фото связаны с id реального образца, а не с классом Arma. Индекс атомарно
// обновляется загрузчиком; перечитываем его без перезапуска панели.
function photos(directory = PHOTO_DIR) {
  const index = photoCommon.readPhotoIndex(directory);
  function entry(id) {
    if (!/^[A-Za-z0-9_-]{1,128}$/.test(id) || !real.BY_ID.has(id)) return null;
    const result = photoCommon.indexedPhoto(index, id, directory);
    return result && /^[A-Za-z0-9_-]{1,128}\.(jpg|png)$/.test(result.row.file) ? result : null;
  }
  return {
    file: id => entry(id)?.file || null,
    get: id => {
      const row = entry(id)?.row;
      return row ? { license: row.license, artist: typeof row.artist === 'string' ? row.artist : null, commonsUrl: row.commonsUrl, article: typeof row.article === 'string' ? row.article : null, analogOf: real.BY_ID.get(id).fict ? real.BY_ID.get(id).analog : null } : null;
    }
  };
}

function photo(req, res, url, directory = PHOTO_DIR) {
  if (req.method !== 'GET' || !url.pathname.startsWith('/api/armies/photo/')) return false;
  let id = '';
  try { id = decodeURIComponent(url.pathname.slice('/api/armies/photo/'.length)); } catch {}
  const file = photos(directory).file(id);
  return photoLibrary.sendPhoto(res, file);
}

// Индекс картинок: {classes: {"класс": "Файл.jpg"}}; перечитывается, когда файл изменился.
let previewCache = null, previewStamp = -1;
function previews() {
  let stamp = 0;
  try { stamp = fs.statSync(path.join(PREVIEW_DIR, 'index.json')).mtimeMs; } catch {}
  if (previewCache && stamp === previewStamp) return previewCache;
  const map = new Map();
  if (stamp) {
    try {
      const classes = JSON.parse(fs.readFileSync(path.join(PREVIEW_DIR, 'index.json'), 'utf8')).classes || {};
      for (const key of Object.keys(classes)) if (CLASS_NAME.test(key) && /^[A-Za-z0-9_]+\.jpg$/.test(String(classes[key]))) map.set(key.toLowerCase(), classes[key]);
    } catch {}
  }
  previewStamp = stamp;
  previewCache = { has: id => map.has(String(id).toLowerCase()), file: id => map.get(String(id).toLowerCase()) || null, size: map.size };
  return previewCache;
}

function page(req, res, url) {
  if (req.method !== 'GET') return false;
  if (url.pathname === '/vehicle-art.js') {
    res.writeHead(200, { 'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
    res.end(fs.readFileSync(path.join(__dirname, 'vehicle-art.js'), 'utf8'));
    return true;
  }
  return false;
}

// Двоичные ответы (картинки). true — запрос обработан.
function raw(req, res, url) {
  if (photoLibrary.referencePhoto(req, res, url) || photo(req, res, url)) return true;
  if (req.method !== 'GET' || !url.pathname.startsWith('/api/armies/preview/')) return false;
  const id = decodeURIComponent(url.pathname.slice('/api/armies/preview/'.length));
  const name = CLASS_NAME.test(id) ? previews().file(id) : null;
  const file = name ? path.join(PREVIEW_DIR, name) : null;
  if (!file || path.dirname(file) !== PREVIEW_DIR || !fs.existsSync(file)) {
    res.writeHead(404, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify({ error: 'Картинки для этого класса нет.' }));
    return true;
  }
  res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'private, max-age=3600', 'X-Content-Type-Options': 'nosniff', 'Content-Security-Policy': "default-src 'none'" });
  const stream = fs.createReadStream(file);
  stream.on('error', () => res.destroy());   // файл мог исчезнуть между проверкой и чтением
  stream.pipe(res);
  return true;
}

// Армия (состав) → то, что рисует страница: карточки по трём разделам.
function withUnits(army) {
  const p = previews();
  return {
    army,
    units: {
      infantry: army.infantry === null ? [] : catalog.resolve(army.infantry, 'infantry', p),
      vehicles: catalog.resolve(army.vehicles, 'vehicles', p),
      statics: catalog.resolve(army.statics, 'statics', p)
    }
  };
}

function presetList() {
  const setups = sideSetups.list().map(row => ({ id: 'setup:' + row.id, kind: 'setup', name: row.name, side: row.side, faction: row.faction, units: row.assets, infantry: row.infantry }));
  const factions = catalog.factionPresets().map(row => ({ id: row.id, kind: 'faction', name: row.name, side: row.side, faction: row.faction, units: row.vehicles + row.statics, infantry: row.infantry }));
  return { setups, factions };
}

function presetArmy(id) {
  const text = String(id || '');
  if (text.startsWith('setup:')) {
    const record = sideSetups.get(text.slice(6));
    return { ...armiesStore.fromSetup(record.setup, catalog.sectionOf, record.name), origin: { type: 'setup', ref: record.id } };
  }
  const faction = text.match(/^faction:(west|east|green):([A-Za-z0-9_]{1,128})$/);
  if (faction) return { ...catalog.factionArmy(faction[1], faction[2]), origin: { type: 'faction', ref: faction[2] } };
  throw new Error('Пресет не найден.');
}

function reference() {
  const p = photos();
  return {
    sections: catalog.SECTIONS.map(id => ({ id, label: catalog.SECTION_LABEL[id] })),
    sides: armiesStore.SIDES.map(id => ({ id, label: armiesStore.SIDE_LABEL[id] })),
    limits: armiesStore.LIMITS,
    classes: real.CLASS_ORDER.map(id => ({ id, label: real.classLabel(id), art: real.classArt(id) })),
    samples: real.SAMPLES.map(sample => ({ ...real.publicSample(sample), photo: p.get(sample.id) })),
    recognition: catalog.recognition(),
    previews: previews().size
  };
}

// undefined — маршрут не наш; иначе объект для ответа JSON.
async function api(method, url, data) {
  const route = url.pathname;
  if (!route.startsWith('/api/armies/')) return undefined;
  const q = name => url.searchParams.get(name) || '';
  if (method === 'GET') {
    if (route === '/api/armies/reference') return reference();
    if (route === '/api/armies/realworld') return photoLibrary.realworldReference();
    if (route === '/api/armies/presets') return presetList();
    if (route === '/api/armies/preset') return withUnits(presetArmy(q('id')));
    if (route === '/api/armies/list') return store.list();
    if (route === '/api/armies/army') return withUnits(store.get(q('id')));
    if (route === '/api/armies/facets') return catalog.facets({ section: q('section'), side: q('side') });
    if (route === '/api/armies/catalog') return catalog.query({ section: q('section'), side: q('side'), faction: q('faction'), mod: q('mod'), q: q('q'), group: q('group'), offset: q('offset'), limit: q('limit') }, previews());
    throw new Error('Не найдено.');
  }
  if (method !== 'POST') throw new Error('Не найдено.');
  const body = data || {};
  if (route === '/api/armies/save') {
    try { return { ...withUnits(store.save(body)), list: store.list() }; } catch (error) {
      // «Название занято» — не ошибка, а вопрос к пользователю: страница переспросит и повторит.
      if (error.code === 'NAME_TAKEN') return { nameTaken: true, message: error.message };
      throw error;
    }
  }
  if (route === '/api/armies/delete') return { ...store.remove(body.id, body.revision), list: store.list() };
  if (route === '/api/armies/export-setup') { const result = store.exportSetup(body.id); return { setup: result.setup, army: result.army, list: store.list() }; }
  throw new Error('Не найдено.');
}

module.exports = { page, raw, api, store, previews, photos, photo, presetArmy, presetList, reference };
