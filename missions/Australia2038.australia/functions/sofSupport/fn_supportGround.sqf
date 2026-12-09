/*
    A38_fnc_supportGround — a ground element sent to a point and its life there (server, war thread only).

    ["SPAWN", key, pos, player, uid, near] -> BOOL
      SQUAD: 8 men of the donor's faction on a truck (pool 9) or cars (pool 4), the donor pays 8 F_STR.
      ARMOR: a vehicle of the donor's faction, pool 5 while the force is thin and pool 6 from heavy 40,
      the other pool when that one is empty, the donor pays 3 F_STR.
      Forces are taken only after everything has been created, so a failed spawn costs nothing.
      They start on a road on the side of the nearest NATO sector, more than 1500 m from any player.
      near (headquarters reacting to coordinates, uid "HQ", player objNull): a road 900-2000 m from the point and
      900 m from any player, the men on cars rather than a truck. These rows take no place of the players' limit.
    ["TICK"]
      Reports arrival, sends the element home after 1500 real seconds, removes it out of sight. A destroyed
      element stays until no human is near the target or what is left of it, and no longer counts as working.
      An element moves in one of two modes. MARCH: a column on the road, SAFE, YELLOW, normal speed, so the AI does
      not cut across country. FIGHT: free of the road, AWARE, RED, FULL. Contact (its lead is in COMBAT or knows of an
      enemy within 800 m) or the line (600 m from the target) turn a march into a fight. With no contact for 60 s,
      off the line and not arrived it marches again. The way home is a march too. Orders go out only on a change.
      A vehicle on the march that has not left a 25 m circle for 60 s and that nobody can see goes on from the road
      ahead: the AI can still leave a tank on a ditch. How close it comes to the target says nothing here, a road
      may lead away from it for kilometres. These vehicles carry A38_noRoad: A38_fnc_roadMarch keeps out.

    A38_SUPPORT_GROUND rows: [uid, key, group, vehicles, men, untilDiag, target, arrived, leaving, player, home, stuck, march]
    stuck: [position of the vehicle, real time it was there]
    march: [mode "MARCH" or "FIGHT", real time of the last contact]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_mode", ["_key", ""], ["_pos", []], ["_unit", objNull], ["_uid", ""], ["_near", false]];

private _human = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _say = {
    params ["_who", "_event", "_kind"];
    if (isNull _who) exitWith {};
    ["HQ", "Перт", [_event, _kind, floor random 6] call A38_fnc_supportLine, [_who]] call A38_fnc_radioSay;
};
// Called only on a change of mode: repeated every pass these orders would keep resetting the AI.
private _toMarch = {
    params ["_element", "_cars"];
    _element setFormation "COLUMN";
    _element setBehaviour "SAFE";
    _element setCombatMode "YELLOW";
    _element setSpeedMode "NORMAL";
    {
        _x forceFollowRoad true;
        if (count _cars > 1) then { _x setConvoySeparation 30; };
    } forEach (_cars select { alive _x });
};
private _toFight = {
    params ["_element", "_cars"];
    { _x forceFollowRoad false; } forEach (_cars select { alive _x });
    _element setBehaviour "AWARE";
    _element setCombatMode "RED";
    _element setSpeedMode "FULL";
};

if (_mode == "TICK") exitWith {
    private _real = diag_tickTime;
    A38_SUPPORT_GROUND = A38_SUPPORT_GROUND select {
        private _row = _x;
        _row params ["", "_kind", "_group", "_vehicles", "_men", "_until", "_target", "_arrived", "_leaving", "_who", "_home"];
        private _left = _men select { alive _x };
        private _keep = count _left > 0;
        private _gone = false;
        if (_keep) then {
            private _lead = _left select 0;
            if (!_arrived && {_lead distance2D _target < 200}) then {
                _arrived = true;
                _row set [7, true];
                [_who, "ARRIVED", _kind] call _say;
            };
            private _sentHome = _leaving;
            if (!_leaving && {_real >= _until}) then {
                _leaving = true;
                _row set [8, true];
                [_who, "DONE", _kind] call _say;
                { deleteWaypoint _x; } forEachReversed waypoints _group;
                (_group addWaypoint [_home, 0]) setWaypointType "MOVE";
            };
            (_row select 12) params ["_move", "_contactAt"];
            private _enemy = _lead findNearestEnemy _lead;
            private _contact = (behaviour _lead) == "COMBAT" || {!isNull _enemy && {(_lead distance _enemy) < 800}};
            if (_contact) then { _contactAt = _real; };
            private _onLine = !_leaving && {(_lead distance2D _target) < 600};
            if (_move == "MARCH") then {
                if (_contact || {_onLine}) then {
                    _move = "FIGHT";
                    [_group, _vehicles] call _toFight;
                    ["SUPPORT", ["%1 of %2: fight, %3, %4 m from the point", _kind, _row select 0, ["the line", "contact"] select _contact, round (_lead distance2D _target)]] call A38_fnc_log;
                };
            } else {
                if (!_onLine && {_real - _contactAt >= 60} && {_leaving || {!_arrived}}) then {
                    _move = "MARCH";
                    [_group, _vehicles] call _toMarch;
                    // The fight is not time lost on the road: the check for a stuck vehicle starts again.
                    _row set [11, [[], _real]];
                    ["SUPPORT", ["%1 of %2: march, %3 m from the point, leaving %4", _kind, _row select 0, round (_lead distance2D _target), _leaving]] call A38_fnc_log;
                };
            };
            _row set [12, [_move, _contactAt]];
            private _ride = objectParent _lead;
            if (_move == "MARCH" && {!_arrived} && {!_leaving} && {!isNull _ride}) then {
                (_row select 11) params ["_mark", "_since"];
                if (count _mark != 3 || {(_ride distance2D _mark) > 25}) then {
                    _row set [11, [getPosATL _ride, _real]];
                } else {
                    if (_real - _since >= 60 && {(_human findIf { _x distance2D _ride < 1050 }) < 0}) then {
                        private _ahead = _ride getPos [350, _ride getDir _target];
                        private _roads = (_ahead nearRoads 300) select { (_x distance2D _target) < (_ride distance2D _target) };
                        if (count _roads > 0) then { _ahead = getPosATL (_roads select 0); };
                        private _free = _ahead findEmptyPosition [0, 40, typeOf _ride];
                        if (count _free == 3 && {!surfaceIsWater _free}) then {
                            _ride setPosATL _free;
                            _ride setVectorUp surfaceNormal _free;
                            ["SUPPORT", ["%1 of %2 was stuck, set down at %3", _kind, _row select 0, _free]] call A38_fnc_log;
                        };
                        _row set [11, [getPosATL _ride, _real]];
                    };
                };
            };
            if (_sentHome && {(_human findIf { _x distance2D _lead < 1050 }) < 0}) then {
                _gone = true;
                _keep = false;
            };
        } else {
            _row set [8, true];
            private _remains = (_men + _vehicles) select { !isNull _x };
            _keep = (_human findIf {
                private _person = _x;
                (_person distance2D _target) < 1050 || {(_remains findIf { (_x distance2D _person) < 1050 }) >= 0}
            }) >= 0;
            _gone = !_keep;
        };
        if (_gone) then {
            { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach _men;
            { if (!isNull _x && {(crew _x findIf { isPlayer _x }) < 0}) then { deleteVehicle _x; }; } forEach _vehicles;
            if (!isNull _group && {count units _group == 0}) then { deleteGroup _group; };
        };
        _keep
    };
};

// The nearest donor among those that may pay. A formation in the bubble pays only when there is no other.
private _squad = _key == "SQUAD";
private _types = [["MECH", "ARM", "MOT"], ["INF", "MOT", "GAR"]] select _squad;
private _least = [6, 12] select _squad;
private _heavy = 0;
private _ranked = [];
{
    if ((_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W}) then {
        private _f = _x;
        if ((_f select F_TYPE) in ["MECH", "ARM"]) then { _heavy = _heavy + (_f select F_STR); };
        if ((_f select F_TYPE) == "MOT") then { _heavy = _heavy + (_f select F_STR) / 2; };
        if ((_f select F_TYPE) in _types && {(_f select F_STR) >= _least} && {(_f select F_CMD) != "UA_HOLD"} && {!_squad || {!(_f select F_PHYS)}}) then {
            private _sid = _f select F_SECTOR;
            private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
            if (_j >= 0 && {((A38_SECTORS select _j) select S_THREAT) < 60}) then {
                _ranked pushBack [((_f select F_POS) distance2D _pos) + ([0, 1e6] select (_f select F_PHYS)), _forEachIndex];
            };
        };
    };
} forEach A38_FORMATIONS;
_ranked sort true;

private _donor = [];
private _pool = [];
private _classes = [];
{
    if (count _donor > 0) exitWith {};
    private _f = A38_FORMATIONS select (_x select 1);
    private _faction = _f select F_FACTION;
    private _i = A38_POOLS findIf { (_x select 0) == _faction };
    if (_i >= 0) then {
        private _row = A38_POOLS select _i;
        private _list = if (_squad) then {
            if (_near) then {
                [_row select 9, _row select 4] select (count (_row select 4) > 0)
            } else {
                [_row select 4, _row select 9] select (count (_row select 9) > 0)
            }
        } else {
            private _order = [[5, 6], [6, 5]] select (_heavy >= 40);
            [_row select (_order select 1), _row select (_order select 0)] select (count (_row select (_order select 0)) > 0)
        };
        if (count _list > 0 && {!_squad || {count (_row select 3) > 0}}) then {
            _donor = _f;
            _pool = _row;
            _classes = _list;
        };
    };
} forEach _ranked;
if (count _donor == 0) exitWith { false };

// A road on the way from the nearest NATO sector, out of every player's sight
private _home = [];
private _best = 1e9;
{
    if ((_x select S_OWNER) == SIDE_W && {((_x select S_POS) distance2D _pos) < _best}) then {
        _best = (_x select S_POS) distance2D _pos;
        _home = _x select S_POS;
    };
} forEach A38_SECTORS;
if (count _home == 0) exitWith { false };
private _hidden = { (_human findIf { _x distance2D _this < ([1500, 900] select _near) }) < 0 };
private _road = [];
private _heading = _pos getDir _home;
private _spots = [2000, 2800, 3600, 1600] apply { _pos getPos [_x, _heading] };
if (_near) then {
    _spots = [];
    { private _way = _x; { _spots pushBack (_pos getPos [_x, _way]); } forEach [1200, 1600, 2000, 900]; } forEach [_heading, _heading + 70, _heading - 70];
};
private _reach = (_spots + [_home]) apply {
    (_x nearRoads 500) select { (getPosATL _x) call _hidden }
};
// Open road first: in the streets of a town an AI tank can turn back and forth for ever.
{
    private _open = _x select { count (nearestTerrainObjects [_x, ["HOUSE", "BUILDING"], 40, false, true]) == 0 };
    if (count _open > 0) exitWith { _road = getPosATL (selectRandom _open); };
} forEach _reach;
if (count _road == 0) then {
    { if (count _x > 0) exitWith { _road = getPosATL (selectRandom _x); }; } forEach _reach;
};
if (count _road == 0) exitWith { false };
_road set [2, 0];

private _vehicles = [];
private _park = {
    private _class = selectRandom _classes;
    private _spot = _road findEmptyPosition [2, 60, _class];
    if (count _spot == 0) exitWith { objNull };
    private _veh = createVehicle [_class, _spot, [], 0, "NONE"];
    if (!isNull _veh) then {
        _veh setDir (_veh getDir _pos);
        _veh setVariable ["A38_noRoad", true, true];
        _vehicles pushBack _veh;
    };
    _veh
};
private _group = createGroup [west, true];
if (isNull _group) exitWith { false };
private _men = [];
private _ready = false;

if (_squad) then {
    private _seats = 0;
    while {_seats < 8 && {count _vehicles < 3}} do {
        private _veh = call _park;
        if (isNull _veh) exitWith {};
        _seats = _seats + count (fullCrew [_veh, "", true]);
    };
    for "_i" from 1 to 8 do {
        private _man = _group createUnit [selectRandom (_pool select 3), _road, [], 8, "FORM"];
        if (!isNull _man) then {
            _man setSkill A38_SKILL;
            _men pushBack _man;
        };
    };
    _ready = count _men == 8 && {count _vehicles > 0};
    if (_ready) then {
        {
            private _man = _x;
            { if (_man moveInAny _x) exitWith {}; } forEach _vehicles;
        } forEach _men;
        private _drop = _pos getPos [250, _heading];
        (_group addWaypoint [_drop, 20]) setWaypointType "GETOUT";
    };
} else {
    private _veh = call _park;
    if (!isNull _veh) then {
        createVehicleCrew _veh;
        private _crewGroup = group effectiveCommander _veh;
        (crew _veh) joinSilent _group;
        if (!isNull _crewGroup && {_crewGroup != _group}) then { deleteGroup _crewGroup; };
        _men = crew _veh;
        { _x setSkill A38_SKILL; } forEach _men;
        _ready = count _men > 0 && {!isNull driver _veh};
    };
};

if (!_ready) exitWith {
    { deleteVehicle _x; } forEach _men;
    { deleteVehicle _x; } forEach _vehicles;
    deleteGroup _group;
    false
};

[_group, _vehicles] call _toMarch;
(_group addWaypoint [_pos, 30]) setWaypointType "SAD";
_donor set [F_STR, (_donor select F_STR) - ([3, 8] select _squad)];
A38_SUPPORT_GROUND pushBack [_uid, _key, _group, _vehicles, +_men, diag_tickTime + 1500, +_pos, false, false, _unit, _road, [[], diag_tickTime], ["MARCH", 0]];
["SUPPORT", ["%1 for %2 from %3, %4 vehicles at %5", _key, _uid, _donor select F_ID, count _vehicles, _road]] call A38_fnc_log;
true
