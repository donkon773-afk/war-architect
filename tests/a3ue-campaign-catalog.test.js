"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const catalog = require("../a3ue-extender/addons/maps/catalog/antistasi-ultimate-v12.0.3-campaign.json");

test("A3U v12.0.3 campaign catalog preserves source templates, parameter enums, and blocked ambiguities", () => {
  assert.equal(catalog.schemaVersion, 1);
  assert.equal(catalog.evidenceMode, "source-only");
  assert.equal(catalog.target.version, "12.0.3");
  assert.equal(catalog.target.gitCommit, "ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90");

  const templates = catalog.factionTemplates;
  assert.equal(templates.length, 324);
  assert.equal(new Set(templates.map(item => item.key)).size, 324);
  assert.deepEqual(catalog.counts.factionTemplatesBySide, { Occ: 122, Inv: 79, Reb: 58, Riv: 36, Civ: 29 });
  assert.equal(catalog.counts.factionTemplatesInRootTemplatesHpp, 56);
  assert.equal(catalog.counts.includedHeaderTemplatesWithDirectSide, 205);
  assert.equal(catalog.counts.includedHeaderTemplatesWithInheritedSide, 63);
  assert.equal(catalog.reconciliation.priorExpectedFactionTemplateCount, 209);
  assert.equal(catalog.reconciliation.runtimeReaderCount, 324);
  assert.match(catalog.reconciliation.factionCountExplanation, /56 root Templates\.hpp records.*205.*63.*324/);
  assert.equal(catalog.counts.factionInheritanceAmbiguous, 0);

  for (const template of templates) {
    assert.ok(["Occ", "Inv", "Reb", "Riv", "Civ"].includes(template.factionSide));
    assert.equal(template.fields.side.value, template.factionSide);
    assert.equal(typeof template.fields.file.value, "string");
    assert.ok(Array.isArray(template.fields.requiredAddons.value));
    assert.equal(template.availability.state, "source-only");
    assert.equal(template.availability.runtimeVerified, false);
    assert.equal(template.eligibility.runtimeGate.variable, "A3A_setup_loadedPatches");
    assert.equal(template.eligibility.eligibleOnlyAfterServerPatchCheck, true);
    assert.match(template.source.sha256, /^[A-F0-9]{64}$/);
    for (const field of ["maps", "climate", "forceDLC", "equipFlags"]) {
      const value = template.fields[field].value;
      if (value !== null) assert.ok(Array.isArray(value), `${template.key}.${field}`);
    }
  }

  const params = catalog.campaignParams;
  assert.equal(params.length, 154);
  assert.equal(new Set(params.map(item => item.key)).size, 154);
  assert.equal(catalog.counts.rawTextValueOccurrencesIncludingComments, 157);
  assert.equal(catalog.counts.paramDeclarationsWithValues, 154);
  assert.equal(catalog.counts.paramSpacersExcluded, 16);
  assert.equal(catalog.counts.rawTextSpacerOccurrencesIncludingComments, 17);
  assert.equal(catalog.counts.nonSpacerParamDeclarations, 138);
  assert.equal(catalog.counts.validatedParamSelectors, 135);
  assert.equal(catalog.counts.blockedAmbiguousParams, 3);
  assert.equal(catalog.commentedOutValueExamples.length, 3);
  assert.equal(catalog.counts.commentOnlySpacerExamples, 1);
  assert.deepEqual(catalog.reconciliation.previouslyUnparsedMacroClassKeys, [
    "EGVAR(ultimate,allowLockpickKits)",
    "EGVAR(ultimate,lockpickKitBreakChance)"
  ]);

  for (const param of params) {
    assert.match(param.source.sha256, /^[A-F0-9]{64}$/);
    assert.equal(param.localization.resolved, false);
    assert.ok(param.fields.values);
    assert.ok(param.fields.texts);
    assert.ok(param.fields.default);
    assert.ok(param.fields.lockOnSave);
    assert.ok(param.fields.lockInGame);
    assert.ok(param.fields.lockCondition);
    if (param.dependencies !== null) assert.equal(param.dependencies.className, "dependencies");

    if (param.kind === "spacer") {
      assert.equal(param.selectorStatus, "excluded-spacer");
      assert.deepEqual(param.fields.values.value, []);
      continue;
    }

    const values = param.fields.values.value;
    const texts = param.fields.texts.value;
    assert.ok(Array.isArray(values), `${param.key}: values`);
    assert.ok(Array.isArray(texts), `${param.key}: texts`);
    assert.equal(values.length, texts.length, `${param.key}: value/text count`);
    assert.ok(values.includes(param.fields.default.value), `${param.key}: default belongs to values`);

    if (param.selectorStatus === "source-enum-known-runtime-unverified") {
      assert.equal(param.classKeyResolution.selectorUseAllowed, true);
      assert.equal(param.ambiguity.length, 0);
    } else {
      assert.equal(param.selectorStatus, "blocked-ambiguous");
      assert.ok(param.ambiguity.length > 0);
      assert.equal(param.classKeyResolution.selectorUseAllowed, param.classKeyResolution.status === "literal-class-name");
    }
  }

  const blockedKeys = params.filter(param => param.selectorStatus === "blocked-ambiguous").map(param => param.key).sort();
  assert.deepEqual(blockedKeys, [
    "A3A_flagGarageBlock",
    "EGVAR(ultimate,allowLockpickKits)",
    "EGVAR(ultimate,lockpickKitBreakChance)"
  ]);
  assert.ok(params.some(param => param.dependencies.children.some(child => child.className === "areRivalsEnabled")));
  assert.ok(params.some(param => param.difficulty?.children.some(child => child.className === "solo")));
  assert.ok(catalog.provenance.templateSourceFiles.length > 0);
  for (const item of [...catalog.provenance.templateSourceFiles, catalog.provenance.paramsSource, ...catalog.provenance.selectorEligibilitySources]) {
    assert.match(item.sha256, /^[A-F0-9]{64}$/);
  }
});
