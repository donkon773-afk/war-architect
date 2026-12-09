/*
    A38_fnc_operationsTick — runs the operation layer from the server loop.

    1. Where West players are: a player in a sector gives the West full intelligence of it
       (personal reconnaissance); a player flying above 30 m within 1.5 km counts as aerial reconnaissance.
       A38_ACT_PRESENCE keeps the real seconds an accepting player spent in the sector of a war operation:
       on stages 3-4 of Act I only such work counts (A38_fnc_sofActStep). It is not saved.
    2. Advances operations, applies their effects, rewards players, updates their map tasks.
    3. Delivered supply trucks, expiry of formations under player command, evidence objects.
    4. Generates new operations from the current war.

    Params: 0 NUMBER simulated seconds since the previous tick
    Returns: events [[time, type, sectorId, arg, side]]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_dt"];

private _events = [];
private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west} };
private _ground = [];
private _air = [];
{
    private _sec = _x;
    private _pos = _sec select S_POS;
    {
        private _d = _x distance2D _pos;
        private _flying = (vehicle _x) isKindOf "Air" && {((getPosATL vehicle _x) select 2) > 30};
        if (_flying && {_d < 1500}) then { _air pushBackUnique (_sec select S_ID); };
        if (!_flying && {_d < (_sec select S_RADIUS)}) then {
            _ground pushBackUnique (_sec select S_ID);
            (_sec select S_INTEL) set [SIDE_W, 100];
        };
    } forEach _players;
} forEach A38_SECTORS;

// Recognize arrivals before the operation tick can expire the delivery.
{
    private _sid = _x getVariable ["A38_supplyFor", ""];
    if (_sid != "" && {alive _x}) then {
        private _opId = _x getVariable ["A38_convoyOp", ""];
        private _oi = A38_OPS findIf { (_x select OP_ID) == _opId && {(_x select OP_KIND) == "CONVOY"} && {(_x select OP_STATE) == "ACTIVE"} };
        if (_oi < 0) then {
            _x setVariable ["A38_supplyFor", "", true];
        } else {
            private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
            if (_j >= 0 && {(_x distance2D ((A38_SECTORS select _j) select S_POS)) < ((A38_SECTORS select _j) select S_RADIUS)}) then {
                private _data = (A38_OPS select _oi) select OP_DATA;
                while {count _data < 4} do { _data pushBack ""; };
                _data set [3, true];
                _x setVariable ["A38_supplyFor", "", true];
                private _cargoName = switch (_x getVariable ["A38_convoyCargo", "FOOD"]) do { case "MEDICAL": {"медицинские наборы"}; case "AMMO": {"боеприпасы"}; default {"продовольствие"}; };
                _events pushBack [A38_NOW, "SYSTEM", "", format ["Конвой с грузом «%1» достиг района %2; штаб оценивает результат доставки.", _cargoName, (A38_SECTORS select _j) select S_NAME], 0];
            };
        };
    };
} forEach (missionNamespace getVariable ["A38_TRUCKS", []]);
A38_TRUCKS = (missionNamespace getVariable ["A38_TRUCKS", []]) select { alive _x && {(_x getVariable ["A38_supplyFor", ""]) != ""} };

if (isNil "A38_ACT_PRESENCE") then { A38_ACT_PRESENCE = createHashMap; };
{
    private _op = _x;
    private _id = _op select OP_ID;
    if ((_op select OP_STATE) == "ACTIVE" && {(_op select OP_CAT) in ["DEF", "OFF", "RECON", "AIR", "LOG", "HUM", "SPEC"] || {_id in ["A38-COALITION-LEONORA", "A38-COALITION-NULLARBOR"]}}) then {
        private _sid = _op select OP_SECTOR;
        private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
        private _accepted = ((_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 };
        if (_j >= 0 && {count _accepted > 0}) then {
            private _sec = A38_SECTORS select _j;
            private _reach = [_sec select S_RADIUS, 1500] select ((_op select OP_KIND) == "AIRRECON");
            private _inside = _players findIf {
                private _uid = getPlayerUID _x;
                if (_uid == "") then { _uid = "_SP_PLAYER_"; };
                _uid in _accepted && {(_x distance2D (_sec select S_POS)) < _reach}
            };
            if (_inside >= 0) then { A38_ACT_PRESENCE set [_id, (A38_ACT_PRESENCE getOrDefault [_id, 0]) + _dt / A38_TIMESCALE]; };
        };
    };
} forEach A38_OPS;

private _before = A38_OPS apply { _x select OP_ID };
[] call A38_fnc_sofStoryTick;
private _res = [A38_OPS, A38_SECTORS, A38_FORMATIONS, A38_STORY, A38_NOW, [_ground, _air], _dt] call A38_fnc_operationsUpdate;
_res params ["_ops", "_effects", "_rewards", "_opEvents"];
private _fxEvents = [_effects, A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, A38_STORY, A38_NOW] call A38_fnc_effectsApply;
_events append ((_opEvents + _fxEvents) apply { [A38_NOW] + _x });
{
    _x params ["_opId", "_points", "_uids"];
    private _op = A38_OPS select (A38_OPS findIf { (_x select OP_ID) == _opId });
    [_uids, _points, _op select OP_TITLE] call A38_fnc_playerReward;
} forEach _rewards;

// Map tasks of players who accepted a finished operation
{
    _x params ["_type", "_sid", "_arg"];
    if (_type == "OP_DONE") then {
        _arg params ["_opId", "_result"];
        private _op = A38_OPS select (A38_OPS findIf { (_x select OP_ID) == _opId });
        if (_result == "SUCCEEDED" && {(_op select OP_CAT) == "MAIN"} && {((_op select OP_DATA) param [5, ""]) == "DENY"}) then {
            A38_EXT set ["SOF_STRIKE_DENIED_UNTIL", A38_NOW + 1800];
            A38_SAVE_REQUEST = true;
        };
        private _state = ["FAILED", "SUCCEEDED"] select (_result == "SUCCEEDED");
        {
            private _uid = _x select 0;
            if ((_x select 1) == "ACCEPTED") then {
                private _u = _players select { getPlayerUID _x == _uid || {_uid == "_SP_PLAYER_" && {getPlayerUID _x == ""}} };
                if (count _u > 0) then { [_opId, "", "", [], [_state, "CANCELED"] select (_result == "EXPIRED")] remoteExec ["A38_fnc_opTask", _u select 0]; };
            };
        } forEach (_op select OP_PLAYERS);
    };
} forEach _opEvents;

// Formations under player command return to the West command when done or after an hour
if (!isNil "A38_PLAYER_CMD") then {
    A38_PLAYER_CMD = A38_PLAYER_CMD select {
        _x params ["_fid", "_until", "_uid", "_target"];
        private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
        private _keep = false;
        if (_i >= 0) then {
            private _f = A38_FORMATIONS select _i;
            private _j = A38_SECTORS findIf { (_x select S_ID) == _target };
            private _done = (_f select F_DEST) == "" && {(_f select F_SECTOR) == _target} && {((A38_SECTORS select _j) select S_OWNER) == SIDE_W};
            _keep = (_f select F_ALIVE) && {A38_NOW < _until} && {!_done};
            if (!_keep && {(_f select F_ALIVE)}) then { _f set [F_CMD, "WCOM"]; if ((_f select F_DEST) == "") then { _f set [F_ORDER, "HOLD"]; }; };
        };
        _keep
    };
};

[] call A38_fnc_evidenceTick;

(A38_EXT getOrDefault ["SOF_ACT", []]) params [["_stage", 5], "", "", "", "", "", "", ["_line", ""]];
private _gen = [A38_SECTORS, A38_FORMATIONS, A38_OPS, A38_POLITICS, A38_STORY, A38_NOW, A38_OPNEXT,
    _line == "GUR" && {_stage <= 2}, missionNamespace getVariable ["A38_ACT_FORBIDDEN", []]] call A38_fnc_operationsGenerate;
A38_OPS = _gen select 0;
A38_OPNEXT = _gen select 1;
{
    private _id = _x;
    if ((A38_OPS findIf { (_x select OP_ID) == _id }) < 0) then { A38_ACT_PRESENCE deleteAt _id; };
} forEach (keys A38_ACT_PRESENCE);
{
    if !((_x select OP_ID) in _before) then {
        _events pushBack [A38_NOW, "SYSTEM", _x select OP_SECTOR, format ["Новая операция: %1.", _x select OP_TITLE], 0];
    };
} forEach A38_OPS;
publicVariable "A38_OPS";

_events
