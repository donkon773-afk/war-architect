'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const auditRoot = path.resolve(root, 'docs/becti-integration-audit-20261024');
const [sourceArg, modsArg, outputArg] = process.argv.slice(2);
if (!sourceArg || !modsArg || !outputArg) {
  throw new Error('Usage: node tools/prepare-becti-mechanics-audit.js <built-mission-source> <mods.txt> <audit-output-folder>');
}

const source = path.resolve(sourceArg);
const modsFile = path.resolve(modsArg);
const output = path.resolve(outputArg);
if (!output.startsWith(auditRoot + path.sep)) throw new Error('Audit output must remain inside docs/becti-integration-audit-20261024.');
for (const file of ['mission.sqm', 'description.ext', 'init.sqf', 'operation.json']) {
  if (!fs.existsSync(path.join(source, file))) throw new Error(`Built BECTI mission is missing ${file}: ${source}`);
}
if (!fs.existsSync(modsFile)) throw new Error(`Selected mod list does not exist: ${modsFile}`);
const design = JSON.parse(fs.readFileSync(path.join(source, 'operation.json'), 'utf8'));
if (design.bectiParameters?.CTI_PERSISTANT !== 0) throw new Error('Mechanics audit requires a private mission with CTI_PERSISTANT=0.');
const modsText = fs.readFileSync(modsFile, 'utf8').trim();
if (!/^-mod=/i.test(modsText)) throw new Error('Selected mod list must begin with the -mod= startup parameter.');

fs.mkdirSync(output, { recursive: false });
const missionName = `WA_Mechanics_${crypto.randomBytes(5).toString('hex')}`;
const world = path.basename(source).split('.').at(-1).toLowerCase();
const mission = path.join(output, 'mission');
fs.cpSync(source, mission, { recursive: true, errorOnExist: true });

const extraFunctions = ['campaignDropPlan', 'campaignDropFlight', 'campaignDeliveryGate', 'campaignDropSafe', 'campaignGraph', 'airArm'];
for (const name of extraFunctions) {
  const sourceDir = name === 'airArm' ? 'operation-assets' : 'campaign-assets';
  const from = path.join(__dirname, sourceDir, `fn_${name}.sqf`);
  const to = path.join(mission, 'neroOps', `fn_${name}.sqf`);
  fs.copyFileSync(from, to);
}

const descriptionPath = path.join(mission, 'description.ext');
let description = fs.readFileSync(descriptionPath, 'utf8');
const registrationAnchor = 'class campaignSensors {};';
if (!description.includes(registrationAnchor)) throw new Error('BECTI function registration anchor changed.');
description = description.replace(registrationAnchor, `${extraFunctions.map(name => `class ${name} {};`).join('')}${registrationAnchor}`);
const operationAnchor = 'class CfgNeroOperation {';
if (!description.includes(operationAnchor)) throw new Error('BECTI operation config anchor changed.');
description = description.replace(operationAnchor, `${operationAnchor}class WEST {deliveryTransport="B_T_VTOL_01_infantry_F";deliveryFighter="B_Plane_Fighter_01_F";};`);
const dropAnchor = 'physicalDrop=0;';
if (!description.includes(dropAnchor)) throw new Error('BECTI physical-drop setting anchor changed.');
description = description.replace(dropAnchor, 'physicalDrop=1;');
fs.writeFileSync(descriptionPath, description);

const testAssets = path.join(__dirname, 'becti-assets');
for (const [from, to] of [['audit-worker.sqf', 'auditWorker.sqf'], ['audit-mobility.sqf', 'auditMobility.sqf'], ['audit-armor.sqf', 'auditArmor.sqf'], ['audit-mechanics.sqf', 'auditMechanics.sqf']]) {
  fs.copyFileSync(path.join(testAssets, from), path.join(mission, 'warArchitect', to));
}
fs.appendFileSync(path.join(mission, 'init.sqf'), '\nif (isServer) then {[] execVM "warArchitect\\auditMechanics.sqf";};\n');

const armaRoot = 'H:/SteamLibrary/steamapps/common/Arma 3';
const pboDir = path.join(armaRoot, 'MPMissions');
const pbo = path.join(pboDir, `${missionName}.${world}.pbo`);
const shellRuntime = path.join(process.env.USERPROFILE || '', '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe');
const shell = fs.existsSync(shellRuntime) ? shellRuntime : fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe') ? 'C:/Program Files/PowerShell/7/pwsh.exe' : 'powershell.exe';
const packArgs = ['-NoProfile', '-File', path.join(__dirname, 'pack-pbo.ps1'), '-SourceDir', mission, '-OutputDir', pboDir, '-OutputPbo', path.basename(pbo), '-Mission'];
const packed = cp.spawnSync(shell, packArgs, { encoding: 'utf8', windowsHide: true, timeout: 60000, maxBuffer: 4 * 1024 * 1024 });
if (packed.error || packed.status !== 0) throw new Error(packed.error?.message || packed.stderr || packed.stdout || 'Mission PBO packaging failed.');
const verified = cp.spawnSync(process.execPath, [path.join(__dirname, 'verify-pbo.js'), pbo, mission, '--mission'], { encoding: 'utf8', windowsHide: true, timeout: 60000, maxBuffer: 4 * 1024 * 1024 });
if (verified.error || verified.status !== 0) throw new Error(verified.error?.message || verified.stderr || verified.stdout || 'Mission PBO verification failed.');

fs.copyFileSync(modsFile, path.join(output, 'mods.txt'));
fs.writeFileSync(path.join(output, 'server.cfg'), `hostname="WA private mechanics audit";password="wa-mechanics";loopback=1;maxPlayers=2;verifySignatures=0;persistent=1;battlEye=0;allowedFilePatching=1;class Missions {class Audit {template="${missionName}.${world}";difficulty="Regular";};};missionsToShutdown=1;`);
fs.writeFileSync(path.join(output, 'audit.json'), JSON.stringify({ missionName, world, source, sourceCampaignKey: design.campaignKey, persistence: design.bectiParameters.CTI_PERSISTANT, modsFile, pbo, verified: JSON.parse(verified.stdout) }, null, 2));
console.log(JSON.stringify({ output, mission, missionName, world, pbo, verification: JSON.parse(verified.stdout) }, null, 2));
