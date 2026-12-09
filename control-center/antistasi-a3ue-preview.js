'use strict';

const planStore = require('./antistasi-plan-store');
const maps = require('../a3ue-extender/addons/maps');

function previewControlCenterPlan(input, options = {}) {
  const plan = planStore.validate(input);
  const world = plan.map.trim();
  if (!/^[a-z_][a-z0-9_]*$/i.test(world)) {
    throw Error('Для предпросмотра A3UE укажите точный world ID карты (латиница, цифры и _), например Altis.');
  }

  const safeDisplayName = plan.title.replace(/[^a-z0-9 _.-]/gi, '_').trim().slice(0, 100) || world;
  const a3uePlan = maps.createEmptyMapPlan(world.toLowerCase(), safeDisplayName);
  a3uePlan.description = `Предпросмотр из плана Control Center rev ${plan.revision || 0}; не экспортировано в миссию.`;
  a3uePlan.draftMetadata.editorNotes = `Control Center plan ${plan.id || '(черновик)'}; карта ${plan.mapWidth}x${plan.mapHeight} м.`;
  a3uePlan.draftMetadata.unassignedMarkers = plan.markers.map(marker => ({
    id: marker.id,
    name: marker.name,
    category: marker.category,
    layer: plan.layers.find(layer => layer.id === marker.layerId)?.name || '',
    position2D: [marker.x, marker.y],
    note: marker.note
  }));

  if (options.navGridInput !== undefined) {
    const navGridInput = options.navGridInput;
    if (!navGridInput || typeof navGridInput !== 'object' || Array.isArray(navGridInput)) {
      throw Error('NavGrid input должен быть объектом.');
    }
    const unknownKeys = Object.keys(navGridInput).filter(key => !['worldId', 'passableCells', 'passableEdges', 'generatedAt', 'sourceSqf'].includes(key));
    if (unknownKeys.length) throw Error(`NavGrid input содержит неподдерживаемые поля: ${unknownKeys.join(', ')}.`);
    const gridWorld = navGridInput.worldId;
    if (typeof gridWorld !== 'string' || gridWorld.trim().toLowerCase() !== world.toLowerCase()) {
      throw Error('NavGrid worldId должен точно совпадать с выбранным world ID карты.');
    }
    if (navGridInput.sourceSqf !== undefined) {
      if ('passableCells' in navGridInput || 'passableEdges' in navGridInput) throw Error('NavGrid input должен содержать либо sourceSqf, либо passableCells/passableEdges.');
      const imported = maps.importNavGridSqf(navGridInput.sourceSqf, gridWorld, { generatedAt: navGridInput.generatedAt });
      a3uePlan.navGrid = imported.navGrid;
      a3uePlan.draftMetadata.navGridImport = imported.provenance;
    } else {
      if (navGridInput.passableCells === undefined || navGridInput.passableEdges === undefined) throw Error('Для ручного NavGrid нужны passableCells и passableEdges.');
      a3uePlan.navGrid = maps.generateNavGrid(navGridInput);
    }
  }

  const exported = maps.exportMapPlan(a3uePlan);
  return {
    source: { id: plan.id, revision: plan.revision || 0, status: plan.status },
    targetWorld: exported.targetWorld,
    validation: exported.validation,
    files: Object.entries(exported.files).map(([path, content]) => ({ path, content })),
    draftMetadata: exported.draftMetadata,
    warnings: [
      'Это предпросмотр схемы A3UE, не проверка установленного Workshop PBO и не экспорт в игру.',
      'Маркеры Control Center сохранены только в draftMetadata и не создают объекты или игровые точки.',
      'NavGrid импортируется только как безопасный literal-массив sourceSqf или строится из явных passableCells/passableEdges для совпадающего world ID; заметки и точки редактора не используются.',
      'Синтаксическая и графовая проверка NavGrid не подтверждает, что указанные клетки/рёбра проходимы на реальном рельефе или совпадают с дорогами A3U.'
    ]
  };
}

function previewControlCenterRequest(data) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw Error('Запрос предпросмотра должен быть объектом.');
  const request = { ...data };
  const navGridInput = request.navGridInput;
  delete request.navGridInput;
  return previewControlCenterPlan(request, { navGridInput });
}

module.exports = { previewControlCenterPlan, previewControlCenterRequest };
