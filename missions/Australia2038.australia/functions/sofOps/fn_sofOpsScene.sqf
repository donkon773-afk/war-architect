/*
    A38_fnc_sofOpsScene — one pass of the scripted scenes: SOF_EVAC, SOF_HOLD, SOF_HUNT, SOF_CORRIDOR
    and the guards of SOF_DEMOLISH. Called once per A38_fnc_sofSceneTick, before its orphan loop.

    Progress lives in OP_DATA, the engine objects in A38_SOFOPS_SCENES, which is never saved. A handler
    runs one pass of its kind and returns "", "DONE" or "FAILED"; this function writes the result and
    OP_DATA[9] (accepted humans within 500 m of the scene) and takes the scene down.

    A scene is rebuilt from OP_DATA when a human comes back. One that nobody accepted was within 1600 m of
    for 180 s closes, unless its handler made it sticky: a convoy on the road, saboteurs on their way and
    people in a player's group go on without anyone watching.

    A closing scene moves to a key of its own, because the same operation id can be offered again while
    its men are still in sight. Men are removed only out of sight of every human.

    Scene record (HASHMAP): id, kind, pos (centre of the scene now), men (fighters, counted by the limits),
    groups, people, crew, vehicles, props, seenAt, tickAt, closing, sticky. Handlers add their own keys.

    Params: 0 ARRAY [[uid, unit], ...] West humans in game, 1 ARRAY ids of the operations still running
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params [["_humans", []], ["_live", []]];
if (isNil "A38_SOFOPS_SCENES") then { A38_SOFOPS_SCENES = createHashMap; };
A38_SOFOPS_PASS = 0;
private _now = diag_tickTime;
private _running = [];

{
    private _op = _x;
    private _id = _op select OP_ID;
    private _kind = _op select OP_KIND;
    if (_id in _live) then {
        private _data = _op select OP_DATA;
        private _list = _data param [7, []];
        private _cfg = createHashMap;
        for "_i" from 0 to (count _list - 2) step 2 do { _cfg set [_list select _i, _list select (_i + 1)]; };
        if (_kind in ["SOF_EVAC", "SOF_HOLD", "SOF_HUNT", "SOF_CORRIDOR"] || {_kind == "SOF_DEMOLISH" && {(_cfg getOrDefault ["guards", 0]) > 0}}) then {
            if (count _data < 10) then { _data append ([0, [], 0, []] select [(count _data - 6) max 0, 4]); };
            private _accepted = ((_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 };
            private _players = _humans select { (_x select 0) in _accepted };
            if (!(_id in A38_SOFOPS_SCENES) && {count _players > 0}) then {
                A38_SOFOPS_SCENES set [_id, createHashMapFromArray [
                    ["id", _id], ["kind", _kind], ["pos", +(_op select OP_POS)],
                    ["men", []], ["groups", []], ["people", []], ["crew", []], ["vehicles", []], ["props", []],
                    ["seenAt", _now], ["tickAt", _now], ["closing", false], ["sticky", false]
                ]];
            };
            if (_id in A38_SOFOPS_SCENES) then {
                private _scene = A38_SOFOPS_SCENES get _id;
                private _spot = _scene get "pos";
                private _nearest = objNull;
                private _range = 1e9;
                {
                    private _d = (_x select 1) distance2D _spot;
                    if (_d < _range) then { _range = _d; _nearest = _x select 1; };
                } forEach _players;
                private _dt = ((_now - (_scene get "tickAt")) max 0) min 30;
                _scene set ["tickAt", _now];
                private _args = [_op, _scene, _cfg, _players, _dt, _nearest, _range];
                private _result = switch (_kind) do {
                    case "SOF_EVAC": { _args call A38_fnc_sofOpsEvac };
                    case "SOF_HOLD": { _args call A38_fnc_sofOpsHold };
                    case "SOF_HUNT": { _args call A38_fnc_sofOpsHunt };
                    case "SOF_CORRIDOR": { _args call A38_fnc_sofOpsCorridor };
                    default { _args call A38_fnc_sofOpsGuards };
                };
                _spot = _scene get "pos";
                if ((_players findIf { ((_x select 1) distance2D _spot) < 1600 }) >= 0) then {
                    _scene set ["seenAt", _now];
                    private _entry = A38_SOF_OBJECTS getOrDefault [_id, []];
                    if (_kind != "SOF_DEMOLISH" && {count _entry > 0}) then { _entry set [2, _now]; };
                };
                if (_result in ["DONE", "FAILED"]) then {
                    _data set [9, (_players select { ((_x select 1) distance2D _spot) < 500 }) apply { _x select 0 }];
                    _data set [6, _now];
                    _data set [[0, 4] select (_result == "FAILED"), true];
                } else {
                    if ((_scene get "sticky") || {_now - (_scene get "seenAt") <= 180}) then { _running pushBack _id; };
                };
            };
        };
    };
} forEach A38_OPS;

// Finished, abandoned, expired or replaced operations.
{
    private _key = _x;
    private _scene = A38_SOFOPS_SCENES get _key;
    if (!(_scene get "closing") && {!(_key in _running)}) then {
        _scene set ["closing", true];
        A38_SOFOPS_SCENES deleteAt _key;
        A38_SOFOPS_SCENES set [format ["%1#%2", _key, _now], _scene];
        // The generator of SOF_DEMOLISH belongs to the common branch of A38_fnc_sofSceneTick.
        if ((_scene get "kind") != "SOF_DEMOLISH") then { A38_SOF_OBJECTS deleteAt _key; };
    };
} forEach (keys A38_SOFOPS_SCENES);

private _everyone = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _unseen = {
    params ["_thing"];
    private _point = (getPosASL _thing) vectorAdd [0, 0, 1.5];
    (_everyone findIf {
        private _d = _x distance2D _thing;
        _d < 120 || {_d < 700 && {!terrainIntersectASL [eyePos _x, _point]} && {!lineIntersects [eyePos _x, _point, vehicle _x, vehicle _thing]}}
    }) < 0
};
{
    private _key = _x;
    private _scene = A38_SOFOPS_SCENES get _key;
    if (_scene get "closing") then {
        // People go back to being civilians. A unit in a player's group is local to that player: it joins
        // the server's group first, and moveOut follows on the pass when the unit is local here.
        private _civ = _scene getOrDefault ["civ", grpNull];
        {
            if (alive _x) then {
                if (group _x != _civ) then {
                    if (isNull _civ) then {
                        _civ = createGroup [civilian, true];
                        _scene set ["civ", _civ];
                    };
                    if (!isNull _civ) then {
                        if (local _x) then { moveOut _x; };
                        [_x] joinSilent _civ;
                        _x setVariable ["A38_sofOp", nil, true];
                    };
                } else {
                    if (local _x && {!isNull objectParent _x}) then { moveOut _x; };
                };
            };
        } forEach (_scene get "people");
        if (!isNull _civ && {count units _civ > 0} && {count waypoints _civ < 2}) then {
            (_civ addWaypoint [(getPosATL leader _civ) getPos [120, random 360], 20]) setWaypointType "MOVE";
            _civ setBehaviour "CARELESS";
            _civ setSpeedMode "LIMITED";
        };

        private _left = 0;
        {
            private _man = _x;
            if (!isNull _man) then {
                if (!isPlayer _man && {[_man] call _unseen}) then { deleteVehicle _man; } else { _left = _left + 1; };
            };
        } forEach ((_scene get "men") + (_scene get "people") + (_scene get "crew"));
        {
            private _thing = _x;
            if (!isNull _thing) then {
                // A truck of the scene may carry the player's soldiers home: they are not the scene's to remove.
                if (((crew _thing) findIf { isPlayer _x || {isPlayer leader group _x} }) < 0 && {[_thing] call _unseen}) then {
                    { deleteVehicle _x; } forEach ((crew _thing) arrayIntersect (_scene get "crew"));
                    deleteVehicle _thing;
                } else {
                    _left = _left + 1;
                };
            };
        } forEach ((_scene get "vehicles") + (_scene get "props"));
        {
            if (!isNull _x && {count units _x == 0}) then { deleteGroup _x; };
        } forEach (_scene get "groups");
        if (_left == 0) then { A38_SOFOPS_SCENES deleteAt _key; };
    };
} forEach (keys A38_SOFOPS_SCENES);
