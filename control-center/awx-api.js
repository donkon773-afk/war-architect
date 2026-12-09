'use strict';
// HTTP handlers for Antistasi Architect (AWX). server.js routes /api/awx/* here
// after its loopback, Host, Origin and session checks.
const tpl = require('./awx-template');
const model = require('./awx-scenario');
const store = require('./awx-store');

let launching = false;
const fail = (m, code = 400) => { const e = Error(m); e.statusCode = code; throw e; };

async function handle(req, url, readBody, { job } = {}) {
  const route = url.pathname.slice('/api/awx/'.length);
  if (req.method === 'GET') {
    if (route === 'catalog') {
      const c = model.catalog();
      // real terrain size (map image placement) and whether a map image / the 8K overview exists
      const design = require('./scenario-design'), bg = require('./map-background');
      const worlds = tpl.worlds().map(w => {
        let size = 0, image = false, image8k = false;
        try { const d = design.world(w.worldId); size = d.size || 0; const m = bg.metadata(d); image = !!m; image8k = !!m && m.overviewWidth >= 8192; } catch { /* terrain not in the inventory */ }
        return { worldId: w.worldId, missionClass: w.missionClass, port: w.source.mod ? w.source.label : '', size, image, image8k };
      });
      return { worlds, factions: c.factions, params: c.params, zoneTypes: model.TARGET_TYPES, doctrineFields: model.DOCTRINE, rules: Object.keys(model.RULES), playerSides: model.PLAYER_SIDES, a3uDir: tpl.a3uDir(), strategicFields: model.STRATEGIC_NUMBERS, strikeTargets: model.STRIKE_TARGETS, strategicDefaults: model.strategicDefaults(), buildTypes: model.BUILD_TYPES, buildFields: model.BUILD_NUMBERS, buildDefaults: model.buildDefaults(), missionTypes: model.MISSION_TYPES, missionFields: model.MISSION_NUMBERS, missionDefaults: model.missionDefaults(), commandFields: model.COMMAND_NUMBERS, commandDefaults: model.commandDefaults() };
    }
    if (route === 'template') return tpl.template(url.searchParams.get('world'));
    if (route === 'scenarios') return { scenarios: store.list() };
    if (route === 'mod-status') return require('./awx-launch').modStatus();
    if (route === 'command-status') return require('./awx-launch').commandStatus();
    if (route === 'scenario') return store.get(url.searchParams.get('id'));
    fail('Не найдено.', 404);
  }
  if (req.method !== 'POST') fail('Не найдено.', 404);
  const data = await readBody();
  if (route === 'defaults') return model.defaults(data.world);
  if (route === 'validate') return model.validate(data.scenario);
  if (route === 'scenario') return store.save(data.scenario, data.expectedRevision);
  if (route === 'scenario-delete') return store.remove(data.id, data.revision);
  if (route === 'build-mod') {
    if (launching || job?.status === 'running') fail('Уже идёт подготовка или запуск. Дождитесь окончания.', 409);
    launching = true;
    try { const l = require('./awx-launch'); await l.buildMod(); return l.modStatus(); } finally { launching = false; }
  }
  if (route === 'prepare' || route === 'launch') {
    if (launching || job?.status === 'running') fail('Уже идёт подготовка или запуск. Дождитесь окончания.', 409);
    launching = true;
    try {
      const l = require('./awx-launch');
      return route === 'prepare' ? await l.prepare(data.id) : await l.launch(data.id, { profile: data.profile });
    } finally { launching = false; }
  }
  fail('Не найдено.', 404);
}

module.exports = { handle };
