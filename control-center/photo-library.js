'use strict';
const path = require('node:path');
const common = require('../tools/photo-common');
const infantry = require('./infantry-photos');
const { realworldJobs, GROUPS } = require('../tools/reference-photo-jobs');
const ROOT = path.join(__dirname, '..', 'data');
const INFANTRY_DIR = path.join(ROOT, 'infantry-photos');
const REALWORLD_DIR = path.join(ROOT, 'realworld-photos');
const COMPONENT = /^[A-Za-z0-9_-]{1,128}$/;
function library(directory, type) {
  const index = common.readPhotoIndex(directory);
  function entry(key) {
    if (typeof key !== 'string') return null;
    const [group, role, extra] = key.split('|');
    if (extra !== undefined || !COMPONENT.test(group) || !COMPONENT.test(role || '')) return null;
    if (type === 'infantry' ? !Object.hasOwn(infantry.ARMIES, group) || !Object.hasOwn(infantry.ROLES, role) : !Object.hasOwn(GROUPS, group)) return null;
    let result = common.indexedPhoto(index, key, directory);
    if (!result && type === 'infantry') result = common.indexedPhoto(index, group + '|general', directory);
    // Индекс не может сослаться на фото другой армии или другого справочника.
    if (!result || !result.row.file.startsWith(group + '/')) return null;
    return result;
  }
  return { file: key => entry(key)?.file || null, get: key => {
    const row = entry(key)?.row;
    return row ? { artist: typeof row.artist === 'string' ? row.artist : null, license: row.license, commonsUrl: row.commonsUrl, role: row.role || null, thematic: row.thematic === true } : null;
  } };
}
const infantryPhotos = (directory = INFANTRY_DIR) => library(directory, 'infantry');
function realworldReference(directory = REALWORLD_DIR) {
  const photos = library(directory, 'realworld');
  return realworldJobs().map(job => ({ ...job, photoKey: job.id, photo: photos.get(job.id) }));
}
function referencePhoto(req, res, url, directories = {}) {
  if (req.method !== 'GET') return false;
  const routes = [['/api/armies/infantry-photo/', 'infantry', directories.infantry || INFANTRY_DIR], ['/api/armies/realworld-photo/', 'realworld', directories.realworld || REALWORLD_DIR]];
  const route = routes.find(([prefix]) => url.pathname.startsWith(prefix));
  if (!route) return false;
  const [prefix, type, directory] = route;
  let key = '';
  try {
    const parts = url.pathname.slice(prefix.length).split('/').map(decodeURIComponent);
    if (parts.length === 2 && parts.every(p => COMPONENT.test(p))) key = parts.join('|');
  } catch {}
  const file = library(directory, type).file(key);
  return sendPhoto(res, file);
}
function sendPhoto(res, file) {
  if (!file) {
    res.writeHead(404, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify({ error: 'Фотографии для этого образца нет.' })); return true;
  }
  res.writeHead(200, { 'Content-Type': file.endsWith('.png') ? 'image/png' : 'image/jpeg', 'Cache-Control': 'private, max-age=3600', 'X-Content-Type-Options': 'nosniff', 'Content-Security-Policy': "default-src 'none'" });
  const stream = require('node:fs').createReadStream(file);
  stream.on('error', () => res.destroy()); stream.pipe(res); return true;
}
module.exports = { INFANTRY_DIR, REALWORLD_DIR, library, infantryPhotos, realworldReference, referencePhoto, sendPhoto };
