'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const { Writable } = require('node:stream');
const { finished } = require('node:stream/promises');
const photos = require('../tools/fetch-vehicle-photos');
const real = require('../control-center/real-vehicles');
const backend = require('../control-center/armies-api');

const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
const sample = id => real.BY_ID.get(id);
function temp(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-vehicle-photos-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  return dir;
}
function wikipedia(overrides = {}) {
  return { query: { redirects: [{ from: 'Test tank', to: 'Test article' }], pages: { 7: {
    title: 'T-72', fullurl: 'https://en.wikipedia.org/wiki/T-72', pageimage: 'Test_tank.jpg',
    thumbnail: { source: 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Test_tank.jpg/1024px-Test_tank.jpg' }, ...overrides
  } } } };
}
function commons(license = 'CC BY-SA 4.0', extra = {}) {
  return { query: { pages: { 9: { title: 'File:Test_tank.jpg', imageinfo: [{
    url: 'https://upload.wikimedia.org/wikipedia/commons/a/ab/Test_tank.jpg',
    width: 2400, height: 1600, thumburl: 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Test_tank.jpg/1024px-Test_tank.jpg',
    descriptionurl: 'https://commons.wikimedia.org/wiki/File:Test_tank.jpg',
    extmetadata: { LicenseShortName: { value: license }, Artist: { value: '<a href="/User:Artist">Artist &amp; Co</a> &#169; <b>2020</b>' }, ...extra }
  }] } } } };
}
function fakeClock() {
  let time = 0;
  return { now: () => time, sleep: async ms => { time += ms; } };
}
const json = data => new Response(JSON.stringify(data), { headers: { 'content-type': 'application/json' } });
function fakeRun(t, selected, replies, extra = {}) {
  const dir = extra.outDir || temp(t), calls = [], clock = fakeClock();
  const options = { samples: selected, outDir: dir, log() {}, ...clock, ...extra, fetchImpl: async (url, init) => {
    calls.push({ url: new URL(url), init, time: clock.now() });
    assert(replies.length, 'неожиданный сетевой запрос: ' + url);
    const result = replies.shift();
    return result instanceof Response ? result : json(result);
  } };
  return { dir, calls, options };
}

test('photo queries clean Russian labels, use analogs and class hints; known titles cover at least 150 samples', () => {
  assert.equal(photos.cleanName('Танк «Имя» (пометка) [служебное] — описание'), 'Танк Имя');
  assert.equal(photos.plan({ id: 'unknown', name: 'БМП «Тест» (новая)', cls: 'IFV' }).query, 'БМП Тест infantry fighting vehicle');
  const job = photos.plan(sample('a3_slammer'));
  assert.equal(job.query, 'Merkava Mk 4 tank');
  assert.equal(job.title, 'Merkava');
  assert.equal(job.key, photos.plan(sample('merkava4')).key);
  assert.equal(photos.plan(sample('a3_tigris')), null);
  assert.equal(photos.plan(sample('truck_generic')), null);
  assert.equal(photos.plan({ id: 'test', name: 'Русское имя', en: 'English name', wiki: 'Article', cls: 'BOAT' }).title, 'Article');
  assert.equal(photos.plan({ id: 'test', name: 'Русское имя', en: 'English name', cls: 'BOAT' }).query, 'English name boat');
  assert(Object.keys(photos.TITLES).length >= 150);
  for (const id of Object.keys(photos.TITLES)) assert(real.BY_ID.has(id), 'id таблицы отсутствует в справочнике: ' + id);
  for (const cls of real.CLASS_ORDER) assert(photos.CLASS_WORD[cls], cls);
  for (const id of ['t72b3', 't90m', 'm1a2', 'leo2a6', 'bmp2', 'btr82a', 'm2a3', 'stryker', 'ka52', 'mi24', 'ah64', 'f16', 'su25', 'su34', 'mq9']) assert(photos.TITLES[id], id);
  const title = new URL(photos.wikipediaUrl(job));
  assert.equal(title.origin, 'https://en.wikipedia.org');
  for (const [key, value] of Object.entries({ action: 'query', format: 'json', prop: 'pageimages|info', piprop: 'thumbnail|name', pithumbsize: '1024', inprop: 'url', redirects: '1', titles: 'Merkava' })) assert.equal(title.searchParams.get(key), value);
  const search = new URL(photos.wikipediaUrl(job, true));
  assert.equal(search.searchParams.get('generator'), 'search');
  assert.equal(search.searchParams.get('gsrsearch'), job.query);
  assert.equal(search.searchParams.get('gsrlimit'), '5');
  assert.equal(search.searchParams.get('gsrnamespace'), '0');
  assert.equal(search.searchParams.has('titles'), false);
  const credit = new URL(photos.commonsUrl('File:Photo & tank.jpg'));
  assert.equal(credit.searchParams.get('titles'), 'File:Photo & tank.jpg');
  assert.equal(credit.searchParams.get('iiprop'), 'extmetadata|url|size');
});

test('photo file filter excludes flags, coats, maps, emblems, SVG and unsupported formats', () => {
  for (const name of ['Tank.jpg', 'Aircraft.JPEG', 'Boat.png']) assert(photos.allowedFile(name), name);
  for (const name of [null, '', 'Flag_of_USA.jpg', 'Coat_of_arms.png', 'Tank_map.jpg', 'Logo.jpg', 'Emblem.png', 'Insignia.jpeg', 'Tank.svg', 'Tank.svg.png', 'Tank.webp', 'Tank.gif']) assert.equal(photos.allowedFile(name), false, String(name));
  assert.equal(photos.imageExtension(jpeg, 'image/jpeg; charset=binary'), 'jpg');
  assert.equal(photos.imageExtension(png, 'image/png'), 'png');
  assert.equal(photos.imageExtension(Buffer.from('<html>'), 'image/jpeg'), null);
  assert.equal(photos.imageExtension(jpeg, 'text/html'), null);
});

test('Wikipedia parser handles redirects, search, missing images and untrusted thumbnail hosts', () => {
  assert.equal(photos.parseWikipedia(wikipedia()).article, 'T-72');
  assert.equal(photos.parseWikipedia(wikipedia()).articleUrl, 'https://en.wikipedia.org/wiki/T-72');
  for (const value of [{}, { query: { pages: { '-1': { title: 'Absent', missing: '' } } } }, wikipedia({ missing: '' }), wikipedia({ pageimage: 'Tank_map.png' }), wikipedia({ thumbnail: null }), wikipedia({ thumbnail: { source: 'https://evil.test/picture.jpg' } })]) assert.equal(photos.parseWikipedia(value), null);
});

test('Commons attribution strips HTML, decodes entities and fails closed on nonfree or unknown licenses', () => {
  assert.deepEqual(photos.parseCommons(commons()), { license: 'CC BY-SA 4.0', artist: 'Artist & Co © 2020', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Test_tank.jpg' });
  assert.equal(photos.parseCommons(commons('Public domain', { Artist: { value: '' } })).artist, null);
  for (const license of ['CC BY 4.0', 'CC BY-SA 3.0', 'CC0 1.0', 'Public domain', 'GFDL 1.2', 'FAL']) assert(photos.parseCommons(commons(license)), license);
  for (const license of ['', 'Fair use', 'Non-free', 'All rights reserved', 'CC BY-NC 4.0', 'CC BY-ND 4.0', 'CC BY-SA 4.0 / Fair use', 'Unknown']) assert.equal(photos.parseCommons(commons(license)), null, license);
  assert.equal(photos.parseCommons({}), null);
  assert.equal(photos.parseCommons(commons('CC BY 4.0', { Restrictions: { value: 'non-commercial' } })), null);
  assert.equal(photos.plainText('<script>bad()</script><b>А</b>&nbsp;&#x41;&#99999999;'), 'А A');
});

test('CLI validates arguments and dry-run has no network or filesystem side effects', async t => {
  assert.deepEqual(photos.parseArgs(['--limit', '10', '--only', 't72b3,mq9', '--force', '--dry-run']), { limit: 10, only: new Set(['t72b3', 'mq9']), force: true, dryRun: true });
  for (const args of [['--limit', '-1'], ['--limit'], ['--limit', '1.5'], ['--only', '../outside'], ['--only', 'unknown'], ['--unknown']]) assert.throws(() => photos.parseArgs(args));
  const dir = path.join(temp(t), 'never-created'), lines = [];
  await photos.run({ outDir: dir, samples: [sample('t72b3'), sample('mq9')], limit: 1, dryRun: true, log: line => lines.push(line), fetchImpl() { throw Error('dry-run использовал сеть'); } });
  assert.equal(fs.existsSync(dir), false);
  assert.equal(lines.length, 4); // заголовок, запасной поиск, статистика
  assert(lines[0].startsWith('t72b3: https://en.wikipedia.org/'));
});

test('downloader saves verified JPEG and attribution, shares analogs, resumes and repairs missing files', async t => {
  const selected = [sample('a3_slammer'), sample('merkava4')];
  const article = wikipedia({ title: 'Merkava', fullurl: 'https://en.wikipedia.org/wiki/Merkava' });
  const f = fakeRun(t, selected, [article, commons(), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })]);
  const result = await photos.run(f.options);
  assert.equal(result.title, 2); assert.equal(result.reused, 1); assert.equal(result.errors, 0);
  assert.equal(f.calls.length, 3);
  for (let i = 0; i < f.calls.length; i++) {
    assert.equal(f.calls[i].init.headers['User-Agent'], photos.USER_AGENT);
    if (i) assert(f.calls[i].time - f.calls[i - 1].time >= 400);
  }
  let index = JSON.parse(fs.readFileSync(path.join(f.dir, 'index.json')));
  assert.equal(index.a3_slammer.file, 'a3_slammer.jpg');
  assert.equal(index.merkava4.file, index.a3_slammer.file);
  assert.equal(index.a3_slammer.analogOf, sample('a3_slammer').analog);
  assert.equal(Object.hasOwn(index.merkava4, 'analogOf'), false);
  assert.equal(index.merkava4.matchedBy, 'title');
  assert.deepEqual(fs.readFileSync(path.join(f.dir, index.merkava4.file)), jpeg);
  assert.equal((await photos.run(f.options)).skipped, 2);
  assert.equal(f.calls.length, 3);
  delete index.merkava4;
  fs.writeFileSync(path.join(f.dir, 'index.json'), JSON.stringify(index));
  assert.equal((await photos.run({ ...f.options, only: new Set(['merkava4']) })).reused, 1);
  assert.equal(f.calls.length, 3);
  fs.unlinkSync(path.join(f.dir, index.a3_slammer.file));
  const repair = fakeRun(t, selected, [article, commons(), new Response(png, { headers: { 'content-type': 'image/png' } })], { outDir: f.dir });
  assert.equal((await photos.run(repair.options)).errors, 0);
  index = JSON.parse(fs.readFileSync(path.join(f.dir, 'index.json')));
  assert.equal(index.merkava4.file, 'a3_slammer.png');
  const force = fakeRun(t, selected, [article, commons(), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })], { outDir: f.dir, force: true });
  assert.equal((await photos.run(force.options)).skipped, 0);
  assert.equal(force.calls.length, 3);
});

test('missing title falls back to search; nonfree Commons image is never downloaded', async t => {
  const absent = { query: { pages: { '-1': { missing: '', title: 'Absent' } } } };
  const noVariant = { query: { pages: {} } }; // поиск снимка именно T-72B3 на Commons ничего не дал
  const f = fakeRun(t, [sample('t72b3')], [noVariant, absent, wikipedia(), commons('Fair use'), commons('Fair use')]);
  const result = await photos.run(f.options);
  assert.equal(result.notFound, 1); assert.equal(result.errors, 0);
  assert.equal(f.calls[2].url.searchParams.get('generator'), 'search');
  assert.deepEqual(fs.readdirSync(f.dir), []);
  const search = fakeRun(t, [sample('t72b3')], [noVariant, absent, wikipedia(), commons(), new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })]);
  assert.equal((await photos.run(search.options)).search, 1);
  assert.equal(JSON.parse(fs.readFileSync(path.join(search.dir, 'index.json'))).t72b3.matchedBy, 'search');
  const missing = fakeRun(t, [sample('t72b3')], [noVariant, absent, absent, absent]);
  assert.equal((await photos.run(missing.options)).notFound, 1);
});

test('bad bytes and oversized downloads leave no photo or index entry', async t => {
  for (const response of [new Response('<html>', { headers: { 'content-type': 'image/jpeg' } }), new Response(jpeg, { headers: { 'content-type': 'image/jpeg', 'content-length': String(4 * 1024 * 1024) } }), new Response(Buffer.alloc(3 * 1024 * 1024 + 1), { headers: { 'content-type': 'image/jpeg' } })]) {
    const f = fakeRun(t, [sample('t72b3')], [{ query: { pages: {} } }, wikipedia(), commons(), response]);
    assert.equal((await photos.run(f.options)).errors, 1);
    assert.deepEqual(fs.readdirSync(f.dir), []);
  }
});

test('request queue retries 429/5xx, honors Retry-After and has a total deadline', async () => {
  const clock = fakeClock(), calls = [];
  const replies = [new Response('', { status: 429, headers: { 'retry-after': '2' } }), new Response('', { status: 503 }), json(wikipedia())];
  const client = photos.createClient({ ...clock, fetchImpl: async () => { calls.push(clock.now()); return replies.shift(); } });
  assert.equal(photos.parseWikipedia(await client.request('https://en.wikipedia.org/w/api.php')).article, 'T-72');
  assert.equal(calls.length, 3);
  assert(calls[1] - calls[0] >= 2000); assert(calls[2] - calls[1] >= 2000);
  const short = photos.createClient({ ...fakeClock(), maxTimeMs: 1000, fetchImpl: async () => new Response('', { status: 429, headers: { 'retry-after': '300' } }) });
  await assert.rejects(short.request('https://en.wikipedia.org/w/api.php'), { code: 'DEADLINE' });
  let attempts = 0;
  const failed = photos.createClient({ ...fakeClock(), fetchImpl: async () => { attempts++; return new Response('', { status: 500 }); } });
  await assert.rejects(failed.request('https://en.wikipedia.org/w/api.php'), /HTTP 500/);
  assert.equal(attempts, 5);
});

test('photo API serves indexed JPEG/PNG, exposes attribution and rejects traversal and malformed URLs', async t => {
  const dir = temp(t), outside = path.join(temp(t), 'outside.jpg');
  fs.writeFileSync(outside, jpeg);
  fs.writeFileSync(path.join(dir, 't72b3.jpg'), jpeg); fs.writeFileSync(path.join(dir, 'mq9.png'), png);
  const entry = { file: 't72b3.jpg', license: 'CC BY 4.0', artist: 'Author', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Tank.jpg', article: 'T-72' };
  const index = { t72b3: entry, mq9: { ...entry, file: 'mq9.png' }, a3_slammer: { ...entry, analogOf: 'неверные данные индекса' }, t90m: { ...entry, file: '../outside.jpg' }, bmp2: { ...entry, file: outside }, btr80: { ...entry, file: 'missing.jpg' }, m1a2: { ...entry, commonsUrl: 'javascript:alert(1)' } };
  const writeIndex = () => fs.writeFileSync(path.join(dir, 'index.json'), JSON.stringify(index));
  writeIndex();
  assert.equal(backend.photos(dir).get('t72b3').artist, 'Author');
  assert.equal(backend.photos(dir).get('a3_slammer').analogOf, sample('a3_slammer').analog);
  for (const id of ['t72b3', 'mq9']) {
    const chunks = [], res = new Writable({ write(chunk, _, next) { chunks.push(chunk); next(); } });
    res.writeHead = (status, headers) => { res.status = status; res.headers = headers; };
    assert.equal(backend.photo({ method: 'GET' }, res, new URL('http://localhost/api/armies/photo/' + id), dir), true);
    await finished(res);
    assert.equal(res.status, 200);
    assert.equal(res.headers['Content-Type'], id === 'mq9' ? 'image/png' : 'image/jpeg');
    assert.equal(res.headers['X-Content-Type-Options'], 'nosniff');
    assert.deepEqual(Buffer.concat(chunks), id === 'mq9' ? png : jpeg);
  }
  for (const id of ['t90m', 'bmp2', 'btr80', 'm1a2', 'unknown', '%2e%2e%2foutside', 't72b3%5c..%5coutside', '%E0%A4%A', '%00', '__proto__']) {
    const res = { writeHead(status) { this.status = status; }, end() {} };
    assert.equal(backend.photo({ method: 'GET' }, res, new URL('http://localhost/api/armies/photo/' + id), dir), true);
    assert.equal(res.status, 404, id);
  }
  assert.equal(backend.photo({ method: 'POST' }, {}, new URL('http://localhost/api/armies/photo/t72b3'), dir), false);
  // Маршрут подключён к существующему raw(), после проверки сессии в server.js.
  const missing = { writeHead(status) { this.status = status; }, end() {} };
  assert.equal(backend.raw({ method: 'GET' }, missing, new URL('http://localhost/api/armies/photo/%2foutside')), true);
  assert.equal(missing.status, 404);
  const original = fs.readFileSync;
  t.mock.method(fs, 'readFileSync', (file, ...args) => file === path.join(photos.OUT, 'index.json') ? JSON.stringify(index) : original(file, ...args));
  const realpath = fs.realpathSync, stat = fs.statSync;
  t.mock.method(fs, 'realpathSync', (file, ...args) => String(file).startsWith(photos.OUT) ? realpath(path.join(dir, path.relative(photos.OUT, file)), ...args) : realpath(file, ...args));
  t.mock.method(fs, 'statSync', (file, ...args) => String(file).startsWith(photos.OUT) ? stat(path.join(dir, path.relative(photos.OUT, file)), ...args) : stat(file, ...args));
  assert.equal(backend.reference().samples.find(s => s.id === 't72b3').photo.license, 'CC BY 4.0');
  // Даже если файл существует, симлинк за пределы папки запрещён.
  t.mock.method(fs, 'realpathSync', (file, ...args) => file === path.join(dir, 't72b3.jpg') ? outside : realpath(file, ...args));
  assert.equal(backend.photos(dir).file('t72b3'), null);
});

// Минимальный DOM: проверяем действительные обработчики, без браузера и сервера.
function ui(fetchImpl) {
  class Element {
    constructor(tag) { this.tag = tag; this.childNodes = []; this.dataset = {}; this.events = {}; this.isConnected = true; this.content = {}; }
    append(...nodes) { this.childNodes.push(...nodes); }
    replaceChildren(...nodes) { this.childNodes = nodes; }
    setAttribute(key, value) { this[key] = value; if (key === 'data-cls') this.dataset.cls = value; }
    addEventListener(key, fn) { this.events[key] = fn; }
    showModal() { this.open = true; }
    close() { this.open = false; this.events.close?.(); }
    remove() { this.removed = true; }
  }
  const body = new Element('body'), elements = new Map(), created = [];
  const document = { body, createElement: tag => { const node = new Element(tag); created.push(node); return node; }, getElementById: id => { if (!elements.has(id)) elements.set(id, new Element('div')); return elements.get(id); }, querySelectorAll: () => [], createTextNode: text => ({ textContent: text }) };
  const objectUrls = Object.assign(class extends URL {}, { createObjectURL: () => 'blob:test', revokeObjectURL() {} });
  const context = vm.createContext({ document, URL: objectUrls, URLSearchParams, window: { addEventListener() {} }, fetch: fetchImpl, setTimeout, clearTimeout, IntersectionObserver: class { observe() {} unobserve() {} } });
  const html = fs.readFileSync(path.join(__dirname, '../control-center/armies.html'), 'utf8');
  const source = html.match(/<script>\s*([\s\S]*?)<\/script>/)[1].replace('action(start);', 'globalThis.ui = { picture, loadPicture, showPhoto, setSamples: rows => { samples = new Map(rows.map(s => [s.id, s])); } };');
  vm.runInContext(source, context);
  return { ...context.ui, body, created };
}

test('cards use authenticated photo fetch, safe text attribution and an accessible enlarged view', async () => {
  const calls = [];
  const page = ui(async (url, init) => { calls.push({ url, init }); return new Response(jpeg); });
  const record = { ...real.publicSample(sample('a3_slammer')), photo: { artist: '<img onerror=bad()>', license: 'CC BY-SA 4.0', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Test.jpg', analogOf: 'Merkava Mk 4' } };
  page.setSamples([record]);
  // С превью из игры вымышленная техника показывает его, а не фото аналога.
  assert.equal(page.picture({ real: record.id, realClass: 'MBT', section: 'vehicles', class: 'B_MBT_01_cannon_F', preview: true }).photo, null);
  const box = page.picture({ real: record.id, realClass: 'MBT', section: 'vehicles', class: 'B_MBT_01_cannon_F', preview: false });
  assert.equal(box.credit.hidden, true);
  await page.loadPicture(box);
  assert.equal(calls[0].url, '/api/armies/photo/a3_slammer');
  assert.equal(calls[0].init.headers['x-nero-session'], '__SESSION_TOKEN__');
  assert(!calls[0].url.includes('__SESSION_TOKEN__'));
  const img = page.created.find(node => node.tag === 'img');
  assert.equal(box.credit.hidden, true);
  img.events.load();
  assert.equal(box.childNodes[0], img);
  assert.equal(box.credit.hidden, false);
  assert.equal(box.role, 'button'); assert.equal(box.tabindex, '0');
  let prevented = false;
  box.onkeydown({ key: 'Enter', preventDefault() { prevented = true; } });
  assert.equal(prevented, true);
  const dialog = page.body.childNodes[0];
  assert.equal(dialog.open, true);
  assert.equal(dialog.childNodes[1].src, 'blob:test');
  const credit = dialog.childNodes[2];
  assert.equal(credit.childNodes[0].textContent, 'Фото: <img onerror=bad()>, CC BY-SA 4.0, Wikimedia Commons');
  assert.equal(credit.childNodes[0].href, record.photo.commonsUrl);
  assert.equal(credit.childNodes[1].textContent, 'аналог: Merkava Mk 4');
  assert.equal(credit.childNodes[0].innerHTML, undefined);
  dialog.childNodes[0].events.click(); assert.equal(dialog.removed, true);
  box.onclick(); assert.equal(page.body.childNodes[1].open, true);
});

test('missing real photo falls back to the previous game preview', async () => {
  const calls = [];
  const page = ui(async url => { calls.push(url); return new Response(jpeg, { status: calls.length === 1 ? 404 : 200 }); });
  page.setSamples([{ ...real.publicSample(sample('t72b3')), photo: { artist: null, license: 'Public domain', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Test.jpg' } }]);
  const box = page.picture({ real: 't72b3', realClass: 'MBT', section: 'vehicles', class: 'mod_t72b3', preview: true });
  await page.loadPicture(box);
  assert.deepEqual(calls, ['/api/armies/photo/t72b3', '/api/armies/preview/mod_t72b3']);
  assert.equal(box.credit.hidden, true);
});

test('infantry and realworld pictures fetch their own authenticated routes and enlarge with attribution', async () => {
  const calls = [];
  const page = ui(async (url, init) => { calls.push({ url, init }); return new Response(jpeg); });
  for (const [section, key, route] of [['infantry', 'us|medic', '/api/armies/infantry-photo/us/medic'], ['realworld', 'missiles|aim9x', '/api/armies/realworld-photo/missiles/aim9x']]) {
    const unit = { section, class: key, label: 'Тест', photoKey: key, photoAnalog: section === 'infantry', photoArmy: 'Армия США', photo: { license: 'CC BY 4.0', artist: 'Author', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Photo.jpg' } };
    const box = page.picture(unit);
    await page.loadPicture(box);
    assert.equal(calls.at(-1).url, route); assert(Object.hasOwn(calls.at(-1).init.headers, 'x-nero-session'));
    const img = page.created.filter(node => node.tag === 'img').at(-1);
    img.events.load(); assert.equal(box.credit.hidden, false);
    box.onclick();
    const dialog = page.body.childNodes.at(-1); assert.equal(dialog.open, true);
    assert.match(dialog.childNodes[2].childNodes[0].textContent, /Author, CC BY 4.0, Wikimedia Commons/);
    if (section === 'infantry') assert.equal(dialog.childNodes[2].childNodes[1].textContent, 'аналог: Армия США');
  }
});

// Regression coverage for real-network failures (all requests are fake).
{
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const photos = require('../tools/fetch-vehicle-photos');
const common = require('../tools/photo-common');
const real = require('../control-center/real-vehicles');
const { runReference } = require('../tools/fetch-reference-photos');
const subject = require('../tools/photo-subject');
const { realworldJobs } = require('../tools/reference-photo-jobs');
const json = value => new Response(JSON.stringify(value));
const jpeg = () => new Response(Buffer.from([0xff, 0xd8, 0xff, 0xd9]), { headers: { 'content-type': 'image/jpeg' } });
function candidate(name, width = 2400) {
  return { title: 'File:' + name, imageinfo: [{ width, height: 1200,
    thumburl: 'https://upload.wikimedia.org/' + name,
    descriptionurl: 'https://commons.wikimedia.org/wiki/File:' + name,
    extmetadata: { LicenseShortName: { value: 'CC BY 4.0' } } }] };
}
const response = (...rows) => ({ query: { pages: Object.fromEntries(rows.map((r, i) => [i + 1, r])) } });
function fixture(t, replies) {
  const outDir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-network-photos-'));
  t.after(() => fs.rmSync(outDir, { force: true, recursive: true }));
  let clock = 0;
  const calls = [], lines = [];
  return { outDir, calls, lines, options: { outDir, log: s => lines.push(s), now: () => clock,
    sleep: async ms => { clock += ms; }, fetchImpl: async url => {
      calls.push(new URL(url)); assert(replies.length, 'лишний запрос: ' + url);
      const r = replies.shift(); return r instanceof Response ? r : json(r);
    } } };
}

test('too-busy API responses retry five times with the specified backoff', async () => {
  let clock = 0, attempts = 0; const times = [];
  const client = common.createClient({ now: () => clock, sleep: async ms => { clock += ms; },
    fetchImpl: async () => { times.push(clock); return json(++attempts < 5 ? { error: { code: 'cirrussearch-too-busy-error' } } : { ok: true }); } });
  assert.deepEqual(await client.request('https://commons.wikimedia.org/w/api.php'), { ok: true });
  assert.equal(attempts, 5);
  assert.deepEqual(times.slice(1).map((n, i) => n - times[i]), [2000, 5000, 15000, 30000]);
});

test('default run has no total deadline even after two hours', () => {
  let clock = 0;
  const client = common.createClient({ now: () => clock });
  clock = 2 * 60 * 60 * 1000;
  assert.doesNotThrow(() => client.check());
});

test('unrelated search results for Osa never download a Patriot image', async t => {
  const wrong = { title: 'MIM-104 Patriot', pageimage: 'Patriot.jpg', fullurl: 'https://en.wikipedia.org/wiki/MIM-104_Patriot', thumbnail: { source: 'https://upload.wikimedia.org/Patriot.jpg' } };
  const f = fixture(t, [response(wrong), response(wrong), response(candidate('Patriot.jpg'))]);
  const stats = await photos.run({ ...f.options, samples: [real.BY_ID.get('osa')] });
  assert.equal(stats.errors, 0); assert.equal(stats.notFound, 1);
  assert(f.calls.every(u => u.hostname !== 'upload.wikimedia.org'));
});

test('infantry cascade reaches a shorter army soldiers search', async t => {
  const f = fixture(t, [response(), response(), response(candidate('Afghan_soldiers.jpg')), jpeg()]);
  const stats = await runReference({ ...f.options, mode: 'infantry', jobs: [{ id: 'afghanistan|medic', country: 'afghanistan', role: 'medic', query: 'old narrow query' }] });
  assert.equal(stats.errors, 0); assert.equal(stats.saved, 1);
  assert.equal(f.calls[0].searchParams.get('gsrsearch'), 'Afghan National Army soldier combat medic');
  assert.equal(f.calls[1].searchParams.get('gsrsearch'), 'combat medic soldier');
  assert.equal(f.calls[2].searchParams.get('gsrsearch'), 'Afghan National Army soldiers');
  assert.equal(JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')))['afghanistan|medic'].role, 'general');
});

test('designation matching ignores case and separators, rejects other systems and partial words', () => {
  const job = id => photos.plan(real.BY_ID.get(id));
  for (const [id, name] of [['osa', 'File:9k33-Osa.jpg'], ['osa', 'File:OSA.jpg'], ['kub', 'File:2 K 12.jpg'], ['s400', 'File:s 400_launcher.jpg'], ['patriot', 'File:MIM_104.jpg']]) assert(subject.matchesSubject(job(id), null, name), name);
  for (const [id, name] of [['osa', 'Patriot.jpg'], ['patriot', 'Osa.jpg'], ['s400', 'Rhea.jpg'], ['s400', 'S-500.jpg'], ['s400', 'S4000.jpg'], ['osa', 'Mimosa.jpg'], ['tor', 'Torpedo.jpg']]) assert.equal(subject.matchesSubject(job(id), null, name), false, id + '/' + name);
  assert(subject.matchesSubject(job('osa'), '9K33 Osa', 'Uninformative.jpg'));
  assert.equal(subject.matchesSubject(job('osa'), 'MIM-104 Patriot', 'Uninformative.jpg'), false);
});

test('429 and permanent too-busy errors stop after five attempts; nontransient API errors do not retry', async () => {
  for (const code of ['429', 'cirrussearch-too-busy-error', 'badvalue']) {
    let attempts = 0, clock = 0;
    const client = common.createClient({ now: () => clock, sleep: async ms => { clock += ms; }, fetchImpl: async () => {
      attempts++; return code === '429' ? new Response('', { status: 429 }) : json({ error: { code } });
    } });
    await assert.rejects(client.request('https://commons.wikimedia.org/w/api.php'), new RegExp(code));
    assert.equal(attempts, code === 'badvalue' ? 1 : 5);
    assert.equal(clock, code === 'badvalue' ? 0 : 52000);
  }
});

test('CLI time limit is explicit, positive and expressed in minutes', async () => {
  assert.equal(photos.parseArgs([]).maxTimeMs, undefined);
  assert.equal(photos.parseArgs(['--time-limit', '90']).maxTimeMs, 5400000);
  assert.equal(photos.parseArgs(['--time-limit', '.5']).maxTimeMs, 30000);
  assert.equal(photos.parseArgs(['--verify']).verify, true);
  for (const value of ['0', '-1', 'NaN', 'Infinity', '', 'foo']) assert.throws(() => photos.parseArgs(['--time-limit', value]));
  let clock = 0;
  const client = common.createClient({ now: () => clock, maxTimeMs: 60000 });
  clock = 60000; assert.throws(() => client.check(), { code: 'DEADLINE' });
});

test('all realworld aircraft, missiles and air-defence records have exact article plans', () => {
  const jobs = realworldJobs();
  for (const j of jobs) { assert(j.title, j.id); assert(subject.subjectTokens(j).length, j.id); }
  for (const [id, title] of [['air_defense|osa', '9K33 Osa'], ['air_defense|s400', 'S-400 missile system'], ['air_defense|patriot_pac3_mse', 'MIM-104 Patriot'], ['missiles|kh101', 'Kh-101'], ['aircraft|ka52', 'Kamov Ka-52']]) assert.equal(jobs.find(j => j.id === id).title, title);
});

test('Commons category evaluates files beyond the first five and shares a labelled general photo', async t => {
  const names = Array.from({ length: 8 }, (_, i) => 'Russian_soldier_' + i + '.jpg');
  const rows = names.map((name, i) => candidate(name, i === 7 ? 3000 : 640));
  const f = fixture(t, [{ query: { categorymembers: [{ title: 'File:parade.jpg' }, ...names.map(name => ({ title: 'File:' + name }))] } }, response(...rows), jpeg()]);
  const jobs = ['medic', 'sniper'].map(role => ({ id: 'russia|' + role, country: 'russia', role, query: 'legacy' }));
  const stats = await runReference({ ...f.options, mode: 'infantry', jobs });
  assert.equal(stats.errors, 0); assert.equal(stats.saved, 2); assert.equal(f.calls.length, 3);
  assert.equal(f.calls[0].searchParams.get('list'), 'categorymembers');
  assert.equal(f.calls[0].searchParams.get('cmtype'), 'file'); assert.equal(f.calls[0].searchParams.get('cmlimit'), '20');
  assert(!f.calls[1].searchParams.get('titles').includes('parade'));
  const index = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')));
  assert.equal(index['russia|sniper'].role, 'general'); assert.equal(index['russia|medic'].photoOwner, 'russia|general');
  assert.equal(index['russia|general'].commonsUrl.endsWith('_7.jpg'), true);
});

test('infantry tries army alone last and only then uses an original of at least 640 px', async t => {
  const f = fixture(t, [response(candidate('Afghan_National_Army_medic.jpg', 640)), response(), response(candidate('Afghan_soldiers.jpg', 639)), response(candidate('museum.jpg')), jpeg()]);
  const stats = await runReference({ ...f.options, mode: 'infantry', jobs: [{ id: 'afghanistan|medic', country: 'afghanistan', role: 'medic', query: 'legacy' }] });
  assert.equal(stats.errors, 0); assert.equal(stats.saved, 1);
  assert.equal(f.calls[3].searchParams.get('gsrsearch'), 'Afghan National Army');
  const row = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')))['afghanistan|medic'];
  assert.equal(row.quality, 'low'); assert.equal(row.width, 640); assert.equal(row.role, 'medic');
});

test('later infantry high-quality fallback wins over a low-quality role photo', async t => {
  const f = fixture(t, [response(candidate('Afghan_National_Army_medic.jpg', 640)), response(), response(candidate('Afghan_soldiers.jpg', 1024)), jpeg()]);
  const stats = await runReference({ ...f.options, mode: 'infantry', jobs: [{ id: 'afghanistan|medic', country: 'afghanistan', role: 'medic', query: 'legacy' }] });
  assert.equal(stats.errors, 0);
  const row = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')))['afghanistan|medic'];
  assert.equal(row.quality, undefined); assert.equal(row.width, 1024); assert.equal(row.role, 'general');
});

test('vehicle low-quality fallback keeps its Wikipedia evidence after all other stages fail', async t => {
  const wiki = { title: '9K33 Osa', fullurl: 'https://en.wikipedia.org/wiki/9K33_Osa', pageimage: 'Unknown.jpg', thumbnail: { source: 'https://upload.wikimedia.org/Unknown.jpg' } };
  const f = fixture(t, [response(wiki), response(candidate('Unknown.jpg', 640)), response(candidate('Patriot.jpg')), jpeg()]);
  const stats = await photos.run({ ...f.options, samples: [real.BY_ID.get('osa')] });
  assert.equal(stats.errors, 0); assert.equal(stats.title, 1);
  const row = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json'))).osa;
  assert.equal(row.quality, 'low'); assert.equal(row.article, '9K33 Osa'); assert.equal(row.photoOwner, 'osa');
});

test('a low-quality original without a generated thumbnail is downloaded only after the cascade', async t => {
  const original = candidate('Osa.jpg', 640);
  delete original.imageinfo[0].thumburl;
  original.imageinfo[0].url = 'https://upload.wikimedia.org/Osa-original.jpg';
  const f = fixture(t, [response(), response(), response(original), jpeg()]);
  const stats = await photos.run({ ...f.options, samples: [real.BY_ID.get('osa')] });
  assert.equal(stats.errors, 0); assert.equal(stats.search, 1);
  assert.equal(f.calls.at(-1).href, original.imageinfo[0].url);
  assert.equal(JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json'))).osa.quality, 'low');
  original.imageinfo[0].url = 'https://evil.test/Osa.jpg';
  assert.deepEqual(common.commonsCandidates(response(original), false, true), []);
});

test('the same Commons image is not shared between different subjects even when both appear in the filename', async t => {
  const credit = response(candidate('Osa_and_Patriot.jpg'));
  const f = fixture(t, [response(), response(), credit, jpeg(), response(), response(), credit, jpeg()]);
  const stats = await photos.run({ ...f.options, samples: ['osa', 'patriot'].map(id => real.BY_ID.get(id)) });
  assert.equal(stats.errors, 0); assert.equal(stats.search, 2);
  const index = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')));
  assert.notEqual(index.osa.file, index.patriot.file); assert.equal(index.osa.photoOwner, 'osa'); assert.equal(index.patriot.photoOwner, 'patriot');
});

test('verify checks source names and shared-file ownership without networking or writing', async t => {
  const f = fixture(t, []);
  common.savePhoto(f.outDir, 'a3_defender.jpg', Buffer.from('local fixture'));
  common.savePhoto(f.outDir, 'a3_rhea.jpg', Buffer.from('local fixture'));
  const row = { file: 'a3_defender.jpg', article: null, license: 'CC BY 4.0', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Patriot.jpg' };
  const index = { osa: row, patriot: row, s400: { ...row, file: 'a3_rhea.jpg', commonsUrl: 'https://commons.wikimedia.org/wiki/File:S-500.jpg' } };
  common.savePhotoIndex(f.outDir, index);
  const before = fs.readFileSync(path.join(f.outDir, 'index.json'));
  const report = await photos.run({ ...f.options, verify: true, force: true });
  assert.deepEqual(new Set(report.suspicious.map(r => r.id)), new Set(['osa', 'patriot', 's400']));
  assert.deepEqual(fs.readFileSync(path.join(f.outDir, 'index.json')), before); assert.equal(f.calls.length, 0);
  assert(f.lines.some(s => s.includes('подозрительно')));
  fs.writeFileSync(path.join(f.outDir, 'index.json'), '{broken');
  await assert.rejects(photos.run({ ...f.options, verify: true }), /index.json/);
});

test('an invalid saved match is removed rather than resumed or retained when no replacement is found', async t => {
  const f = fixture(t, [response(), response(), response()]);
  common.savePhoto(f.outDir, 'old.jpg', Buffer.from('local fixture'));
  common.savePhotoIndex(f.outDir, { osa: { file: 'old.jpg', license: 'CC BY 4.0', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Patriot.jpg' } });
  const stats = await photos.run({ ...f.options, samples: [real.BY_ID.get('osa')] });
  assert.equal(stats.errors, 0); assert.equal(stats.notFound, 1); assert.equal(stats.skipped, 0);
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json'))), {});
});

test('progress is printed after every 25 samples even when no sample has a photo plan', async t => {
  const f = fixture(t, []);
  await photos.run({ ...f.options, samples: Array.from({ length: 51 }, (_, i) => ({ id: 'generic_' + i, generic: true })) });
  assert.deepEqual(f.lines.filter(s => s.startsWith('Прогресс:')).map(s => s.match(/\d+\/\d+/)[0]), ['25/51', '50/51']);
  assert.equal(f.calls.length, 0);
});

test('thematic role photo of any army is tried before the general army photo and is marked', async t => {
  const f = fixture(t, [response(), response(candidate('Stinger_MANPADS_soldier.jpg')), jpeg()]);
  const stats = await runReference({ ...f.options, mode: 'infantry', jobs: [{ id: 'afghanistan|air_defense', country: 'afghanistan', role: 'air_defense', query: 'legacy' }] });
  assert.equal(stats.errors, 0); assert.equal(stats.saved, 1);
  assert.equal(f.calls[1].searchParams.get('gsrsearch'), 'Igla MANPADS soldier');
  const row = JSON.parse(fs.readFileSync(path.join(f.outDir, 'index.json')))['afghanistan|air_defense'];
  assert.equal(row.role, 'air_defense'); assert.equal(row.thematic, true);
});

test('Russian-named samples also search ru.wikipedia and are confirmed by the Russian word', () => {
  const job = photos.plan(real.BY_ID.get('khrizantema'));
  assert.equal(job.ruTokens[0], 'хризантема');
  assert(subject.matchesSubject(job, 'Хризантема (противотанковый ракетный комплекс)', 'File:X.jpg'));
  assert.equal(subject.matchesSubject(job, 'Корнет (противотанковый ракетный комплекс)', 'File:X.jpg'), false);
  assert.match(subject.wikipediaUrl({ query: job.ruQuery }, true, 'ru'), /^https:\/\/ru\.wikipedia\.org\//);
  assert.equal(photos.plan(real.BY_ID.get('a3_varsuk')).ruQuery, undefined);
});

test('manually picked photos survive verification; the hunt list names only known samples', () => {
  const hunt = require('../tools/photo-hunt');
  for (const id of Object.keys(hunt.QUERIES)) assert(real.BY_ID.has(id), id);
  const row = { file: 'x.jpg', license: 'CC BY 4.0', commonsUrl: 'https://commons.wikimedia.org/wiki/File:Unrelated.jpg', article: null, matchedBy: 'manual', subject: 'manual:linebacker', photoOwner: 'linebacker' };
  const jobs = [{ id: 'linebacker', ...photos.plan(real.BY_ID.get('linebacker')) }];
  const reasons = dir => subject.inspectIndex({ linebacker: row }, jobs, dir).suspicious.flatMap(r => r.reasons);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aw-manual-')); fs.writeFileSync(path.join(dir, 'x.jpg'), Buffer.from([0xff, 0xd8, 0xff, 0xd9]));
  assert.deepEqual(reasons(dir), []);
  assert(subject.inspectIndex({ linebacker: { ...row, matchedBy: 'search' } }, jobs, dir).suspicious.length);
  fs.rmSync(dir, { recursive: true, force: true });
});

}

test('a modification takes a Commons photo naming it; thumb.wikimedia.org previews are accepted', async t => {
  const re = id => new RegExp(photos.plan(sample(id)).variant.re, 'i');
  assert(re('t72b').test('T-72B tank 2014') && !re('t72b').test('T-72B3 2015') && !re('t72b').test('T-72BA'));
  assert(re('mi24p').test('Mil Mi-24P Hind') && !re('mi24p').test('Mi-24PN'));
  assert.notEqual(photos.plan(sample('t72a')).key, photos.plan(sample('t72b')).key);
  const name = 'T-72B3_-_Tankbiathlon.jpg';
  const found = { query: { pages: { 9: { title: 'File:' + name, imageinfo: [{
    url: 'https://upload.wikimedia.org/wikipedia/commons/a/ab/' + name, width: 2400, height: 1600,
    thumburl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ab/' + name + '/1280px-' + name,
    descriptionurl: 'https://commons.wikimedia.org/wiki/File:' + name, extmetadata: { LicenseShortName: { value: 'CC BY-SA 4.0' } }
  }] } } } };
  const f = fakeRun(t, [sample('t72b3')], [found, new Response(jpeg, { headers: { 'content-type': 'image/jpeg' } })]);
  await photos.run(f.options);
  assert.equal(f.calls[1].url.hostname, 'thumb.wikimedia.org');
  const row = JSON.parse(fs.readFileSync(path.join(f.dir, 'index.json'))).t72b3;
  assert.equal(row.matchedBy, 'variant'); assert.equal(row.commonsUrl, 'https://commons.wikimedia.org/wiki/File:' + name);
});
