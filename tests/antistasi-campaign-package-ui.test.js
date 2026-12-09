'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'control-center', 'antistasi-campaign-package-ui.js'), 'utf8');
const packageResult = {
  format: 'war-architect-antistasi-campaign-package-v1', status: 'validated-unapplied',
  packageSha256: 'b'.repeat(64), target: { worldId: 'Altis' },
  a3aSaveDataFields: { factions: ['occ', 'inv', 'reb', 'civ', 'riv'], params: [] }
};

function createPage(fetch) {
  const elements = new Map();
  class MockOption {
    constructor(text, value) { this.textContent = text; this.value = value; this.dataset = {}; }
  }
  const getElementById = id => {
    if (!elements.has(id)) {
      const element = {
        id, value: '', textContent: '', disabled: false, children: [], handlers: {},
        replaceChildren(...children) { this.children = children; },
        append(child) { this.children.push(child); },
        addEventListener(name, callback) { this.handlers[name] = callback; },
        get selectedOptions() { return [this.children.find(option => option.value === this.value)].filter(Boolean); }
      };
      elements.set(id, element);
    }
    return elements.get(id);
  };
  vm.runInNewContext(source, {
    document: { getElementById }, window: { NERO_SESSION_TOKEN: 'test-token' }, fetch,
    Option: MockOption, JSON, Error, Promise, Number, Object, String
  }, { filename: 'antistasi-campaign-package-ui.js' });
  return { get: getElementById };
}

function response(value, ok = true, status = 200) { return { ok, status, json: async () => value }; }
const campaignId = '5cfdc37e-b81e-4a53-a72c-476aa9f459b1';
const worldId = 'e5b47e49-2269-4b36-bc6c-fcc96d508b0a';

test('UI posts selected saved draft IDs/revisions and labels the preview unapplied', async () => {
  const requests = [];
  const page = createPage(async (url, init = {}) => {
    requests.push({ url, init });
    if (url === '/api/antistasi-campaign-drafts') return response([{ id: campaignId, revision: 4, factionCount: 5, parameterCount: 1 }]);
    if (url === '/api/antistasi-world-selection-drafts') return response([{ id: worldId, revision: 2, worldId: 'Altis' }]);
    return response(packageResult);
  });
  await new Promise(resolve => setImmediate(resolve));

  const campaign = page.get('campaignPackageCampaignDraft');
  const world = page.get('campaignPackageWorldDraft');
  campaign.value = campaignId;
  world.value = worldId;
  campaign.handlers.change();
  world.handlers.change();
  const button = page.get('buildCampaignPackage');
  assert.equal(button.disabled, false);
  await button.onclick();

  const post = requests.find(item => item.url === '/api/antistasi-campaign-package');
  assert.ok(post);
  assert.equal(post.init.method, 'POST');
  assert.equal(post.init.headers['x-nero-session'], 'test-token');
  assert.deepEqual(JSON.parse(post.init.body), {
    campaignDraft: { id: campaignId, revision: 4 },
    worldSelectionDraft: { id: worldId, revision: 2 }
  });
  assert.match(page.get('campaignPackageStatus').textContent, /не применён/);
  assert.match(page.get('campaignPackagePreview').textContent, /validated-unapplied/);
});

test('UI rejects stale API revisions and does not show a successful preview', async () => {
  const page = createPage(async url => {
    if (url === '/api/antistasi-campaign-drafts') return response([{ id: campaignId, revision: 4 }]);
    if (url === '/api/antistasi-world-selection-drafts') return response([{ id: worldId, revision: 2 }]);
    return response({ error: 'Campaign draft revision changed.' }, false, 409);
  });
  await new Promise(resolve => setImmediate(resolve));
  page.get('campaignPackageCampaignDraft').value = campaignId;
  page.get('campaignPackageWorldDraft').value = worldId;
  await page.get('buildCampaignPackage').onclick();
  assert.match(page.get('campaignPackageStatus').textContent, /revision changed/);
  assert.equal(page.get('campaignPackagePreview').textContent, 'Пакет не создан; источник или ревизия не прошли проверку.');
});

test('revalidation clears the old package and blocks publication on failure', async () => {
  let builds = 0, publishes = 0, finishBuild;
  const page = createPage(async url => {
    if (url === '/api/antistasi-campaign-drafts') return response([{ id: campaignId, revision: 4 }]);
    if (url === '/api/antistasi-world-selection-drafts') return response([{ id: worldId, revision: 2 }]);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([{ sessionId: 'a'.repeat(32), worldName: 'Altis', missionClass: 'A3A', candidate: 'r37' }]);
    if (url === '/api/antistasi-campaign-publish') { publishes++; return response({}); }
    if (++builds === 1) return response(packageResult);
    return new Promise(resolve => { finishBuild = resolve; });
  });
  await new Promise(resolve => setImmediate(resolve));
  page.get('campaignPackageCampaignDraft').value = campaignId;
  page.get('campaignPackageWorldDraft').value = worldId;
  page.get('campaignPackageRuntimeSession').value = 'a'.repeat(32);
  await page.get('buildCampaignPackage').onclick();
  assert.equal(page.get('publishCampaignPackage').disabled, false);
  const pending = page.get('buildCampaignPackage').onclick();
  assert.equal(page.get('publishCampaignPackage').disabled, true);
  await page.get('publishCampaignPackage').onclick();
  assert.equal(publishes, 0);
  finishBuild(response({ error: 'stale' }, false, 409));
  await pending;
  assert.equal(page.get('publishCampaignPackage').disabled, true);
  await page.get('publishCampaignPackage').onclick();
  assert.equal(publishes, 0);
});

test('an older build cannot re-enable the button or replace a newer pending build', async () => {
  const pendingResponses = [];
  const page = createPage(async url => {
    if (url === '/api/antistasi-campaign-drafts') return response([{ id: campaignId, revision: 4 }]);
    if (url === '/api/antistasi-world-selection-drafts') return response([{ id: worldId, revision: 2 }]);
    if (url === '/api/antistasi-campaign-runtime-sessions') return response([]);
    return new Promise(resolve => pendingResponses.push(resolve));
  });
  await new Promise(resolve => setImmediate(resolve));
  page.get('campaignPackageCampaignDraft').value = campaignId;
  page.get('campaignPackageWorldDraft').value = worldId;
  const button = page.get('buildCampaignPackage');
  const first = button.onclick();
  page.get('campaignPackageWorldDraft').handlers.change();
  const second = button.onclick();
  pendingResponses[0](response(packageResult));
  await first;
  assert.equal(button.disabled, true);
  assert.doesNotMatch(page.get('campaignPackagePreview').textContent, /validated-unapplied/);
  pendingResponses[1](response(packageResult));
  await second;
  assert.equal(button.disabled, false);
  assert.match(page.get('campaignPackagePreview').textContent, /validated-unapplied/);
});
