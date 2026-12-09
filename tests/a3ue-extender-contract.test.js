'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createEmptyMapPlan, exportMapPlan } = require('../a3ue-extender/addons/maps');

const root = path.resolve('a3ue-extender');
const manifest = JSON.parse(fs.readFileSync(path.join(root, 'integration-manifest.json'), 'utf8'));

function extractClassBody(source, className) {
    const match = source.match(new RegExp('\\bclass\\s+' + className + '\\s*\\{'));
    assert.ok(match, 'missing class ' + className);
    const open = source.indexOf('{', match.index);
    let depth = 0;
    for (let index = open; index < source.length; index += 1) {
        if (source[index] === '{') depth += 1;
        if (source[index] === '}') {
            depth -= 1;
            if (depth === 0) return source.slice(open + 1, index);
        }
    }
    assert.fail('unterminated class ' + className);
}

test('SQF module manifest classes match each module CfgFunctions declarations', () => {
    for (const module of manifest.modules.filter(item => item.cfgFunctions)) {
        const config = fs.readFileSync(path.join(root, module.source, 'config.cpp'), 'utf8');
        const functions = extractClassBody(config, 'CfgFunctions');
        const namespace = extractClassBody(functions, module.cfgFunctions.tag);
        const categoryMatch = namespace.match(/\bclass\s+([A-Za-z][A-Za-z0-9_]*)\s*\{[^{}]*\bfile\s*=/s);
        assert.ok(categoryMatch, module.id + ': missing CfgFunctions category');
        const category = extractClassBody(namespace, categoryMatch[1]);
        const fileMatch = category.match(/\bfile\s*=\s*"([^"]+)"/);
        assert.ok(fileMatch, module.id + ': missing CfgFunctions.file');
        assert.equal(module.cfgFunctions.file, fileMatch[1], module.id + ': manifest CfgFunctions.file must match source');
        for (const className of module.cfgFunctions.classes) {
            assert.match(category, new RegExp('\\bclass\\s+' + className + '\\s*\\{[^{}]*\\};'), module.id + ': ' + className);
        }
        const declared = [...category.matchAll(/\bclass\s+([A-Za-z][A-Za-z0-9_]*)\s*\{[^{}]*\};/g)].map(match => match[1]).sort();
        assert.deepEqual([...module.cfgFunctions.classes].sort(), declared, module.id + ': manifest must list every function exactly once');
    }
});

test('A3UE CfgPatches names and dependencies match the integration manifest', () => {
    for (const module of manifest.modules.filter(item => item.patchClass && item.requiredAddons)) {
        const config = fs.readFileSync(path.join(root, module.source, 'config.cpp'), 'utf8');
        const patches = extractClassBody(config, 'CfgPatches');
        const declaredPatches = [...patches.matchAll(/\bclass\s+([A-Za-z][A-Za-z0-9_]*)\s*\{/g)].map(match => match[1]);
        assert.deepEqual(declaredPatches, [module.patchClass], module.id + ': exactly one declared patch must match the manifest');
        const patch = extractClassBody(patches, module.patchClass);
        const requiredMatch = patch.match(/\brequiredAddons\s*\[\s*\]\s*=\s*\{([^}]*)\}/);
        assert.ok(requiredMatch, module.id + ': requiredAddons must be declared');
        const required = [...requiredMatch[1].matchAll(/"([^"]+)"/g)].map(match => match[1]);
        assert.deepEqual(required, module.requiredAddons, module.id + ': requiredAddons must match the manifest in order');
    }
});

test('every file-based CfgFunctions namespace has a matching PBO prefix marker', () => {
    for (const module of manifest.modules.filter(item => item.cfgFunctions && item.id !== 'maps')) {
        const config = fs.readFileSync(path.join(root, module.source, 'config.cpp'), 'utf8');
        const match = config.match(/\bfile\s*=\s*\"\\([^\\\"]+(?:\\[^\\\"]+)*)\"/);
        assert.ok(match, module.id + ': missing CfgFunctions.file');
        const configuredPrefix = match[1].replace(/\\functions$/, '');
        const markerPath = path.join(root, module.source, '$PBOPREFIX$');
        assert.ok(fs.existsSync(markerPath), module.id + ': missing $PBOPREFIX$');
        const marker = fs.readFileSync(markerPath, 'utf8').trim().replace(/\//g, '\\');
        assert.equal(marker, configuredPrefix, module.id + ': marker and CfgFunctions.file must agree');
        assert.equal(module.prefix.value, marker, module.id + ': manifest prefix must match source marker');
    }
});

test('air manifest includes both registered dry-run functions', () => {
    const air = manifest.modules.find(module => module.id === 'air');
    assert.ok(air.cfgFunctions.classes.includes('planEnemyLongRangeSortie'));
    assert.ok(air.cfgFunctions.classes.includes('validateLinkedRadarDryRun'));
});

test('AI counterattack adapter is registered and fails closed behind server-owned gates', () => {
    const ai = manifest.modules.find(module => module.id === 'ai');
    assert.ok(ai.cfgFunctions.classes.includes('aiDispatchCounterAttack'));
    assert.ok(ai.cfgFunctions.classes.includes('aiAcceptBridgeResponse'));
    assert.ok(ai.cfgFunctions.classes.includes('aiPollBridgeResponses'));
    assert.ok(ai.cfgFunctions.classes.includes('aiQueueBridgeRequest'));
    assert.ok(ai.cfgFunctions.classes.includes('aiBuildStrategicSnapshot'));
    const config = fs.readFileSync(path.join(root, 'addons/ai/config.cpp'), 'utf8');
    const runtime = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiRuntimeInit.sqf'), 'utf8');
    const validator = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiValidateIntent.sqf'), 'utf8');
    const dispatcher = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiDispatchCounterAttack.sqf'), 'utf8');
    const reconciler = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiReconcileCounterAttackDispatch.sqf'), 'utf8');
    const rollback = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiRollbackCounterAttack.sqf'), 'utf8');
    assert.match(config, /class\s+aiDispatchCounterAttack\s*\{\s*\};/);
    assert.match(config, /class\s+aiReconcileCounterAttackDispatch\s*\{\s*\};/);
    assert.match(config, /class\s+aiRuntimeInit\s*\{\s*postInit\s*=\s*1\s*;\s*\};/);
    assert.match(config, /requiredAddons\s*\[[^\]]*\]\s*=\s*\{[^}]*cba_settings/);
    assert.match(runtime, /A3UE_AI_dryRunOnly",\s*true/);
    assert.match(runtime, /if\s*\(!isServer\s*\|\|\s*\{isRemoteExecuted\}\)\s*exitWith\s*\{false\}/);
    assert.match(runtime, /A3UE_fnc_aiReconcileCounterAttackDispatch/);
    assert.match(runtime, /A3UE_AI_counterAttackDispatchEnabled",\s*false/);
    assert.match(runtime, /"A3UE_AI_counterAttackDispatchEnabled",\s*"CHECKBOX"/);
    assert.match(runtime, /"A3UE_AI_modelProposalsEnabled",\s*"CHECKBOX"/);
    assert.match(runtime, /call\s+CBA_fnc_addSetting/);
    assert.match(runtime, /CBA proposal setting unavailable; model transport remains off/);
    assert.match(runtime, /CBA proposal setting registered; enabled=%1/);
    assert.match(runtime, /if !\(_proposalSetting isEqualType true\) then \{_proposalSetting = false\}/);
    assert.match(validator, /"COUNTERATTACK_REQUEST"/);
    assert.match(validator, /"reactive"/);
    assert.match(validator, /"SAM_INTERCEPT_REQUEST"/);
    const bridgeAdapter = fs.readFileSync(path.join(root, "addons/ai/functions/fn_aiAcceptBridgeResponse.sqf"), "utf8");
    const bridgePoller = fs.readFileSync(path.join(root, "addons/ai/functions/fn_aiPollBridgeResponses.sqf"), "utf8");
    const bridgeWriter = fs.readFileSync(path.join(root, "addons/ai/functions/fn_aiQueueBridgeRequest.sqf"), "utf8");
    const strategicSnapshot = fs.readFileSync(path.join(root, "addons/ai/functions/fn_aiBuildStrategicSnapshot.sqf"), "utf8");
    assert.match(bridgeAdapter, /A3UE_AI_pendingRequests/);
    assert.match(bridgeAdapter, /A3UE_fnc_aiAcceptIntent/);
    assert.match(bridgeAdapter, /A3UE_fnc_aiDispatchCounterAttack/);
    assert.match(bridgeAdapter, /A3UE_AI_counterAttackDispatchEnabled/);
    assert.match(bridgeAdapter, /if\s*\(isRemoteExecuted\)\s*exitWith/);
    assert.match(bridgeAdapter, /DRY_RUN/);
    assert.match(bridgePoller, /WA_A3UE_in/);
    assert.match(bridgePoller, /if\s*\(!isServer\s*\|\|\s*\{isRemoteExecuted\}\)\s*exitWith\s*\{false\}/);
    assert.match(reconciler, /if\s*\(!isServer\s*\|\|\s*\{isRemoteExecuted\}\)/);
    assert.match(reconciler, /recoveryRequiredAtServerTime/);
    assert.doesNotMatch(reconciler, /deleteAt|A3A_support(?:Spends|Strikes)/);
    assert.match(rollback, /A3UE_AI_counterAttackRollbackAuthorization/);
    assert.match(rollback, /capabilityToken/);
    assert.match(bridgePoller, /WA_A3UE_out/);
    assert.doesNotMatch(bridgePoller, /\[\s*"(?:new|read|deleteKey)"\s*,\s*(?:\[)?"Nero(?:BECTI|WL)_/);
    assert.match(bridgeWriter, /"WA_A3UE_out"/);
    assert.match(bridgeWriter, /\["write",\s*\["WA_A3UE_out"/);
    assert.match(bridgeWriter, /7900/);
    assert.match(bridgeWriter, /_snapshotAt\s*=\s*floor\s+_snapshotAt/);
    assert.match(bridgeWriter, /_expiresAt\s*=\s*floor\s+_expiresAt/);
    assert.match(bridgeWriter, /A3UE_AI_pendingRequests/);
    assert.match(bridgeWriter, /private\s+_requestContactEvidence\s*=\s*\[\]/);
    assert.match(bridgeWriter, /SNAPSHOT_CONTACT_TARGETS_MISMATCH/);
    assert.match(bridgeWriter, /requestBoundContactEvidenceRequestId/);
    assert.match(bridgeWriter, /requestBoundContactEvidence/);
    assert.doesNotMatch(bridgeWriter, /\[\s*"new"\s*,\s*"Nero(?:BECTI|WL)_/);
    assert.match(bridgePoller, /\["new",\s*"WA_A3UE_in"\]/);
    assert.match(bridgePoller, /\["read",\s*\["WA_A3UE_in"/);
    assert.match(bridgePoller, /\["new",\s*"WA_A3UE_out"\]/);
    assert.match(bridgePoller, /\["deleteKey",\s*\["WA_A3UE_in"/);
    assert.match(runtime, /floor\s*\(random\s+1000000\)/);
    assert.match(strategicSnapshot, /teamPlayer/);
    assert.match(strategicSnapshot, /A3UE_AI_modelProposalsEnabled/);
    assert.match(strategicSnapshot, /A3UE_fnc_aiQueueBridgeRequest/);
    assert.match(strategicSnapshot, /count\s+_position\s*==\s*3/);
    assert.match(strategicSnapshot, /private\s+_position2D\s*=\s*\[_position#0,\s*_position#1\]/);
    assert.doesNotMatch(strategicSnapshot, /allUnits|allGroups|allDead|A3A_fnc_enemyList/i);
    assert.match(dispatcher, /if\s*\(!isServer\)/);
    assert.match(dispatcher, /isRemoteExecuted/);
    assert.match(dispatcher, /A3UE_AI_counterAttackDispatchEnabled/);
    assert.doesNotMatch(dispatcher, /UNSCHEDULED_SERVER_CALL_REQUIRED|DRY_RUN_ONLY/);
    assert.doesNotMatch(dispatcher, /\["capabilityToken",\s*""\]/);
    assert.match(dispatcher, /A3UE_AI_counterAttackDispatchEnabled/);
    assert.match(dispatcher, /isNotEqualTo\s+teamPlayer/);
    assert.match(dispatcher, /A3A_fnc_maxDefenceSpend/);
    assert.match(dispatcher, /A3A_fnc_calculateSupportCallReveal/);
    assert.match(dispatcher, /A3A_fnc_useRadioKey/);
    assert.match(dispatcher, /controlledFaction/);
    assert.match(dispatcher, /case\s+resistance:\s*\{"INDEPENDENT"\}/);
    assert.doesNotMatch(dispatcher, /str\s+(?:Occupants|Invaders)/);
    assert.match(dispatcher, /areOccupantsDefeated/);
    assert.match(dispatcher, /A3A_supportStrikes\s+pushBack/);
    assert.match(dispatcher, /A3A_supportSpends\s+pushBack/);
    assert.match(dispatcher, /A3UE_fnc_aiRunCounterAttack/);
    assert.doesNotMatch(dispatcher, /A3A_fnc_singleAttack/);
    assert.doesNotMatch(dispatcher, /doMove|doFire|setWaypointPosition|deleteGroup|deleteVehicle/i);
    const fireBridge = fs.readFileSync(path.join(root, "addons/integration/functions/fn_planIntentFireDryRun.sqf"), "utf8");
    const aiValidator = fs.readFileSync(path.join(root, "addons/ai/functions/fn_aiValidateIntent.sqf"), "utf8");
    assert.match(aiValidator, /\["WA_A3UE_CONTACT_V3", targetId, targetSide, perceivedClass, perceivedPosition3D,[\s\S]*positionFrame/);
    assert.match(fireBridge, /requestBoundContactEvidenceRequestId/);
    assert.match(fireBridge, /REQUEST_BOUND_CONTACT_TARGET_MISMATCH/);
    assert.match(fireBridge, /TARGET_POSITION_FRAME_UNVERIFIED/);
    assert.match(fireBridge, /\["availablePosition",\s*"Position3D"\]/);
    assert.match(fireBridge, /\["positionFrame",\s*_positionFrame\]/);
    assert.match(fireBridge, /\["positionErrorMeters",\s*"PRESERVED_NOT_PROBABILITY"\]/);
    assert.match(fireBridge, /\["fireSafetyData",\s*"UNAVAILABLE"\]/);
    assert.match(fireBridge, /\["requiredPosition",\s*"ASL"\]/);
    assert.doesNotMatch(fireBridge, /_fireSnapshot\s+getOrDefault\s+\["targetRecords"/);
    assert.doesNotMatch(fireBridge, /_fireSnapshot\s+getOrDefault\s+\["noFireZonesComplete"/);
    assert.doesNotMatch(fireBridge, /WA_A3UE_Fires_fnc_planFireTask/);
});

test('AI startup diagnostics report registered settings instead of a static dispatch OFF', () => {
    const runtime = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiRuntimeInit.sqf'), 'utf8');
    assert.match(runtime, /"A3UE_AI_modelProposalsEnabled",\s*"CHECKBOX",\s*\[[^\]]*\],\s*\[[^\]]*\],\s*false,/);
    assert.match(runtime, /"A3UE_AI_counterAttackDispatchEnabled",\s*"CHECKBOX",\s*\[[^\]]*\],\s*\[[^\]]*\],\s*false,/);
    assert.doesNotMatch(runtime, /counterAttackDispatch=OFF/);
    assert.doesNotMatch(runtime, /hard execution gate=DRY_RUN_ONLY/);
    assert.doesNotMatch(runtime, /\bmode=DRY_RUN_ONLY/);
    const registration = runtime.search(/"A3UE_AI_counterAttackDispatchEnabled",\s*"CHECKBOX"/);
    const settingRead = runtime.search(/private\s+_counterAttackDispatchSetting\s*=\s*missionNamespace\s+getVariable\s+\["A3UE_AI_counterAttackDispatchEnabled",\s*false\]/);
    const startup = runtime.indexOf('[A3UE AI] runtime initialized');
    assert.ok(registration >= 0 && settingRead > registration && startup > settingRead, 'startup status must be read after CBA setting registration');
    assert.match(runtime, /if !\(_counterAttackDispatchSetting isEqualType true\) then \{_counterAttackDispatchSetting = false\}/);
    assert.match(runtime, /runtime initialized epoch=%1 session=%2 modelProposals=%3 nativeCounterattackDispatch=%4 firePlannerMode=DRY_RUN_ONLY/);
    assert.match(runtime, /if \(_proposalSetting\) then \{"ON"\} else \{"OFF"\}/);
    assert.match(runtime, /if \(_counterAttackDispatchSetting\) then \{"ON"\} else \{"OFF"\}/);
    assert.match(runtime, /transport poller started; strategic model proposals=%1; fire planner=DRY_RUN_ONLY; native counterattack dispatch=%2 \(separate opt-in\)/);
    assert.match(runtime, /\(missionNamespace getVariable \["A3UE_AI_counterAttackDispatchEnabled", false\]\) isEqualTo true/);
});

test('AIVehInit observer is postInit-registered, owner-local, bounded and read-only', () => {
    const air = manifest.modules.find(module => module.id === 'air');
    assert.ok(air.cfgFunctions.classes.includes('registerAIVehicleInitAdapter'));
    assert.ok(air.cfgFunctions.classes.includes('onAIVehicleInit'));
    assert.ok(air.cfgFunctions.classes.includes('registerRadarPairObserver'));
    assert.ok(air.cfgFunctions.classes.includes('onRadarPairAIVehInit'));
    assert.ok(air.cfgFunctions.classes.includes('onRadarPairLocationSpawned'));
    assert.ok(air.cfgFunctions.classes.includes('reconcileRadarPairs'));
    assert.ok(air.cfgFunctions.classes.includes('getRadarTemplateClasses'));
    const register = fs.readFileSync(path.join(root, 'addons/air/functions/fn_registerAIVehicleInitAdapter.sqf'), 'utf8');
    const observer = fs.readFileSync(path.join(root, 'addons/air/functions/fn_onAIVehicleInit.sqf'), 'utf8');
    const config = fs.readFileSync(path.join(root, 'addons/air/config.cpp'), 'utf8');
    assert.match(config, /class\s+registerAIVehicleInitAdapter\s*\{\s*postInit\s*=\s*1\s*;\s*\};/);
    assert.match(register, /isServer\s*\|\|\s*\{!hasInterface\}/);
    assert.match(register, /A3A_Events_fnc_addEventListener/);
    assert.match(register, /WA_A3UE_Diag_AIVehInit_v1/);
    assert.match(register, /WA_A3UE_Air_AIVehInitObserverRegistered/);
    assert.match(register, /_listenerResult\s+isEqualTo\s+\["AIVehInit",\s*"WA_A3UE_Diag_AIVehInit_v1"\]/);
    assert.match(observer, /isKindOf\s+"Air"/);
    assert.match(observer, /local\s+_vehicle/);
    assert.match(observer, /_count\s*>=\s*128/);
    assert.match(observer, /finite\s+_count/);
    assert.match(observer, /floor\s+_count/);
    assert.match(observer, /payload-arity-mismatch/);
    assert.match(observer, /diag_log/);
    assert.doesNotMatch(observer, /setPos|setVelocity|addEventHandler|removeAllEventListeners|doMove|doFire|fireAtTarget/i);
});

test('map exporter uses the declared A3UE map namespace for NavGrid', () => {
    const plan = createEmptyMapPlan('Altis', 'Altis', 'temperate');
    const exported = exportMapPlan(plan);
    assert.equal(manifest.modules.find(module => module.id === 'maps').prefix.value, 'x\\wa_a3ue\\addons\\maps');
    assert.match(exported.addonConfigCpp, /altis\s*=\s*\"\\x\\wa_a3ue\\addons\\maps\\altis\\navGrid\.sqf\";/);
    assert.equal(exported.files['altis/navGrid.sqf'], exported.navGridSqf);
});
