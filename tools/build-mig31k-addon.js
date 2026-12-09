"use strict";

const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const { spawnSync } = require("node:child_process");
const { parseConfig } = require("./validate-mission");

const root = path.resolve(__dirname, "..");
const source = path.join(root, "addons", "WarArchitectMiG31K");
const configPath = path.join(source, "config.cpp");
const config = fs.readFileSync(configPath, "utf8");
const parsed = parseConfig(config, { rejectDuplicateDeclarations: true });
const patch = parsed.classes.CfgPatches?.classes.WarArchitect_MiG31K;
const magazine = parsed.classes.CfgMagazines?.classes.WA_PylonRack_1Rnd_kh47m2;
const weapon = parsed.classes.CfgWeapons?.classes.WA_Kh47m2_Launcher;
const vehicle = parsed.classes.CfgVehicles?.classes.WA_MiG31K_OPFOR;
const pylon5 = vehicle?.classes.Components?.classes.TransportPylonsComponent?.classes.Pylons?.classes.Pylon5;
const requiredAddons = ["pook_SovAF", "TT_added_bombs", "TT_kh47m2", "NeroMissileProfiles"];
if (patch?.parent || !requiredAddons.every(name => patch?.values.requiredAddons?.includes(name))) {
  throw new Error("MiG-31K patch dependency declarations are incomplete.");
}
if (magazine?.parent !== "TT_PylonRack_1Rnd_kh47m2"
  || !magazine.values.hardpoints?.includes("POOK_MIG25_CENTERLINE")
  || magazine.values.pylonWeapon !== "WA_Kh47m2_Launcher") {
  throw new Error("KH-47 magazine must inherit TT's magazine and support the MiG-31 centerline pylon.");
}
if (weapon?.parent !== "TT_kh47m2_Launcher"
  || !weapon.values.magazines?.includes("WA_PylonRack_1Rnd_kh47m2")) {
  throw new Error("KH-47 pylon weapon does not advertise its compatible magazine.");
}
if (vehicle?.parent !== "pook_MIG31_OPFOR"
  || !parsed.classes.Extended_InitPost_EventHandlers?.classes.WA_MiG31K_OPFOR) {
  throw new Error("MiG-31K must inherit the OPFOR MiG-31 and default to one KH-47 on Pylon5.");
}

const hash = crypto.createHash("sha256").update(config).update(fs.readFileSync(path.join(source,"functions/fn_initLoadout.sqf"))).digest("hex").slice(0, 12);
const mod = path.join(root, "dist", "mig31k-candidates", `@WarArchitect_MiG31K_${hash}`);
const addons = path.join(mod, "addons");
const pbo = path.join(addons, "WarArchitectMiG31K.pbo");
fs.mkdirSync(addons, { recursive: true });
fs.writeFileSync(path.join(mod, "mod.cpp"), [
  'name = "War Architect MiG-31K";',
  'picture = "";',
  'logo = "";',
  'logoOver = "";',
  'tooltip = "MiG-31K with one KH-47M2 centerline pylon";',
  'overview = "Optional aircraft addon for Pook Soviet Air Force Pack and the TT KH-47M2 missile.";',
  'author = "War Architect";',
  'hideName = 0;',
  'hidePicture = 0;',
  ""
].join("\n"), "utf8");

function run(executable, args) {
  const result = spawnSync(executable, args, {
    cwd: root,
    encoding: "utf8",
    windowsHide: true,
    timeout: 60000,
    maxBuffer: 1024 * 1024
  });
  if (result.error || result.status !== 0) {
    throw new Error(result.error?.message || result.stderr || result.stdout || `${executable} failed`);
  }
  return result.stdout;
}

run("powershell.exe", [
  "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
  path.join(root, "tools", "pack-pbo.ps1"),
  "-SourceDir", source,
  "-OutputDir", addons,
  "-OutputPbo", path.basename(pbo),
  "-Prefix", "WarArchitectMiG31K"
]);

const verification = JSON.parse(run(process.execPath, [
  path.join(root, "tools", "verify-pbo.js"),
  pbo,
  source,
  "WarArchitectMiG31K"
]));
const manifest = {
  type: "optionalArma3AddonCandidate",
  class: "WA_MiG31K_OPFOR",
  pbo,
  prefix: "WarArchitectMiG31K",
  configSha256: crypto.createHash("sha256").update(config).digest("hex"),
  requiredAddons,
  status: "built and PBO-verified; not installed into Arma 3",
  verification
};
fs.writeFileSync(path.join(mod, "candidate.json"), JSON.stringify(manifest, null, 2) + "\n", "utf8");
console.log(JSON.stringify({ mod, pbo, class: manifest.class, verification }, null, 2));
