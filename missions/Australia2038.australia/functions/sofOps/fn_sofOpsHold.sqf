/*
    A38_fnc_sofOpsHold — one pass of an SOF_HOLD scene.

    params: ["seconds", 240, "waves", 3]
    A post on the road near the operation point and six allies of the senior NATO formation of the sector,
    AUS when there is none. The timer in OP_DATA[8] runs while an accepted human is within 400 m of the post, and the
    radio tells him how far it has gone, or why it stands still: the order ends at 100%.
    Waves of 4-6 fighters of the OSPD or the ORA come out of sight. They walk the 900-1200 m, so the waves
    leave in the first half of the timer and reach the post through the second. OP_DATA[1] counts the waves.
    Success: the timer ran out, so the post stood. Failure: the allies are dead and nobody was at the post for 120 s.

    Params and returns: see A38_fnc_sofOpsEvac.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_op", "_scene", "_cfg", "_players", "_dt", "_nearest", "_range"];
private _data = _op select OP_DATA;
private _id = _op select OP_ID;
private _seconds = _cfg getOrDefault ["seconds", 240];
private _waves = _cfg getOrDefault ["waves", 3];
private _base = getMarkerPos "A38_base";

private _post = _data select 2;
if (count _post != 3) then {
    private _origin = _op select OP_POS;
    private _at = +_origin;
    private _roads = _origin nearRoads 250;
    if (count _roads > 0) then {
        private _best = _roads select 0;
        { if ((_x distance2D _origin) < (_best distance2D _origin)) then { _best = _x; }; } forEach _roads;
        _at = getPosATL _best;
    };
    private _free = _at findEmptyPosition [8, 60, "Land_BagBunker_Small_F"];
    if (count _free == 3) then { _at = _free; };
    _post = [_at select 0, _at select 1, 0];
    _data set [2, _post];
};
_scene set ["pos", _post];

if !(_scene getOrDefault ["built", false]) exitWith {
    if (!isNull _nearest && {_range <= 1200}) then {
        private _senior = "AUS";
        private _strength = -1;
        private _sid = _op select OP_SECTOR;
        {
            if ((_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} && {(_x select F_SECTOR) == _sid} && {(_x select F_STR) > _strength}) then {
                _strength = _x select F_STR;
                _senior = _x select F_FACTION;
            };
        } forEach A38_FORMATIONS;
        private _grp = ["GROUP", _scene, SIDE_W, _senior, 6, _post, "AWARE"] call A38_fnc_sofOpsSpawn;
        if (!isNull _grp) then {
            (_grp addWaypoint [_post, 0]) setWaypointType "HOLD";
            _scene set ["allies", units _grp];
            _scene set ["built", true];
            private _front = _base getDir _post;
            {
                _x params ["_class", "_far", "_side", "_turn"];
                if (isClass (configFile >> "CfgVehicles" >> _class)) then {
                    private _piece = createVehicle [_class, _post getPos [_far, _front + _side], [], 0, "CAN_COLLIDE"];
                    _piece setDir (_front + _turn);
                    _piece allowDamage false;
                    (_scene get "props") pushBack _piece;
                };
            } forEach [
                ["Land_BagBunker_Small_F", 0, 0, 180],
                ["Land_BagFence_Round_F", 9, 0, 180],
                ["Land_BagFence_Long_F", 8, -40, 0],
                ["Land_BagFence_Long_F", 8, 40, 0]
            ];
            private _props = _scene get "props";
            A38_SOF_OBJECTS set [_id, [_props param [0, objNull], grpNull, diag_tickTime]];
        };
    };
    ""
};

private _inZone = (_players findIf { ((_x select 1) distance2D _post) < 400 }) >= 0;
if (_inZone) then { _data set [8, (_data select 8) + _dt]; };
private _people = _players apply { _x select 1 };
private _share = 25 * floor (4 * (_data select 8) / _seconds);
if (_inZone && {_share > (_scene getOrDefault ["told", 0])} && {_share < 100}) then {
    _scene set ["told", _share];
    ["INTEL", "Застава", format ["Держим заставу: %1%2.", _share, "%"], _people] call A38_fnc_radioSay;
};
if (!_inZone && {_range < 1200} && {!(_scene getOrDefault ["away", false])}) then {
    _scene set ["away", true];
    ["INTEL", "Застава", format ["До заставы %1 м. Отсчёт идёт, только когда вы рядом, не дальше 400 м.", round (_range / 10) * 10], _people] call A38_fnc_radioSay;
};
if (_inZone) then { _scene set ["away", false]; };
private _standing = { alive _x } count (_scene get "allies");
if (_standing == 0) then {
    _scene set ["absent", [(_scene getOrDefault ["absent", 0]) + _dt, 0] select _inZone];
};
if ((_scene getOrDefault ["absent", 0]) >= 120) exitWith { "FAILED" };
if ((_data select 8) >= _seconds) exitWith { "DONE" };

private _sent = _data select 1;
if (_inZone && {_sent < _waves} && {(_data select 8) >= _sent * _seconds / (2 * _waves)}) then {
    private _at = ["PLACE", getPosATL _nearest, 900, 1200, _base getDir _post] call A38_fnc_sofOpsSpawn;
    if (count _at == 3) then {
        private _grp = ["GROUP", _scene, selectRandom [SIDE_E, SIDE_G], "", 4 + floor random 3, _at, "COMBAT"] call A38_fnc_sofOpsSpawn;
        if (!isNull _grp) then {
            (_grp addWaypoint [_post, 30]) setWaypointType "SAD";
            _grp setSpeedMode "FULL";
            _data set [1, _sent + 1];
            if (_sent == 0) then { ["INTEL", "Застава", "Дозор видит пыль на дороге. Идут к нам, готовьтесь.", _players apply { _x select 1 }] call A38_fnc_radioSay; };
        };
    };
};
""
