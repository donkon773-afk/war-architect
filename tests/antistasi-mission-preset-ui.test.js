'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'antistasi-mission-preset-ui.js'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'antistasi.html'), 'utf8');
const server = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'server.js'), 'utf8');
const campaignId = '5cfdc37e-b81e-4a53-a72c-476aa9f459b1';
const worldDraftId = 'e5b47e49-2269-4b36-bc6c-fcc96d508b0a';
const presetId = 'b5f8c4e0-e5ad-4897-a9c2-726ef61f4530';

function response(value, ok = true, status = 200) { return { ok, status, json: async () => value }; }
function createPage(fetch, sessionStorage = null) {
  const elements = new Map();
  class MockOption {
    constructor(text, value) { this.textContent = text; this.value = value; this.dataset = {}; }
  }
  const document = {
    getElementById(id) {
      if (!elements.has(id)) elements.set(id, {
        id, value: '', textContent: '', disabled: false, children: [], handlers: {},
        replaceChildren(...children) { this.children = children; },
        append(child) { this.children.push(child); },
        addEventListener(name, callback) { this.handlers[name] = callback; },
        get selectedOptions() { return [this.children.find(option => option.value === this.value)].filter(Boolean); }
      });
      return elements.get(id);
    },
    createElement(tag) { return {
      tag, textContent: '', children: [], handlers: {}, disabled: false, style: {},
      append(...children) { this.children.push(...children); },
      addEventListener(name, callback) { this.handlers[name] = callback; }
    }; }
  };
  vm.runInNewContext(source, { document, window: { NERO_SESSION_TOKEN: 'test-token', sessionStorage: sessionStorage || undefined }, fetch, Option: MockOption, JSON, Error, Promise, Number, Object, String, Map, Set }, { filename: 'antistasi-mission-preset-ui.js' });
  return { get: id => document.getElementById(id) };
}

function createSessionStorage() {
  const values = new Map();
  return {
    getItem(key) { return values.has(key) ? values.get(key) : null; },
    setItem(key, value) { values.set(key, String(value)); },
    removeItem(key) { values.delete(key); }
  };
}

const campaigns = [{ id: campaignId, revision: 4, factionCount: 5, parameterCount: 3 }];
const worlds = [{ id: worldDraftId, revision: 2, worldId: 'Altis' }];
const preset = {
  schemaId: 'war-architect.antistasi-mission-preset', schemaVersion: 1,
  id: presetId, revision: 1, target: { worldId: 'Altis' },
  sourceFingerprint: 'c'.repeat(64), presetSha256: 'd'.repeat(64),
  runtimeAvailability: 'unknown', delivery: { status: 'not-delivered' },
  eligibility: { status: 'source-eligible' }
};

test('Antistasi page serves the preset UI and exposes the create/list controls', () => {
  assert.match(html, /id="buildMissionPreset"/);
  assert.match(html, /id="missionPresetList"/);
  assert.match(html, /id="missionPresetCampaignDraft"/);
  assert.match(html, /id="missionPresetWorldDraft"/);
  assert.match(html, /antistasi-mission-preset-ui\.js/);
  assert.match(server, /'\/antistasi-mission-preset-ui\.js'/);
});

test('UI creates and lists source-only preset from exact selected draft revisions', async () => {
  const requests = [];
  let saved = [];
  const page = createPage(async (url, init = {}) => {
    requests.push({ url, init });
    if (url === '/api/antistasi-campaign-drafts') return response(campaigns);
    if (url === '/api/antistasi-world-selection-drafts') return response(worlds);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([]);
    if (url === '/api/antistasi-mission-presets') return response(saved);
    if (url === '/api/antistasi-mission-preset' && init.method === 'POST') { saved = [{ id: presetId, revision: 1, worldId: 'Altis', sourceFingerprint: 'c'.repeat(64), deliveryStatus: 'not-delivered' }]; return response(preset); }
    return response({ error: `unexpected route ${url}` }, false, 404);
  });
  await new Promise(resolve => setImmediate(resolve));
  const c = page.get('missionPresetCampaignDraft'), w = page.get('missionPresetWorldDraft');
  c.value = campaignId; w.value = worldDraftId;
  c.handlers.change(); w.handlers.change();
  assert.equal(page.get('buildMissionPreset').disabled, false);
  await page.get('buildMissionPreset').onclick();
  const post = requests.find(item => item.url === '/api/antistasi-mission-preset' && item.init.method === 'POST');
  assert.ok(post);
  assert.equal(post.init.headers['x-nero-session'], 'test-token');
  assert.deepEqual(JSON.parse(post.init.body), {
    campaignDraft: { id: campaignId, revision: 4 },
    worldSelectionDraft: { id: worldDraftId, revision: 2 }
  });
  assert.match(page.get('missionPresetStatus').textContent, /подтверждённую запущенную сессию/);
  assert.match(page.get('missionPresetPreview').textContent, /source-eligible/);
  assert.match(page.get('missionPresetList').children[0].children[0].textContent, /not-delivered/);
  assert.equal(requests.some(item => /publish|apply|launch/i.test(item.url)), false);
});

test('UI surfaces source eligibility conflicts and does not claim preset creation', async () => {
  const page = createPage(async (url, init = {}) => {
    if (url === '/api/antistasi-campaign-drafts') return response(campaigns);
    if (url === '/api/antistasi-world-selection-drafts') return response(worlds);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([]);
    if (url === '/api/antistasi-mission-presets') return response([]);
    if (url === '/api/antistasi-mission-preset' && init.method === 'POST') return response({ error: 'Mission preset has source eligibility conflicts.', conflicts: [{ code: 'FACTION_MAP_INELIGIBLE', side: 'Occ' }] }, false, 422);
    return response({ error: 'unexpected route' }, false, 404);
  });
  await new Promise(resolve => setImmediate(resolve));
  page.get('missionPresetCampaignDraft').value = campaignId;
  page.get('missionPresetWorldDraft').value = worldDraftId;
  await page.get('buildMissionPreset').onclick();
  assert.match(page.get('missionPresetStatus').textContent, /FACTION_MAP_INELIGIBLE/);
  assert.match(page.get('missionPresetPreview').textContent, /blocked/);
  assert.equal(page.get('missionPresetList').textContent, 'Сохранённых пресетов пока нет.');
});

test('preset delivery requires a verified live session and only queues a package pending explicit A3U import', async () => {
  const requests = [];
  const saved = [{ id: presetId, revision: 2, worldId: 'Altis', sourceFingerprint: 'c'.repeat(64), deliveryStatus: 'not-delivered' }];
  const page = createPage(async (url, init = {}) => {
    requests.push({ url, init });
    if (url === '/api/antistasi-campaign-drafts') return response(campaigns);
    if (url === '/api/antistasi-world-selection-drafts') return response(worlds);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([{ sessionId: 'a'.repeat(32), worldName: 'Altis', missionClass: 'Antistasi_Altis', candidate: 'R36' }]);
    if (url === '/api/antistasi-mission-presets') return response(saved);
    if (url === '/api/antistasi-mission-preset-publish' && init.method === 'POST') return response({
      status: 'pending-ack', packageId: 'c3a1df26-5687-452b-9fd7-81d0c0e26e4a', sessionId: 'a'.repeat(32), setupDbName: 'WA_A3UE_setup_test'
    });
    if (url === '/api/antistasi-campaign-package-status' && init.method === 'POST') { const body = JSON.parse(init.body); return response({ status: 'pending-ack', packageId: body.packageId, sessionId: body.sessionId }); }
    return response({ error: `unexpected route ${url}` }, false, 404);
  });
  await new Promise(resolve => setImmediate(resolve));
  page.get('missionPresetRuntimeSession').value = 'a'.repeat(32);
  await page.get('missionPresetRuntimeSession').handlers.change();
  const row = page.get('missionPresetList').children[0];
  const publish = row.children[1];
  assert.equal(publish.disabled, false);
  await publish.handlers.click();
  const sent = requests.find(item => item.url === '/api/antistasi-mission-preset-publish');
  assert.deepEqual(JSON.parse(sent.init.body), { missionPresetId: presetId, presetRevision: 2, sessionId: 'a'.repeat(32) });
  assert.equal(page.get('missionPresetList').children[0].children[2].disabled, false);
  assert.match(page.get('missionPresetStatus').textContent, /Кампания не запущена/);
  assert.match(page.get('missionPresetStatus').textContent, /Пресет передан в игру .*но ещё не применён/);
  assert.equal(page.get('missionPresetList').children[0].children[1].textContent, 'Передан · ждём ответа игры');
  assert.equal(page.get('missionPresetList').children[0].children[2].textContent, 'Проверить ответ игры');
  await page.get('missionPresetList').children[0].children[2].handlers.click();
  assert.match(page.get('missionPresetStatus').textContent, /не запуск миссии/);
});

test('delivery receipts are isolated by preset revision and session and survive page reload', async () => {
  const storage = createSessionStorage();
  const sessionA = 'a'.repeat(32), sessionB = 'b'.repeat(32);
  const packageA = 'c3a1df26-5687-452b-9fd7-81d0c0e26e4a';
  const packageB = 'e14a48c1-305f-4ed8-9e09-3819e7314dcb';
  const requests = [];
  const fetcher = async (url, init = {}) => {
    requests.push({ url, init });
    if (url === '/api/antistasi-campaign-drafts') return response(campaigns);
    if (url === '/api/antistasi-world-selection-drafts') return response(worlds);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([
      { sessionId: sessionA, worldName: 'Altis', missionClass: 'Antistasi_Altis', candidate: 'R36' },
      { sessionId: sessionB, worldName: 'Altis', missionClass: 'Antistasi_Altis', candidate: 'R36' }
    ]);
    if (url === '/api/antistasi-mission-presets') return response([{ id: presetId, revision: 2, worldId: 'Altis', sourceFingerprint: 'c'.repeat(64), deliveryStatus: 'not-delivered' }]);
    if (url === '/api/antistasi-mission-preset-publish' && init.method === 'POST') {
      const body = JSON.parse(init.body), packageId = body.sessionId === sessionA ? packageA : packageB;
      return response({ status: 'pending-ack', packageId, sessionId: body.sessionId, setupDbName: `WA_A3UE_setup_${body.sessionId}` });
    }
    if (url === '/api/antistasi-campaign-package-status' && init.method === 'POST') {
      const body = JSON.parse(init.body);
      return response({ status: body.sessionId === sessionA ? 'applied' : 'pending-ack', packageId: body.packageId, sessionId: body.sessionId });
    }
    return response({ error: `unexpected route ${url}` }, false, 404);
  };

  const page = createPage(fetcher, storage);
  await new Promise(resolve => setImmediate(resolve));
  const sessionSelect = page.get('missionPresetRuntimeSession');
  sessionSelect.value = sessionA;
  await sessionSelect.handlers.change();
  let row = page.get('missionPresetList').children[0];
  await row.children[1].handlers.click();
  row = page.get('missionPresetList').children[0];
  assert.equal(row.children[2].disabled, false);
  const staleSessionAAckButton = row.children[2];

  sessionSelect.value = sessionB;
  await sessionSelect.handlers.change();
  row = page.get('missionPresetList').children[0];
  assert.equal(row.children[1].disabled, false, 'session B can publish its own receipt');
  assert.equal(row.children[2].disabled, true, 'session A ACK is not shown for session B');
  const statusCountBeforeWrongSessionAck = requests.filter(item => item.url === '/api/antistasi-campaign-package-status').length;
  await staleSessionAAckButton.handlers.click();
  assert.equal(requests.filter(item => item.url === '/api/antistasi-campaign-package-status').length, statusCountBeforeWrongSessionAck,
    'an old session A button cannot query its receipt while session B is selected');

  row = page.get('missionPresetList').children[0];
  await row.children[1].handlers.click();
  const persisted = JSON.parse(storage.getItem('wa.antistasi.missionPresetReceipts.v1'));
  assert.equal(persisted.length, 2);
  assert.deepEqual(persisted.map(item => [item.sessionId, item.packageId]).sort(), [[sessionA, packageA], [sessionB, packageB]].sort());

  const reloaded = createPage(fetcher, storage);
  await new Promise(resolve => setImmediate(resolve));
  const reloadSession = reloaded.get('missionPresetRuntimeSession');
  let reloadRow = reloaded.get('missionPresetList').children[0];
  assert.equal(reloadRow.children[2].disabled, true, 'no receipt action is enabled before choosing a session');
  reloadSession.value = sessionA;
  await reloadSession.handlers.change();
  reloadRow = reloaded.get('missionPresetList').children[0];
  assert.equal(reloadRow.children[1].disabled, true, 'persisted session A receipt prevents duplicate send');
  assert.equal(reloadRow.children[2].disabled, false, 'pending ACK receipt is restored for matching session');
  await reloadRow.children[2].handlers.click();
  const ackRequest = requests.filter(item => item.url === '/api/antistasi-campaign-package-status').at(-1);
  assert.deepEqual(JSON.parse(ackRequest.init.body), { packageId: packageA, sessionId: sessionA });
  assert.match(reloaded.get('missionPresetStatus').textContent, /не означает запуск кампании/);
  reloadSession.value = sessionB;
  await reloadSession.handlers.change();
  reloadRow = reloaded.get('missionPresetList').children[0];
  assert.equal(reloadRow.children[2].disabled, false, 'session B keeps its independent pending ACK after session A completes');
});

