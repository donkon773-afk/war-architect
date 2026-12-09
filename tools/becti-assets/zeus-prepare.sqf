/* Cache actual loaded patch records, not legacy dependency names which can
   appear in activatedAddons/configSourceAddonList without a CfgPatches class.
   Zeus reads each patch's units array; patches without that array are skipped. */
WA_BECTI_filterCuratorAddons={
    params ["_addons"];
    _addons select {isClass(configFile >> "CfgPatches" >> _x) && {isArray(configFile >> "CfgPatches" >> _x >> "units")} && {getArray(configFile >> "CfgPatches" >> _x >> "units") findIf {!(_x isEqualType "") || {!isClass(configFile >> "CfgVehicles" >> _x)} || {!isNumber(configFile >> "CfgVehicles" >> _x >> "scope")}}<0}}
};
WA_BECTI_curatorAddons=[("true" configClasses (configFile >> "CfgPatches")) apply {configName _x}] call WA_BECTI_filterCuratorAddons;
/* This function is registered as a CfgFunctions preInit. Calling activateAddons
   directly from that config init can replace mission.sqm required addons in MP.
   Run it as a script so the editor mission dependencies remain active too. */
[+WA_BECTI_curatorAddons] spawn {params ["_addons"];activateAddons _addons;};
