/*
    A38_fnc_sofAirTick — air tasks of a player in an aircraft (server, from the war loop, every 5 s).

    Anyone at the controls of an armed plane for 15 s gets the next task of A38_fnc_sofAirPlan: nobody opens a
    tablet in a cockpit, so the operation is accepted for him and he hears it on the radio. A group still
    neutral (GUR before Willare) gets none. At most two tasks in the air at a time.

    AIR_RADAR      a radar in an enemy district, always air defence next to it, sometimes a fighter on patrol.
    AIR_INTERCEPT  two strike aircraft fly to a NATO district and fail the task over it, sometimes with cover.
    AIR_BOMBER     a Tu-95 flies to 8 km from a NATO district, with enemy fighters, and two NATO fighters join the player.
    Sometimes air defence stands under the route of the last two. A pilot hears it when he comes within 7 km.

    A task is an operation "A38-AIR-<n>" of category AIR: OP_DATA[0] done, OP_DATA[4] failed,
    A38_fnc_operationsUpdate ends it. The objects live in A38_SOFAIR, which is never saved, so a task
    found after a load is taken back. What a finished task left stays until no human is within 2500 m.
    A38_EXT["SOF_AIR"] = [next task number].
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
if (isNil "A38_SOFAIR") then {
    A38_SOFAIR = createHashMap;
    A38_SOFAIR_LEFT = [];
    A38_SOFAIR_NEXT = createHashMap;
    A38_SOFAIR_SEAT = createHashMap;
    A38_SOFAIR_AT = 0;
};
private _real = diag_tickTime;
if (_real < A38_SOFAIR_AT) exitWith {};
A38_SOFAIR_AT = _real + 5;

private _say = {
    params ["_who", "_text"];
    if (!isNull _who) then { ["HQ", "Перт", _text, [_who]] call A38_fnc_radioSay; };
};
private _human = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _inMap = {
    params ["_p"];
    (_p select 0) > 500 && {(_p select 1) > 500} && {(_p select 0) < worldSize - 500} && {(_p select 1) < worldSize - 500}
};

// After a load the op is there and its objects are not.
{
    if ((_x select OP_KIND) in ["AIR_RADAR", "AIR_INTERCEPT", "AIR_BOMBER"] && {(_x select OP_STATE) == "ACTIVE"} && {!((_x select OP_ID) in A38_SOFAIR)}) then {
        _x set [OP_STATE, "EXPIRED"];
        _x set [OP_RESULT, "Штаб снял задачу."];
        _x set [OP_DEADLINE, A38_NOW];
        [_x select OP_ID, ((_x select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 }] call A38_ACT_CANCEL;
    };
} forEach A38_OPS;

// Tasks in the air
{
    private _id = _x;
    private _scene = A38_SOFAIR get _id;
    private _i = A38_OPS findIf { (_x select OP_ID) == _id };
    private _unit = _scene get "unit";
    if (_i < 0 || {((A38_OPS select _i) select OP_STATE) != "ACTIVE"}) then {
        deleteMarker (_scene get "marker");
        A38_SOFAIR_LEFT append ((_scene get "objects") + (_scene get "groups"));
        A38_SOFAIR_NEXT set [_scene get "uid", _real + 90];
        // NATO fighters and the survivors leave the map's way: nobody needs them to hang over the point.
        { if (!isNull _x) then { _x move ((getPosATL leader _x) getPos [9000, random 360]); }; } forEach (_scene get "groups");
        A38_SOFAIR deleteAt _id;
    } else {
        private _op = A38_OPS select _i;
        private _data = _op select OP_DATA;
        private _kind = _op select OP_KIND;
        private _goal = _op select OP_POS;
        private _left = (_scene get "targets") select { !([_x] call A38_fnc_sofAirDown) };
        // Air defence is not the target, but the pilot has to hear that the hit counted.
        private _silenced = { [_x] call A38_fnc_sofAirDown } count (_scene get "defence");
        if (_silenced > (_scene getOrDefault ["silenced", 0])) then {
            _scene set ["silenced", _silenced];
            if (count _left > 0) then { [_unit, ["ПВО подавлена. Цель ещё работает.", "ПВО подавлена. Цель в задаче ещё цела."] select (_kind == "AIR_RADAR")] call _say; };
        };
        if (count _left == 0) then {
            if (!(_data select 0)) then {
                _data set [0, true];
                _data set [3, _scene get "uid"];
                [_unit, switch (_kind) do {
                    case "AIR_RADAR": { "Станция молчит. Отличная работа." };
                    case "AIR_BOMBER": { "Ту‑95 упал. Город вы сегодня спасли. Возвращайтесь." };
                    default { "Штурмовики сбиты, на цель никто не вышел." };
                }] call _say;
            };
        } else {
            private _lead = _left select 0;
            (_scene get "marker") setMarkerPos getPosATL _lead;
            west reportRemoteTarget [_lead, 30];
            _lead confirmSensorTarget [west, true];
            if (!isNull _unit) then { [_left] remoteExec ["A38_fnc_sofAirReveal", _unit]; };
            // Fighters are sent after the target again and again: a waypoint would go stale in a minute.
            {
                private _g = _x;
                if (!isNull _g && {count units _g > 0}) then {
                    _g move getPosATL _lead;
                    { (leader _g) reveal [_x, 4]; } forEach _left;
                };
            } forEach (_scene get "hunters");
            if (_kind != "AIR_RADAR" && {!(_data select 4)}) then {
                private _line = [900, 8000] select (_kind == "AIR_BOMBER");
                if ((_left findIf { (_x distance2D _goal) <= _line }) >= 0) then {
                    _data set [4, true];
                    [_unit, ["Штурмовики вышли на цель. Район под ударом.", "Ту‑95 вышел на рубеж и отстрелялся. Район получил своё."] select (_kind == "AIR_BOMBER")] call _say;
                };
            };
        };
        if (!isNull _unit && {!(_scene get "warned")}) then {
            private _aa = (_scene get "defence") select { alive _x && {(_x distance2D _unit) < 7000} };
            if (count _aa > 0 && {(vehicle _unit) isKindOf "Air"}) then {
                _scene set ["warned", true];
                [_unit, "Вижу работу ПВО по вашему маршруту. Снижайтесь и держите ловушки наготове."] call _say;
            };
        };
    };
} forEach (keys A38_SOFAIR);

A38_SOFAIR_LEFT = A38_SOFAIR_LEFT select {
    private _thing = _x;
    if (_thing isEqualType grpNull) then {
        if (isNull _thing) then { false } else {
            if (count units _thing == 0) then { deleteGroup _thing; false } else { true }
        }
    } else {
        if (isNull _thing) then { false } else {
            if ((_human findIf { _x distance2D _thing < 2500 }) < 0) then {
                { deleteVehicle _x; } forEach ((crew _thing) select { !isPlayer _x });
                deleteVehicle _thing;
                false
            } else { true }
        }
    }
};

// New tasks
(A38_EXT getOrDefault ["SOF_ACT", []]) params [["_stage", 5], "", "", "", "", "", "", ["_line", ""], "", "", ["_engaged", false]];
private _pilots = _human select {
    private _v = vehicle _x;
    isPlayer _x && {side group _x == west} && {_v isKindOf "Plane"} && {driver _v == _x}
};
private _uidOf = {
    private _uid = getPlayerUID _this;
    if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
    _uid
};
private _seated = _pilots apply { _x call _uidOf };
{ if !(_x in _seated) then { A38_SOFAIR_SEAT deleteAt _x; }; } forEach (keys A38_SOFAIR_SEAT);
{
    private _unit = _x;
    private _plane = vehicle _unit;
    private _uid = _unit call _uidOf;
    if (_uid != "" && {!(_uid in A38_SOFAIR_SEAT)}) then { A38_SOFAIR_SEAT set [_uid, _real]; };
    private _busy = ((keys A38_SOFAIR) findIf { ((A38_SOFAIR get _x) get "uid") == _uid }) >= 0;
    private _armed = (({ _x != "" } count getPylonMagazines _plane) + ({ private _w = toLower _x; (_w find "flare") < 0 && {(_w find "fake") < 0} } count weapons _plane)) > 0;
    private _neutral = (_unit getVariable ["A38_sofOrigin", A38_ORIGIN]) == "UA" && {_line == "GUR"} && {_stage <= 2} && {!_engaged};
    if (_uid != "" && {!_busy} && {_armed} && {!_neutral} && {count A38_SOFAIR < 2}
        && {_real - (A38_SOFAIR_SEAT getOrDefault [_uid, _real]) >= 15} && {_real >= (A38_SOFAIR_NEXT getOrDefault [_uid, 0])}) exitWith {
        private _store = A38_EXT getOrDefault ["SOF_AIR", []];
        private _n = _store param [0, 0, [0]];
        {
            if ((_x find "A38-AIR-") == 0) then { _n = _n max (1 + parseNumber (_x select [8, 12])); };
        } forEach ((A38_OPS apply { _x select OP_ID }) + ((A38_EXT getOrDefault ["SOF_ACT", []]) param [5, []]));
        private _bombers = missionNamespace getVariable ["A38_WORLD_BOMBERS", []];
        ([_n, count _bombers > 0] call A38_fnc_sofAirPlan) params ["_code", "_kind", "_title", "_brief", "_importance", "_difficulty", "_minutes"];
        private _west = A38_SECTORS select { (_x select S_OWNER) == SIDE_W };
        private _enemy = A38_SECTORS select { (_x select S_OWNER) in [SIDE_E, SIDE_G] };
        private _nearest = {
            params ["_list", "_from", ["_least", 0]];
            private _best = [];
            private _range = 1e9;
            {
                private _d = (_x select S_POS) distance2D _from;
                if (_d < _range && {_d >= _least}) then { _range = _d; _best = _x; };
            } forEach _list;
            _best
        };
        if (count _west > 0 && {count _enemy > 0}) then {
            private _objects = [];
            private _groups = [];
            private _targets = [];
            private _defence = [];
            private _hunters = [];
            private _sector = [];
            private _goal = [];
            private _add = {
                params ["_row", ["_list", []]];
                _row params ["_veh", "_grp"];
                if (!isNull _veh) then {
                    _objects pushBack _veh;
                    _groups pushBack _grp;
                    _list pushBack _veh;
                };
                _grp
            };
            private _fighters = A38_WORLD_FIGHTERS select SIDE_E;
            private _strikers = A38_WORLD_STRIKERS select SIDE_E;
            private _cover = {
                params ["_near", "_toward"];
                if (count _fighters > 0) then {
                    private _grp = [[selectRandom _fighters, east, _near, 600, _near getDir _toward, 160] call A38_fnc_sofAirSpawn] call _add;
                    if (!isNull _grp) then {
                        _grp setBehaviour "COMBAT";
                        _grp setCombatMode "RED";
                        (_grp addWaypoint [_toward, 0]) setWaypointType "SAD";
                    };
                };
            };
            private _battery = {
                params ["_at"];
                private _row = [objNull, grpNull];
                private _way = random 360;
                for "_try" from 0 to 7 do {
                    private _spot = _at getPos [120 * _try, _way + 45 * _try];
                    if (isNull (_row select 0) && {count A38_WORLD_AA > 0} && {[_spot] call _inMap} && {!surfaceIsWater _spot}) then {
                        _row = [selectRandom A38_WORLD_AA, east, _spot] call A38_fnc_sofAirSpawn;
                    };
                };
                private _grp = [_row, _defence] call _add;
                if (!isNull _grp) then {
                    _grp setBehaviour "AWARE";
                    _grp setCombatMode "RED";
                };
            };
            // The first start point inside the map and out of sight
            private _start = {
                params ["_from", "_dir", "_ranges"];
                private _found = [];
                {
                    private _p = _from getPos [_x, _dir];
                    if ([_p] call _inMap && {(_human findIf { _x distance2D _p < 6000 }) < 0}) exitWith { _found = _p; };
                } forEach _ranges;
                _found
            };

            switch (_kind) do {
                case "AIR_RADAR": {
                    _sector = [_enemy, getPosATL _plane, 5000] call _nearest;
                    if (count _sector == 0) then { _sector = [_enemy, getPosATL _plane] call _nearest; };
                    // A station this big needs open ground: around the town, whatever side has it.
                    private _row = [objNull, grpNull];
                    private _way = random 360;
                    for "_try" from 0 to 7 do {
                        if (isNull (_row select 0)) then {
                            _row = ["O_Radar_System_02_F", east, (_sector select S_POS) getPos [700 + 150 * _try, _way + 45 * _try]] call A38_fnc_sofAirSpawn;
                        };
                    };
                    [_row, _targets] call _add;
                    if (count _targets > 0) then {
                        _goal = getPosATL (_targets select 0);
                        [_goal getPos [260, random 360]] call _battery;
                        if (random 1 < 0.5) then { [_goal getPos [4000, random 360], _goal] call _cover; };
                    };
                };
                case "AIR_INTERCEPT": {
                    _sector = [_west, getPosATL _plane] call _nearest;
                    _goal = +(_sector select S_POS);
                    private _home = [_enemy, _goal] call _nearest;
                    private _dir = _goal getDir (_home select S_POS);
                    private _from = [_goal, _dir, [20000, 16000, 12000]] call _start;
                    if (count _from == 0) then { _from = [_goal, _dir + 90, [20000, 16000, 12000]] call _start; };
                    if (count _from > 0 && {count _strikers > 0}) then {
                        private _grp = grpNull;
                        for "_i" from 0 to 1 do {
                            private _spot = _from getPos [250 * _i, _dir + 90];
                            private _g = [[selectRandom _strikers, east, _spot, 350, _spot getDir _goal, 100] call A38_fnc_sofAirSpawn, _targets] call _add;
                            if (isNull _grp) then { _grp = _g; } else {
                                if (!isNull _g) then {
                                    (units _g) joinSilent _grp;
                                    _groups deleteAt (_groups find _g);
                                    deleteGroup _g;
                                };
                            };
                        };
                        if (!isNull _grp) then {
                            _grp setBehaviour "CARELESS";
                            _grp setCombatMode "BLUE";
                            _grp setSpeedMode "LIMITED";
                            (_grp addWaypoint [_goal, 0]) setWaypointType "MOVE";
                            { _x forceSpeed 100; _x flyInHeight 350; } forEach _targets;
                        };
                        if (random 1 < 0.5) then { [_from getPos [1500, _dir], _goal] call _cover; };
                        if (random 1 < 0.4) then { [_from getPos [(_from distance2D _goal) / 2, _from getDir _goal]] call _battery; };
                    };
                };
                default {
                    _sector = [["W_PERTH"], _west] call {
                        params ["_ids", "_list"];
                        private _named = _list select { (_x select S_ID) in _ids };
                        if (count _named > 0) then { _named select 0 } else { _list select 0 }
                    };
                    _goal = +(_sector select S_POS);
                    private _home = [_enemy, _goal] call _nearest;
                    private _dir = _goal getDir (_home select S_POS);
                    private _from = [_goal, _dir, [30000, 26000, 22000, 18000]] call _start;
                    if (count _from == 0) then { _from = [_goal, _dir + 60, [30000, 26000, 22000, 18000]] call _start; };
                    if (count _from > 0) then {
                        private _grp = [[selectRandom _bombers, east, _from, 1250, _from getDir _goal, 110] call A38_fnc_sofAirSpawn, _targets] call _add;
                        if (!isNull _grp) then {
                            private _bomber = _targets select 0;
                            // RHS gives the bomber its own launch AI, only this task decides where it flies.
                            { _x disableAI "TARGET"; _x disableAI "AUTOTARGET"; } forEach units _grp;
                            _grp setBehaviour "CARELESS";
                            _grp setCombatMode "BLUE";
                            (_grp addWaypoint [_goal, 0]) setWaypointType "MOVE";
                            _bomber forceSpeed 110;
                            [_from getPos [1500, _from getDir _goal], _goal] call _cover;
                            [_from getPos [2500, _from getDir _goal], _goal] call _cover;
                            if (random 1 < 0.5) then { [_from getPos [(_from distance2D _goal) / 2, _from getDir _goal]] call _battery; };
                            private _friends = A38_WORLD_FIGHTERS select SIDE_W;
                            if (count _friends > 0) then {
                                for "_i" from 1 to 2 do {
                                    private _wing = (_plane getPos [2500, getDir _plane + 90 * _i]);
                                    private _g = [[selectRandom _friends, west, _wing, ((getPosATL _plane) select 2) max 400, getDir _plane, 160] call A38_fnc_sofAirSpawn] call _add;
                                    if (!isNull _g) then {
                                        _g setBehaviour "COMBAT";
                                        _g setCombatMode "RED";
                                        _hunters pushBack _g;
                                    };
                                };
                            };
                        };
                    };
                };
            };

            if (count _targets > 0) then {
                private _id = format ["A38-AIR-%1", _n];
                private _name = _sector select S_NAME;
                private _marker = createMarker [format ["A38_air_%1", _n], _goal];
                _marker setMarkerType "hd_warning";
                _marker setMarkerColor "ColorOPFOR";
                _marker setMarkerText _title;
                A38_OPS pushBack [_id, "AIR", _kind, _title, format [_brief, _name], _sector select S_ID, +_goal, [], A38_NOW, A38_NOW + _minutes * 60 * A38_TIMESCALE, "ACTIVE", [[_uid, "ACCEPTED"]],
                    _importance, _difficulty, "", "WCOM", [false, 0, [], "", false, _code], 0];
                A38_SOFAIR set [_id, createHashMapFromArray [
                    ["unit", _unit], ["uid", _uid], ["targets", _targets], ["objects", _objects], ["groups", _groups], ["defence", _defence],
                    ["hunters", _hunters], ["marker", _marker], ["warned", false]
                ]];
                A38_EXT set ["SOF_AIR", [_n + 1]];
                [_id, _title, format [_brief, _name], _goal, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _unit];
                [_unit, format ["Вижу вас в воздухе, есть работа. %1, район %2. Подробности в задаче на карте.", _title, _name]] call _say;
                publicVariable "A38_OPS";
                A38_SAVE_REQUEST = true;
                ["SUPPORT", ["air task %1 %2 for %3: targets %4, defence %5, sector %6", _id, _code, _uid, count _targets, count _defence, _sector select S_ID]] call A38_fnc_log;
            } else {
                { { deleteVehicle _x; } forEach crew _x; deleteVehicle _x; } forEach _objects;
                { deleteGroup _x; } forEach _groups;
                A38_SOFAIR_NEXT set [_uid, _real + 20];
                ["SUPPORT", ["air task %1 could not be placed", _code]] call A38_fnc_log;
            };
        };
    };
} forEach _pilots;
