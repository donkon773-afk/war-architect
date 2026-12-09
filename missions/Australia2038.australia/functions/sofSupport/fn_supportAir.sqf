/*
    A38_fnc_supportAir — aircraft sent to a point and their stay in the sector (server, war thread only).

    ["SPAWN", key, pos, player, effect] -> BOOL
      CAS: a strike aircraft, its targets revealed, 280 s in the sector.
      HELI: the same with an armed helicopter of a NATO contingent. Only headquarters sends it (A38_fnc_supportReact).
      INTERCEPT: a fighter, East aircraft revealed, A38_SUPPORT_CAP over the point for 280 s.
      Both are the DOGFIGHT kind of A38_fnc_sofWorldSpawn (RED, COMBAT, SAD), so they count against the air
      budget. The 8th element of the asset row keeps A38_fnc_sofWorldTick from removing them while
      no player is near the point. effect = [confirmed, sectorId] for the virtual CAS effect.
    ["TICK"]
      The aircraft reports on station, the CAS effect goes into the queue, and it leaves when the time is up.

    A38_SUPPORT_AIR rows: [key, vehicle, group, pos, untilDiag, player, onStation, effect]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_mode", ["_key", ""], ["_pos", []], ["_unit", objNull], ["_effect", [false, ""]]];

private _say = {
    params ["_who", "_event", "_kind"];
    if (isNull _who) exitWith {};
    ["HQ", "Перт", [_event, _kind, floor random 6] call A38_fnc_supportLine, [_who]] call A38_fnc_radioSay;
};

if (_mode == "TICK") exitWith {
    private _real = diag_tickTime;
    A38_SUPPORT_AIR = A38_SUPPORT_AIR select {
        private _row = _x;
        _row params ["_kind", "_veh", "_group", "_point", "_until", "_who", "_onStation", "_hit"];
        private _keep = alive _veh;
        if (_keep) then {
            if (!_onStation && {_veh distance2D _point < 1500}) then {
                _row set [6, true];
                [_who, "ONSTATION", _kind] call _say;
                if (_kind in ["CAS", "HELI"]) then { A38_SUPPORT_QUEUE pushBack ["EFFECT", _real, "CAS", _point, _hit select 0, _hit select 1]; };
            };
            if (_real >= _until) then {
                _keep = false;
                [_who, "DONE", _kind] call _say;
                { deleteWaypoint _x; } forEachReversed waypoints _group;
                (_group addWaypoint [_point getPos [8500, _point getDir _veh], 0]) setWaypointType "MOVE";
            };
        };
        _keep
    };
};

private _classes = ([A38_WORLD_STRIKERS, A38_WORLD_FIGHTERS] select (_key == "INTERCEPT")) select SIDE_W;
// A real gunship first, few seats and weapons or pylons. A transport with door guns only flies when no contingent has one.
if (_key == "HELI") then {
    if (isNil "A38_SUPPORT_HELIS") then {
        private _strike = [];
        private _guns = [];
        {
            if ((_x select 1) == SIDE_W) then {
                {
                    private _cfg = configFile >> "CfgVehicles" >> _x;
                    private _weapons = getArray (_cfg >> "weapons");
                    { _weapons append getArray (_x >> "weapons"); } forEach ("true" configClasses (_cfg >> "Turrets"));
                    _weapons = _weapons select { private _w = toLower _x; (_w find "flare") < 0 && {(_w find "smoke") < 0} && {(_w find "fake") < 0} };
                    private _name = toLower _x;
                    private _armed = (count _weapons > 0 || {isClass (_cfg >> "Components" >> "TransportPylonsComponent")})
                        && {(["cargo", "unarmed", "mev", "medevac"] findIf { (_name find _x) >= 0 }) < 0};
                    if (_armed) then {
                        if (getNumber (_cfg >> "transportSoldier") <= 4) then { _strike pushBackUnique _x; } else { _guns pushBackUnique _x; };
                    };
                } forEach (_x select 7);
            };
        } forEach A38_POOLS;
        A38_SUPPORT_HELIS = [_guns, _strike] select (count _strike > 0);
        if (count A38_SUPPORT_HELIS == 0) then {
            A38_SUPPORT_HELIS = ["B_Heli_Attack_01_dynamicLoadout_F", "B_Heli_Light_01_dynamicLoadout_F"] select { isClass (configFile >> "CfgVehicles" >> _x) };
        };
    };
    _classes = A38_SUPPORT_HELIS;
};
if (count _classes == 0) exitWith { false };
(["DOGFIGHT", SIDE_W, _pos, random 360, selectRandom _classes] call A38_fnc_sofWorldSpawn) params ["_veh", "_group"];
if (isNull _veh || {isNull _group}) exitWith { false };

private _asset = A38_WORLD_ASSETS findIf { (_x select 1) == _veh };
if (_asset >= 0) then {
    private _row = A38_WORLD_ASSETS select _asset;
    _row set [7, true];
    // Time to report and fly off before the director may remove the aircraft.
    _row set [5, diag_tickTime + 340];
};
if (_key == "HELI") then {
    private _dir = getDir _veh;
    _veh setPosATL [(getPosATL _veh) select 0, (getPosATL _veh) select 1, 120];
    _veh setVelocity [sin _dir * 55, cos _dir * 55, 0];
    _veh flyInHeight 90;
};
private _pilot = driver _veh;
private _targets = if (_key in ["CAS", "HELI"]) then {
    (_pos nearEntities [["LandVehicle", "CAManBase"], 600]) select { (side group effectiveCommander _x) in [east, independent] }
} else {
    (_pos nearEntities ["Air", 6000]) select { (side group effectiveCommander _x) == east }
};
{ _pilot reveal [_x, 4]; } forEach (_targets select [0, 12]);
if (_key == "INTERCEPT") then { A38_SUPPORT_CAP = [+_pos, diag_tickTime + 280]; };
A38_SUPPORT_AIR pushBack [_key, _veh, _group, +_pos, diag_tickTime + 280, _unit, false, _effect];
["SUPPORT", ["%1 airborne, class=%2 pos=%3 revealed=%4", _key, typeOf _veh, _pos, count _targets]] call A38_fnc_log;
true
