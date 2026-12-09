/*
    AWX_fnc_stratInit  (server: from AWX_fnc_serverStart; headless client: from AWX_fnc_postInit)
    Starts the strategic-weapons part of AWX (doc section 5b). Nothing runs unless the
    mission defines CfgWarArchitectAWX >> Strategic and a feature is enabled for a side.

    - AWX_radarClasses: Strategic.radarClasses[] (lower case) for AWX_fnc_adClass.
    - airDefense: AWX_fnc_adLoop on the server and on each headless client (local vehicles).
    - artillery:  AWX_fnc_artyLoop likewise.
    - server only: AWX_fnc_stratApply (A3U support weights) and, when any of tu95 /
      missiles / ballistic is enabled, the enemy strike loop AWX_fnc_stratLoop.
*/
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX" >> "Strategic")) exitWith {};
if (!isNil "AWX_stratInitDone") exitWith {};
AWX_stratInitDone = true;
AWX_radarClasses = ([["Strategic", "radarClasses"], []] call AWX_fnc_cfg) apply { toLowerANSI _x };
private _enabled = { params ["_feature"]; ([Occupants, Invaders] findIf { [_x, _feature] call AWX_fnc_stratEnabled }) >= 0 };
if (["airDefense"] call _enabled) then { [] spawn AWX_fnc_adLoop };
if (["artillery"] call _enabled) then { [] spawn AWX_fnc_artyLoop };
if (isServer) then {
    AWX_stratLog = createHashMap;
    AWX_stratStruck = createHashMap;
    call AWX_fnc_stratApply;
    if ((["tu95", "missiles", "ballistic"] findIf { [_x] call _enabled }) >= 0) then { [] spawn AWX_fnc_stratLoop };
};
["stratInit: air defence %1, artillery %2, strikes %3, radar classes %4",
    ["airDefense"] call _enabled, ["artillery"] call _enabled,
    (["tu95", "missiles", "ballistic"] select { [_x] call _enabled }), count AWX_radarClasses] call AWX_fnc_log;
