/* Server. Materialize only nearby, accepted tasks. Persist progress in OP_DATA, never engine objects. */
#include "..\..\a38_macros.hpp"
params [["_players", []]];
if (!isServer || {isRemoteExecuted}) exitWith {};
if (count _this == 0) then {
    _players = allPlayers select { alive _x && {isPlayer _x} && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west} };
};
private _humans = _players apply {
    private _uid = getPlayerUID _x;
    if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
    [_uid, _x]
};
private _live = [];
private _now = diag_tickTime;
private _created = 0;
private _dropScene = {
    params ["_id", "_scene"];
    _scene params ["_obj", "_group"];
    if (!isNull _obj) then { deleteVehicle _obj; };
    if (!isNull _group && {count units _group == 0}) then { deleteGroup _group; };
    A38_SOF_OBJECTS deleteAt _id;
};
{
    private _op = _x;
    private _id = _op select OP_ID;
    private _kind = _op select OP_KIND;
    if ((_kind select [0, 4]) == "SOF_" && {(_op select OP_CAT) in ["MAIN", "SOF"]} && {(_op select OP_STATE) == "ACTIVE"}) then {
        private _data = _op select OP_DATA;
        private _accepted = (_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" } apply { _x select 0 };
        if (!(_data select 0) && {!(_data select 4)}) then {
            if (_kind == "SOF_INTERCEPT") then {
                private _sid = _op select OP_SECTOR;
                private _captures = missionNamespace getVariable ["A38_RADIO_CAPTURES", []];
                private _index = _captures findIf {
                    (_x select 0) in _accepted && {(_x select 1) == _sid} && {_now - (_x select 2) <= 90}
                };
                if (_index >= 0) then {
                    private _captured = _captures select _index;
                    _captures deleteAt _index;
                    _data set [0, true];
                    _data set [3, _captured select 0];
                    _data set [6, _now];
                };
            } else {
                _live pushBack _id;
                // These kinds own their objects in A38_fnc_sofOpsScene, nothing below is for them.
                if !(_kind in ["SOF_EVAC", "SOF_HOLD", "SOF_HUNT", "SOF_CORRIDOR"]) then {
                    private _phase = _data select 1;
                    private _owner = _data select 3;
                    private _participants = _humans select { (_x select 0) in _accepted };
                    private _actorIdx = _participants findIf { (_x select 0) == _owner };
                    private _actor = if (_actorIdx >= 0) then { (_participants select _actorIdx) select 1 } else { objNull };
                    private _dest = _data select 2;
                    private _origin = _op select OP_POS;
                    private _scene = A38_SOF_OBJECTS getOrDefault [_id, []];
                    if (_phase > 0 && {isNull _actor} && {(_participants findIf { ((_x select 1) distance2D _origin) < 700 }) >= 0}) then {
                        _phase = 0;
                        _data set [1, 0];
                        _data set [2, []];
                        _data set [3, ""];
                        if (count _scene > 0) then { [_id, _scene] call _dropScene; _scene = []; };
                    };
                    private _spot = if (_kind == "SOF_AID" && {_phase == 1}) then { _dest } else { _origin };
                    private _near = (_participants findIf { ((_x select 1) distance2D _spot) < 700 }) >= 0;
                    if (count _scene > 0) then {
                        _scene params ["_obj", "_grp", "_seenAt"];
                        if (_kind == "SOF_ESCORT" && {isNull _obj || {!alive _obj}}) then {
                            _data set [4, true];
                            [_id, _scene] call _dropScene;
                        } else {
                            if (_near) then { _scene set [2, _now]; };
                            // An escort follows the participant, not the abandoned starting point.
                            private _escorting = _kind == "SOF_ESCORT" && {_phase == 1} && {!isNull _actor} && {_obj distance2D _actor < 450};
                            if (!_near && {!_escorting} && {_now - _seenAt > 90}) then { [_id, _scene] call _dropScene; };
                            if (_kind == "SOF_ESCORT" && {_phase == 1} && {!isNull _actor} && {alive _obj}) then {
                                private _actorPos = getPosATL _actor;
                                if ((_obj distance2D _dest) < 35 && {(_actor distance2D _dest) < 45}) then {
                                    _data set [0, true];
                                    _data set [6, _now];
                                } else {
                                    if ((_obj distance2D _actor) > 9 && {(_obj distance2D _actor) < 400}) then {
                                        _obj doMove _actorPos;
                                    };
                                };
                            };
                            if (isNull _obj && {_kind != "SOF_ESCORT"}) then { [_id, _scene] call _dropScene; };
                        };
                    } else {
                        if (_near && {_created < 1}) then {
                            _created = _created + 1;
                            private _class = switch (_kind) do {
                                case "SOF_DEMOLISH": {"Land_PortableGenerator_01_F"};
                                case "SOF_AID": {"Box_NATO_Equip_F"};
                                case "SOF_ESCORT": {"C_man_1"};
                                default {"Land_Laptop_unfolded_F"};
                            };
                            if !(isClass (configFile >> "CfgVehicles" >> _class)) then { _class = "Land_Laptop_unfolded_F"; };
                            private _pos = _spot findEmptyPosition [0, 105, _class];
                            if (count _pos != 3) then { _pos = +_spot; };
                            private _grp = grpNull;
                            private _obj = objNull;
                            if (_kind == "SOF_ESCORT") then {
                                _grp = createGroup [civilian, true];
                                if (!isNull _grp) then {
                                    _obj = _grp createUnit [_class, _pos, [], 0, "NONE"];
                                    if (!isNull _obj) then {
                                        _obj setBehaviour "CARELESS";
                                        if ((_data param [5,""]) == "WITNESS") then { _obj setName ["Мэтт Коул", "Мэтт", "Коул"]; };
                                        if ((_data param [5,""]) == "AFTERMATH") then { _obj setName ["Ноа Рид", "Ноа", "Рид"]; };
                                    };
                                };
                            } else {
                                _obj = createVehicle [_class, _pos, [], 0, "CAN_COLLIDE"];
                                if (!isNull _obj) then { _obj allowDamage false; };
                            };
                            if (!isNull _obj) then {
                                _obj setVariable ["A38_sofOp", _id, true];
                                A38_SOF_OBJECTS set [_id, [_obj, _grp, _now]];
                            } else {
                                if (!isNull _grp) then { deleteGroup _grp; };
                            };
                        };
                    };
                };
            };
        };
    };
} forEach A38_OPS;
// Before the loop below: a finished scene takes its own objects out of A38_SOF_OBJECTS.
[_humans, _live] call A38_fnc_sofOpsScene;
{
    if !(_x in _live) then { [_x, A38_SOF_OBJECTS get _x] call _dropScene; };
} forEach (keys A38_SOF_OBJECTS);

// Two co-op players can finish both second-chapter offers between world ticks.
// Only the first completed action is allowed to change the story and pay out.
private _choices = A38_OPS select {
    (_x select OP_CAT) == "MAIN" && {(_x select OP_STATE) == "ACTIVE"}
    && {((_x select OP_DATA) param [5,""]) in ["WITNESS","RELAY"]} && {(_x select OP_DATA) select 0}
};
if (count _choices > 1) then {
    private _best = 0;
    {
        if (((_x select OP_DATA) param [6, _now]) < (((_choices select _best) select OP_DATA) param [6, _now])) then { _best = _forEachIndex; };
    } forEach _choices;
    { if (_forEachIndex != _best) then { (_x select OP_DATA) set [0, false]; }; } forEach _choices;
};
