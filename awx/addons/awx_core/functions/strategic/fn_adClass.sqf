/*
    AWX_fnc_adClass
    Air-defence role of a ground vehicle, cached per class (doc section 5b).
    The campaign reads these numbers from its generated CfgNeroAirDefense addon; AWX
    derives them from the vehicle's own config so no extra War Architect addon is needed.

    RADAR: class in Strategic.radarClasses[] (campaign radar list, AWX_radarClasses) or an
           A3U faction "vehicleRadar" (fn_compileMissionAssets.sqf:129), or a weaponless
           vehicle with an active air radar of at least 8 km.
    SAM:   carries a missile with airLock >= 2 (real range: AWX_fnc_missileRange).
    AAA:   air-capable gun on a class listed as A3U "vehiclesAA"/"staticAA" or named like
           an AA system (ZU-23, ZSU, Tunguska, Gepard, Skynex, ...).

    Arguments: 0: <OBJECT> vehicle
    Return: [category "RADAR"|"SAM"|"AAA"|"", radarRange, missileRange, gunRange, ahead <BOOL>]
*/
params [["_v", objNull, [objNull]]];
private _none = ["", 0, 0, 0, false];
if (isNull _v) exitWith { _none };
if (isNil "AWX_adClassCache") then { AWX_adClassCache = createHashMap };
private _type = toLowerANSI typeOf _v;
private _hit = AWX_adClassCache getOrDefault [_type, []];
if (_hit isNotEqualTo []) exitWith { _hit };
if (_v isKindOf "Air" || {_v isKindOf "CAManBase"} || {_v isKindOf "Ship"}) exitWith { AWX_adClassCache set [_type, _none]; _none };

private _cfg = configOf _v;
private _radar = 0;
{
    if (configName _x == "ActiveRadarSensorComponent" || {getText (_x >> "componentType") == "ActiveRadarSensorComponent"}) then {
        _radar = _radar max getNumber (_x >> "AirTarget" >> "maxRange");
    };
} forEach ("true" configClasses (_cfg >> "Components" >> "SensorsManagerComponent" >> "Components"));

private _missile = 0;
private _gunAmmo = false;
{
    private _ammo = configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> (_x select 0) >> "ammo");
    private _sim = getText (_ammo >> "simulation");
    if (_sim == "shotMissile" && {getNumber (_ammo >> "airLock") >= 2}) then {
        _missile = _missile max ([getNumber (_ammo >> "missileLockMaxDistance"), getNumber (_ammo >> "maxControlRange"), getNumber (_ammo >> "maxSpeed"), getNumber (_ammo >> "timeToLive")] call AWX_fnc_missileRange);
    };
    if (_sim in ["shotBullet", "shotShell"] && {getNumber (_ammo >> "airLock") >= 1}) then { _gunAmmo = true };
} forEach magazinesAllTurrets _v;

// Gun range: the longest weapon mode on any turret, capped at 4 km
private _gun = 0;
if (_gunAmmo) then {
    {
        private _path = _x;
        {
            private _w = configFile >> "CfgWeapons" >> _x;
            if (getText (_w >> "simulation") != "cmlauncher") then {
                _gun = _gun max getNumber (_w >> "maxRange");
                { _gun = _gun max getNumber (_w >> _x >> "maxRange") } forEach (getArray (_w >> "modes"));
            };
        } forEach (_v weaponsTurret _path);
    } forEach ([[-1]] + allTurrets _v);
    _gun = if (_gun <= 0) then { 2500 } else { (_gun max 1500) min 4000 };
};

private _inFaction = {
    params ["_keys"];
    private _found = false;
    {
        private _faction = missionNamespace getVariable [_x, createHashMap];
        if (_faction isEqualType createHashMap) then {
            {
                private _list = _faction getOrDefault [_x, []];
                if (_list isEqualType "") then { _list = [_list] };
                if (_list isEqualType [] && {(_list findIf { _x isEqualType "" && {toLowerANSI _x == _type} }) >= 0}) exitWith { _found = true };
            } forEach _keys;
        };
        if (_found) exitWith {};
    } forEach ["A3A_faction_occ", "A3A_faction_inv"];
    _found
};

private _aaName = (["_aa", "zu23", "zu-23", "zsu", "tunguska", "2s6", "gepard", "skynex", "aaa_system", "praetorian", "flak", "cheetah", "tigris"] findIf { (_type find _x) >= 0 }) >= 0;
private _category = call {
    if (_type in (missionNamespace getVariable ["AWX_radarClasses", []]) || {[["vehicleRadar"]] call _inFaction}) exitWith { "RADAR" };
    if (_missile > 0) exitWith { "SAM" };
    if (_gun > 0 && {_aaName || {[["vehiclesAA", "staticAA"]] call _inFaction}}) exitWith { "AAA" };
    if (_radar >= 8000 && {_gun == 0}) exitWith { "RADAR" };
    ""
};
if (_category == "RADAR" && {_radar <= 0}) then { _radar = 16000 };
// A SAM keeps its gun in the AD loop only on an AA gun/missile system (e.g. Tunguska)
if (_category == "SAM" && {!_aaName} && {!([["vehiclesAA", "staticAA"]] call _inFaction)}) then { _gun = 0 };
private _ahead = (["skynex", "aaa_system"] findIf { (_type find _x) >= 0 }) >= 0;
private _result = [_category, _radar, _missile, [0, _gun] select (_category in ["SAM", "AAA"]), _ahead && {_category == "AAA"}];
AWX_adClassCache set [_type, _result];
if (_category != "") then { ["ad: %1 -> %2 (radar %3 m, missile %4 m, gun %5 m)", typeOf _v, _category, round _radar, round _missile, round (_result select 3)] call AWX_fnc_log };
_result
