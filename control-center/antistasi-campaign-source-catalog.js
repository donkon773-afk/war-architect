'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const CATALOG_PATH = path.join(__dirname, '..', 'a3ue-extender', 'addons', 'maps', 'catalog', 'antistasi-ultimate-v12.0.3-campaign.json');
const MANIFEST_PATH = path.join(__dirname, '..', 'a3ue-extender', 'integration-manifest.json');
const COMMIT = 'ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90';
const SIDES = ['Occ', 'Inv', 'Reb', 'Riv', 'Civ'];
const HASH = /^[a-f0-9]{64}$/i;
function sha256(data) { return crypto.createHash('sha256').update(data).digest('hex'); }
function fail(message) { throw Error(message); }
function str(value, name, max = 300) {
  if (typeof value !== 'string' || !value.trim() || value.length > max || /[\u0000-\u001f]/.test(value)) fail(`${name}: invalid string.`);
  return value;
}
function digest(value, name) {
  if (typeof value !== 'string' || !HASH.test(value)) fail(`${name}: missing SHA-256.`);
  return value.toLowerCase();
}
function stringList(value, name) {
  if (!Array.isArray(value) || value.length > 4096 || value.some(x => typeof x !== 'string' || !x.trim() || x.length > 200)) fail(`${name}: expected a string array.`);
  return value;
}
function sourceRef(source, name) {
  if (!source || typeof source !== 'object') fail(`${name}: missing source provenance.`);
  return { path: str(source.path, `${name}.path`, 300), sha256: digest(source.sha256, `${name}.sha256`), line: Number.isSafeInteger(source.line) && source.line > 0 ? source.line : null };
}

function validateCampaignCatalog(catalog, { catalogSha256, pinnedSha256 } = {}) {
  if (!catalog || typeof catalog !== 'object' || Array.isArray(catalog)) fail('Campaign catalog must be a JSON object.');
  const actual = digest(catalogSha256, 'Actual campaign catalog SHA-256');
  if (actual !== digest(pinnedSha256, 'Pinned campaign catalog SHA-256')) fail('Campaign catalog SHA-256 mismatch; campaign draft selection blocked.');
  if (catalog.schemaVersion !== 1 || catalog.catalogId !== 'antistasi-ultimate-campaign-source-catalog' || catalog.evidenceMode !== 'source-only') fail('Unsupported campaign catalog schema/evidence mode.');
  const target = catalog.target;
  if (!target || target.mod !== 'Antistasi Ultimate' || target.version !== '12.0.3' || target.gitTag !== 'v12.0.3' || target.gitCommit !== COMMIT) fail('Campaign catalog target version/source mismatch; selection blocked.');
  if (catalog.runtimeEligibility?.params?.includes('not verified') !== true || !catalog.runtimeEligibility.factionTemplates?.includes('A3A_setup_loadedPatches') || !catalog.runtimeEligibility.factionTemplates?.includes('source-only')) fail('Campaign source-only/A3A_setup_loadedPatches gate is missing.');
  const counts = catalog.counts;
  const templates = catalog.factionTemplates;
  const params = catalog.campaignParams;
  if (!counts || !Array.isArray(templates) || templates.length !== 324 || !Array.isArray(params) || params.length !== 154 || counts.factionTemplates !== templates.length || counts.blockedAmbiguousParams !== 3 || counts.validatedParamSelectors !== 135) fail('Campaign catalog counts are incomplete or inconsistent.');
  const templateKeys = new Set(), bySide = Object.fromEntries(SIDES.map(side => [side, []]));
  for (let i = 0; i < templates.length; i++) {
    const item = templates[i], key = str(item?.key, `factionTemplates[${i}].key`, 120);
    if (!/^[A-Za-z0-9_]+$/.test(key) || templateKeys.has(key) || item.inheritanceResolved !== true || !SIDES.includes(item.factionSide)) fail(`factionTemplates[${i}]: unsupported or ambiguous template.`);
    const fields = item.fields;
    if (!fields || typeof fields !== 'object') fail(`factionTemplates[${i}]: missing resolved fields.`);
    const resolved = name => {
      const field = fields[name];
      if (!field || field.resolved !== true || !Object.hasOwn(field, 'value')) fail(`factionTemplates[${i}].fields.${name}: unresolved source value.`);
      return field.value;
    };
    const optionalResolvedList = name => {
      const field = fields[name];
      if (!field) fail(`factionTemplates[${i}].fields.${name}: field missing from catalog schema.`);
      if (field.resolved !== true && field.status === 'not-defined-in-resolved-source-chain') return null;
      return stringList(resolved(name), `${key}.${name}`);
    };
    const side = resolved('side'), displayName = str(resolved('name'), `${key}.name`, 240), file = str(resolved('file'), `${key}.file`, 240);
    if (side !== item.factionSide) fail(`${key}: faction side differs from resolved source.`);
    const sourceRequiredAddons = stringList(resolved('requiredAddons'), `${key}.requiredAddons`);
    const maps = optionalResolvedList('maps'), climate = optionalResolvedList('climate'), forceDLC = optionalResolvedList('forceDLC'), equipFlags = optionalResolvedList('equipFlags');
    const requiredAddons = stringList(item.eligibility?.effectiveRequiredAddons, `${key}.effectiveRequiredAddons`);
    if (JSON.stringify(requiredAddons) !== JSON.stringify(sourceRequiredAddons) || item.eligibility?.state !== 'runtime-unverified' || item.eligibility?.runtimeGate?.variable !== 'A3A_setup_loadedPatches' || item.eligibility?.eligibleOnlyAfterServerPatchCheck !== true || item.availability?.state !== 'source-only' || item.availability?.runtimeVerified !== false) fail(`${key}: runtime availability or A3A_setup_loadedPatches gate contract mismatch.`);
    const source = sourceRef(item.source, `${key}.source`);
    templateKeys.add(key);
    bySide[side].push({ key, side, displayName, file, requiredAddons, maps, climate, forceDLC, equipFlags, source, runtimeEligibility: 'not-checked; requires server A3A_setup_loadedPatches check' });
  }
  for (const side of SIDES) if (bySide[side].length !== counts.factionTemplatesBySide?.[side]) fail(`Faction count mismatch for ${side}.`);
  const paramKeys = new Set(), selectable = [], blocked = [];
  for (let i = 0; i < params.length; i++) {
    const item = params[i], key = str(item?.key, `campaignParams[${i}].key`, 160), status = str(item?.selectorStatus, `${key}.selectorStatus`, 100);
    if (paramKeys.has(key)) fail(`campaignParams[${i}]: duplicate key.`);
    paramKeys.add(key);
    if (status === 'blocked-ambiguous' || item.kind === 'spacer' || status === 'excluded-spacer') {
      if (status === 'blocked-ambiguous') blocked.push(key);
      continue;
    }
    if (status !== 'source-enum-known-runtime-unverified' || item.kind !== 'selectable-param' || item.classKeyResolution?.selectorUseAllowed !== true || item.inheritanceResolved !== true || !Array.isArray(item.ambiguity) || item.ambiguity.length) fail(`${key}: param is not an unambiguous selectable source enum.`);
    const fields = item.fields, values = fields?.values?.value, texts = fields?.texts?.value, defaultValue = fields?.default?.value;
    if (fields?.values?.resolved !== true || !Array.isArray(values) || !values.length || values.some(v => typeof v !== 'number' || !Number.isFinite(v)) || values.some((v, n) => values.indexOf(v) !== n) || !values.some(v => Object.is(v, defaultValue))) fail(`${key}: only finite, unique, typed source enum values with a valid default may be selected.`);
    if (!Array.isArray(texts) || texts.length !== values.length || texts.some(t => typeof t !== 'string')) fail(`${key}: selector text/value count mismatch.`);
    const source = sourceRef(item.source, `${key}.source`);
    selectable.push({ key, category: str(fields.type?.value, `${key}.type`, 120), title: typeof fields.title?.value === 'string' ? fields.title.value : key, values, texts, defaultValue, source });
  }
  if (selectable.length !== counts.validatedParamSelectors || blocked.length !== 3 || blocked.length !== counts.blockedAmbiguousParams) fail('Campaign parameter selector/blocked ambiguity counts do not reconcile.');
  const sourceRoot = sourceRef(catalog.provenance?.sourceRoot, 'sourceRoot');
  const paramsSource = sourceRef(catalog.provenance?.paramsSource, 'paramsSource');
  return {
    ready: true, status: 'ready', sourceOnly: true,
    catalogRef: { catalogId: catalog.catalogId, schemaVersion: catalog.schemaVersion, catalogSha256: actual, sourceVersion: target.version, sourceCommit: target.gitCommit, sourceRootSha256: sourceRoot.sha256, paramsSourceSha256: paramsSource.sha256 },
    target: { mod: target.mod, version: target.version, gitTag: target.gitTag, gitCommit: target.gitCommit },
    capturedAt: str(catalog.capturedAt, 'capturedAt', 40),
    counts: { factionTemplates: templates.length, factionTemplatesBySide: counts.factionTemplatesBySide, selectableParams: selectable.length, blockedAmbiguousParams: blocked.length, spacersExcluded: counts.paramSpacersExcluded },
    runtimeGates: { factionTemplates: 'A3A_setup_loadedPatches must be checked by server; not checked here', params: 'A3A_setup_loadedPatches and engine parameter registration not verified', runtimeAvailability: 'unknown' },
    factionTemplates: bySide, campaignParams: selectable, blockedParamKeys: blocked,
    limitations: [catalog.runtimeEligibility.factionTemplates, catalog.runtimeEligibility.params, catalog.runtimeEligibility.localization]
  };
}

function loadManifestPin(manifestPath = MANIFEST_PATH) {
  try {
    const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
    const pin = manifest.modules?.find(x => x.id === 'maps')?.campaignCatalog;
    if (!pin || pin.path !== 'addons/maps/catalog/antistasi-ultimate-v12.0.3-campaign.json' || pin.schemaVersion !== 1 || pin.targetVersion !== '12.0.3' || pin.evidenceMode !== 'source-only' || pin.runtimeFactionEligibilityVerified !== false || pin.activeServerPatchSetVerified !== false || pin.parameterRegistrationVerified !== false || pin.runtimeAvailability !== 'unknown' || pin.factionTemplateCount !== 324 || pin.selectableParamCount !== 135 || pin.blockedAmbiguousParamCount !== 3 || !HASH.test(pin.sha256 || '')) return { ready: false, status: 'missing-campaign-catalog-pin', message: 'integration-manifest.json has no valid source-only campaign catalog pin.' };
    return { ready: true, sha256: pin.sha256.toLowerCase(), pin };
  } catch (error) { return { ready: false, status: 'missing-campaign-catalog-pin', message: `Campaign catalog pin unavailable: ${error.message}` }; }
}

async function loadCampaignCatalog({ catalogPath = CATALOG_PATH, manifestPath = MANIFEST_PATH } = {}) {
  const pin = loadManifestPin(manifestPath);
  if (!pin.ready) return pin;
  let raw;
  try { raw = fs.readFileSync(catalogPath); }
  catch (error) { return { ready: false, status: error.code === 'ENOENT' ? 'missing-campaign-catalog' : 'campaign-catalog-read-error', message: `Pinned source catalog unavailable: ${error.message}` }; }
  const actualSha = sha256(raw);
  if (actualSha !== pin.sha256) return { ready: false, status: 'campaign-catalog-hash-mismatch', message: 'Campaign catalog SHA-256 differs from integration-manifest pin; selection blocked.', catalogSha256: actualSha, pinnedSha256: pin.sha256 };
  try { return validateCampaignCatalog(JSON.parse(raw.toString('utf8')), { catalogSha256: actualSha, pinnedSha256: pin.sha256 }); }
  catch (error) { return { ready: false, status: 'campaign-catalog-invalid', message: error.message, catalogSha256: actualSha }; }
}

module.exports = { CATALOG_PATH, MANIFEST_PATH, SIDES, validateCampaignCatalog, loadManifestPin, loadCampaignCatalog };
