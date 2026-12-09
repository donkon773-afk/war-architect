'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const durable = require('./durable');

const dir = path.join(__dirname, 'data', 'antistasi', 'map-plans');
const deletedDir = path.join(__dirname, 'data', 'antistasi', 'deleted');
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function boundedText(value, name, max, required = true) {
  if (typeof value !== 'string' || value.length > max || /[\u0000-\u001f]/.test(value)) throw Error(`${name}: некорректный текст.`);
  const result = value.trim();
  if (required && !result) throw Error(`${name}: заполните поле.`);
  return result;
}

function number(value, name, min, max) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) throw Error(`${name}: допустимо значение от ${min} до ${max}.`);
  return value;
}

function validId(value, name) {
  if (typeof value !== 'string' || !uuid.test(value)) throw Error(`${name}: некорректный ID.`);
  return value.toLowerCase();
}

function validate(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) || input.version !== 1) throw Error('Неподдерживаемая версия плана.');
  const plan = structuredClone(input);
  plan.id = plan.id ? validId(plan.id, 'План') : crypto.randomUUID();
  plan.title = boundedText(plan.title, 'Название плана', 100);
  plan.map = boundedText(plan.map, 'Карта', 120);
  plan.mapWidth = number(plan.mapWidth, 'Ширина карты, м', 100, 10000000);
  plan.mapHeight = number(plan.mapHeight, 'Высота карты, м', 100, 10000000);
  if (!Array.isArray(plan.layers) || plan.layers.length < 1 || plan.layers.length > 100) throw Error('Добавьте от 1 до 100 слоёв.');
  if (!Array.isArray(plan.markers) || plan.markers.length > 2000) throw Error('Допустимо не более 2000 маркеров.');
  const layerIds = new Set();
  for (const layer of plan.layers) {
    layer.id = validId(layer.id, 'Слой');
    if (layerIds.has(layer.id)) throw Error('ID слоёв должны различаться.');
    layerIds.add(layer.id);
    layer.name = boundedText(layer.name, 'Название слоя', 80);
    if (typeof layer.visible !== 'boolean') throw Error(`Слой «${layer.name}»: некорректная видимость.`);
  }
  const markerIds = new Set();
  for (const marker of plan.markers) {
    marker.id = validId(marker.id, 'Маркер');
    if (markerIds.has(marker.id)) throw Error('ID маркеров должны различаться.');
    markerIds.add(marker.id);
    if (!layerIds.has(marker.layerId)) throw Error(`Маркер «${marker.name || marker.id}» ссылается на неизвестный слой.`);
    marker.name = boundedText(marker.name, 'Название маркера', 80);
    marker.note = boundedText(marker.note || '', 'Заметка', 500, false);
    marker.category = boundedText(marker.category || 'note', 'Категория маркера', 40);
    if (!['note', 'objective-note', 'route-note', 'risk-note'].includes(marker.category)) throw Error(`Маркер «${marker.name}»: неизвестная категория заметки.`);
    marker.x = number(marker.x, `Маркер «${marker.name}», координата X`, 0, plan.mapWidth);
    marker.y = number(marker.y, `Маркер «${marker.name}», координата Y`, 0, plan.mapHeight);
  }
  plan.status = input.status === 'validated' ? 'validated' : 'draft';
  return plan;
}

function fileFor(id) {
  const safe = validId(id, 'План');
  return path.join(dir, safe + '.json');
}

function get(id) {
  const file = fileFor(id);
  if (!fs.existsSync(file)) throw Error('План карты не найден. Обновите список.');
  const plan = JSON.parse(fs.readFileSync(file, 'utf8'));
  return validate(plan);
}

function list() {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter(name => /^[0-9a-f-]{36}\.json$/i.test(name)).map(name => {
    const p = get(name.slice(0, -5));
    return { id: p.id, title: p.title, map: p.map, status: p.status, revision: p.revision, updatedAt: p.updatedAt, markerCount: p.markers.length, layerCount: p.layers.length };
  }).sort((a, b) => (b.updatedAt || '').localeCompare(a.updatedAt || ''));
}

function save(input, { validateOnly = false } = {}) {
  const plan = validate(input);
  const old = input.id ? get(input.id) : null;
  const expectedRevision = input.revision ?? 0;
  if (old && old.revision !== expectedRevision) throw Error('План изменён в другом окне. Перезагрузите его, чтобы не затереть новые изменения.');
  if (!old && expectedRevision !== 0) throw Error('Новый план должен начинаться с ревизии 0.');
  const now = new Date().toISOString();
  plan.revision = (old?.revision || 0) + 1;
  plan.createdAt = old?.createdAt || now;
  plan.updatedAt = now;
  plan.status = validateOnly ? 'validated' : 'draft';
  fs.mkdirSync(dir, { recursive: true });
  durable.write(fileFor(plan.id), plan);
  return { ...plan, verified: true };
}

function remove(id, revision) {
  const plan = get(id);
  if (revision !== undefined && revision !== plan.revision) throw Error('План изменён в другом окне; удаление отменено. Обновите список.');
  fs.mkdirSync(deletedDir, { recursive: true });
  fs.renameSync(fileFor(id), path.join(deletedDir, `${plan.id}-${Date.now()}.json`));
  return { deleted: true, id: plan.id };
}

function blank() {
  const layer = { id: crypto.randomUUID(), name: 'Основной слой', visible: true };
  return { version: 1, id: null, revision: 0, title: 'Новый план Antistasi', map: '', mapWidth: 20000, mapHeight: 20000, status: 'draft', layers: [layer], markers: [] };
}

// Imported plans always start a new local identity; never trust imported metadata.
function prepareImport(input) {
  const source = validate(input);
  return {
    version: 1, id: null, revision: 0, status: 'draft',
    title: source.title, map: source.map, mapWidth: source.mapWidth, mapHeight: source.mapHeight,
    layers: source.layers.map(({ id, name, visible }) => ({ id, name, visible })),
    markers: source.markers.map(({ id, layerId, name, category, x, y, note }) => ({ id, layerId, name, category, x, y, note }))
  };
}

module.exports = { validate, blank, get, list, save, remove, prepareImport };
