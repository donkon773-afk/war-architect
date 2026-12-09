/*
    A38_fnc_sofOpsEvac — one pass of an SOF_EVAC scene.

    params: ["people", n, "names", [...], "dest", "BASE"|"NEAR", "hot", bool, "truck", pool id]
    Phase 0: the people wait in a building at the operation point. The task action on any of them
    (A38_fnc_sofInteract) writes phase 1, the destination and the leader into OP_DATA.
    Phase 1: they are prepared here while still local to the server, then join the leader's group. That
    moves them to his machine, so nothing local is called on them afterwards: boarding goes through
    A38_fnc_sofRadioExecute there, and the task menu or a save restores them to any accepted player.
    OP_DATA[8] counts the dead; the first name dying fails the operation.
    OP_DATA[10] = [last position, indexes of the dead names]: a load brings the living back where they were
    and the leader goes back for them. OP_DATA[2] is the building until they are taken, the destination after.

    "hot": groups of the ORA, shelling and a flight of the OSPD around the building. The first shots near
    the group, the first hits or losses raise A38_ACT_ENGAGED_REQ, the war tick turns it into S2_ENGAGED.

    Params: 0 operation, 1 scene, 2 HASHMAP settings, 3 ARRAY [[uid, unit], ...] accepted humans in game,
            4 NUMBER real seconds since the last pass, 5 OBJECT accepted human nearest to the scene, 6 NUMBER his distance
    Returns: "", "DONE" or "FAILED"
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_op", "_scene", "_cfg", "_players", "_dt", "_nearest", "_range"];
private _data = _op select OP_DATA;
private _id = _op select OP_ID;
private _origin = _op select OP_POS;
private _hot = _cfg getOrDefault ["hot", false];
private _total = (_cfg getOrDefault ["people", 1]) max 1;
private _base = getMarkerPos "A38_base";
private _people = _scene get "people";
private _phase = _data select 1;
private _ownerAt = _players findIf { (_x select 0) == (_data select 3) };
private _actor = if (_ownerAt >= 0) then { (_players select _ownerAt) select 1 } else { objNull };
(_data param [10, []]) params [["_lastPos", []], ["_lost", []]];

// A save brought back phase 1 without its leader: whoever comes to the point starts over.
if (count _people == 0 && {_phase == 1} && {isNull _actor} && {_range <= 1200}) then {
    _phase = 0;
    _data set [1, 0];
    _data set [2, []];
    _data set [3, ""];
    _lastPos = [];
};

if (count _people == 0) exitWith {
    private _restored = _phase == 1 && {!isNull _actor};
    private _spot = +_origin;
    if (_restored && {count _lastPos == 3}) then { _spot = +_lastPos; };
    _scene set ["sticky", _restored];
    // The people wait where they were. The leader far from them is led back, they do not come to him.
    private _far = _restored && {(_actor distance2D _spot) > 1200};
    if (_far && {!(_scene getOrDefault ["guided", false])}) then {
        _scene set ["guided", true];
        [_id, _op select OP_TITLE, _op select OP_DESC, _spot, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _actor];
    };
    if (!_far && {_restored || {_phase == 0 && {!isNull _nearest} && {_range <= 1200}}} && {A38_SOFOPS_PASS < 1}) then {
        A38_SOFOPS_PASS = A38_SOFOPS_PASS + 1;
        private _grp = createGroup [civilian, true];
        if (!isNull _grp) then {
            private _cells = [];
            private _left = (_total - (_data select 8)) max 1;
            // The dead stay dead: only the places of the living come back, by the order of the names.
            private _slots = [];
            for "_i" from 0 to (_total - 1) do { if !(_i in _lost) then { _slots pushBack _i; }; };
            _slots resize ((count _slots) min _left);
            private _placed = [];
            if (!_restored) then {
                // Ground floor only: "House" also means a water tower, and from its top the only way down is a ladder.
                private _houses = nearestObjects [_origin, ["House"], 200];
                private _floor = { (_this buildingPos -1) select { (_x select 2) < 1.5 } };
                private _pick = _houses findIf { alive _x && {count (_x call _floor) >= _left} };
                if (_pick < 0) then {
                    private _most = 0;
                    {
                        private _room = count (_x call _floor);
                        if (alive _x && {_room > _most}) then { _most = _room; _pick = _forEachIndex; };
                    } forEach _houses;
                };
                if (_pick >= 0) then {
                    _cells = (_houses select _pick) call _floor;
                    _spot = getPosATL (_houses select _pick);
                };
            };
            private _names = _cfg getOrDefault ["names", []];
            private _classes = ["C_man_polo_1_F", "C_man_polo_2_F", "C_man_polo_4_F", "C_man_1"] select { isClass (configFile >> "CfgVehicles" >> _x) };
            {
                private _slot = _x;
                private _man = _grp createUnit [selectRandom _classes, _spot, [], [0, 6] select _restored, "NONE"];
                if (!isNull _man) then {
                    if (count _cells > 0) then { _man setPosATL (_cells select (_forEachIndex mod count _cells)); };
                    if (_slot < count _names) then {
                        private _full = _names select _slot;
                        private _parts = _full splitString " ";
                        _man setName [_full, _parts param [0, ""], _parts param [1, ""]];
                        _man setVariable ["A38_sofEvacName", _full, true];
                        // setName is local: in his group the player's machine takes the name from here (A38_fnc_sofActClient).
                        _man setVariable ["A38_sofName", _full, true];
                    };
                    _man allowFleeing 0;
                    if (!_restored) then {
                        _man disableAI "MOVE";
                        _man disableAI "PATH";
                        _man setUnitPos "MIDDLE";
                    };
                    _man setVariable ["A38_sofEvac", true, true];
                    _man setVariable ["A38_sofOp", _id, true];
                    _people pushBack _man;
                    _placed pushBack _slot;
                };
            } forEach _slots;
            _grp setBehaviour "CARELESS";
            _grp setCombatMode "BLUE";
            if (count _people > 0) then {
                _scene set ["pos", _spot];
                _scene set ["spot", _spot];
                _scene set ["slots", _placed];
                A38_SOF_OBJECTS set [_id, [_people select 0, grpNull, diag_tickTime]];
                _scene set ["waveAt", 0];
                _scene set ["shellAt", diag_tickTime + 20];
                _scene set ["salvo", 3 + floor random 3];
                _scene set ["flightAt", diag_tickTime + 15];
                _scene set ["plan", selectRandom [[8, 8], [6, 5, 5], [6, 6, 4]]];
                if (_restored) then {
                    if (_scene getOrDefault ["guided", false]) then {
                        [_id, _op select OP_TITLE, _op select OP_DESC, _data select 2, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _actor];
                    };
                } else {
                    _data set [2, +_spot];
                    { [_id, _op select OP_TITLE, _op select OP_DESC, _spot, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _x select 1]; } forEach _players;
                };

                // The truck stands on the way to the base, empty, for whoever gets there first. Trucks are not
                // saved: after a load one waits next to the people, so the promise of the task still holds.
                private _faction = _cfg getOrDefault ["truck", ""];
                private _pool = A38_POOLS findIf { (_x select 0) == _faction };
                if (_pool >= 0) then {
                    private _row = A38_POOLS select _pool;
                    private _types = if (count (_row select 9) > 0) then { _row select 9 } else { (_row select 4) select { getNumber (configFile >> "CfgVehicles" >> _x >> "transportSoldier") >= _left } };
                    if (count _types == 0) then { _types = ["B_Truck_01_transport_F"]; };
                    private _class = selectRandom _types;
                    private _at = _spot getPos [[400, 60] select _restored, _spot getDir _base];
                    private _roads = _at nearRoads 120;
                    if (count _roads > 0) then { _at = getPosATL (_roads select 0); };
                    private _free = _at findEmptyPosition [0, 60, _class];
                    if (count _free == 3) then { _at = _free; };
                    if (!surfaceIsWater _at) then {
                        private _truck = createVehicle [_class, _at, [], 0, "NONE"];
                        if (!isNull _truck) then {
                            _truck setDir (_truck getDir _base);
                            _truck setVariable ["A38_noRoad", true, true];
                            (_scene get "vehicles") pushBack _truck;
                        };
                    };
                };
            };
        };
    };
    ""
};

private _alive = _people select { alive _x };
_data set [8, _total - count _alive];
private _first = _people select 0;
if !(alive _first) exitWith { "FAILED" };
private _firstAt = getPosATL _first;
_scene set ["pos", _firstAt];
_scene set ["sticky", _phase == 1 && {!isNull _actor}];
private _dead = +_lost;
private _places = _scene getOrDefault ["slots", []];
{ if (!alive _x) then { _dead pushBackUnique (_places param [_forEachIndex, -1]); }; } forEach _people;
_data set [10, [[_firstAt select 0, _firstAt select 1, 0], _dead]];

if (_phase == 1 && {!isNull _actor}) then {
    private _target = group _actor;
    {
        if (group _x != _target) then {
            // Only the machine of the unit can do this. The server owns them until the first join;
            // a change of leader finds them already free.
            if (local _x) then {
                _x enableAI "MOVE";
                _x enableAI "PATH";
                _x setUnitPos "AUTO";
                _x setBehaviour "AWARE";
            };
            [_x] joinSilent _target;
        };
    } forEach _alive;

    // People get into the leader's vehicle by themselves and leave a vehicle no player is in.
    if (leader _target == _actor && {diag_tickTime >= (_scene getOrDefault ["boardAt", 0])}) then {
        private _ride = vehicle _actor;
        private _mine = _alive select { group _x == _target };
        if (_ride != _actor) then {
            private _walking = _mine select { isNull objectParent _x && {_x distance2D _ride < 40} };
            if (count _walking > 0 && {(_ride emptyPositions "Cargo") > 0}) then {
                _scene set ["boardAt", diag_tickTime + 12];
                [_actor, "BOARD", [], _ride, _walking] remoteExecCall ["A38_fnc_sofRadioExecute", (owner (_walking select 0)) max 2];
            };
        } else {
            private _sitting = _mine select { !isNull objectParent _x && {((crew objectParent _x) findIf { isPlayer _x }) < 0} };
            if (count _sitting > 0) then {
                _scene set ["boardAt", diag_tickTime + 12];
                [_actor, "EXIT", [], objNull, _sitting] remoteExecCall ["A38_fnc_sofRadioExecute", (owner (_sitting select 0)) max 2];
            };
        };
    };
};

private _dest = _data select 2;
private _arrived = false;
if (_phase == 1 && {count _dest == 3}) then {
    _arrived = (_alive findIf { (_x distance2D _dest) >= ([40, 60] select (!isNull objectParent _x)) }) < 0;
};
if (_arrived) exitWith { "DONE" };

// A load in the middle of the fight does not end the fight. Far down the road there is none to go on with.
if (_hot && {((_scene get "spot") distance2D _origin) < 1500}) then {
    private _spot = _scene get "spot";
    private _close = (_players select { ((_x select 1) distance2D _spot) < 1500 }) apply { _x select 1 };
    if (count _close > 0) then {
        // Waves: 2-3 groups, 16 men in all, always out of sight of the player nearest to the building.
        private _anchor = _close select 0;
        { if ((_x distance2D _spot) < (_anchor distance2D _spot)) then { _anchor = _x; }; } forEach _close;
        private _plan = _scene get "plan";
        private _sent = _scene getOrDefault ["sent", 0];
        if (_sent < count _plan && {diag_tickTime >= (_scene get "waveAt")}) then {
            private _at = ["PLACE", getPosATL _anchor, 900, 1200, _base getDir _spot] call A38_fnc_sofOpsSpawn;
            if (count _at == 3) then {
                private _grp = ["GROUP", _scene, SIDE_G, "", _plan select _sent, _at, "COMBAT"] call A38_fnc_sofOpsSpawn;
                if (!isNull _grp) then {
                    (_grp addWaypoint [_spot, 60]) setWaypointType "SAD";
                    _grp setSpeedMode "FULL";
                    _scene set ["sent", _sent + 1];
                    _scene set ["waveAt", diag_tickTime + 40 + random 30];
                    {
                        _x addEventHandler ["Fired", {
                            params ["_unit"];
                            if ((allPlayers findIf { alive _x && {side group _x == west} && {_x distance2D _unit < 500} }) >= 0) then {
                                A38_ACT_ENGAGED_REQ = true;
                                _unit removeEventHandler ["Fired", _thisEventHandler];
                            };
                        }];
                        _x addEventHandler ["Hit", {
                            params ["", "_source", "", "_instigator"];
                            private _who = if (isNull _instigator) then { _source } else { _instigator };
                            if (!isNull _who && {side group _who == west}) then { A38_ACT_ENGAGED_REQ = true; };
                        }];
                        _x addEventHandler ["Killed", {
                            params ["", "_killer", "_instigator"];
                            private _who = if (isNull _instigator) then { _killer } else { _instigator };
                            if (!isNull _who && {side group _who == west}) then { A38_ACT_ENGAGED_REQ = true; };
                        }];
                    } forEach units _grp;
                };
            };
        };

        // Salvos fall one shell per pass, so no thread is needed and the rule below holds for each shell.
        if (diag_tickTime >= (_scene get "shellAt") && {isClass (configFile >> "CfgAmmo" >> "Sh_155mm_AMOS")}) then {
            private _clear = _people + (_scene get "vehicles") + allPlayers;
            { _clear append (units group _x); } forEach _close;
            private _hit = _spot getPos [60 + random 340, random 360];
            if (!surfaceIsWater _hit && {(_clear findIf { alive _x && {_x distance2D _hit < 70} }) < 0}) then {
                private _shell = createVehicle ["Sh_155mm_AMOS", [_hit select 0, _hit select 1, 250], [], 0, "CAN_COLLIDE"];
                _shell setVectorUp [0, 0, -1];
                _shell setVelocity [0, 0, -150];
            };
            private _salvo = (_scene get "salvo") - 1;
            _scene set ["salvo", [_salvo, 3 + floor random 3] select (_salvo <= 0)];
            _scene set ["shellAt", diag_tickTime + ([1, 35 + random 30] select (_salvo <= 0))];
        };

        if (diag_tickTime >= (_scene get "flightAt")) then {
            private _flight = ["FLIGHT", SIDE_E, _spot, random 360] call A38_fnc_sofWorldSpawn;
            _scene set ["flightAt", diag_tickTime + ([45, 240 + random 60] select (!isNull (_flight select 0)))];
        };

        // Hits and losses of the player's side are read here: those units are not local to the server.
        if !(missionNamespace getVariable ["A38_ACT_ENGAGED_REQ", false]) then {
            private _watch = _scene getOrDefault ["watch", []];
            private _team = +_alive;
            { _team append (units group _x); } forEach _close;
            {
                private _man = _x;
                if (alive _man && {(_watch findIf { (_x select 0) == _man }) < 0}) then { _watch pushBack [_man, damage _man]; };
            } forEach _team;
            _scene set ["watch", _watch];
            if ((_watch findIf {
                private _man = _x select 0;
                !isNull _man && {!alive _man || {damage _man > (_x select 1) + 0.05}}
            }) >= 0) then { A38_ACT_ENGAGED_REQ = true; };
        };
    };
};
""
