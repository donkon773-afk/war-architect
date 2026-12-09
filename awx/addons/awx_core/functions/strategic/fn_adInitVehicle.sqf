/*
    AWX_fnc_adInitVehicle
    Adds the AWX event handlers to an air-defence vehicle once per machine
    (the flag is local on purpose: Fired fires where the handler was added, and
    AWX_fnc_adFired acts only where the projectile is local, so locality changes
    between server and headless client are covered).

    - Fired: AWX_fnc_adFired (IFF, radar-link denial, guidance, programmable fuse).
    - IncomingMissile: an anti-radiation missile silences the emitter for 25 s
      (port of the IncomingMissile handler of fn_campaignAirDefense.sqf).

    Arguments: 0: <OBJECT> vehicle
*/
params [["_v", objNull, [objNull]]];
if (isNull _v || {_v getVariable ["AWX_adInit", false]}) exitWith {};
_v setVariable ["AWX_adInit", true];
_v addEventHandler ["Fired", { _this call AWX_fnc_adFired }];
_v addEventHandler ["IncomingMissile", {
    params ["_v", "_ammo"];
    if (!local _v) exitWith {};
    private _a = configFile >> "CfgAmmo" >> _ammo;
    private _name = toLowerANSI _ammo;
    private _arm = isClass (_a >> "Components" >> "SensorsManagerComponent" >> "Components" >> "AntiRadiationSensorComponent") || {(_name find "harm") >= 0} || {(_name find "kh31p") >= 0} || {(_name find "kh25mp") >= 0};
    if (_arm && {((crew _v) findIf { isPlayer _x }) < 0}) then {
        _v setVariable ["AWX_radarSilentUntil", time + 25];
        _v setVehicleRadar 2;
        ["ad: %1 radar silent 25 s (anti-radiation %2)", typeOf _v, _ammo] call AWX_fnc_log;
    };
}];
