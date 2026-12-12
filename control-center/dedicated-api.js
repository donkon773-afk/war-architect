'use strict';
// HTTP surface of the dedicated-server panel. server.js calls page() before
// the session check (static page and its script) and api() after it.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const settings = require('./dedicated-settings');
const config = require('./dedicated-config');
const {MODES, ProfileStore} = require('./dedicated-profiles');
const launch = require('./dedicated-launch');
const warkit = require('./warkit-server');

// 2026-12-12: на вкладке «Сервер» только режимы WarKit; профили прежних режимов остаются в файле
const SHOWN = new Set(['napf', 'antistasi']);
const store = new ProfileStore(path.join(__dirname, 'data', 'dedicated-profiles.json'));
const hideSecrets = text => text.replace(/^(password|passwordAdmin|serverCommandPassword) = "(.+)";$/gm, '$1 = "***";');

function page(req, res, url, token) {
  if (req.method !== 'GET') return false;
  if (url.pathname === '/dedicated') {
    res.writeHead(200, {'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'X-Frame-Options': 'SAMEORIGIN', 'Content-Security-Policy': "frame-ancestors 'self'"});
    res.end(fs.readFileSync(path.join(__dirname, 'dedicated.html'), 'utf8').replace('__SESSION_TOKEN__', token));
    return true;
  }
  if (url.pathname === '/dedicated-settings.js') {
    res.writeHead(200, {'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff'});
    res.end(fs.readFileSync(path.join(__dirname, 'dedicated-settings.js'), 'utf8'));
    return true;
  }
  return false;
}

// Returns undefined when the route is not ours, otherwise the JSON to send.
async function api(method, url, data) {
  const route = url.pathname;
  if (!route.startsWith('/api/dedicated/')) return undefined;
  if (method === 'GET') {
    if (route === '/api/dedicated/schema') return {modes: MODES.filter(m => SHOWN.has(m[0])), sections: settings.SECTIONS, fields: settings.FIELDS, presets: launch.listPresets(), missions: launch.listMissions(), scenarios: warkit.scenarios(), installedMods: warkit.installed(), gameDir: launch.gameDir(), logicalCpus: os.cpus().length, maxHc: config.MAX_HC};
    if (route === '/api/dedicated/profiles') return store.list(url.searchParams.get('mode'));
    if (route === '/api/dedicated/status') return launch.status();
    throw new Error('Не найдено.');
  }
  const body = data || {};
  if (route === '/api/dedicated/profile-save') return store.save(body.mode, body.name, body.settings);
  if (route === '/api/dedicated/profile-select') return store.select(body.mode, body.name);
  if (route === '/api/dedicated/profile-delete') return store.remove(body.mode, body.name);
  if (route === '/api/dedicated/preview') {
    const result = await launch.preview(body.mode, body.settings, body);
    return {commands: config.describePlan(result.plan), files: result.plan.files.map(file => ({path: file.path, text: hideSecrets(file.text)})), slots: result.plan.slots, pinned: result.plan.pinned, gameAffinity: result.plan.gameAffinity === null ? null : '0x' + result.plan.gameAffinity.toString(16), modCount: result.modCount, missingMods: result.missingMods, balancer: result.balancer, mods: result.mods, required: result.required, scenario: result.scenario, missingClasses: result.missingClasses, missingPatches: result.missingPatches};
  }
  if (route === '/api/dedicated/start') return launch.start(body.mode, body.settings, body);
  if (route === '/api/dedicated/stop') return launch.stop();
  throw new Error('Не найдено.');
}

module.exports = {page, api, store};
