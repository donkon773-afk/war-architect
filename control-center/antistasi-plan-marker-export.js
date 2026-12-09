'use strict';
const store = require('./antistasi-plan-store');

// SQF strings escape quotes by doubling them. Input text was bounded by the plan validator.
const sqfString = value => '"' + value.replace(/"/g, '""') + '"';
const coordinate = value => value.toFixed(6).replace(/\.?0+$/, '') || '0';

function generate(plan) {
  const valid = store.validate(plan);
  if (!plan.id || !Number.isSafeInteger(plan.revision) || plan.revision < 1) throw Error('Для экспорта нужна сохранённая ревизия плана.');
  if (!/^[a-z_][a-z0-9_]*$/i.test(valid.map)) throw Error('Укажите точный world ID карты.');
  const lines = [
    '/* Visual notes only. Start a new session for revisions; existing notes are not updated or removed. */',
    `if (!isServer || {toLower worldName != ${sqfString(valid.map.toLowerCase())}}) exitWith {};`
  ];
  for (const marker of valid.markers) {
    const name = `WA_NOTE_${valid.id.replace(/-/g, '')}_${marker.id.replace(/-/g, '')}`;
    const nameLiteral = sqfString(name);
    lines.push(`if !(${nameLiteral} in allMapMarkers) then {`);
    lines.push(`  private _marker = createMarker [${nameLiteral}, [${coordinate(marker.x)}, ${coordinate(marker.y)}, 0]];`);
    lines.push('  _marker setMarkerType "mil_dot";');
    lines.push(`  _marker setMarkerText ${sqfString(marker.name)};`);
    lines.push('};');
  }
  return { format: 'war-architect-visual-markers-sqf-v1', worldId: valid.map, planId: valid.id, revision: plan.revision, markerCount: valid.markers.length, filename: `wa-visual-markers-${valid.id}-r${plan.revision}.sqf`, content: lines.join('\n') + '\n' };
}

function exportSaved({ id, revision } = {}) {
  const saved = store.get(id);
  if (!Number.isSafeInteger(revision) || revision < 1 || saved.revision !== revision) throw Error('Ревизия плана изменилась; обновите её перед экспортом.');
  return generate(saved);
}
module.exports = { generate, exportSaved };
