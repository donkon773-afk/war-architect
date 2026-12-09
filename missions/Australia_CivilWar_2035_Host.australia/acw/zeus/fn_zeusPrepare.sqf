/* preInit is required: add-on activation and the Loaded EH must exist before a save is restored. */
activateAddons (("true" configClasses (configFile >> "CfgPatches")) apply {configName _x});
addMissionEventHandler ["Loaded", {
    // Saved scripts can resume; terminate our saved handles before restarting them.
    if (isServer) then {
        terminate (missionNamespace getVariable ["ACW_zeusServerHandle", scriptNull]);
        missionNamespace setVariable ["ACW_zeusServerHandle", scriptNull];
        [] spawn ACW_fnc_zeusInit;
    };
    if (hasInterface && {isServer}) then {
        terminate (missionNamespace getVariable ["ACW_zeusClientHandle", scriptNull]);
        missionNamespace setVariable ["ACW_zeusClientHandle", scriptNull];
        uiNamespace setVariable ["ACW_zeusOpening", false];
        [] spawn ACW_fnc_zeusClient;
    };
}];
