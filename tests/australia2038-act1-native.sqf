/*
    Act I in the real engine, server side. Run by tools/run-act1-server-qa.js inside a QA copy of the mission:
    two AI soldiers stand in for players (A38QA_PLAYERS), isPlayer and getPlayerUID of the copy read their variables.
    Every check writes "[A38][ACT1] PASS|FAIL name detail" to the RPT, the last line is "[A38][ACT1] DONE".

    Phase PLAY plays the Act from the first profile to the landing and saves under the QA key.
    Phase LOAD starts the same profile folder again and compares what came back.

    A section runs in its own thread: a script error ends that section, not the run. Time is real.
*/
#include "a38_macros.hpp"
if (!isServer) exitWith {};

A38QA_NPASS = 0;
A38QA_NFAIL = 0;
A38QA_MSGS = [];
A38QA_SHELLS = [];
A38QA_UID1 = "76561198000000001";
A38QA_UID2 = "76561198000000002";

A38QA_check = {
    params ["_ok", "_name", ["_detail", ""]];
    private _good = _ok isEqualTo true;
    if (_good) then { A38QA_NPASS = A38QA_NPASS + 1; } else { A38QA_NFAIL = A38QA_NFAIL + 1; };
    diag_log text format ["[A38][ACT1] %1 %2 %3", ["FAIL", "PASS"] select _good, _name, _detail];
};
A38QA_note = { diag_log text format ["[A38][ACT1] INFO %1", _this]; };
A38QA_until = {
    params ["_cond", ["_limit", 30]];
    private _end = diag_tickTime + _limit;
    waitUntil { sleep 0.5; (call _cond) || {diag_tickTime >= _end} };
    call _cond
};
A38QA_act = { A38_EXT getOrDefault ["SOF_ACT", []] };
A38QA_stage = { (call A38QA_act) param [0, 0] };
A38QA_op = {
    params ["_id"];
    private _i = A38_OPS findIf { (_x select OP_ID) == _id };
    if (_i < 0) then { [] } else { A38_OPS select _i }
};
A38QA_opState = {
    params ["_id"];
    private _op = [_id] call A38QA_op;
    if (count _op == 0) then { "NONE" } else { _op select OP_STATE }
};
A38QA_sector = {
    params ["_id"];
    A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == _id })
};
A38QA_scene = { params ["_id"]; A38_SOFOPS_SCENES getOrDefault [_id, createHashMap] };
// Every wording of an event of A38_fnc_supportLine, as the radio would print it.
A38QA_said = {
    params ["_event", "_key"];
    private _lines = [];
    for "_i" from 0 to 7 do { _lines pushBackUnique format ["Перт: %1", [_event, _key, _i] call A38_fnc_supportLine]; };
    (A38QA_MSGS findIf { _x in _lines }) >= 0
};
A38QA_move = {
    params ["_unit", "_pos"];
    if (!isNull objectParent _unit) then { moveOut _unit; };
    _unit setPosATL [_pos select 0, _pos select 1, 0];
    {
        if (_x != _unit && {isNull objectParent _x} && {!(_x getVariable ["A38_sofEvac", false])}) then {
            private _at = _pos getPos [10 + random 12, random 360];
            _x setPosATL [_at select 0, _at select 1, 0];
        };
    } forEach units group _unit;
};
A38QA_accept = {
    params ["_unit", "_id"];
    private _uid = _unit getVariable "A38QA_UID";
    [_unit, _id, "ACCEPT"] remoteExecCall ["A38_fnc_opAction", 2];
    private _ok = [{ [_uid, "ACCEPTED"] in (([_id] call A38QA_op) param [OP_PLAYERS, []]) }, 10] call A38QA_until;
    [_ok, "ACCEPT_" + (_id select [8]), [_id] call A38QA_opState] call A38QA_check;
    _ok
};
// Marks an active operation as done the way a scene would: the next operations tick closes it.
A38QA_force = {
    params ["_id"];
    private _op = [_id] call A38QA_op;
    if (count _op > 0) then { (_op select OP_DATA) set [0, true]; };
    [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until
};
A38QA_objectOp = {
    params ["_unit", "_id"];
    if !([_unit, _id] call A38QA_accept) exitWith { false };
    [_unit, ([_id] call A38QA_op) select OP_POS] call A38QA_move;
    private _made = [{ count (A38_SOF_OBJECTS getOrDefault [_id, []]) > 0 }, 15] call A38QA_until;
    [_made, "OBJECT_" + (_id select [8]), typeOf ((A38_SOF_OBJECTS getOrDefault [_id, [objNull]]) select 0)] call A38QA_check;
    if (!_made) exitWith { false };
    private _obj = (A38_SOF_OBJECTS get _id) select 0;
    [_unit, (getPosATL _obj) getPos [2, random 360]] call A38QA_move;
    sleep 0.5;
    [_unit, _obj] call A38_fnc_sofInteract;
    private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
    [_won, "SUCCEEDED_" + (_id select [8]), ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    _won
};
A38QA_stock = {
    params ["_key", "_stock"];
    isNil {
        private _rows = ((A38_EXT get "SUPPORT") select 0) select { (_x select 0) == _key };
        if (count _rows > 0) then { (_rows select 0) set [1, _stock]; (_rows select 0) set [2, 0]; };
    };
};
A38QA_clearCooldown = {
    params ["_uid"];
    A38_SUPPORT_COOLDOWN deleteAt ("Q:" + _uid);
    A38_SUPPORT_COOLDOWN deleteAt ("R:" + _uid);
};
A38QA_rushAnswers = {
    isNil { { if ((_x select 0) == "DUE") then { _x set [1, 0]; }; } forEach A38_SUPPORT_QUEUE; };
};
A38QA_flushBeats = { A38_ACT_BEAT_UNTIL = 0; };

// A clear line of sight from a stand-in to open ground: the check of the report must be able to pass.
A38QA_openSpot = {
    params ["_unit", "_dist"];
    private _eye = eyePos _unit;
    private _found = [];
    for "_b" from 0 to 345 step 15 do {
        if (count _found == 0) then {
            private _p = _unit getPos [_dist, _b];
            if (!surfaceIsWater _p && {count (nearestTerrainObjects [_p, ["TREE", "SMALL TREE", "BUSH", "HOUSE", "BUILDING", "ROCK", "ROCKS"], 6, false]) == 0}) then {
                private _to = (AGLToASL _p) vectorAdd [0, 0, 1.3];
                if (!terrainIntersectASL [_eye, _to] && {(lineIntersectsSurfaces [_eye, _to, vehicle _unit, objNull, true, 1, "VIEW", "GEOM"]) isEqualTo []}) then {
                    _found = [_p select 0, _p select 1, 0];
                };
            };
        };
    };
    _found
};
A38QA_enemy = {
    params ["_pos", ["_class", "O_Soldier_F"]];
    private _grp = createGroup [east, true];
    private _man = _grp createUnit [_class, _pos, [], 0, "CAN_COLLIDE"];
    { _man disableAI _x; } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET", "FSM"];
    _grp setCombatMode "BLUE";
    _grp setBehaviour "CARELESS";
    _man
};
// Trucks in a ring and men among them. They do not move and do not shoot.
A38QA_strikeTarget = {
    params ["_pos"];
    private _things = [];
    {
        private _at = _pos getPos [16, _x];
        private _v = createVehicle ["O_Truck_02_transport_F", [_at select 0, _at select 1, 0], [], 0, "CAN_COLLIDE"];
        _things pushBack _v;
    } forEach [0, 90, 180, 270];
    private _grp = createGroup [east, true];
    for "_i" from 1 to 6 do {
        private _at = _pos getPos [8, _i * 60];
        private _man = _grp createUnit ["O_Soldier_F", [_at select 0, _at select 1, 0], [], 0, "CAN_COLLIDE"];
        { _man disableAI _x; } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET", "FSM"];
        _things pushBack _man;
    };
    _grp setCombatMode "BLUE";
    _things
};
A38QA_watchShell = {
    params ["_shell", "_key", "_aim"];
    private _row = [_key, typeOf _shell, getPosASL _shell, vectorDir _shell, _aim, [], 0, false, 0];
    A38QA_SHELLS pushBack _row;
    _shell setVariable ["A38QA_row", _row];
    _shell addEventHandler ["Explode", {
        params ["_projectile", "_pos"];
        private _row = _projectile getVariable ["A38QA_row", []];
        if (count _row > 0) then {
            _row set [5, _pos];
            _row set [7, true];
            diag_log text format ["[A38][ACT1] INFO SHELL %1 %2 exploded at %3, %4 m from the aim", _row select 0, _row select 1, _pos, round (_pos distance2D (_row select 4))];
        };
    }];
    _shell addEventHandler ["SubmunitionCreated", {
        params ["_projectile", "_sub"];
        private _row = _projectile getVariable ["A38QA_row", []];
        if (count _row > 0) then { _row set [8, (_row select 8) + 1]; };
        diag_log text format ["[A38][ACT1] INFO SHELL submunition %1 at %2", typeOf _sub, getPosASL _sub];
    }];
    [_shell, _row] spawn {
        params ["_s", "_row"];
        private _born = diag_tickTime;
        private _last = getPosASL _s;
        private _speed = velocity _s;
        private _dir = vectorDir _s;
        while { !isNull _s && {diag_tickTime - _born < 60} } do {
            _last = getPosASL _s;
            _speed = velocity _s;
            _dir = vectorDir _s;
            sleep 0.05;
        };
        _row set [6, diag_tickTime - _born];
        diag_log text format ["[A38][ACT1] INFO TRACK %1 %2 lived %3 s, last pos %4 (%5 m from the aim), last speed %6, last dir %7", _row select 0, _row select 1, (diag_tickTime - _born) toFixed 1, _last, round (_last distance2D (_row select 4)), _speed, _dir];
    };
};
A38QA_shellReport = {
    params ["_key", "_class", "_count", "_spread", "_things"];
    private _rows = A38QA_SHELLS select { (_x select 0) == _key };
    private _exploded = _rows select { _x select 7 };
    private _near = _exploded select { ((_x select 5) distance2D (_x select 4)) <= _spread + 60 };
    private _hurt = { (damage _x) > 0.01 || {!alive _x} } count _things;
    private _killed = { !alive _x } count _things;
    [count _rows == _count, _key + "_SHELLS_SPAWNED", [count _rows, _count]] call A38QA_check;
    [(_rows findIf { (_x select 1) != _class }) < 0, _key + "_SHELL_CLASS", (_rows apply { _x select 1 }) arrayIntersect (_rows apply { _x select 1 })] call A38QA_check;
    [count _exploded == _count, _key + "_SHELLS_EXPLODED", [count _exploded, _count]] call A38QA_check;
    [count _near == _count, _key + "_SHELLS_ON_TARGET", _rows apply { if (_x select 7) then { round ((_x select 5) distance2D (_x select 4)) } else { -1 } }] call A38QA_check;
    [_hurt > 0, _key + "_TARGET_DAMAGED", format ["hurt %1, dead %2 of %3, damage %4", _hurt, _killed, count _things, _things apply { round (100 * damage _x) }]] call A38QA_check;
};
A38QA_watchAir = {
    params ["_veh", "_key"];
    _veh setVariable ["A38QA_key", _key];
    _veh setVariable ["A38QA_born", diag_tickTime];
    _veh addEventHandler ["Killed", {
        params ["_unit", "_killer", "_instigator"];
        diag_log text format ["[A38][ACT1] INFO AIR %1 %2 killed by %3 (%4, side %5) at %6, speed %7, %8 s after spawn", _unit getVariable ["A38QA_key", ""], typeOf _unit, typeOf _killer, name _instigator, side group _instigator, getPosATL _unit, round speed _unit, round (diag_tickTime - (_unit getVariable ["A38QA_born", 0]))];
    }];
    [_veh, _key] spawn {
        params ["_v", "_k"];
        while { alive _v } do {
            diag_log text format ["[A38][ACT1] INFO AIR %1 height %2, speed %3, behaviour %4, target %5", _k, round ((getPosATL _v) select 2), round speed _v, behaviour driver _v, typeOf assignedTarget driver _v];
            sleep 10;
        };
    };
};
A38QA_watchGround = {
    params ["_veh", "_key", "_target"];
    [_veh, _key, _target] spawn {
        params ["_v", "_k", "_t"];
        private _from = getPosATL _v;
        private _last = _from;
        private _odo = 0;
        private _jumps = 0;
        private _samples = 0;
        private _onRoad = 0;
        private _nearRoad = 0;
        private _tick = 0;
        private _end = "";
        while { _end == "" } do {
            private _i = A38_SUPPORT_GROUND findIf { (_x select 1) == _k };
            if (_i < 0) exitWith { _end = "row removed"; };
            private _row = A38_SUPPORT_GROUND select _i;
            private _men = (_row select 4) select { alive _x };
            if (count _men == 0) exitWith { _end = "all dead"; };
            private _lead = _men select 0;
            private _body = vehicle _lead;
            private _step = _body distance2D _last;
            // A set-down or a move of the harness is no road.
            if (_step > 200) then { _jumps = _jumps + 1; } else { _odo = _odo + _step; };
            _last = getPosATL _body;
            if (_body != _lead) then {
                _samples = _samples + 1;
                if (isOnRoad _body) then { _onRoad = _onRoad + 1; };
                if (count (_body nearRoads 15) > 0) then { _nearRoad = _nearRoad + 1; };
            };
            if ((_tick mod 5) == 0) then {
                diag_log text format ["[A38][ACT1] INFO ROAD %1 %2, %3 m driven, %4 m to the point, speed %5, on road %6, near road %7, %8 %9 %10, order %11, wp %12, in vehicle %13", _k, (_row select 12) select 0, round _odo, round (_body distance2D _t), round speed _body, isOnRoad _body, count (_body nearRoads 15) > 0, behaviour _lead, combatMode group _lead, speedMode group _lead, currentCommand _lead, currentWaypoint group _lead, _body != _lead];
            };
            _tick = _tick + 1;
            sleep 3;
        };
        diag_log text format ["[A38][ACT1] INFO ROADSUM %1 ended (%2): %3 m driven, %4 jumps, %5 samples in the vehicle, %6 on road, %7 within 15 m of a road", _k, _end, round _odo, _jumps, _samples, _onRoad, _nearRoad];
    };
};
A38QA_standIn = {
    params ["_uid", "_pos"];
    private _group = createGroup [west, false];
    private _unit = _group createUnit ["B_Soldier_SL_F", _pos, [], 0, "CAN_COLLIDE"];
    _unit setVariable ["A38QA_P", true, true];
    _unit setVariable ["A38QA_UID", _uid, true];
    _unit allowDamage false;
    { _unit disableAI _x; } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET"];
    _unit linkItem "ItemRadio";
    _group setCombatMode "BLUE";
    _unit addEventHandler ["Killed", {
        params ["_dead", "_killer", "_instigator"];
        diag_log text format ["[A38][ACT1] INFO STAND-IN %1 killed by %2 (%3) at %4, in %5, damage allowed %6", _dead getVariable ["A38QA_UID", ""], typeOf _killer, name _instigator, getPosATL _dead, typeOf objectParent _dead, isDamageAllowed _dead];
    }];
    _unit addEventHandler ["Deleted", {
        params ["_gone"];
        diag_log text format ["[A38][ACT1] INFO STAND-IN %1 deleted at %2", _gone getVariable ["A38QA_UID", ""], getPosATL _gone];
    }];
    _unit
};
// A stand-in lost to the war comes back as a player would, the rest of the run does not depend on him.
A38QA_keepPlayers = {
    {
        _x params ["_var", "_uid"];
        private _old = missionNamespace getVariable [_var, objNull];
        if (!alive _old) then {
            private _at = if (isNull _old) then { getMarkerPos "A38_base" } else { getPosATL _old };
            private _new = [_uid, _at] call A38QA_standIn;
            _new setVariable ["A38_sofOrigin", _old getVariable ["A38_sofOrigin", ["UA", "AUS"] select (_var == "A38QA_P2")], true];
            _new setVariable ["A38_sofReady", true, true];
            _new setVariable ["A38_sofTeamAttached", true];
            missionNamespace setVariable [_var, _new];
            A38QA_PLAYERS = (A38QA_PLAYERS - [_old]) + [_new];
            (format ["stand-in %1 replaced", _uid]) call A38QA_note;
        };
    } forEach [["A38QA_P1", A38QA_UID1], ["A38QA_P2", A38QA_UID2]];
};
A38QA_forceStage = {
    params ["_stage"];
    if ((call A38QA_stage) >= _stage) exitWith {};
    private _end = diag_tickTime + 30;
    waitUntil {
        isNil { private _s = call A38QA_act; _s set [0, _stage]; _s set [1, 0]; _s set [6, A38_NOW]; _s set [10, true]; };
        sleep 6;
        (call A38QA_stage) == _stage || {diag_tickTime >= _end}
    };
    (format ["forced stage %1", _stage]) call A38QA_note;
};
A38QA_needStage = { params ["_stage"]; [_stage] call A38QA_forceStage; };
A38QA_west = { (A38_COMMANDS select { (_x select C_SIDE) == SIDE_W }) select 0 };

// ---- sections -----------------------------------------------------------------------------------------

A38QA_BOOT = {
    private _ready = [{ !isNil "A38_READY" && {A38_READY} }, 120] call A38QA_until;
    [_ready, "A38_READY"] call A38QA_check;
    [{ !isNil "A38_RUNNING" }, 5] call A38QA_until;
    private _keyOk = A38_KEY == "A38_CAMPAIGN_QA" && {A38_KEY_PREV == "A38_CAMPAIGN_QA_PREV"};
    [_keyOk, "QA_KEY_ONLY", A38_KEY] call A38QA_check;
    private _alive = { _x select F_ALIVE } count A38_FORMATIONS;
    [_alive == 45, "FORMATIONS_45", _alive] call A38QA_check;
    [(date select [0, 3]) isEqualTo [2038, 11, 8] && {(date select 3) == 6}, "DATE_8_NOVEMBER", date] call A38QA_check;
    [isDedicated && {!hasInterface}, "DEDICATED_SERVER"] call A38QA_check;
    [(missionNamespace getVariable ["A38_MACS_ON", true]) isEqualTo false && {isNil "JLC_fnc_send"}, "MACS_OFF", missionNamespace getVariable ["A38_MACS_ON", "nil"]] call A38QA_check;
    [!A38_RADIO_LLM && {!A38_LLM_ENABLED}, "NO_MODEL_CALLS", [A38_RADIO_LLM, A38_LLM_ENABLED]] call A38QA_check;
    [A38_TIMESCALE == 8, "TIMESCALE_X8", A38_TIMESCALE] call A38QA_check;
    private _chain = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
    [count _chain == 1 && {((_chain select 0) select 1) == 1}, "PHASE_1", _chain] call A38QA_check;
    private _act = call A38QA_act;
    [count _act == 12 && {(_act select 0) == 1} && {(_act select 7) == ""} && {(_act select 5) isEqualTo []}, "SOF_ACT_STATE", _act] call A38QA_check;
    private _support = A38_EXT getOrDefault ["SUPPORT", []];
    [count _support == 4 && {_support isEqualTypeAll []}, "SUPPORT_STATE", count _support] call A38QA_check;
    [A38_SUPPORT_AMMO isEqualTo [true, true], "SUPPORT_AMMO_CFG", A38_SUPPORT_AMMO] call A38QA_check;
    [{ count A38_SUPPORT_PUBLIC == 6 }, 25] call A38QA_until;
    [count A38_SUPPORT_PUBLIC == 6, "SUPPORT_PUBLIC", A38_SUPPORT_PUBLIC] call A38QA_check;
    {
        [!isNil _x, "PUBLIC_" + _x] call A38QA_check;
    } forEach ["A38_ACT_PUBLIC", "A38_ACT_BEATS", "A38_ACT_FORBIDDEN", "A38_ACT_PINNED", "A38_SUPPORT_TARGETS", "A38_RADIO_PUBLIC"];
    [count A38_ACT_PUBLIC == 9 && {(A38_ACT_PUBLIC select 0) == 1}, "ACT_PUBLIC_SHAPE", A38_ACT_PUBLIC] call A38QA_check;
    [A38_ACT_FORBIDDEN isEqualTo ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"], "FORBIDDEN_STAGE_1", A38_ACT_FORBIDDEN] call A38QA_check;
    [A38_ACT_PINNED isEqualTo ["NW_WILLARE"], "PINNED_STAGE_1", A38_ACT_PINNED] call A38QA_check;
    [({ ((_x select OP_ID) find "A38-ACT-") == 0 } count A38_OPS) == 0, "NO_ACT_OPS_WITHOUT_PROFILE", A38_OPS apply { _x select OP_ID }] call A38QA_check;
    [(A38_POLITICS select P_WUNITY) == 60, "UNITY_60", A38_POLITICS select P_WUNITY] call A38QA_check;
    private _willare = ["NW_WILLARE"] call A38QA_sector;
    [(_willare select S_OWNER) == SIDE_W, "WILLARE_NATO", _willare select S_CONTROL] call A38QA_check;
    private _hold = A38_FORMATIONS select { (_x select F_CMD) == "UA_HOLD" };
    [count _hold == 1 && {((_hold select 0) select F_FACTION) == "UA"} && {((_hold select 0) select F_STR) == 40}, "UA_HOLD_ROW", count _hold] call A38QA_check;
    private _west = (A38_COMMANDS select { (_x select C_SIDE) == SIDE_W }) select 0;
    private _rows = _west select C_ARRIVALS;
    [count (_rows select { (_x select 0) >= 1e8 }) == 9, "CONTINGENTS_UNDATED", count _rows] call A38QA_check;
    (A38_POOLS apply { [_x select 0, _x select 2, _x select 10, count (_x select 3), count (_x select 4), count (_x select 9)] }) call A38QA_note;
};

A38QA_JOIN = {
    private _base = getMarkerPos "A38_base";
    A38QA_P1 = [A38QA_UID1, _base getPos [14, 90]] call A38QA_standIn;
    A38QA_P2 = [A38QA_UID2, _base getPos [14, 270]] call A38QA_standIn;
    A38QA_PLAYERS = [A38QA_P1, A38QA_P2];
    { [_x] spawn A38_fnc_playerJoin; } forEach A38QA_PLAYERS;
    private _known = [{ ({ (_x select PL_UID) in [A38QA_UID1, A38QA_UID2] } count A38_PLAYERS) == 2 }, 20] call A38QA_until;
    [_known, "STAND_INS_JOINED", count A38_PLAYERS] call A38QA_check;
    { _x setVariable ["A38_sofReady", true, true]; } forEach A38QA_PLAYERS;

    [A38QA_P1, "UA"] call A38_fnc_sofSelect;
    private _profile = (A38_EXT getOrDefault ["SOF", []]) select { (_x select 0) == A38QA_UID1 };
    [count _profile == 1 && {((_profile select 0) select 1) == "UA"}, "PROFILE_UA", count _profile] call A38QA_check;
    private _lined = [{ (A38_ACT_PUBLIC select 6) == "GUR" }, 15] call A38QA_until;
    [_lined, "LINE_GUR", A38_ACT_PUBLIC] call A38QA_check;
    private _offered = [{ (["A38-ACT-SHARDS", "A38-ACT-CONSUL", "A38-ACT-EYES"] findIf { ([_x] call A38QA_opState) != "ACTIVE" }) < 0 }, 15] call A38QA_until;
    [_offered, "STAGE_1_OPS", A38_OPS apply { _x select OP_ID }] call A38QA_check;
    private _consul = ["A38-ACT-CONSUL"] call A38QA_op;
    [(_consul param [OP_DESC, ""]) find "Тарас Литвин" >= 0 && {(_consul param [OP_TITLE, ""]) == "Консул"}, "GUR_TEXT_CONSUL", _consul param [OP_TITLE, ""]] call A38QA_check;
    private _shards = ["A38-ACT-SHARDS"] call A38QA_op;
    [(_shards param [OP_DESC, ""]) find "стрелять только в ответ" >= 0, "GUR_TEXT_SHARDS"] call A38QA_check;
    private _data = _consul param [OP_DATA, []];
    [count _data == 10 && {(_consul param [OP_DEADLINE, 0]) > A38_NOW + 9e6}, "OP_DATA_SHAPE", _data] call A38QA_check;
    [!isNil "A38_ACT_INTRO_AT" && {A38_ACT_INTRO_AT > diag_tickTime} && {A38_ACT_INTRO_AT <= diag_tickTime + 60}, "INTRO_SCHEDULED", (missionNamespace getVariable ["A38_ACT_INTRO_AT", 0]) - diag_tickTime] call A38QA_check;
    private _taken = [{ (["A38-COALITION-LEONORA"] call A38QA_opState) != "ACTIVE" && {(["A38-COALITION-NULLARBOR"] call A38QA_opState) != "ACTIVE"} }, 12] call A38QA_until;
    [_taken, "GUR_NO_DEFENCE_OFFER", [["A38-COALITION-LEONORA"] call A38QA_opState, ["A38-COALITION-NULLARBOR"] call A38QA_opState]] call A38QA_check;

    [A38QA_P2, "AUS"] call A38_fnc_sofSelect;
    private _teams = [{ (A38QA_PLAYERS findIf { !(_x getVariable ["A38_sofTeamAttached", false]) }) < 0 }, 20] call A38QA_until;
    [_teams, "TEAMS_ATTACHED", A38QA_PLAYERS apply { count units group _x }] call A38QA_check;
    private _radio = (units group A38QA_P1) select { (_x getVariable ["A38_sofRole", ""]) == "Радист" };
    [count units group A38QA_P1 == 10 && {count _radio == 1} && {leader group A38QA_P1 == A38QA_P1}, "TEAM_SHAPE", (units group A38QA_P1) apply { _x getVariable ["A38_sofRole", ""] }] call A38QA_check;
    private _deputy = (units group A38QA_P1) select { (_x getVariable ["A38_sofRole", ""]) == "Заместитель командира" };
    [count _deputy == 1 && {name (_deputy select 0) == "Андрей Кравец"}, "DEPUTY_NAMED", _deputy apply { name _x }] call A38QA_check;
    private _ours = ["UA", "AUS"] apply { private _o = _x; A38_POOLS findIf { (_x select 0) == _o } };
    [(_ours findIf { _x < 0 }) < 0, "POOLS_OF_THE_PROFILES", _ours] call A38QA_check;
};

A38QA_REPORTS = {
    private _p1 = A38QA_P1;
    private _p2 = A38QA_P2;
    private _link = [_p1] call A38_fnc_supportLink;
    [_link isEqualTo [true, 1], "LINK_RELAY_PERTH", _link] call A38QA_check;
    private _spot = [_p1, 170] call A38QA_openSpot;
    if (count _spot != 3) then { _spot = [_p1, 90] call A38QA_openSpot; };
    [count _spot == 3, "OPEN_GROUND_FOUND", _spot] call A38QA_check;
    private _enemy = [_spot] call A38QA_enemy;
    _enemy allowDamage false;
    sleep 1;
    private _before = [A38QA_UID1] call A38_fnc_walletGet;
    private _t0 = diag_tickTime;
    A38QA_MSGS = [];
    [_p1, "INF", getPosATL _enemy, "", "TABLET"] call A38_fnc_supportReport;
    [{ ["REPORT_SENT", "INF"] call A38QA_said }, 15] call A38QA_until;
    [["REPORT_SENT", "INF"] call A38QA_said, "REPORT_RECEIVED", A38QA_MSGS] call A38QA_check;
    private _queued = (A38_SUPPORT_QUEUE select { (_x select 0) == "DUE" });
    [count _queued == 1 && {((_queued select 0) select 5) == "INF"} && {((_queued select 0) select 6) == 1}, "REPORT_SNAPSHOT_SEES_ENEMY", _queued] call A38QA_check;
    private _paid = [{ ([A38QA_UID1] call A38_fnc_walletGet) > _before }, 130] call A38QA_until;
    private _delay = diag_tickTime - _t0;
    private _credits = ([A38QA_UID1] call A38_fnc_walletGet) - _before;
    [_paid && {_delay >= 45}, "REPORT_PAID_AFTER_DELAY", format ["%1 credits after %2 s", _credits, round _delay]] call A38QA_check;
    [_credits >= 10 && {_credits <= 70}, "REPORT_CREDITS_RANGE", _credits] call A38QA_check;
    [([A38QA_UID1] call A38_fnc_supportTrust) == 54, "REPORT_TRUST_PLUS_4", [A38QA_UID1] call A38_fnc_supportTrust] call A38QA_check;
    // The pay and the line come from one pass of the server thread, this thread can look in between.
    [{ ["REPORT_OK", "INF"] call A38QA_said }, 5] call A38QA_until;
    [["REPORT_OK", "INF"] call A38QA_said, "REPORT_OK_SAID"] call A38QA_check;
    private _target = A38_SUPPORT_TARGETS param [0, []];
    [count A38_SUPPORT_TARGETS == 1 && {(_target select 1) == "INF"} && {(_target select 3) > A38_NOW + 4000}, "REPORT_TARGET_LISTED", A38_SUPPORT_TARGETS] call A38QA_check;
    [(markerType format ["A38_supTarget_%1", _target param [0, 0]]) == "hd_warning", "REPORT_TARGET_MARKER"] call A38QA_check;

    // The same unit again: same key, nothing paid. The answer is hurried, its logic is not.
    private _credit2 = [A38QA_UID1] call A38_fnc_walletGet;
    A38QA_MSGS = [];
    sleep (((A38_SUPPORT_COOLDOWN getOrDefault ["R:" + A38QA_UID1, 0]) - diag_tickTime + 1) max 0);
    [_p1, "INF", getPosATL _enemy, "", "TABLET"] call A38_fnc_supportReport;
    [{ call A38QA_rushAnswers; ["REPORT_DUP", "INF"] call A38QA_said }, 25] call A38QA_until;
    [["REPORT_DUP", "INF"] call A38QA_said, "DUPLICATE_ANSWERED", A38QA_MSGS] call A38QA_check;
    [([A38QA_UID1] call A38_fnc_walletGet) == _credit2 && {([A38QA_UID1] call A38_fnc_supportTrust) == 54}, "DUPLICATE_NOT_PAID", ([A38QA_UID1] call A38_fnc_walletGet) - _credit2] call A38QA_check;

    // Empty ground
    private _empty = [];
    {
        private _p = _p2 getPos [1600, _x];
        if (count _empty == 0 && {!surfaceIsWater _p}
            && {count ((_p nearEntities [["CAManBase", "LandVehicle", "Ship"], 500]) select { (side group effectiveCommander _x) in [east, independent] }) == 0}) then { _empty = _p; };
    } forEach [0, 45, 90, 135, 180, 225, 270, 315];
    private _credit3 = [A38QA_UID2] call A38_fnc_walletGet;
    A38QA_MSGS = [];
    [_p2, "ARM", _empty, "", "TABLET"] call A38_fnc_supportReport;
    [{ call A38QA_rushAnswers; ["REPORT_NO", "ARM"] call A38QA_said }, 25] call A38QA_until;
    [["REPORT_NO", "ARM"] call A38QA_said, "EMPTY_GROUND_REFUSED", A38QA_MSGS] call A38QA_check;
    [([A38QA_UID2] call A38_fnc_walletGet) == _credit3 && {([A38QA_UID2] call A38_fnc_supportTrust) == 44}, "EMPTY_GROUND_MINUS_TRUST", [A38QA_UID2] call A38_fnc_supportTrust] call A38QA_check;
    [count A38_SUPPORT_TARGETS == 1, "EMPTY_GROUND_NO_TARGET"] call A38QA_check;

    // Points
    private _grid = mapGridPosition _p1;
    private _point = [_p1, "квадрат " + _grid, [], "RADIO"] call A38_fnc_supportPoint;
    [(_point select 1) == "GRID" && {((_point select 0) distance2D _p1) < 200}, "POINT_GRID", _point] call A38QA_check;
    [([_p1, "квадрат 999999", [], "RADIO"] call A38_fnc_supportPoint) select 1 == "BAD_GRID", "POINT_BAD_GRID"] call A38QA_check;
    private _named = [_p1, "по леоноре", [], "RADIO"] call A38_fnc_supportPoint;
    [(_named select 1) == "SECTOR", "POINT_SECTOR", _named] call A38QA_check;
    [([_p1, "ко мне", [], "RADIO"] call A38_fnc_supportPoint) select 1 == "SELF", "POINT_SELF"] call A38QA_check;
    [([_p1, "Удар по ЛЕОНОРЕ", [], "RADIO"] call A38_fnc_supportPoint) select 1 == "SECTOR", "POINT_SECTOR_CAPITALS"] call A38QA_check;
    [([_p1, "Сюда, срочно", [], "RADIO"] call A38_fnc_supportPoint) select 1 == "SELF", "POINT_SELF_CAPITAL"] call A38QA_check;
    [([_p1, "КВАДРАТ не помню", [], "RADIO"] call A38_fnc_supportPoint) select 1 == "BAD_GRID", "POINT_GRID_WORD_CAPITALS"] call A38QA_check;
    [([_p1, "", getPosATL _enemy, "TABLET"] call A38_fnc_supportPoint) select 1 == "MAP", "POINT_MAP"] call A38QA_check;
    [([_p1, "", [], "TABLET"] call A38_fnc_supportPoint) select 1 == "NONE", "POINT_NONE"] call A38QA_check;
    [_p1, getPosATL _enemy, getDir _p1, objNull] call A38_fnc_supportLook;
    private _look = [_p1, "", [], "TABLET"] call A38_fnc_supportPoint;
    [(_look select 1) == "LOOK", "POINT_LOOK", _look] call A38QA_check;

    // The radio way in: the panel calls this on the server by remote execution
    A38QA_MSGS = [];
    [A38QA_UID2] call A38QA_clearCooldown;
    A38_RADIO_COOLDOWN deleteAt A38QA_UID2;
    private _radioEnemy = [_p2, 150] call A38QA_openSpot;
    private _guest = [_radioEnemy, "O_Soldier_AR_F"] call A38QA_enemy;
    _guest allowDamage false;
    private _credit4 = [A38QA_UID2] call A38_fnc_walletGet;
    [_p2, "REPORT", 79.4, format ["вижу пехоту, квадрат %1", mapGridPosition _guest], [], objNull] remoteExecCall ["A38_fnc_sofRadioAction", 2];
    private _radioPaid = [{ call A38QA_rushAnswers; ([A38QA_UID2] call A38_fnc_walletGet) > _credit4 }, 25] call A38QA_until;
    [_radioPaid, "RADIO_REPORT_PAID", ([A38QA_UID2] call A38_fnc_walletGet) - _credit4] call A38QA_check;
    deleteVehicle _guest;

    // An aircraft seen in the sky: the sector of the look, not a point on the ground
    private _at = _p2 getPos [2400, 90];
    private _plane = createVehicle ["O_Plane_CAS_02_dynamicLoadout_F", [_at select 0, _at select 1, 500], [], 0, "FLY"];
    _plane setPosATL [_at select 0, _at select 1, 500];
    _plane setDir 0;
    _plane setVelocity [0, 120, 0];
    private _crewGroup = createVehicleCrew _plane;
    _crewGroup setCombatMode "BLUE";
    _crewGroup setBehaviour "CARELESS";
    _plane flyInHeight 500;
    _plane allowDamage false;
    [A38QA_UID2] call A38QA_clearCooldown;
    A38QA_MSGS = [];
    private _credit5 = [A38QA_UID2] call A38_fnc_walletGet;
    [_p2, getPosATL _plane, _p2 getDir _plane, objNull] call A38_fnc_supportLook;
    [_p2, "AIR", [], "", "TABLET"] call A38_fnc_supportReport;
    private _airPaid = [{ call A38QA_rushAnswers; ([A38QA_UID2] call A38_fnc_walletGet) > _credit5 }, 25] call A38QA_until;
    [_airPaid, "AIR_REPORT_PAID", format ["%1 credits, messages %2", ([A38QA_UID2] call A38_fnc_walletGet) - _credit5, A38QA_MSGS]] call A38QA_check;
    private _air = A38_SUPPORT_TARGETS select { (_x select 1) == "AIR" };
    [count _air == 1, "AIR_TARGET_LISTED", _air] call A38QA_check;
    { deleteVehicle _x; } forEach (crew _plane);
    deleteVehicle _plane;
    deleteVehicle _enemy;

    // Outside every relay, away from the radio operator
    private _far = (["C_ALICE"] call A38QA_sector) select S_POS;
    private _home = getPosATL _p2;
    _p2 setPosATL [_far select 0, _far select 1, 0];
    [([_p2] call A38_fnc_supportLink) isEqualTo [false, 1], "NO_LINK_OUTSIDE", [_p2] call A38_fnc_supportLink] call A38QA_check;
    A38QA_MSGS = [];
    [A38QA_UID2] call A38QA_clearCooldown;
    [_p2, "INF", _spot, "", "TABLET"] call A38_fnc_supportReport;
    [{ ["LINK", ""] call A38QA_said }, 12] call A38QA_until;
    [["LINK", ""] call A38QA_said, "LINK_LINE_SAID", A38QA_MSGS] call A38QA_check;
    _p2 setPosATL _home;
    private _team = (units group _p1) select { (_x getVariable ["A38_sofRole", ""]) == "Радист" };
    private _home1 = getPosATL _p1;
    { _x setPosATL [_far select 0, (_far select 1) + 5, 0]; } forEach _team;
    _p1 setPosATL [_far select 0, _far select 1, 0];
    [([_p1] call A38_fnc_supportLink) isEqualTo [true, 1.4], "LINK_THROUGH_RADIO_OPERATOR", [_p1] call A38_fnc_supportLink] call A38QA_check;
    { _x setPosATL _home1; } forEach _team;
    _p1 setPosATL _home1;

    // The INTRO beat has had its minute by now
    private _intro = [{ "INTRO" in ((call A38QA_act) select 8) }, 40] call A38QA_until;
    [_intro, "INTRO_PLAYED", (call A38QA_act) select 8] call A38QA_check;
};

A38QA_PURE = {
    private _caps1 = [A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, 1, 1] call A38_fnc_supportCaps;
    private _row = { params ["_caps", "_key"]; (_caps select { (_x select 0) == _key }) select 0 };
    (["caps stage 1", _caps1]) call A38QA_note;
    [(_caps1 apply { _x select 0 }) isEqualTo ["SQUAD", "ARMOR", "ARTY", "MLRS", "CAS", "INTERCEPT"], "CAPS_ORDER"] call A38QA_check;
    [(([_caps1, "ARMOR"] call _row) select 1) == 0 && {(([_caps1, "ARMOR"] call _row) select 3) == "NO_HEAVY"}, "CAPS_NO_ARMOR_STAGE_1", [_caps1, "ARMOR"] call _row] call A38QA_check;
    [(([_caps1, "MLRS"] call _row) select 1) == 0, "CAPS_NO_MLRS_STAGE_1", [_caps1, "MLRS"] call _row] call A38QA_check;
    [(([_caps1, "SQUAD"] call _row) select 1) == 1 && {(([_caps1, "SQUAD"] call _row) select 3) == ""}, "CAPS_SQUAD_STAGE_1", [_caps1, "SQUAD"] call _row] call A38QA_check;
    [(([_caps1, "CAS"] call _row) select 3) == "" && {(([_caps1, "INTERCEPT"] call _row) select 3) == ""}, "CAPS_AIR_FROM_PERTH", [_caps1, "CAS"] call _row] call A38QA_check;
    private _caps3 = [A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, 1, 3] call A38_fnc_supportCaps;
    [(([_caps3, "ARMOR"] call _row) select 1) >= 1 && {(([_caps3, "ARTY"] call _row) select 1) == 2} && {(([_caps3, "MLRS"] call _row) select 1) == 1} && {(([_caps3, "CAS"] call _row) select 1) == 2}, "CAPS_STAGE_3", _caps3] call A38QA_check;
    private _caps2 = [A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, 2, 5] call A38_fnc_supportCaps;
    [(([_caps2, "SQUAD"] call _row) select 1) == 2 && {(([_caps2, "CAS"] call _row) select 1) == 4} && {(([_caps2, "MLRS"] call _row) select 1) == 2}, "CAPS_PHASE_2", _caps2] call A38QA_check;
    private _cap = [_caps3, "ARTY"] call _row;
    private _ask = { params ["_ctx", ["_stock", 2], ["_key", "ARTY"], ["_row3", _cap]]; ([_key, _row3, _stock, A38_NOW + 100, A38_NOW, _ctx] call A38_fnc_supportDecide) select 1 };
    //            hasPoint inRange reach friendly confirmed populated perth trust neutral busy
    private _good = [true, true, true, 1e6, false, false, 0, 50, false, false];
    private _with = { params ["_i", "_v"]; private _c = +_good; _c set [_i, _v]; _c };
    [([_good] call _ask) == "OK", "DECIDE_OK"] call A38QA_check;
    [([[0, false] call _with] call _ask) == "NO_POINT", "DECIDE_NO_POINT"] call A38QA_check;
    [([[8, true] call _with] call _ask) == "NEUTRAL", "DECIDE_NEUTRAL"] call A38QA_check;
    [([[7, 10] call _with] call _ask) == "LOW_TRUST", "DECIDE_LOW_TRUST"] call A38QA_check;
    [([[1, false] call _with] call _ask) == "OUT_OF_RANGE", "DECIDE_OUT_OF_RANGE"] call A38QA_check;
    [([[3, 100] call _with] call _ask) == "DANGER_CLOSE", "DECIDE_DANGER_CLOSE"] call A38QA_check;
    [([[5, true] call _with] call _ask) == "CIVILIANS", "DECIDE_CIVILIANS"] call A38QA_check;
    [([[9, true] call _with] call _ask) == "BUSY", "DECIDE_BUSY"] call A38QA_check;
    [([_good, 0] call _ask) == "NO_STOCK", "DECIDE_NO_STOCK"] call A38QA_check;
    [([[6, 70] call _with, 1] call _ask) == "PRIORITY", "DECIDE_PRIORITY"] call A38QA_check;
    private _eta = ["ARTY", _cap, 0, A38_NOW + 100, A38_NOW, _good] call A38_fnc_supportDecide;
    [(_eta select 2) == 100, "DECIDE_ETA", _eta] call A38QA_check;
    [([[2, false] call _with, 1, "SQUAD", [_caps3, "SQUAD"] call _row] call _ask) == "NO_ROUTE", "DECIDE_NO_ROUTE"] call A38QA_check;

    [(["INF", "INF", 4, 1, 50, false] call A38_fnc_supportValue) isEqualTo [21, 1], "VALUE_INF", ["INF", "INF", 4, 1, 50, false] call A38_fnc_supportValue] call A38QA_check;
    [((["AD", "INF", 4, 1, 50, false] call A38_fnc_supportValue) select 0) == 13, "VALUE_MISMATCH", ["AD", "INF", 4, 1, 50, false] call A38_fnc_supportValue] call A38QA_check;
    [(["INF", "INF", 4, 1, 50, true] call A38_fnc_supportValue) isEqualTo [0, 0], "VALUE_DUPLICATE"] call A38QA_check;
    [((["AD", "AD", 9, 1, 100, false] call A38_fnc_supportValue) select 0) == 70, "VALUE_CAP", ["AD", "AD", 9, 1, 100, false] call A38_fnc_supportValue] call A38QA_check;
    private _low = ["INF", "INF", 0, 0, 0, false] call A38_fnc_supportValue;
    [(_low select 0) == 10, "VALUE_FLOOR", _low] call A38QA_check;

    // Refused on the real path at stage 1
    private _p1 = A38QA_P1;
    private _leo = (["W_LEONORA"] call A38QA_sector) select S_POS;
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    [_p1, "ARTY", _leo getPos [2500, 90], "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["NEUTRAL", "ARTY"] call A38QA_said }, 12] call A38QA_until;
    [["NEUTRAL", "ARTY"] call A38QA_said, "NEUTRAL_REFUSED_STAGE_1", A38QA_MSGS] call A38QA_check;
    A38QA_MSGS = [];
    [A38QA_UID2] call A38QA_clearCooldown;
    [A38QA_P2, "ARMOR", _leo getPos [1500, 90], "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["NO_HEAVY", "ARMOR"] call A38QA_said }, 12] call A38QA_until;
    [["NO_HEAVY", "ARMOR"] call A38QA_said, "NO_HEAVY_REFUSED_STAGE_1", A38QA_MSGS] call A38QA_check;

    // A kill of a calm soldier by the GUR group counts as the first shot, and the rule then pays nothing.
    private _calm = [(getPosATL _p1) getPos [40, 45]] call A38QA_enemy;
    private _shooter = (units group _p1) select { _x != _p1 } select 0;
    sleep 1;
    _calm setDamage [1, true, _shooter, _shooter];
    private _shot = [{ ((call A38QA_act) select 3) == 1 }, 15] call A38QA_until;
    [_shot, "FIRST_SHOT_COUNTED", (call A38QA_act) select 3] call A38QA_check;
    private _beat = [{ call A38QA_flushBeats; "FIRST_SHOT" in ((call A38QA_act) select 8) }, 20] call A38QA_until;
    [_beat, "FIRST_SHOT_BEAT", (call A38QA_act) select 8] call A38QA_check;
    // Back to clean hands, the bonus of stage 3 is checked later
    isNil { (call A38QA_act) set [3, 0]; };
    sleep 6;
    isNil { (call A38QA_act) set [3, 0]; };

    // Live functions that only clients and the MACS bridge reach
    if (isNil "A38_MACS_ORDERS") then { A38_MACS_ORDERS = createHashMap; };
    if (isNil "A38_MACS_REQUESTS") then { A38_MACS_REQUESTS = []; };
    if (isNil "A38_RP_STORY") then { A38_RP_STORY = []; };
    private _hq = [_p1, objNull, "", [], "HQ"] call A38_fnc_rpContext;
    private _kv = _hq select 0;
    private _situation = _kv select ((_kv find "situation") + 1);
    private _story = _kv select ((_kv find "story") + 1);
    [(_hq select 1) isEqualTo ["HQ_MARK", "HQ_REPORT", "HQ_SQUAD", "HQ_ARMOR", "HQ_ARTY", "HQ_MLRS", "HQ_CAS", "HQ_INTERCEPT"], "RP_HQ_8_COMMANDS", _hq select 1] call A38QA_check;
    forceUnicode 1;
    [count _situation == 6 && {(_situation findIf { count _x > 150 }) < 0}, "RP_HQ_SITUATION", _situation apply { count _x }] call A38QA_check;
    [count _story == 4, "RP_HQ_STORY", count _story] call A38QA_check;
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    [_p1, objNull, [], "HQ_REPORT", "", "", "radio", "HQ", "вижу пехоту ко мне"] call A38_fnc_macsRp;
    [{ (A38_SUPPORT_COOLDOWN getOrDefault ["R:" + A38QA_UID1, 0]) > diag_tickTime }, 3] call A38QA_until;
    [(A38_SUPPORT_COOLDOWN getOrDefault ["R:" + A38QA_UID1, 0]) > diag_tickTime, "MACS_HQ_REPORT_QUEUED"] call A38QA_check;

    // The service of the tablet takes men from the same donors
    A38QA_MSGS = [];
    [A38QA_P2, "SQUAD"] remoteExecCall ["A38_fnc_playerService", 2];
    [{ "Отделение прибыло." in A38QA_MSGS }, 8] call A38QA_until;
    [("Отделение прибыло." in A38QA_MSGS), "PLAYER_SERVICE_SQUAD", A38QA_MSGS] call A38QA_check;
};

A38QA_STAGE1 = {
    private _p1 = A38QA_P1;
    [_p1, "A38-ACT-SHARDS"] call A38QA_objectOp;
    private _id = "A38-ACT-CONSUL";
    [_p1, _id] call A38QA_accept;
    private _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [150, 200]] call A38QA_move;
    private _made = [{ count (([_id] call A38QA_scene) getOrDefault ["people", []]) == 1 }, 20] call A38QA_until;
    private _scene = [_id] call A38QA_scene;
    private _people = _scene getOrDefault ["people", []];
    [_made, "EVAC_PERSON_CREATED", _scene getOrDefault ["pos", []]] call A38QA_check;
    [{ count (_scene getOrDefault ["people", []]) == 1 && {((getPosATL ((_scene get "people") select 0)) select 2) < 2} }, 3] call A38QA_until;
    if (!_made) exitWith {};
    private _person = _people select 0;
    _person allowDamage false;
    [(_person getVariable ["A38_sofEvac", false]) && {(_person getVariable ["A38_sofEvacName", ""]) == "Тарас Литвин"} && {(_person getVariable ["A38_sofOp", ""]) == _id}, "EVAC_PERSON_FLAGS", name _person] call A38QA_check;
    [!(_person checkAIFeature "MOVE"), "EVAC_WAITS_IN_PLACE"] call A38QA_check;
    [_p1, (getPosATL _person) getPos [3, 90]] call A38QA_move;
    sleep 0.5;
    [_p1, _person] call A38_fnc_sofInteract;
    private _data = _op select OP_DATA;
    [(_data select 1) == 1 && {count (_data select 2) == 3} && {(_data select 3) == A38QA_UID1}, "EVAC_TAKEN", _data select [1, 3]] call A38QA_check;
    private _joined = [{ group _person == group _p1 }, 12] call A38QA_until;
    [_joined, "EVAC_JOINSILENT", [group _person, group _p1]] call A38QA_check;
    [_person checkAIFeature "MOVE" && {side group _person == west}, "EVAC_FREE_TO_WALK", side group _person] call A38QA_check;
    [leader group _p1 == _p1, "EVAC_LEADER_STAYS"] call A38QA_check;
    private _radio = (units group _p1) select { (_x != _p1) && {!(_x getVariable ["A38_sofEvac", false])} };
    [!(_person in _radio), "EVAC_NOT_IN_RADIO_ROSTER"] call A38QA_check;
    private _ctx = [_p1, _person, "subordinate", ["FOLLOW"], "SQUAD"] call A38_fnc_rpContext;
    [(_ctx select 1) isEqualTo [], "RP_EVAC_NO_ACTIONS", _ctx select 1] call A38QA_check;
    private _sqd = [_p1, objNull, "", [], "HQ"] call A38_fnc_rpContext;
    private _status = (_sqd select 0) select (((_sqd select 0) find "story") + 1);
    [((_status select 0) find "гражданских при группе 1") >= 0, "RP_COUNTS_CIVILIAN_APART", _status select 0] call A38QA_check;
    // The walk is 2000 km of nothing for this test, the arrival is what matters.
    private _dest = _data select 2;
    [_p1, _dest] call A38QA_move;
    _person setPosATL [_dest select 0, (_dest select 1) + 3, 0];
    [_id, _person, _data, _p1] spawn {
        params ["_opId", "_who", "_row", "_lead"];
        for "_i" from 1 to 10 do {
            private _now = [_opId] call A38QA_scene;
            diag_log text format ["[A38][ACT1] INFO EVACWATCH %1 m from dest, leader %2 m, alive %3, group same %4, vehicle %5, row %6, same row %7, ops with id %8, scene %9, people %10, same person %11, closing %12, sticky %13, seen %14 s ago, state %15, scenes %16",
                round (_who distance2D (_row select 2)), round (_lead distance2D (_row select 2)), alive _who, group _who == group _lead, typeOf objectParent _who, _row select [0, 5],
                (([_opId] call A38QA_op) param [OP_DATA, []]) isEqualTo _row, { (_x select OP_ID) == _opId } count A38_OPS, count _now > 0, count (_now getOrDefault ["people", []]),
                _who in (_now getOrDefault ["people", []]), _now getOrDefault ["closing", "-"], _now getOrDefault ["sticky", "-"], round (diag_tickTime - (_now getOrDefault ["seenAt", 0])), [_opId] call A38QA_opState, keys A38_SOFOPS_SCENES];
            sleep 3;
        };
    };
    private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 20] call A38QA_until;
    [_won, "SUCCEEDED_CONSUL", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    [(_data param [9, []]) isEqualTo [A38QA_UID1], "EVAC_REWARD_NEAR_SCENE", _data param [9, []]] call A38QA_check;
    private _stage2 = [{ (call A38QA_stage) == 2 }, 15] call A38QA_until;
    [_stage2, "STAGE_2_REACHED", call A38QA_act] call A38QA_check;
    [(["A38-ACT-EYES"] call A38QA_opState) == "EXPIRED", "UNACCEPTED_OP_EXPIRES_WITH_STAGE", ["A38-ACT-EYES"] call A38QA_opState] call A38QA_check;
    [{ (["A38-ACT-NORTHSHORE"] call A38QA_opState) == "ACTIVE" }, 15] call A38QA_until;
    private _north = ["A38-ACT-NORTHSHORE"] call A38QA_op;
    [count _north > 0 && {((_north select OP_DESC) find "Роман Ткач") >= 0}, "STAGE_2_OP_OFFERED", _north param [OP_TITLE, ""]] call A38QA_check;
    // People of a finished scene go back to being civilians and go away when nobody sees them.
    private _gone = [{ isNull _person || {side group _person == civilian} }, 15] call A38QA_until;
    [_gone, "EVAC_RELEASED_AFTER_SUCCESS", side group _person] call A38QA_check;
    private _home2 = getPosATL A38QA_P2;
    [_p1, (getPosATL _p1) getPos [1500, 180]] call A38QA_move;
    [A38QA_P2, _home2 getPos [1500, 0]] call A38QA_move;
    private _deleted = [{ isNull _person }, 20] call A38QA_until;
    [_deleted, "EVAC_PERSON_REMOVED_UNSEEN"] call A38QA_check;
    [A38QA_P2, _home2] call A38QA_move;
};

A38QA_STAGE2 = {
    [2] call A38QA_needStage;
    private _p1 = A38QA_P1;
    private _id = "A38-ACT-NORTHSHORE";
    [{ count ([_id] call A38QA_op) > 0 }, 15] call A38QA_until;
    [_p1, _id] call A38QA_accept;
    private _op = [_id] call A38QA_op;
    private _origin = _op select OP_POS;
    [_p1, _origin getPos [250, 180]] call A38QA_move;
    private _made = [{ count (([_id] call A38QA_scene) getOrDefault ["people", []]) == 3 }, 20] call A38QA_until;
    private _scene = [_id] call A38QA_scene;
    private _people = _scene getOrDefault ["people", []];
    [_made, "HOT_PEOPLE_3", _people apply { _x getVariable ["A38_sofEvacName", ""] }] call A38QA_check;
    if (!_made) exitWith {};
    [{ ((_people select 2) getVariable ["A38_sofOp", ""]) == _id && {count (_scene getOrDefault ["slots", []]) == 3} }, 8] call A38QA_until;
    sleep 1;
    [(_people findIf { ((getPosATL _x) select 2) >= 2 }) < 0, "HOT_PEOPLE_ON_THE_GROUND", _people apply { round (((getPosATL _x) select 2) * 10) / 10 }] call A38QA_check;
    (format ["people wait at %1, nearest house %2", _scene get "spot", typeOf nearestBuilding (_people select 0)]) call A38QA_note;
    { _x allowDamage false; } forEach _people;
    [{ count (_scene get "vehicles") >= 1 }, 10] call A38QA_until;
    private _trucks = _scene get "vehicles";
    private _spot = _scene get "spot";
    [count _trucks == 1 && {((_trucks select 0) distance2D _spot) < 520}, "HOT_TRUCK_READY", _trucks apply { [typeOf _x, round (_x distance2D _spot)] }] call A38QA_check;

    // What falls on the town: groups out of sight, shells and an OSPD flight
    private _waves = [{ count (_scene get "groups") >= 1 }, 25] call A38QA_until;
    [_waves, "HOT_FIRST_WAVE", count (_scene get "men")] call A38QA_check;
    private _men = _scene get "men";
    private _far = _men findIf { (_x distance2D _p1) < 800 };
    [_far < 0, "HOT_WAVE_OUT_OF_SIGHT", _men apply { round (_x distance2D _p1) }] call A38QA_check;
    private _grp = (_scene get "groups") param [0, grpNull];
    [(_grp getVariable ["A38_hostile", false]) && {side _grp == independent} && {combatMode _grp == "RED"}, "HOT_WAVE_HOSTILE", [side _grp, combatMode _grp, behaviour leader _grp]] call A38QA_check;
    private _flight = [{ ({ (_x select 0) == "FLIGHT" } count A38_WORLD_ASSETS) > 0 }, 30] call A38QA_until;
    [_flight, "HOT_FLIGHT_OSPD", A38_WORLD_ASSETS apply { [_x select 0, typeOf (_x select 1)] }] call A38QA_check;
    private _shells = [{ ({ (_x select 0) == "SCENE" } count A38QA_SHELLS) >= 1 }, 45] call A38QA_until;
    [_shells, "HOT_SHELLS_FALL", { (_x select 0) == "SCENE" } count A38QA_SHELLS] call A38QA_check;
    private _second = [{ (_scene getOrDefault ["sent", 0]) >= 2 }, 80] call A38QA_until;
    [_second, "HOT_SECOND_WAVE", _scene getOrDefault ["sent", 0]] call A38QA_check;
    [count (_scene get "men") <= 16, "HOT_LIMIT_16", count (_scene get "men")] call A38QA_check;

    private _lead = _people select 0;
    [_p1, (getPosATL _lead) getPos [3, 0]] call A38QA_move;
    sleep 0.5;
    [_p1, _lead] call A38_fnc_sofInteract;
    private _data = _op select OP_DATA;
    private _joined = [{ (_people findIf { group _x != group _p1 }) < 0 }, 12] call A38QA_until;
    [_joined, "HOT_ALL_THREE_JOINED", _people apply { str group _x }] call A38QA_check;

    private _truck = _trucks select 0;
    _truck setPosATL ((getPosATL _p1) getPos [10, 90]);
    _truck setVectorUp [0, 0, 1];
    _truck allowDamage false;
    _p1 moveInDriver _truck;
    // The order to board is the scene's. Obeying it is not testable here: the leader of this group is an AI
    // and in combat an AI leader orders his men out again. A human leader does not.
    private _ordered = [{ ({ (assignedVehicleRole _x) isEqualTo ["cargo"] } count _people) >= 1 }, 30] call A38QA_until;
    [_ordered, "HOT_BOARD_ORDER_GIVEN", _people apply { [assignedVehicleRole _x, currentCommand _x] }] call A38QA_check;
    private _seated = [{
        { if (isNull objectParent _x) then { _x moveInCargo _truck; }; } forEach _people;
        ({ objectParent _x == _truck } count _people) == 3
    }, 6] call A38QA_until;
    [_seated, "HOT_TRUCK_HOLDS_ALL_THREE", format ["%1, free cargo seats %2", _people apply { !isNull objectParent _x }, _truck emptyPositions "Cargo"]] call A38QA_check;
    // Nobody at the wheel: the scene takes them out again, then they go back in.
    moveOut _p1;
    private _exit = [{ (_people findIf { (currentCommand _x) == "GET OUT" || {isNull objectParent _x} }) >= 0 }, 25] call A38QA_until;
    [_exit, "HOT_EXIT_ORDER_GIVEN", _people apply { [isNull objectParent _x, currentCommand _x] }] call A38QA_check;
    _p1 moveInDriver _truck;
    { if (isNull objectParent _x) then { _x moveInCargo _truck; }; } forEach _people;

    private _engaged = [{ (call A38QA_act) select 10 }, 100] call A38QA_until;
    [_engaged, "S2_ENGAGED_FROM_THE_FIGHT", (call A38QA_act) select 10] call A38QA_check;
    if (!_engaged) then { A38_ACT_ENGAGED_REQ = true; [{ (call A38QA_act) select 10 }, 12] call A38QA_until; };

    private _dest = _data select 2;
    _truck setPosATL [_dest select 0, _dest select 1, 0];
    // The AI leader may have sent someone out again: on foot the same point counts, closer.
    private _carried = [{
        { if (isNull objectParent _x && {(_x distance2D _dest) > 30}) then { _x setPosATL [(_dest select 0) + 6, _dest select 1, 0]; }; } forEach _people;
        ([_id] call A38QA_opState) == "SUCCEEDED"
    }, 25] call A38QA_until;
    [_carried, "SUCCEEDED_NORTHSHORE", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    private _stage3 = [{ (call A38QA_stage) == 3 }, 15] call A38QA_until;
    [_stage3, "STAGE_3_REACHED", (call A38QA_act) select [0, 3]] call A38QA_check;

    private _spent = [{ (_people findIf { !isNull objectParent _x && {alive _x} }) < 0 }, 25] call A38QA_until;
    [_spent, "HOT_PEOPLE_OUT_OF_THE_TRUCK", _people apply { [isNull objectParent _x, str side group _x] }] call A38QA_check;
    moveOut _p1;
    sleep 1;
    // Their destination is at the base: nobody may stand there while they go.
    private _base2 = getMarkerPos "A38_base";
    [_p1, _base2 getPos [1500, 0]] call A38QA_move;
    private _home2 = getPosATL A38QA_P2;
    [A38QA_P2, _base2 getPos [1500, 180]] call A38QA_move;
    private _cleared = [{ (_people + (_scene get "men")) findIf { !isNull _x } < 0 }, 40] call A38QA_until;
    [_cleared, "HOT_SCENE_REMOVED", { !isNull _x } count (_people + (_scene get "men"))] call A38QA_check;
    [A38QA_P2, _home2] call A38QA_move;
    [_p1, _base2 getPos [20, 90]] call A38QA_move;
};

A38QA_STAGE3FACTS = {
    [3] call A38QA_needStage;
    private _act = call A38QA_act;
    [A38_ACT_FORBIDDEN isEqualTo ["W_PERTH"], "FORBIDDEN_STAGE_3", A38_ACT_FORBIDDEN] call A38QA_check;
    [A38_ACT_PINNED isEqualTo [], "PINNED_STAGE_3", A38_ACT_PINNED] call A38QA_check;
    private _hold = A38_FORMATIONS select { (_x select F_CMD) == "UA_HOLD" };
    [count _hold == 0, "UA_INSTRUCTORS_RELEASED", count _hold] call A38QA_check;
    private _qrf = ((call A38QA_west) select C_ARRIVALS) select { (_x param [5, ""]) == "QRF1" };
    [count _qrf == 0 || {((_qrf select 0) select 0) <= A38_NOW + 4800 + 1}, "QRF1_BROUGHT_FORWARD", _qrf] call A38QA_check;
    if ((_act select 3) == 0 && {"A38-ACT-CONSUL" in (_act select 5)}) then {
        private _bonus = [{ ([A38QA_UID1] call A38_fnc_walletGet) >= 1650 }, 5] call A38QA_until;
        [_bonus, "CLEAN_HANDS_BONUS_150", [A38QA_UID1] call A38_fnc_walletGet] call A38QA_check;
    };
};

A38QA_SUPPORT = {
    [3] call A38QA_needStage;
    private _p1 = A38QA_P1;
    private _p2 = A38QA_P2;
    private _base = getMarkerPos "A38_base";
    [_p1, _base getPos [20, 90]] call A38QA_move;
    [_p2, _base getPos [20, 270]] call A38QA_move;
    private _leo = (["W_LEONORA"] call A38QA_sector) select S_POS;
    private _t1 = _leo getPos [2600, 90];
    private _t2 = _leo getPos [2600, 180];
    private _t3 = _leo getPos [7000, 45];
    private _g1 = _leo getPos [2300, 300];
    [!surfaceIsWater _t1 && {!surfaceIsWater _t2} && {!surfaceIsWater _t3} && {!surfaceIsWater _g1}, "STRIKE_SITES_ON_LAND", [_t1, _t2, _t3, _g1]] call A38QA_check;
    private _perth = ["W_PERTH"] call A38QA_sector;
    (format ["supply of Perth %1, stage %2", round (_perth select S_SUPPLY), call A38QA_stage]) call A38QA_note;
    // The rockets need 40: the first strategic ticks eat the supply of Perth and it comes back later.
    if ((_perth select S_SUPPLY) < 45) then { _perth set [S_SUPPLY, 60]; };
    ["ARTY", 2] call A38QA_stock;
    ["MLRS", 1] call A38QA_stock;
    ["CAS", 2] call A38QA_stock;
    ["INTERCEPT", 2] call A38QA_stock;
    ["SQUAD", 1] call A38QA_stock;
    ["ARMOR", 2] call A38QA_stock;
    sleep 6;
    private _left = { params ["_key"]; (((A38_EXT get "SUPPORT") select 0) select { (_x select 0) == _key }) select 0 select 1 };

    // Aircraft first, so the rest of the section is the time they must stay alive.
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    private _casTarget = [_t3] call A38QA_enemy;
    [_p1, "CAS", _t3, "", "TABLET"] call A38_fnc_supportRequest;
    private _cas = [{ (A38_SUPPORT_AIR findIf { (_x select 0) == "CAS" }) >= 0 }, 12] call A38QA_until;
    private _casRow = if (_cas) then { A38_SUPPORT_AIR select (A38_SUPPORT_AIR findIf { (_x select 0) == "CAS" }) } else { [] };
    [_cas, "CAS_GRANTED", A38QA_MSGS] call A38QA_check;
    private _casVeh = _casRow param [1, objNull];
    private _casBorn = diag_tickTime;
    [_casVeh, "CAS"] call A38QA_watchAir;
    [alive _casVeh && {(toLower typeOf _casVeh) find "cas" >= 0} && {side group driver _casVeh == west}, "CAS_AIRCRAFT", typeOf _casVeh] call A38QA_check;
    private _assets = A38_WORLD_ASSETS select { (_x select 1) == _casVeh };
    [count _assets == 1 && {((_assets select 0) param [7, false]) isEqualTo true}, "CAS_ASSET_MARKED_SUPPORT", count (_assets param [0, []])] call A38QA_check;
    [combatMode group driver _casVeh == "RED" && {(behaviour driver _casVeh) == "COMBAT"}, "CAS_RED_COMBAT", [combatMode group driver _casVeh, behaviour driver _casVeh]] call A38QA_check;

    A38QA_MSGS = [];
    [A38QA_UID2] call A38QA_clearCooldown;
    [_p2, "INTERCEPT", _t3 getPos [1500, 0], "", "TABLET"] call A38_fnc_supportRequest;
    private _int = [{ (A38_SUPPORT_AIR findIf { (_x select 0) == "INTERCEPT" }) >= 0 }, 12] call A38QA_until;
    private _intRow = if (_int) then { A38_SUPPORT_AIR select (A38_SUPPORT_AIR findIf { (_x select 0) == "INTERCEPT" }) } else { [] };
    private _intVeh = _intRow param [1, objNull];
    [_intVeh, "INTERCEPT"] call A38QA_watchAir;
    [_int, "INTERCEPT_GRANTED", A38QA_MSGS] call A38QA_check;
    [alive _intVeh && {(typeOf _intVeh) in (A38_WORLD_FIGHTERS select 0)}, "INTERCEPT_AIRCRAFT", typeOf _intVeh] call A38QA_check;
    [count A38_SUPPORT_CAP == 2 && {(A38_SUPPORT_CAP select 1) > diag_tickTime + 200}, "INTERCEPT_CAP", A38_SUPPORT_CAP] call A38QA_check;

    // Shells
    private _arty = [_t1] call A38QA_strikeTarget;
    private _mlrs = [_t2] call A38QA_strikeTarget;
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    private _stock = ["ARTY"] call _left;
    [_p1, "ARTY", _t1, "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["ACCEPT", "ARTY"] call A38QA_said }, 12] call A38QA_until;
    [["ACCEPT", "ARTY"] call A38QA_said, "ARTY_GRANTED", A38QA_MSGS] call A38QA_check;
    [(["ARTY"] call _left) == _stock - 1, "ARTY_STOCK_TAKEN", ["ARTY"] call _left] call A38QA_check;
    [A38QA_UID2] call A38QA_clearCooldown;
    A38QA_MSGS = [];
    [_p2, "MLRS", _t2, "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["ACCEPT", "MLRS"] call A38QA_said }, 12] call A38QA_until;
    [["ACCEPT", "MLRS"] call A38QA_said, "MLRS_GRANTED", A38QA_MSGS] call A38QA_check;

    // Ground elements from the same players, so one each
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    private _power = A38_FORMATIONS apply { [_x select F_ID, _x select F_STR] };
    [_p1, "SQUAD", _g1, "", "TABLET"] call A38_fnc_supportRequest;
    private _squad = [{ (A38_SUPPORT_GROUND findIf { (_x select 1) == "SQUAD" }) >= 0 }, 12] call A38QA_until;
    [_squad, "SQUAD_GRANTED", A38QA_MSGS] call A38QA_check;
    A38QA_MSGS = [];
    [A38QA_UID2] call A38QA_clearCooldown;
    [_p2, "ARMOR", _g1 getPos [300, 90], "", "TABLET"] call A38_fnc_supportRequest;
    private _armor = [{ (A38_SUPPORT_GROUND findIf { (_x select 1) == "ARMOR" }) >= 0 }, 12] call A38QA_until;
    private _armorBorn = diag_tickTime;
    [_armor, "ARMOR_GRANTED", A38QA_MSGS] call A38QA_check;
    private _row = { params ["_key"]; private _i = A38_SUPPORT_GROUND findIf { (_x select 1) == _key }; if (_i < 0) then { [] } else { A38_SUPPORT_GROUND select _i } };
    private _sq = ["SQUAD"] call _row;
    private _ar = ["ARMOR"] call _row;
    [count (_sq param [4, []]) == 8 && {count (_sq param [3, []]) >= 1}, "SQUAD_SPAWNED", [count (_sq param [4, []]), (_sq param [3, []]) apply { typeOf _x }]] call A38QA_check;
    [(((_sq param [4, []]) findIf { isNull objectParent _x }) < 0), "SQUAD_MOUNTED", ((_sq param [4, []]) apply { isNull objectParent _x })] call A38QA_check;
    [count (_ar param [4, []]) >= 1 && {side (_ar param [2, grpNull]) == west}, "ARMOR_SPAWNED", (_ar param [3, []]) apply { typeOf _x }] call A38QA_check;
    private _paid = 0;
    {
        private _i = _power findIf { (_x select 0) == ((A38_FORMATIONS select _forEachIndex) select F_ID) };
        if (_i >= 0) then { _paid = _paid + (((_power select _i) select 1) - ((A38_FORMATIONS select _forEachIndex) select F_STR)); };
    } forEach A38_FORMATIONS;
    (format ["donors paid about %1 F_STR for SQUAD and ARMOR", _paid]) call A38QA_note;

    // One ground support per player, two per server
    A38QA_MSGS = [];
    ["ARMOR", 1] call A38QA_stock;
    [A38QA_UID1] call A38QA_clearCooldown;
    [_p1, "ARMOR", _g1, "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["BUSY", "ARMOR"] call A38QA_said }, 12] call A38QA_until;
    [["BUSY", "ARMOR"] call A38QA_said, "GROUND_LIMIT_PER_PLAYER", A38QA_MSGS] call A38QA_check;

    private _squadStart = (_sq param [3, [objNull]]) select 0;
    private _armorStart = (_ar param [3, [objNull]]) select 0;
    private _from1 = getPosATL _squadStart;
    private _from2 = getPosATL _armorStart;
    [_squadStart, "SQUAD", _g1] call A38QA_watchGround;
    [_armorStart, "ARMOR", _g1 getPos [300, 90]] call A38QA_watchGround;

    // Time for the shells, the aircraft and the road
    private _fired = [{ ({ (_x select 0) == "ARTY" } count A38QA_SHELLS) >= 6 && {({ (_x select 0) == "MLRS" } count A38QA_SHELLS) >= 12} }, 110] call A38QA_until;
    sleep 12;
    ["ARTY", "Sh_155mm_AMOS", 6, 60, _arty] call A38QA_shellReport;
    ["MLRS", "R_230mm_fly", 12, 110, _mlrs] call A38QA_shellReport;

    private _wait = (_casBorn + 110) - diag_tickTime;
    if (_wait > 0) then { sleep _wait; };
    private _armorWait = (_armorBorn + 170) - diag_tickTime;
    if (_armorWait > 0) then { sleep _armorWait; };
    private _moved1 = _squadStart distance2D _from1;
    private _moved2 = _armorStart distance2D _from2;
    [_moved1 > 30, "SQUAD_MOVES", format ["%1 m of the way, %2 km/h", round _moved1, round speed _squadStart]] call A38QA_check;
    [!isNull _armorStart && {_moved2 > 100}, "ARMOR_MOVES", format ["%1 m of the way, %2 km/h", round _moved2, round speed _armorStart]] call A38QA_check;

    // The director must not remove them: destroyed by the war is another matter, the log says who did it.
    [!isNull _casVeh, "CAS_NOT_DELETED_EARLY", format ["alive %1 after %2 s, %3 m from the point, height %4", alive _casVeh, round (diag_tickTime - _casBorn), round (_casVeh distance2D _t3), round ((getPosATL _casVeh) select 2)]] call A38QA_check;
    [!isNull _intVeh, "INTERCEPT_NOT_DELETED_EARLY", format ["alive %1, %2 m, height %3", alive _intVeh, round (_intVeh distance2D _t3), round ((getPosATL _intVeh) select 2)]] call A38QA_check;
    private _onStation = [{ (A38_SUPPORT_AIR findIf { !(_x select 6) }) < 0 }, 40] call A38QA_until;
    [_onStation, "AIRCRAFT_ON_STATION", A38_SUPPORT_AIR apply { [_x select 0, _x select 6, round ((_x select 1) distance2D (_x select 3))] }] call A38QA_check;

    // Their time is up: the row goes, the group gets a way out
    A38QA_MSGS = [];
    isNil { { _x set [4, 0]; } forEach A38_SUPPORT_AIR; };
    [{ count A38_SUPPORT_AIR == 0 }, 12] call A38QA_until;
    [count A38_SUPPORT_AIR == 0, "AIRCRAFT_LEAVE_WHEN_DONE", A38QA_MSGS] call A38QA_check;
    if (alive _casVeh) then {
        [(waypoints group driver _casVeh) findIf { waypointType _x == "MOVE" } >= 0, "AIRCRAFT_FLY_OFF", waypoints group driver _casVeh] call A38QA_check;
    };

    // These two come after the aircraft: the director takes those away 340 s after their start.
    private _marching = { params ["_kind"]; (A38_SUPPORT_GROUND findIf { (_x select 1) == _kind && {!(_x select 7)} && {((_x select 12) select 0) == "MARCH"} }) >= 0 };
    // Contact and back: an enemy the element knows of, then none for 60 s.
    private _who = ["SQUAD", "ARMOR"] select (["ARMOR"] call _marching);
    if ([_who] call _marching) then {
        private _mine = [_who] call _row;
        private _head = ((_mine select 4) select { alive _x }) select 0;
        private _spot = (getPosATL _head) getPos [300, _head getDir (_mine select 6)];
        private _foe = [[_spot select 0, _spot select 1, 0]] call A38QA_enemy;
        _foe allowDamage false;
        _head reveal [_foe, 4];
        private _toFight = [{ ((([_who] call _row) param [12, ["", 0]]) select 0) == "FIGHT" }, 15] call A38QA_until;
        [_toFight, "CONTACT_TURNS_MARCH_INTO_FIGHT", format ["%1, %2, %3, %4", _who, behaviour _head, combatMode group _head, speedMode group _head]] call A38QA_check;
        [combatMode group _head == "RED" && {speedMode group _head == "FULL"}, "FIGHT_ORDERS_GIVEN", [combatMode group _head, speedMode group _head]] call A38QA_check;
        deleteVehicle _foe;
        private _calm = diag_tickTime;
        private _toMarch = [{ ((([_who] call _row) param [12, ["", 0]]) select 0) == "MARCH" }, 130] call A38QA_until;
        [_toMarch, "QUIET_RETURNS_TO_MARCH", format ["%1 s later, %2, %3, %4", round (diag_tickTime - _calm), behaviour _head, combatMode group _head, speedMode group _head]] call A38QA_check;
        [!_toMarch || {diag_tickTime - _calm >= 50}, "MARCH_NOT_BEFORE_60_S", round (diag_tickTime - _calm)] call A38QA_check;
    } else {
        "contact test skipped: no element on the march at this moment" call A38QA_note;
    };

    // A vehicle that stopped on the way and that nobody sees goes on from the road ahead.
    if (alive _armorStart && {["ARMOR"] call _marching}) then {
        private _parked = getPosATL _armorStart;
        _armorStart setFuel 0;
        private _jumped = [{ (_armorStart distance2D _parked) > 120 }, 95] call A38QA_until;
        [_jumped, "STUCK_ARMOR_GOES_ON", format ["%1 m from where it stopped", round (_armorStart distance2D _parked)]] call A38QA_check;
        _armorStart setFuel 1;
    } else {
        "stuck test skipped: the armour is not on the march at this moment" call A38QA_note;
    };

    // Virtual effect of a strike on the formations
    private _victims = A38_FORMATIONS select { (_x select F_ALIVE) && {(_x select F_SIDE) != SIDE_W} && {!(_x select F_PHYS)} && {(_x select F_STR) > 2} };
    private _f = _victims select 0;
    private _str = _f select F_STR;
    private _town = (["W_LEONORA"] call A38QA_sector) select S_ID;
    private _civil = A38_POLITICS select P_CIVIL;
    A38_SUPPORT_QUEUE pushBack ["EFFECT", 0, "ARTY", +(_f select F_POS), false, _town];
    private _hit = [{ (_f select F_STR) < _str }, 12] call A38QA_until;
    [_hit && {(A38_POLITICS select P_CIVIL) < _civil}, "VIRTUAL_EFFECT", format ["%1 -> %2, civil %3 -> %4", _str, _f select F_STR, _civil, A38_POLITICS select P_CIVIL]] call A38QA_check;

    // Arrival and the way home of the ground elements
    A38QA_MSGS = [];
    private _squadRow = ["SQUAD"] call _row;
    private _squadAlive = (_squadRow param [4, []]) select { alive _x };
    if (count _squadAlive > 0 && {!(_squadRow select 7)}) then {
        // On foot or in the truck, whichever it is by now.
        (vehicle (_squadAlive select 0)) setPosATL ((_g1 getPos [120, 0]) vectorAdd [0, 0, 0]);
        private _here = [{ (["ARRIVED", "SQUAD"] call A38QA_said) }, 12] call A38QA_until;
        [_here, "SQUAD_ARRIVED_SAID", A38QA_MSGS] call A38QA_check;
    } else {
        "the squad was at the point by itself or is gone: nothing to place" call A38QA_note;
    };
    // The way home shows only with someone near: alone it is removed on the spot, as it should be.
    private _going = ["SQUAD", "ARMOR"] select ((A38_SUPPORT_GROUND findIf { (_x select 1) == "ARMOR" }) >= 0);
    private _watched = [_going] call _row;
    private _home2 = getPosATL _p2;
    if (count _watched > 0 && {count ((_watched select 4) select { alive _x }) > 0}) then {
        private _head2 = ((_watched select 4) select { alive _x }) select 0;
        [_p2, (getPosATL _head2) getPos [800, random 360]] call A38QA_move;
        isNil { _watched set [5, 0]; };
        private _homeward = [{ (_watched select 8) && {((_watched select 12) select 0) == "MARCH"} }, 75] call A38QA_until;
        [_homeward, "WAY_HOME_IS_A_MARCH", format ["%1, %2, %3, %4, waypoint %5", _going, behaviour _head2, combatMode group _head2, speedMode group _head2, waypointType [group _head2, currentWaypoint group _head2]]] call A38QA_check;
        sleep 20;
    };
    A38QA_MSGS = [];
    [_p2, _home2] call A38QA_move;
    isNil { { _x set [5, 0]; } forEach A38_SUPPORT_GROUND; };
    private _leaving = [{ (A38_SUPPORT_GROUND findIf { !(_x select 8) }) < 0 }, 12] call A38QA_until;
    private _gone = [{ count A38_SUPPORT_GROUND == 0 }, 30] call A38QA_until;
    [_leaving || {_gone}, "GROUND_SENT_HOME", A38QA_MSGS] call A38QA_check;
    [_gone, "GROUND_REMOVED_UNSEEN", count A38_SUPPORT_GROUND] call A38QA_check;
    [isNull _squadStart && {isNull _armorStart}, "GROUND_VEHICLES_DELETED", [isNull _squadStart, isNull _armorStart]] call A38QA_check;

    // Civilians in a sector and a shell with no confirmed target
    A38QA_MSGS = [];
    ["ARTY", 2] call A38QA_stock;
    [A38QA_UID1] call A38QA_clearCooldown;
    [_p1, "ARTY", (["W_LEONORA"] call A38QA_sector) select S_POS, "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["CIVILIANS", "ARTY"] call A38QA_said }, 12] call A38QA_until;
    [["CIVILIANS", "ARTY"] call A38QA_said, "CIVILIANS_REFUSED", A38QA_MSGS] call A38QA_check;
    A38QA_MSGS = [];
    [A38QA_UID1] call A38QA_clearCooldown;
    [_p1, "ARTY", (getPosATL _p1) getPos [40, 45], "", "TABLET"] call A38_fnc_supportRequest;
    [{ ["DANGER_CLOSE", "ARTY"] call A38QA_said }, 12] call A38QA_until;
    [["DANGER_CLOSE", "ARTY"] call A38QA_said, "DANGER_CLOSE_REFUSED", A38QA_MSGS] call A38QA_check;

    { deleteVehicle _x; } forEach (_arty + _mlrs + [_casTarget]);
};

A38QA_STAGE3 = {
    [3] call A38QA_needStage;
    private _p1 = A38QA_P1;
    private _uid = A38QA_UID1;
    private _id = "A38-ACT-POST_N";
    [{ count ([_id] call A38QA_op) > 0 }, 15] call A38QA_until;
    [_p1, _id] call A38QA_accept;
    private _op = [_id] call A38QA_op;
    [_p1, _op select OP_POS] call A38QA_move;
    private _built = [{ ([_id] call A38QA_scene) getOrDefault ["built", false] }, 20] call A38QA_until;
    private _scene = [_id] call A38QA_scene;
    [_built, "HOLD_POST_BUILT", _scene getOrDefault ["pos", []]] call A38QA_check;
    if (!_built) exitWith {};
    private _allies = _scene get "allies";
    { _x allowDamage false; } forEach _allies;
    [count _allies == 6 && {side (_scene get "groups" select 0) == west}, "HOLD_ALLIES_6", (_allies apply { typeOf _x }) select [0, 2]] call A38QA_check;
    [{ count (_scene get "props") == 4 }, 8] call A38QA_until;
    [count (_scene get "props") == 4, "HOLD_PROPS", (_scene get "props") apply { typeOf _x }] call A38QA_check;
    private _data = _op select OP_DATA;
    [_p1, _data select 2] call A38QA_move;
    private _wave = [{ (_data select 1) >= 1 }, 15] call A38QA_until;
    private _men = _scene get "men";
    private _waveMen = _men - _allies;
    [_wave && {count _waveMen >= 4}, "HOLD_FIRST_WAVE", count _waveMen] call A38QA_check;
    private _hostile = (_scene get "groups") select { _x getVariable ["A38_hostile", false] };
    [count _hostile >= 1, "HOLD_WAVE_HOSTILE", count _hostile] call A38QA_check;
    private _timer = _data select 8;
    sleep 6;
    [(_data select 8) > _timer, "HOLD_TIMER_RUNS", [_timer, _data select 8]] call A38QA_check;
    _data set [8, 419];
    private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
    [_won, "SUCCEEDED_POST_N", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;

    // The hunt: a detained man counts, the others are shot
    _id = "A38-ACT-HUNT_N";
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [120, 30]] call A38QA_move;
    private _found = [{ count (([_id] call A38QA_scene) getOrDefault ["team", []]) >= 1 }, 25] call A38QA_until;
    _scene = [_id] call A38QA_scene;
    private _team = _scene getOrDefault ["team", []];
    private _object = _scene getOrDefault ["object", objNull];
    [_found && {count _team == 5}, "HUNT_TEAM_5", count _team] call A38QA_check;
    [!isNull _object, "HUNT_OBJECT", typeOf _object] call A38QA_check;
    if (!_found) exitWith {};
    private _start = (_team select 0) distance2D _object;
    [_start >= 700 && {_start <= 1700}, "HUNT_FAR_FROM_OBJECT", round _start] call A38QA_check;
    [(_team findIf { (_x distance2D _p1) < 800 }) < 0, "HUNT_OUT_OF_SIGHT", _team apply { round (_x distance2D _p1) }] call A38QA_check;
    [(side group (_team select 0)) == east && {((_team select 0) getVariable ["A38_sofOp", ""]) == _id}, "HUNT_FLAGS", side group (_team select 0)] call A38QA_check;
    sleep 25;
    private _walked = _start - ((_team select 0) distance2D _object);
    [_walked > 5, "HUNT_WALKS_TO_OBJECT", round _walked] call A38QA_check;
    private _man = _team select 0;
    { _x allowDamage false; } forEach [_man];
    [_p1, (getPosATL _man) getPos [3, 0]] call A38QA_move;
    sleep 0.5;
    [_p1, _man] call A38_fnc_sofInteract;
    [captive _man, "HUNT_DETAINED", captive _man] call A38QA_check;
    { _x setDamage 1; } forEach (_team - [_man]);
    private _stopped = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
    [_stopped, "SUCCEEDED_HUNT_N", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;

    // The other hunt ends badly: the saboteurs reach the object
    _id = "A38-ACT-HUNT_S";
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [120, 30]] call A38QA_move;
    _found = [{ count (([_id] call A38QA_scene) getOrDefault ["team", []]) >= 1 }, 25] call A38QA_until;
    _scene = [_id] call A38QA_scene;
    [_found && {side group ((_scene get "team") select 0) == independent}, "HUNT_ORA_TEAM", count (_scene getOrDefault ["team", []])] call A38QA_check;
    private _sector = [_op select OP_SECTOR] call A38QA_sector;
    private _supply = _sector select S_SUPPLY;
    (_op select OP_DATA) set [8, 700];
    _scene set ["stay", 118];
    private _lost = [{ ([_id] call A38QA_opState) == "FAILED" }, 15] call A38QA_until;
    [_lost, "HUNT_FAILS_AT_OBJECT", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    [(_sector select S_SUPPLY) < _supply, "HUNT_FAILURE_COSTS_SUPPLY", [_op select OP_SECTOR, _supply, _sector select S_SUPPLY]] call A38QA_check;

    // The other post falls with nobody there
    _id = "A38-ACT-POST_S";
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    [_p1, _op select OP_POS] call A38QA_move;
    [{ ([_id] call A38QA_scene) getOrDefault ["built", false] }, 20] call A38QA_until;
    _scene = [_id] call A38QA_scene;
    { _x setDamage 1; } forEach (_scene get "allies");
    [_p1, (_op select OP_POS) getPos [700, 0]] call A38QA_move;
    _scene set ["absent", 119];
    _lost = [{ ([_id] call A38QA_opState) != "ACTIVE" }, 20] call A38QA_until;
    // At x8 the south can fall while this runs: then the operation ends by the rule of a lost sector.
    private _end = [_id] call A38QA_op;
    [_lost && {(_end select OP_STATE) == "FAILED" || {(_end select OP_RESULT) == "Район потерян, задача снята."}}, "HOLD_FAILS_WITHOUT_ANYONE", [_end select OP_STATE, _end select OP_RESULT]] call A38QA_check;

    // A stage takes any three: the REPORTER line stays out of this run, so one forced success of the war
    private _third = "SOF-SIDE-QA";
    private _rows = A38_OPS select { ((_x select OP_ID) find "SOF-SIDE-") == 0 && {(_x select OP_STATE) == "ACTIVE"} };
    private _side = [{ (A38_OPS findIf { ((_x select OP_ID) find "SOF-SIDE-") == 0 && {(_x select OP_STATE) == "ACTIVE"} }) >= 0 }, 30] call A38QA_until;
    [_side, "SIDE_ROTATION_FROM_STAGE_3", A38_OPS select { ((_x select OP_ID) find "SOF-SIDE-") == 0 } apply { _x select OP_ID }] call A38QA_check;
    if (_side) then {
        private _i = A38_OPS findIf { ((_x select OP_ID) find "SOF-SIDE-") == 0 && {(_x select OP_STATE) == "ACTIVE"} };
        [(A38_OPS select _i) select OP_ID] call A38QA_force;
    };
    private _stage4 = [{ (call A38QA_stage) == 4 }, 20] call A38QA_until;
    [_stage4, "STAGE_4_REACHED", (call A38QA_act) select [0, 3]] call A38QA_check;
    [_p1, getMarkerPos "A38_base"] call A38QA_move;
};

A38QA_STAGE4 = {
    [4] call A38QA_needStage;
    private _p1 = A38QA_P1;
    [(["A38-ACT-REPORTER_1"] call A38QA_opState) == "ACTIVE", "REPORTER_1_OFFERED", ["A38-ACT-REPORTER_1"] call A38QA_opState] call A38QA_check;
    [(["A38-ACT-REPORTER_2"] call A38QA_opState) == "NONE", "REPORTER_2_WAITS_FOR_1", ["A38-ACT-REPORTER_2"] call A38QA_opState] call A38QA_check;

    // Demolish with guards
    {
        private _id = _x;
        [{ count ([_id] call A38QA_op) > 0 }, 15] call A38QA_until;
        [_p1, _id] call A38QA_accept;
        private _op = [_id] call A38QA_op;
        [_p1, (_op select OP_POS) getPos [100, 0]] call A38QA_move;
        private _guards = [{ count (([_id] call A38QA_scene) getOrDefault ["men", []]) >= 1 }, 20] call A38QA_until;
        private _scene = [_id] call A38QA_scene;
        [_guards && {count (_scene get "men") == 6}, "GUARDS_6_" + (_id select [8]), count (_scene getOrDefault ["men", []])] call A38QA_check;
        private _grp = (_scene getOrDefault ["groups", []]) param [0, grpNull];
        [side _grp in [east, independent], "GUARDS_SIDE_" + (_id select [8]), side _grp] call A38QA_check;
        private _gen = [{ count (A38_SOF_OBJECTS getOrDefault [_id, []]) > 0 }, 15] call A38QA_until;
        [_gen, "GENERATOR_" + (_id select [8]), typeOf ((A38_SOF_OBJECTS getOrDefault [_id, [objNull]]) select 0)] call A38QA_check;
        if (_gen) then {
            private _obj = (A38_SOF_OBJECTS get _id) select 0;
            [_p1, (getPosATL _obj) getPos [2, 90]] call A38QA_move;
            sleep 0.5;
            [_p1, _obj] call A38_fnc_sofInteract;
            private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
            [_won, "SUCCEEDED_" + (_id select [8]), ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
            [!alive _obj, "GENERATOR_DESTROYED_" + (_id select [8])] call A38QA_check;
        };
        // Guards go when nobody sees them
        { _x setDamage 1; } forEach (_scene getOrDefault ["men", []]);
    } forEach ["A38-ACT-FUEL", "A38-ACT-MAST"];

    // The corridor
    private _id = "A38-ACT-CORRIDOR_W";
    [_p1, _id] call A38QA_accept;
    private _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [200, 90]] call A38QA_move;
    private _made = [{ count (([_id] call A38QA_scene) getOrDefault ["trucks", []]) == 2 }, 20] call A38QA_until;
    private _scene = [_id] call A38QA_scene;
    private _trucks = _scene getOrDefault ["trucks", []];
    [_made, "CORRIDOR_TRUCKS_2", _trucks apply { [typeOf _x, count crew _x] }] call A38QA_check;
    if (!_made) exitWith {};
    private _data = _op select OP_DATA;
    private _rolling = [{ (_data select 1) == 1 && {_scene getOrDefault ["moving", false]} }, 15] call A38QA_until;
    [_rolling, "CORRIDOR_STARTS_WHEN_NEAR", _data select 1] call A38QA_check;
    private _lead = _trucks select 0;
    private _from = getPosATL _lead;
    private _route = _scene getOrDefault ["route", []];
    (format ["corridor route %1 points, %2 m to the end, group %3", count _route, round (_from distance2D (_route select (count _route - 1))), group driver _lead]) call A38QA_note;
    private _ambush = [{ (_data param [10, 0]) >= 1 }, 40] call A38QA_until;
    [_ambush, "CORRIDOR_AMBUSH_SENT", _data param [10, 0]] call A38QA_check;
    [(_scene get "men") findIf { (_x distance2D _p1) < 800 } < 0, "CORRIDOR_AMBUSH_OUT_OF_SIGHT", (_scene get "men") apply { round (_x distance2D _p1) }] call A38QA_check;
    sleep 15;
    [(_lead distance2D _from) > 40, "CORRIDOR_TRUCKS_DRIVE", format ["%1 m, speed %2", round (_lead distance2D _from), round speed _lead]] call A38QA_check;
    [(_data select 8) > 0, "CORRIDOR_CLOCK_RUNS", _data select 8] call A38QA_check;
    _data set [8, 479];
    private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
    [_won, "SUCCEEDED_CORRIDOR_W", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    private _seen = ((A38_EXT get "WORLD") select 2);
    [{ _id in ((A38_EXT get "WORLD") select 2) }, 40] call A38QA_until;
    [_id in ((A38_EXT get "WORLD") select 2), "CORRIDOR_TRUST_PAID", (A38_EXT get "WORLD") select 0] call A38QA_check;

    // The other corridor burns
    sleep 1;
    call A38QA_keepPlayers;
    _p1 = A38QA_P1;
    _id = "A38-ACT-CORRIDOR_S";
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [200, 90]] call A38QA_move;
    _made = [{ count (([_id] call A38QA_scene) getOrDefault ["trucks", []]) == 2 }, 20] call A38QA_until;
    _scene = [_id] call A38QA_scene;
    { _x setDamage 1; } forEach (_scene getOrDefault ["trucks", []]);
    private _burnt = [{ ([_id] call A38QA_opState) == "FAILED" }, 15] call A38QA_until;
    [_burnt, "CORRIDOR_FAILS_WHEN_BURNT", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;

    // The fourth of the stage
    sleep 1;
    call A38QA_keepPlayers;
    _p1 = A38QA_P1;
    [_p1, "A38-ACT-CENTRE_A"] call A38QA_objectOp;
    if ((call A38QA_stage) == 4) then { ["A38-ACT-CENTRE_B"] call A38QA_force; };
    private _end = [{ (call A38QA_stage) == 5 }, 20] call A38QA_until;
    [_end, "ACT_END_REACHED", (call A38QA_act) select [0, 3]] call A38QA_check;
    [((call A38QA_act) select 2) >= 10, "TOTAL_10", (call A38QA_act) select 2] call A38QA_check;
    [_p1, getMarkerPos "A38_base"] call A38QA_move;
};

A38QA_LANDING = {
    [5] call A38QA_needStage;
    [{ (call A38QA_stage) == 5 }, 5] call A38QA_until;
    private _chain = { ((A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" }) select 0 };
    private _tagged = { params ["_tag"]; ((call A38QA_west) select C_ARRIVALS) select { (_x param [5, ""]) == _tag } };
    private _main = ["MAIN"] call _tagged;
    private _times = _main apply { _x select 0 };
    [count _main == 3 && {(_times select 0) < 1e8}, "MAIN_SCHEDULED", _times apply { round (_x - A38_NOW) }] call A38QA_check;
    [abs ((_times select 1) - (_times select 0) - 2400) < 1, "MAIN_STEP_300_X8", _times] call A38QA_check;
    private _held = ((call A38QA_west) select C_ARRIVALS) select { ((_x param [5, ""]) find "HELD") == 0 };
    [count _held == 6 && {(_held findIf { (_x select 0) < 1e8 }) < 0}, "HELD_UNDATED_BEFORE_LANDING", _held apply { [_x select 0, _x select 5] }] call A38QA_check;
    [A38_ACT_FORBIDDEN isEqualTo ["W_PERTH"], "FORBIDDEN_STAGE_5", A38_ACT_FORBIDDEN] call A38QA_check;

    private _before = count A38_FORMATIONS;
    private _first = _times select 0;
    private _landed = false;
    isNil { A38_NOW = _first + 1; };
    _landed = [{ ((call _chain) select 1) == 2 }, 15] call A38QA_until;
    [_landed, "LANDING_PHASE_2", call _chain] call A38QA_check;
    private _left = ["MAIN"] call _tagged;
    [count _left == 2, "ONLY_PART_LANDED", _left apply { [_x select 1, _x select 3] }] call A38QA_check;
    private _new = A38_FORMATIONS select [_before, (count A38_FORMATIONS) - _before];
    [(_new findIf { (_x select F_FACTION) == "US" && {(_x select F_TYPE) == "MECH"} && {(_x select F_STR) == 24} }) >= 0, "FIRST_MAIN_ROW_ASHORE", _new apply { [_x select F_FACTION, _x select F_TYPE, _x select F_STR] }] call A38QA_check;
    private _still = ((call A38QA_west) select C_ARRIVALS) select { ((_x param [5, ""]) find "HELD") == 0 };
    [count _still == 6 && {(_still findIf { (_x select 0) < 1e8 }) < 0}, "HELD_STAY_BACK", _still apply { [_x select 0, _x select 5] }] call A38QA_check;
    [((call A38QA_act) select 4) == 0 && {((call A38QA_act) select 11) == 0}, "NO_EVIDENCE_NO_HELD_RELEASE", [(call A38QA_act) select 4, (call A38QA_act) select 11]] call A38QA_check;
    private _hold = [{ (["A38-COALITION-HOLD"] call A38QA_opState) == "SUCCEEDED" }, 15] call A38QA_until;
    [_hold, "HOLD_OPERATION_SUCCEEDED", ["A38-COALITION-HOLD"] call A38QA_op param [OP_RESULT, ""]] call A38QA_check;
    [A38_ACT_FORBIDDEN isEqualTo [], "FORBIDDEN_PHASE_2", A38_ACT_FORBIDDEN] call A38QA_check;
    private _caps = (A38_SUPPORT_PUBLIC select { (_x select 0) == "CAS" }) select 0;
    [{ ((A38_SUPPORT_PUBLIC select { (_x select 0) == "CAS" }) select 0) select 2 == 4 }, 45] call A38QA_until;
    [((A38_SUPPORT_PUBLIC select { (_x select 0) == "CAS" }) select 0) select 2 == 4, "SUPPORT_PUBLIC_PHASE_2", A38_SUPPORT_PUBLIC select { (_x select 0) == "CAS" }] call A38QA_check;

    private _beats = [{ call A38QA_flushBeats; "LANDING" in ((call A38QA_act) select 8) }, 90] call A38QA_until;
    [_beats, "LANDING_BEAT_PLAYED", (call A38QA_act) select 8] call A38QA_check;
    [!("HOLD_RELEASE" in ((call A38QA_act) select 8)), "NO_HOLD_RELEASE_BEAT"] call A38QA_check;
    private _lines = A38QA_MSGS select { (_x find "малая часть") >= 0 || {(_x find "только часть") >= 0} };
    [count _lines >= 1, "LANDING_LINES_SENT", _lines] call A38QA_check;
};

A38QA_REPORTER = {
    private _p1 = A38QA_P1;
    [5] call A38QA_needStage;
    [{ (["A38-ACT-REPORTER_1"] call A38QA_opState) == "ACTIVE" }, 15] call A38QA_until;
    [_p1, "A38-ACT-REPORTER_1"] call A38QA_objectOp;
    private _one = [{ ((call A38QA_act) select 4) == 1 }, 15] call A38QA_until;
    [_one, "EVIDENCE_1", (call A38QA_act) select 4] call A38QA_check;

    private _id = "A38-ACT-REPORTER_2";
    private _offered = [{ ([_id] call A38QA_opState) == "ACTIVE" }, 15] call A38QA_until;
    [_offered, "REPORTER_2_OFFERED", [_id] call A38QA_opState] call A38QA_check;
    private _op = [_id] call A38QA_op;
    private _relay = A38_RADIO_PUBLIC select { (_x select 0) == "C_COOBER" };
    [(_op param [OP_KIND, ""]) == (["SOF_INTEL", "SOF_INTERCEPT"] select (count _relay > 0)), "REPORTER_2_KIND", _op param [OP_KIND, ""]] call A38QA_check;
    if ((_op param [OP_KIND, ""]) == "SOF_INTERCEPT") then {
        [_p1, _id] call A38QA_accept;
        [_p1, ((_relay select 0) select 3) getPos [300, 180]] call A38QA_move;
        A38_RADIO_COOLDOWN deleteAt A38QA_UID1;
        sleep 1;
        A38QA_MSGS = [];
        [_p1, "LISTEN", 83.5, "", [], objNull] remoteExecCall ["A38_fnc_sofRadioAction", 2];
        private _heard = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 20] call A38QA_until;
        [_heard, "SUCCEEDED_REPORTER_2", [A38QA_MSGS, ([_id] call A38QA_op) select OP_RESULT]] call A38QA_check;
    } else {
        [_p1, _id] call A38QA_objectOp;
    };
    private _two = [{ ((call A38QA_act) select 4) == 2 }, 15] call A38QA_until;
    [_two, "EVIDENCE_2", (call A38QA_act) select 4] call A38QA_check;

    // The reporter dies: the same operation comes back for his cameraman.
    _id = "A38-ACT-REPORTER_3";
    [{ ([_id] call A38QA_opState) == "ACTIVE" }, 15] call A38QA_until;
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    [_p1, (_op select OP_POS) getPos [150, 200]] call A38QA_move;
    private _made = [{ count (([_id] call A38QA_scene) getOrDefault ["people", []]) == 1 }, 20] call A38QA_until;
    [_made, "REPORTER_PERSON", ((([_id] call A38QA_scene) getOrDefault ["people", [objNull]]) select 0) getVariable ["A38_sofEvacName", ""]] call A38QA_check;
    if (!_made) exitWith {};
    (([_id] call A38QA_scene) get "people" select 0) setDamage 1;
    private _lost = [{ ([_id] call A38QA_opState) == "FAILED" }, 15] call A38QA_until;
    [_lost, "EVAC_FAILS_WHEN_THE_MAIN_PERSON_DIES", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    private _dead = [{ "REPORTER_3" in ((call A38QA_act) select 9) }, 15] call A38QA_until;
    [_dead, "DEAD_LEAD_RECORDED", (call A38QA_act) select 9] call A38QA_check;
    isNil { A38_NOW = A38_NOW + 610; };
    private _again = [{ ([_id] call A38QA_opState) == "ACTIVE" }, 20] call A38QA_until;
    _op = [_id] call A38QA_op;
    [_again && {(_op select OP_TITLE) == "Карта памяти"}, "REPORTER_3_COMES_BACK", _op select OP_TITLE] call A38QA_check;
    [_p1, _id] call A38QA_accept;
    _op = [_id] call A38QA_op;
    _made = [{ count (([_id] call A38QA_scene) getOrDefault ["people", []]) == 1 }, 25] call A38QA_until;
    [_made, "CAMERAMAN_PERSON", ((([_id] call A38QA_scene) getOrDefault ["people", [objNull]]) select 0) getVariable ["A38_sofEvacName", ""]] call A38QA_check;
    if (!_made) exitWith {};
    private _person = (([_id] call A38QA_scene) get "people") select 0;
    _person allowDamage false;
    [_p1, (getPosATL _person) getPos [3, 90]] call A38QA_move;
    sleep 0.5;
    [_p1, _person] call A38_fnc_sofInteract;
    private _data = _op select OP_DATA;
    [(_data select 1) == 1 && {((_data select 2) distance2D (_op select OP_POS)) < 1100}, "EVAC_DEST_NEAR", _data select 2] call A38QA_check;
    [{ group _person == group _p1 }, 12] call A38QA_until;
    private _dest = _data select 2;
    private _unity = A38_POLITICS select P_WUNITY;
    [_p1, _dest] call A38QA_move;
    _person setPosATL [_dest select 0, (_dest select 1) + 3, 0];
    private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 20] call A38QA_until;
    [_won, "SUCCEEDED_REPORTER_3", ([_id] call A38QA_op) select OP_RESULT] call A38QA_check;
    private _three = [{ ((call A38QA_act) select 4) == 3 }, 15] call A38QA_until;
    [_three, "EVIDENCE_3", (call A38QA_act) select 4] call A38QA_check;
    [{ (A38_POLITICS select P_WUNITY) >= _unity + 8 }, 15] call A38QA_until;
    [(A38_POLITICS select P_WUNITY) >= _unity + 8, "REPORTER_3_UNITY_PLUS_10", [_unity, A38_POLITICS select P_WUNITY]] call A38QA_check;
    private _released = [{ (((call A38QA_west) select C_ARRIVALS) findIf { (_x param [5, ""]) == "HELD1" && {(_x select 0) < 1e8} }) >= 0 }, 15] call A38QA_until;
    [_released, "HELD1_BROUGHT_FORWARD", ((call A38QA_west) select C_ARRIVALS) apply { [_x param [5, ""], round (_x select 0)] }] call A38QA_check;
    private _third = ((call A38QA_west) select C_ARRIVALS) select { (_x param [5, ""]) == "HELD3" };
    [count _third == 1 && {((_third select 0) select 0) >= 1e8}, "HELD3_NEVER_SCHEDULED", _third] call A38QA_check;
    private _beat = [{ call A38QA_flushBeats; "HOLD_RELEASE" in ((call A38QA_act) select 8) }, 40] call A38QA_until;
    [_beat, "HOLD_RELEASE_BEAT", (call A38QA_act) select 8] call A38QA_check;
    [_p1, getMarkerPos "A38_base"] call A38QA_move;
};

// A QA run keeps the world director quiet (A38_QA). For this section it speaks: a NATO interceptor over a
// point must hold back a strike on it, and the events of the world must run with stand-ins around.
A38QA_DIRECTOR = {
    private _unit = A38QA_P2;
    private _spot = getPosATL _unit;
    A38_WORLD_NEXT_EVENT = diag_tickTime + 1e5;
    A38_QA = false;
    [_unit, 35, "QA one"] call A38_fnc_sofWorldIntel;
    [_unit, 35, "QA two"] call A38_fnc_sofWorldIntel;
    A38_SUPPORT_CAP = [[_spot select 0, _spot select 1, 0], diag_tickTime + 60];
    A38_WORLD_NEXT_STRIKE = 0;
    A38_WORLD_NEXT_TICK = 0;
    sleep 16;
    [A38_WORLD_NEXT_STRIKE == 0, "CAP_HOLDS_THE_STRIKE", A38_WORLD_NEXT_STRIKE] call A38QA_check;
    [_unit, 35, "QA three"] call A38_fnc_sofWorldIntel;
    A38_SUPPORT_CAP = [];
    A38_WORLD_NEXT_TICK = 0;
    private _went = [{ A38_WORLD_NEXT_STRIKE > 0 }, 20] call A38QA_until;
    [_went, "STRIKE_WITHOUT_CAP", A38_WORLD_ASSETS apply { [_x select 0, typeOf (_x select 1)] }] call A38QA_check;
    // Events: as many as a minute gives. The log shows what they spawned, the tool any error they made.
    private _rounds = 0;
    private _end = diag_tickTime + 45;
    while { diag_tickTime < _end } do {
        if (A38_WORLD_NEXT_EVENT > diag_tickTime + 60) then { A38_WORLD_NEXT_EVENT = 0; A38_WORLD_NEXT_TICK = 0; };
        if (A38_WORLD_NEXT_EVENT == 0) then {
            waitUntil { sleep 0.5; A38_WORLD_NEXT_EVENT > 0 || {diag_tickTime >= _end} };
            _rounds = _rounds + 1;
        };
        A38_WORLD_NEXT_EVENT = 0;
        A38_WORLD_NEXT_TICK = 0;
        sleep 1;
    };
    [_rounds >= 2, "WORLD_EVENTS_RAN", _rounds] call A38QA_check;
    A38_WORLD_NEXT_EVENT = diag_tickTime + 1e5;
    A38_QA = true;
};

// Vehicles on the roads (A38_fnc_roadMarch). Nobody here is a player or a scene: plain AI crews with a plain order.
A38QA_roadCar = {
    params ["_class", "_pos", "_dir"];
    private _veh = createVehicle [_class, [_pos select 0, _pos select 1, 0], [], 0, "NONE"];
    _veh setDir _dir;
    createVehicleCrew _veh;
    _veh
};
A38QA_roadGo = { params ["_veh", "_to"]; (effectiveCommander _veh) doMove [_to select 0, _to select 1, 0]; };
// samples, samples within 25 m of a road, metres, samples after it first touched a road, of them near a road
A38QA_roadTrack = {
    params ["_veh", "_tag"];
    _veh setVariable ["A38QA_track", [0, 0, 0, 0, 0]];
    [_veh, _tag] spawn {
        params ["_v", "_t"];
        private _last = getPosATL _v;
        private _touched = false;
        private _tick = 0;
        while { !isNull _v && {alive _v} && {!(_v getVariable ["A38QA_stop", false])} } do {
            sleep 2;
            if (isNull _v) exitWith {};
            (_v getVariable ["A38QA_track", [0, 0, 0, 0, 0]]) params ["_all", "_near", "_metres", "_after", "_afterNear"];
            private _road = count (_v nearRoads 25) > 0;
            private _step = _v distance2D _last;
            _last = getPosATL _v;
            _touched = _touched || {_road};
            if (_step > 2) then {
                _all = _all + 1;
                _metres = _metres + _step;
                if (_road) then { _near = _near + 1; };
                if (_touched) then {
                    _after = _after + 1;
                    if (_road) then { _afterNear = _afterNear + 1; };
                };
            };
            _v setVariable ["A38QA_track", [_all, _near, _metres, _after, _afterNear]];
            if ((_tick mod 5) == 0) then {
                diag_log text format ["[A38][ACT1] INFO ROADS %1 %2: %3 m, speed %4, near road %5, tied %6, %7, plan %8, at %9", _t, typeOf _v, round _metres, round speed _v, _road, _v getVariable ["A38_roadOn", false], behaviour driver _v, (expectedDestination driver _v) select 1, getPosATL _v];
            };
            _tick = _tick + 1;
        };
    };
};
A38QA_roadSum = {
    params ["_veh", "_tag"];
    (_veh getVariable ["A38QA_track", [0, 0, 0, 0, 0]]) params ["_all", "_near", "_metres", "_after", "_afterNear"];
    diag_log text format ["[A38][ACT1] INFO ROADSUM %1 %2: %3 m driven, %4 of %5 moving samples within 25 m of a road, %6 of %7 after it first reached a road", _tag, typeOf _veh, round _metres, _near, _all, _afterNear, _after];
    [_metres, _afterNear, _after]
};
A38QA_ROADS = {
    private _base = getMarkerPos "A38_base";
    private _nearest = {
        params ["_p", "_r"];
        private _list = _p nearRoads _r;
        if (count _list == 0) exitWith { [] };
        private _best = _list select 0;
        { if ((_x distance2D _p) < (_best distance2D _p)) then { _best = _x; }; } forEach _list;
        getPosATL _best
    };
    private _start = [_base getPos [900, 0], 700] call _nearest;
    private _end = [];
    {
        if (count _end == 0) then {
            private _c = [_start getPos [2500, _x], 700] call _nearest;
            if (count _c == 3 && {(_c distance2D _start) > 1800}) then { _end = _c; };
        };
    } forEach [270, 300, 240, 330, 210, 0, 30, 60, 90, 120, 150, 180];
    private _spots = [];
    {
        private _c = _start getPos [100, _x];
        if (!surfaceIsWater _c && {count (_c nearRoads 40) == 0}) then { _spots pushBack _c; };
    } forEach [90, 270, 45, 135, 225, 315, 0, 180];
    [count _start == 3 && {count _end == 3} && {count _spots >= 3}, "ROADS_SITE", [_start, _end, count _spots]] call A38QA_check;
    if (count _start != 3 || {count _end != 3} || {count _spots < 3}) exitWith {};

    private _usPool = A38_POOLS select (A38_POOLS findIf { (_x select 0) == "US" });
    private _usList = (_usPool select 5) + (_usPool select 6) + (_usPool select 4);
    private _modded = _usList select { (((toLower _x) find "rhs") == 0) || {((toLower _x) find "cup") == 0} };
    private _modClass = if (count _modded > 0) then { _modded select 0 } else { _usList select 0 };
    (format ["road test vehicle from the pool: %1, from a mod: %2", _modClass, count _modded > 0]) call A38QA_note;

    private _truck = ["B_T_Truck_01_transport_F", _spots select 0, _start getDir _end] call A38QA_roadCar;
    private _mod = [_modClass, _spots select 1, _start getDir _end] call A38QA_roadCar;
    // The same vehicle under a leader counted as a player: the rule ties it and leaves its stance alone.
    private _modLed = [_modClass, _spots select 2, _start getDir _end] call A38QA_roadCar;
    private _boss = leader group driver _modLed;
    if (_boss != driver _modLed) then { _boss setVariable ["A38QA_P", true, true]; };
    [alive driver _truck && {alive driver _mod}, "ROADS_CREWS", [typeOf _truck, typeOf _mod, typeOf _modLed, _boss != driver _modLed]] call A38QA_check;
    private _toEnd = round (_truck distance2D _end);
    { [_x, _end] call A38QA_roadGo; } forEach [_truck, _mod, _modLed];
    [_truck, "TRUCK"] call A38QA_roadTrack;
    [_mod, "MOD"] call A38QA_roadTrack;
    [_modLed, "MODLED"] call A38QA_roadTrack;
    private _tied = [{ (_truck getVariable ["A38_roadOn", false]) && {_mod getVariable ["A38_roadOn", false]} }, 20] call A38QA_until;
    [_tied, "ROADS_TIED_AFTER_DOMOVE", format ["%1 m to go, %2, %3", _toEnd, _truck getVariable ["A38_roadOn", false], _mod getVariable ["A38_roadOn", false]]] call A38QA_check;
    sleep 80;
    { _x setVariable ["A38QA_stop", true]; } forEach [_truck, _mod, _modLed];
    sleep 3;
    [_modLed, "MODLED"] call A38QA_roadSum;
    (format ["behaviour on the road: rule gave SAFE %1, player-led %2", behaviour driver _mod, behaviour driver _modLed]) call A38QA_note;
    {
        _x params ["_veh", "_tag"];
        ([_veh, _tag] call A38QA_roadSum) params ["_metres", "_near", "_after"];
        [_metres >= 300, "ROADS_DROVE_" + _tag, round _metres] call A38QA_check;
        [_after >= 5 && {_near / _after >= 0.8}, "ROADS_STAYED_ON_ROAD_" + _tag, format ["%1 of %2", _near, _after]] call A38QA_check;
    } forEach [[_truck, "TRUCK"], [_mod, "MOD"]];

    // Contact takes the rule off, 60 quiet seconds put it back. A vehicle already let go for being stuck proves nothing,
    // and the way on must stay longer than 300 m or the last stretch keeps it free.
    private _subject = [_truck, _mod] select !(_truck getVariable ["A38_roadOn", false]);
    private _ready = [{ _subject getVariable ["A38_roadOn", false] }, 30] call A38QA_until;
    [_ready, "ROADS_TIED_BEFORE_CONTACT", typeOf _subject] call A38QA_check;
    private _ahead = (getPosATL _subject) getPos [250, getDir _subject];
    private _foe = [[_ahead select 0, _ahead select 1, 0]] call A38QA_enemy;
    _foe allowDamage false;
    (driver _subject) reveal [_foe, 4];
    (effectiveCommander _subject) reveal [_foe, 4];
    private _freed = [{ !(_subject getVariable ["A38_roadOn", false]) }, 15] call A38QA_until;
    [_freed, "ROADS_CONTACT_FREES", format ["%1, %2, enemy %3", typeOf _subject, behaviour driver _subject, driver _subject findNearestEnemy driver _subject]] call A38QA_check;
    deleteVehicle _foe;
    private _onward = [_start, _end] select ((_subject distance2D _end) > (_subject distance2D _start));
    [_subject, _onward] call A38QA_roadGo;
    private _quiet = diag_tickTime;
    private _back = [{ _subject getVariable ["A38_roadOn", false] }, 130] call A38QA_until;
    private _took = round (diag_tickTime - _quiet);
    [_back && {_took >= 45} && {_took <= 100}, "ROADS_BACK_AFTER_60_S", format ["%1 s, %2, %3 m to go", _took, behaviour driver _subject, round (_subject distance2D _onward)]] call A38QA_check;
    { { deleteVehicle _x; } forEach (crew _x); deleteVehicle _x; } forEach [_truck, _mod, _modLed];

    // A point away from every road: the rule must let go or the vehicle never gets there.
    private _goal = [];
    private _from = [];
    {
        private _centre = _x;
        {
            private _bearing = _x;
            {
                if (count _goal == 0) then {
                    private _c = _centre getPos [_x, _bearing];
                    if (!surfaceIsWater _c && {count (_c nearRoads 380) == 0}) then {
                        private _road = [_c, 900] call _nearest;
                        if (count _road == 3) then { _goal = [_c select 0, _c select 1, 0]; _from = _road; };
                    };
                };
            } forEach [1500, 2500, 3500];
        } forEach [0, 45, 90, 135, 180, 225, 270, 315];
    } forEach [_base, (["W_LEONORA"] call A38QA_sector) select S_POS];
    [count _goal == 3, "ROADS_POINT_FOUND", format ["%1, %2 m from the road", _goal, round (_goal distance2D _from)]] call A38QA_check;
    if (count _goal == 3) then {
        private _lsv = ["B_T_LSV_01_unarmed_F", _from, _from getDir _goal] call A38QA_roadCar;
        [_lsv, _goal] call A38QA_roadGo;
        [_lsv, "OFFROAD"] call A38QA_roadTrack;
        private _there = [{ (_lsv distance2D _goal) < 100 }, 170] call A38QA_until;
        [_there, "ROADS_REACHES_POINT_OFF_ROAD", format ["%1 m left, freed by the rule %2, tied now %3", round (_lsv distance2D _goal), (_lsv getVariable ["A38_roadFreeUntil", 0]) > 0, _lsv getVariable ["A38_roadOn", false]]] call A38QA_check;
        _lsv setVariable ["A38QA_stop", true];
        [_lsv, "OFFROAD"] call A38QA_roadSum;
        { deleteVehicle _x; } forEach (crew _lsv);
        deleteVehicle _lsv;
    };

    // Orders of the war
    private _car = ["B_T_LSV_01_unarmed_F", _start, 0] call A38QA_roadCar;
    private _crew = group driver _car;
    [_crew, "MOVE", _start getPos [1500, 0], "ARM", [], "ATTACK"] call A38_fnc_groupOrders;
    private _wp = (waypoints _crew) select (count waypoints _crew - 1);
    [waypointBehaviour _wp == "SAFE" && {waypointFormation _wp == "COLUMN"}, "ROADS_ORDERS_CREW", [waypointBehaviour _wp, waypointFormation _wp]] call A38QA_check;
    private _riders = createGroup [west, true];
    private _rider = _riders createUnit ["B_Soldier_F", _start, [], 5, "NONE"];
    [_riders, "MOVE", _start getPos [1500, 0], "MOT", [], "ATTACK"] call A38_fnc_groupOrders;
    _wp = (waypoints _riders) select (count waypoints _riders - 1);
    [waypointBehaviour _wp == "SAFE" && {waypointFormation _wp == "COLUMN"}, "ROADS_ORDERS_MOT", [waypointBehaviour _wp, waypointFormation _wp]] call A38QA_check;
    [_riders, "MOVE", _start getPos [1500, 0], "INF", [], "ATTACK"] call A38_fnc_groupOrders;
    _wp = (waypoints _riders) select (count waypoints _riders - 1);
    [waypointBehaviour _wp == "AWARE", "ROADS_ORDERS_INF_ON_FOOT", waypointBehaviour _wp] call A38QA_check;
    { deleteVehicle _x; } forEach (crew _car);
    deleteVehicle _car;
    deleteVehicle _rider;
    (format ["war vehicles tied to a road now: %1 of %2", { _x getVariable ["A38_roadOn", false] } count vehicles, { _x isKindOf "LandVehicle" } count vehicles]) call A38QA_note;
};

A38QA_SAVE = {
    A38_EXT set ["SOF_FREE", [5, 1e9]];
    A38_EXT set ["SOF_AIR", [7]];
    private _act = +(call A38QA_act);
    private _support = +(A38_EXT get "SUPPORT");
    [] call A38_fnc_save;
    private _stored = profileNamespace getVariable ["A38_CAMPAIGN_QA_SOF", []];
    [count _stored == 2, "SAVE_EXTENSION_WRITTEN", count _stored] call A38QA_check;
    private _rows = (_stored param [0, []]) param [2, []];
    private _find = { params ["_key"]; private _i = _rows findIf { (_x select 0) == _key }; if (_i < 0) then { [] } else { (_rows select _i) select 1 } };
    [(["SOF_ACT"] call _find) isEqualTo _act, "SAVE_HOLDS_SOF_ACT", ["SOF_ACT"] call _find] call A38QA_check;
    [count (["SUPPORT"] call _find) == 4 && {((["SUPPORT"] call _find) select 1) isEqualTo (_support select 1)}, "SAVE_HOLDS_SUPPORT", (["SUPPORT"] call _find) select 1] call A38QA_check;
    [isNil { profileNamespace getVariable "A38_CAMPAIGN_V3" } && {isNil { profileNamespace getVariable "A38_CAMPAIGN_V3_SOF" }}, "PLAYER_KEY_UNTOUCHED"] call A38QA_check;
    [([_stored select 0] call A38_fnc_checksum) isEqualTo (_stored select 1), "SAVE_CHECKSUM", _stored select 1] call A38QA_check;
};

// A second server over the same profile folder: only the QA key is read.
A38QA_LOADCHECK = {
    private _ready = [{ !isNil "A38_READY" && {A38_READY} }, 120] call A38QA_until;
    [_ready, "LOAD_READY"] call A38QA_check;
    [A38_LOADED_FROM == "SAVE", "LOAD_FROM_SAVE", A38_LOADED_FROM] call A38QA_check;
    [A38_LOADED_KEY == "A38_CAMPAIGN_QA", "LOAD_QA_KEY", A38_LOADED_KEY] call A38QA_check;
    private _stored = profileNamespace getVariable ["A38_CAMPAIGN_QA_SOF", []];
    private _rows = (_stored param [0, []]) param [2, []];
    private _find = { params ["_key"]; private _i = _rows findIf { (_x select 0) == _key }; if (_i < 0) then { [] } else { (_rows select _i) select 1 } };
    [(A38_EXT getOrDefault ["SOF_FREE", []]) isEqualTo [5, 1e9], "LOAD_KEEPS_FREE_NUMBER", A38_EXT getOrDefault ["SOF_FREE", []]] call A38QA_check;
    [(A38_EXT getOrDefault ["SOF_AIR", []]) isEqualTo [7], "LOAD_KEEPS_AIR_NUMBER", A38_EXT getOrDefault ["SOF_AIR", []]] call A38QA_check;
    private _act = ["SOF_ACT"] call _find;
    [(A38_EXT get "SOF_ACT") isEqualTo _act, "LOAD_SOF_ACT_BACK", A38_EXT get "SOF_ACT"] call A38QA_check;
    [((A38_EXT get "SOF_ACT") select 0) == 5 && {((A38_EXT get "SOF_ACT") select 1) == 0}, "LOAD_STAGE_5"] call A38QA_check;
    private _support = ["SUPPORT"] call _find;
    private _now = A38_EXT get "SUPPORT";
    [(_now select 1) isEqualTo (_support select 1), "LOAD_TRUST_BACK", _now select 1] call A38QA_check;
    [count (_now select 0) == count (_support select 0) && {((_now select 0) apply { _x select 0 }) isEqualTo ((_support select 0) apply { _x select 0 })}, "LOAD_LEDGER_BACK", _now select 0] call A38QA_check;
    [([A38QA_UID1] call A38_fnc_walletGet) > 1500, "LOAD_WALLET_BACK", A38_WALLETS] call A38QA_check;
    private _chain = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
    [((_chain select 0) select 1) == 2, "LOAD_PHASE_2", _chain] call A38QA_check;
    [(A38_OPS findIf { (_x select OP_ID) == "A38-ACT-CONSUL" && {(_x select OP_STATE) == "SUCCEEDED"} }) >= 0, "LOAD_OPS_BACK", count A38_OPS] call A38QA_check;
    [count A38_SUPPORT_TARGETS == 0 && {count A38_SUPPORT_CAP == 0} && {count A38_SUPPORT_GROUND == 0}, "LOAD_SESSION_STATE_EMPTY"] call A38QA_check;
    [isNil { profileNamespace getVariable "A38_CAMPAIGN_V3" }, "LOAD_PLAYER_KEY_UNTOUCHED"] call A38QA_check;
    private _held = ((call A38QA_west) select C_ARRIVALS) select { (_x param [5, ""]) == "HELD3" };
    [count _held == 1 && {((_held select 0) select 0) >= 1e8}, "LOAD_HELD3_STILL_BACK", _held] call A38QA_check;
    [((A38_EXT get "SOF_ACT") select 4) == 3 && {"REPORTER_3" in ((A38_EXT get "SOF_ACT") select 9)}, "LOAD_REPORTER_LINE_BACK", (A38_EXT get "SOF_ACT") select [4, 1]] call A38QA_check;
    // The war goes on from the save for a moment: the loop must not choke on restored rows.
    sleep 15;
    [(call A38QA_stage) == 5, "LOAD_LOOP_RUNS", round A38_NOW] call A38QA_check;
};

// Not part of the acceptance: what stops a tank south of Leonora.
A38QA_ROADLAB = {
    private _spot = [9600, 21225, 0];
    (format ["relays %1", A38_RADIO_PUBLIC apply { [_x select 0, _x select 3] }]) call A38QA_note;
    (format ["objects near the spot %1", (nearestObjects [_spot, [], 30]) apply { [typeOf _x, str _x, round (_x distance2D _spot)] }]) call A38QA_note;
    (format ["terrain near the spot %1", (nearestTerrainObjects [_spot, [], 30, true]) apply { [str _x, round (_x distance2D _spot)] }]) call A38QA_note;
    (format ["roads near the spot %1", (_spot nearRoads 60) apply { [str _x, getPosATL _x, count roadsConnectedTo _x, getRoadInfo _x] }]) call A38QA_note;
    private _group = createGroup [west, true];
    private _tank = createVehicle ["B_T_MBT_01_TUSK_F", [9613.7, 21317.8, 0], [], 0, "NONE"];
    createVehicleCrew _tank;
    (crew _tank) joinSilent _group;
    _group setBehaviour "AWARE";
    _group setCombatMode "RED";
    _group setSpeedMode "FULL";
    (_group addWaypoint [[7904.14, 22571, 0], 30]) setWaypointType "SAD";
    for "_i" from 1 to 12 do {
        sleep 6;
        (format ["tank at %1, speed %2, near %3", getPosATL _tank, round speed _tank, (nearestObjects [_tank, ["Building", "House", "Thing", "Static", "Car", "Tank", "Man"], 14]) apply { [typeOf _x, round (_x distance2D _tank)] }]) call A38QA_note;
    };
    (format ["terrain around the tank %1", (nearestTerrainObjects [_tank, [], 14, true]) apply { [str _x, round (_x distance2D _tank)] }]) call A38QA_note;
    { deleteVehicle _x; } forEach (crew _tank);
    deleteVehicle _tank;
};

// Not part of the acceptance: how people placed by the evacuation scene get out of their house and into a truck.
A38QA_EVACLAB = {
    private _p1 = A38QA_P1;
    private _origin = (["NW_WILLARE"] call A38QA_sector) select S_POS;
    private _houses = nearestObjects [_origin, ["House"], 200];
    private _pick = _houses findIf { alive _x && {count (_x buildingPos -1) >= 3} };
    private _house = _houses select _pick;
    private _cells = _house buildingPos -1;
    (format ["house %1 at %2, %3 m from the point, %4 positions: %5", typeOf _house, getPosATL _house, round (_house distance2D _origin), count _cells, _cells select [0, 8]]) call A38QA_note;
    private _grp = createGroup [civilian, true];
    private _people = [];
    for "_i" from 0 to 2 do {
        private _man = _grp createUnit ["C_man_polo_1_F", getPosATL _house, [], 0, "NONE"];
        _man setPosATL (_cells select _i);
        _man allowFleeing 0;
        _man disableAI "MOVE";
        _man disableAI "PATH";
        _man setUnitPos "MIDDLE";
        _man allowDamage false;
        _people pushBack _man;
    };
    _grp setBehaviour "CARELESS";
    _grp setCombatMode "BLUE";
    sleep 3;
    private _spot = _house getPos [18, _house getDir _origin];
    [_p1, _spot] call A38QA_move;
    {
        _x enableAI "MOVE";
        _x enableAI "PATH";
        _x setUnitPos "AUTO";
        _x setBehaviour "AWARE";
        [_x] joinSilent group _p1;
    } forEach _people;
    private _sample = {
        params ["_tag", "_anchor"];
        {
            (format ["%1 %2: %3 m from the anchor, z %4, command %5, ready %6, anim %7, behaviour %8", _tag, _forEachIndex, round (_x distance2D _anchor), ((getPosATL _x) select 2) toFixed 1, currentCommand _x, unitReady _x, animationState _x, behaviour _x]) call A38QA_note;
        } forEach _people;
    };
    for "_i" from 1 to 6 do { sleep 5; ["FOLLOW", _p1] call _sample; };
    private _truck = createVehicle ["B_T_Truck_01_transport_F", (getPosATL _p1) getPos [14, 90], [], 0, "NONE"];
    _p1 moveInDriver _truck;
    sleep 2;
    for "_i" from 1 to 8 do {
        private _walking = _people select { isNull objectParent _x };
        if (count _walking > 0) then { [_p1, "BOARD", [], _truck, _walking] remoteExecCall ["A38_fnc_sofRadioExecute", 2]; };
        sleep 12;
        ["BOARD", _truck] call _sample;
    };
    [({ !isNull objectParent _x } count _people) == 3, "LAB_ALL_ABOARD", _people apply { !isNull objectParent _x }] call A38QA_check;
    moveOut _p1;
    { deleteVehicle _x; } forEach (_people + [_truck]);
};

A38QA_section = {
    params ["_name", "_code", "_limit", ["_always", false], ["_lab", false]];
    if (_lab && {!(_name in A38QA_ONLY)}) exitWith {};
    if (count A38QA_ONLY > 0 && {!_always} && {!(_name in A38QA_ONLY)}) exitWith {};
    private _start = diag_tickTime;
    A38QA_SECTION_DONE = false;
    diag_log text format ["[A38][ACT1] INFO section %1 starts at %2 s", _name, round (diag_tickTime - A38QA_T0)];
    if (!isNil "A38QA_P1") then { call A38QA_keepPlayers; };
    private _handle = [_code] spawn { params ["_body"]; call _body; A38QA_SECTION_DONE = true; };
    waitUntil { sleep 0.5; scriptDone _handle || {diag_tickTime - _start >= _limit} };
    if (!scriptDone _handle) then {
        terminate _handle;
        [false, "SECTION_TIMEOUT_" + _name, _limit] call A38QA_check;
    } else {
        [A38QA_SECTION_DONE, "SECTION_" + _name, format ["%1 s", round (diag_tickTime - _start)]] call A38QA_check;
    };
};

// Short reports, what headquarters does with them, and the elements it sends on its own
A38QA_SIDES = [["север", 0], ["северо-восток", 45], ["восток", 90], ["юго-восток", 135], ["юг", 180], ["юго-запад", 225], ["запад", 270], ["северо-запад", 315]];
A38QA_sideOf = {
    params ["_bearing"];
    private _i = round (_bearing / 45) mod 8;
    (A38QA_SIDES select _i) select 0
};
A38QA_grid = {
    params ["_gx", "_gy"];
    private _pad = { private _t = str _this; while { count _t < 3 } do { _t = "0" + _t; }; _t };
    format ["%1 %2", _gx call _pad, _gy call _pad]
};
A38QA_REPORTS2 = {
    private _p2 = A38QA_P2;
    { [_x select 0] call A38QA_note; } forEach [["short reports"]];
    [([ "Юговосток" ] call A38_fnc_supportBearing) == 135, "DIRECT_CAPITALS", [ "Юговосток" ] call A38_fnc_supportBearing] call A38QA_check;
    [(([ "Вижу Самолёт" ] call A38_fnc_supportParse) select 1) == "AIR", "PARSE_CAPITALS", [ "Вижу Самолёт" ] call A38_fnc_supportParse] call A38QA_check;

    // A side of the world, up to 1 km, and no kind named
    private _spot = [_p2, 600] call A38QA_openSpot;
    if (count _spot != 3) then { _spot = [_p2, 400] call A38QA_openSpot; };
    [count _spot == 3, "DIRECT_OPEN_GROUND", _spot] call A38QA_check;
    private _man = [_spot] call A38QA_enemy;
    _man allowDamage false;
    [A38QA_UID2] call A38QA_clearCooldown;
    A38_SUPPORT_RATE deleteAt A38QA_UID2;
    private _credit = [A38QA_UID2] call A38_fnc_walletGet;
    private _word = [_p2 getDir _man] call A38QA_sideOf;
    [_p2, "", [], _word, "RADIO"] call A38_fnc_supportReport;
    private _paid = [{ call A38QA_rushAnswers; ([A38QA_UID2] call A38_fnc_walletGet) > _credit }, 25] call A38QA_until;
    [_paid, "DIRECT_REPORT_PAID", format ["%1, +%2", _word, ([A38QA_UID2] call A38_fnc_walletGet) - _credit]] call A38QA_check;
    deleteVehicle _man;

    // Coordinates with the figures 4 off on each axis, and no reaction to count on: the snapshot alone
    _spot = [_p2, 1500] call A38QA_openSpot;
    if (count _spot != 3) then { _spot = [_p2, 1200] call A38QA_openSpot; };
    [count _spot == 3, "GRID_OPEN_GROUND", _spot] call A38QA_check;
    if (count _spot == 3) then {
        _man = [_spot] call A38QA_enemy;
        _man allowDamage false;
        [A38QA_UID2] call A38QA_clearCooldown;
        A38_SUPPORT_RATE deleteAt A38QA_UID2;
        A38_SUPPORT_REACT_AT = diag_tickTime + 600;
        _credit = [A38QA_UID2] call A38_fnc_walletGet;
        private _text = [floor ((_spot select 0) / 100) + 4, floor ((_spot select 1) / 100) - 4] call A38QA_grid;
        [_p2, "", [], _text, "RADIO"] call A38_fnc_supportReport;
        _paid = [{ call A38QA_rushAnswers; ([A38QA_UID2] call A38_fnc_walletGet) > _credit }, 25] call A38QA_until;
        [_paid, "GRID_FOUR_OFF_PAID", format ["%1, +%2", _text, ([A38QA_UID2] call A38_fnc_walletGet) - _credit]] call A38QA_check;
        deleteVehicle _man;
    };

    // Elements of headquarters, away from the groups of the story
    private _west = A38_SECTORS select { (_x select S_OWNER) == SIDE_W };
    private _target = (getPosATL _p2) getPos [2500, 45];
    private _before = count A38_SUPPORT_GROUND;
    private _went = ["SPAWN", "SQUAD", _target, objNull, "HQ", true] call A38_fnc_supportGround;
    [_went && {count A38_SUPPORT_GROUND == _before + 1}, "REACT_LIGHT_SPAWNS", count A38_SUPPORT_GROUND] call A38QA_check;
    if (_went) then {
        private _row = A38_SUPPORT_GROUND select (count A38_SUPPORT_GROUND - 1);
        private _from = (_row select 10) distance2D _target;
        [_from <= 2200 || {_from >= 2200 && {(_west findIf { ((_x select S_POS) distance2D (_row select 10)) < 100 }) >= 0}}, "REACT_LIGHT_NEAR_THE_ENEMY", round _from] call A38QA_check;
        [(_row select 0) == "HQ", "REACT_ROW_IS_HEADQUARTERS", _row select 0] call A38QA_check;
    };
    private _armour = ["SPAWN", "ARMOR", _target, objNull, "HQ", true] call A38_fnc_supportGround;
    [_armour, "REACT_HEAVY_SPAWNS"] call A38QA_check;
    private _helis = count A38_SUPPORT_AIR;
    private _heli = ["SPAWN", "HELI", _target, _p2, [true, ""]] call A38_fnc_supportAir;
    [_heli && {count A38_SUPPORT_AIR == _helis + 1}, "REACT_HELI_SPAWNS", missionNamespace getVariable ["A38_SUPPORT_HELIS", []]] call A38QA_check;
    if (_heli) then {
        private _row = A38_SUPPORT_AIR select (count A38_SUPPORT_AIR - 1);
        private _veh = _row select 1;
        [_veh isKindOf "Helicopter" && {alive _veh} && {!isNull driver _veh}, "REACT_HELI_IS_A_HELICOPTER", typeOf _veh] call A38QA_check;
        sleep 12;
        [alive _veh && {((getPosATL _veh) select 2) > 15}, "REACT_HELI_STAYS_IN_THE_AIR", getPosATL _veh] call A38QA_check;
    };
};

// A plane under a stand-in: the three tasks, one after another
A38QA_pilotTask = {
    params ["_code", "_limit"];
    // The tick closes a finished task first and sets its pause then.
    [{ count A38_SOFAIR == 0 }, 15] call A38QA_until;
    A38_SOFAIR_NEXT set [A38QA_UID1, 0];
    private _found = [{ ((keys A38_SOFAIR) findIf { private _o = [_x] call A38QA_op; count _o > 0 && {((_o select OP_DATA) select 5) == _code} }) >= 0 }, _limit] call A38QA_until;
    [_found, "AIR_OFFER_" + _code, keys A38_SOFAIR] call A38QA_check;
    private _id = "";
    { private _o = [_x] call A38QA_op; if (count _o > 0 && {((_o select OP_DATA) select 5) == _code}) then { _id = _x; }; } forEach (keys A38_SOFAIR);
    _id
};
A38QA_AIRTASK = {
    private _p1 = A38QA_P1;
    private _home = getPosATL _p1;
    // A short run stands on stage 1, where the GUR group is neutral and gets no tasks: that is the next check.
    private _wasEngaged = (call A38QA_act) select 10;
    private _stageNow = call A38QA_stage;
    private _plane = createVehicle ["B_Plane_Fighter_01_F", [9000, 14000, 1500], [], 0, "FLY"];
    _plane setPosATL [9000, 14000, 1500];
    _plane setDir 90;
    _plane setVelocity [200, 0, 0];
    _plane allowDamage false;
    _plane flyInHeight 1500;
    _p1 assignAsDriver _plane;
    _p1 moveInDriver _plane;
    [driver _plane == _p1, "AIR_PILOT_SEATED", driver _plane] call A38QA_check;
    if (!_wasEngaged && {_stageNow <= 2}) then {
        sleep 25;
        [count A38_SOFAIR == 0, "AIR_NEUTRAL_GROUP_GETS_NO_TASK", keys A38_SOFAIR] call A38QA_check;
    };
    // The act tick writes a new state on every pass: only its own request lasts.
    A38_ACT_ENGAGED_REQ = true;

    // The radar: destroyed at once, the op closes by itself
    private _id = ["RADAR", 45] call A38QA_pilotTask;
    if (_id != "") then {
        private _scene = A38_SOFAIR get _id;
        private _radar = (_scene get "targets") select 0;
        [alive _radar, "AIR_RADAR_STANDS", typeOf _radar] call A38QA_check;
        [count (_scene get "defence") > 0, "AIR_RADAR_HAS_AIR_DEFENCE", (_scene get "defence") apply { typeOf _x }] call A38QA_check;
        [(getMarkerType (_scene get "marker")) != "", "AIR_RADAR_MARKER", _scene get "marker"] call A38QA_check;
        [([_id] call A38QA_op) select OP_PLAYERS isEqualTo [[A38QA_UID1, "ACCEPTED"]], "AIR_ACCEPTED_FOR_THE_PILOT"] call A38QA_check;
        _radar setDamage 1;
        private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 60] call A38QA_until;
        [_won, "AIR_RADAR_SUCCEEDED", [_id] call A38QA_opState] call A38QA_check;
    };

    // The strikers: they fly, and over their target the task fails
    _id = ["STRIKERS", 45] call A38QA_pilotTask;
    if (_id != "") then {
        private _scene = A38_SOFAIR get _id;
        private _jets = _scene get "targets";
        [count _jets == 2, "AIR_STRIKERS_TWO", _jets apply { typeOf _x }] call A38QA_check;
        sleep 10;
        [({ alive _x && {((getPosATL _x) select 2) > 60} } count _jets) == 2, "AIR_STRIKERS_FLY", _jets apply { getPosATL _x }] call A38QA_check;
        private _goal = ([_id] call A38QA_op) select OP_POS;
        private _lead = _jets select 0;
        _lead setPosATL [(_goal select 0) + 300, _goal select 1, 350];
        private _lost = [{ ([_id] call A38QA_opState) == "FAILED" }, 60] call A38QA_until;
        [_lost, "AIR_STRIKERS_REACH_THE_TARGET", [_id] call A38QA_opState] call A38QA_check;
    };

    // The bomber: a real Tu-95, friends and enemies around, shot down in the end
    _id = ["BOMBER", 45] call A38QA_pilotTask;
    if (_id != "") then {
        private _scene = A38_SOFAIR get _id;
        private _bomber = (_scene get "targets") select 0;
        [(toLower typeOf _bomber find "tu95") >= 0, "AIR_BOMBER_IS_A_TU95", typeOf _bomber] call A38QA_check;
        [count (_scene get "hunters") == 2, "AIR_BOMBER_HAS_WINGMEN", count (_scene get "hunters")] call A38QA_check;
        private _enemies = ((_scene get "objects") - [_bomber]) select { side effectiveCommander _x == east && {_x isKindOf "Plane"} };
        [count _enemies >= 1, "AIR_BOMBER_HAS_AN_ESCORT", _enemies apply { typeOf _x }] call A38QA_check;
        sleep 10;
        [alive _bomber && {((getPosATL _bomber) select 2) > 300}, "AIR_BOMBER_FLIES", getPosATL _bomber] call A38QA_check;
        _bomber setDamage 1;
        private _won = [{ ([_id] call A38QA_opState) == "SUCCEEDED" }, 60] call A38QA_until;
        [_won, "AIR_BOMBER_SUCCEEDED", [_id] call A38QA_opState] call A38QA_check;
    };

    // Out of the plane no new task comes
    moveOut _p1;
    [_p1, _home] call A38QA_move;
    deleteVehicle _plane;
    A38_SOFAIR_NEXT set [A38QA_UID1, 0];
    sleep 12;
    [count A38_SOFAIR == 0, "AIR_NOTHING_ON_THE_GROUND", keys A38_SOFAIR] call A38QA_check;
};

// Free play on a real war: a campaign without the Ukrainian profile
A38QA_FREEPLAY = {
    private _profiles = A38_EXT get "SOF";
    private _ops = +A38_OPS;
    { if ((_x select 1) == "UA") then { _x set [1, "US"]; }; } forEach _profiles;
    (A38_EXT get "SOF_ACT") set [7, "FREE"];
    A38_EXT set ["SOF_FREE", [0, 0]];
    private _orders = [{ (A38_OPS findIf { ((_x select OP_ID) find "A38-FREE-") == 0 }) >= 0 }, 40] call A38QA_until;
    [_orders, "FREE_ORDER_ISSUED", A38_EXT get "SOF_FREE"] call A38QA_check;
    private _seen = [];
    for "_seq" from 0 to 13 do {
        private _row = [_seq, A38_SECTORS] call A38_fnc_sofFreePlan;
        if (count _row == 8) then { _seen pushBackUnique (_row select 0); };
    };
    [count _seen >= 5, "FREE_ORDERS_ON_THE_REAL_MAP", _seen] call A38QA_check;
    [(([1, "FREE", []] call A38_fnc_sofActPlan) select 0) == "Подступы", "FREE_PLAN_TITLE"] call A38QA_check;
    [count ((["INTRO", "FREE"] call A38_fnc_sofActLines)) == 3, "FREE_INTRO"] call A38QA_check;
};

// The vehicles of the mods, the flags, the targets of the air tasks
A38QA_MODS2 = {
    private _vanilla = {
        params ["_cls"];
        private _from = configSourceAddonList (configFile >> "CfgVehicles" >> _cls);
        count _from > 0 && {((toLower (_from select 0)) find "a3_") == 0}
    };
    if !(isClass (configFile >> "CfgFactionClasses" >> "ADFRC_F_MD")) exitWith { "the new faction mods are not in this run" call A38QA_note; };
    private _aus = A38_POOLS select (A38_POOLS findIf { (_x select 0) == "AUS" });
    private _ca = A38_POOLS select (A38_POOLS findIf { (_x select 0) == "CA" });
    [(_aus select 2) == "ADFRC_F_MD", "FACTION_AUS_ADF", _aus select 2] call A38QA_check;
    [count (_aus select 3) > 5 && {count (_aus select 6) > 0}, "FACTION_AUS_FULL", [count (_aus select 3), count (_aus select 5), count (_aus select 6), count (_aus select 7)]] call A38QA_check;
    [((_ca select 2) find "TFC_") == 0, "FACTION_CA_TFC", _ca select 2] call A38QA_check;
    [count (_ca select 3) > 5 && {((_ca select 3) findIf { (toLower _x find "_ar_f") < 0 }) < 0}, "FACTION_CA_ARID_INFANTRY", _ca select 3] call A38QA_check;
    [((_ca select 6) findIf { (toLower _x find "leopard") >= 0 }) >= 0, "FACTION_CA_LEOPARD", _ca select 6] call A38QA_check;
    private _bad = [];
    { private _row = _x; for "_k" from 4 to 9 do { _bad append ((_row select _k) select { [_x] call _vanilla }); }; } forEach A38_POOLS;
    [count _bad == 0, "POOLS_WITHOUT_VANILLA", _bad select [0, 8]] call A38QA_check;
    private _air = (A38_WORLD_AIR select 0) + (A38_WORLD_AIR select 1) + A38_WORLD_AA;
    [(_air findIf { [_x] call _vanilla }) < 0, "AIR_AND_AA_WITHOUT_VANILLA", _air select { [_x] call _vanilla }] call A38QA_check;
    {
        [count (_x select 0) > 0 && {count (_x select 1) > 0}, _x select 2, _x select [0, 2]] call A38QA_check;
    } forEach [[A38_WORLD_FIGHTERS select 0, A38_WORLD_FIGHTERS select 1, "FIGHTERS_BOTH_SIDES"], [A38_WORLD_STRIKERS select 0, A38_WORLD_STRIKERS select 1, "STRIKERS_BOTH_SIDES"]];
    [count A38_WORLD_AA > 0, "MOD_AIR_DEFENCE", A38_WORLD_AA] call A38QA_check;
    [(A38_SHOP_CATALOG findIf { (_x select 6) != "" && {!((_x select 6) isKindOf "CAManBase")} && {!((_x select 6) isKindOf "StaticWeapon")} && {[_x select 6] call _vanilla} }) < 0, "SHOP_WITHOUT_VANILLA_VEHICLES"] call A38QA_check;
};
A38QA_FLAGS = {
    private _p1 = A38QA_P1;
    [count A38_FLAG_LIST == count A38_SECTORS, "FLAG_IN_EVERY_DISTRICT", count A38_FLAG_LIST] call A38QA_check;
    private _list = A38_SECTORS select { (_x select S_OWNER) in [SIDE_E, SIDE_G] && {(_x select S_ID) != "NW_WILLARE"} };
    if (count _list == 0) exitWith { "no enemy district" call A38QA_note; };
    private _sector = _list select 0;
    private _sid = _sector select S_ID;
    private _flag = A38_FLAGS get _sid;
    private _at = (getPosATL _flag) getPos [5, 0];
    [_p1, _at] call A38QA_move;
    private _grp = createGroup [east, true];
    private _foe = _grp createUnit [(A38_POOLS select (A38_POOLS findIf { (_x select 1) == SIDE_E })) select 3 select 0, _flag getPos [40, 90], [], 0, "NONE"];
    { _foe disableAI _x; } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET"];
    sleep 8;
    [!(_sid in A38_FLAG_OPEN), "FLAG_CLOSED_WITH_ENEMY_NEAR", _sid] call A38QA_check;
    [_p1, _sid, "CHECK"] call A38_fnc_flagRaise;
    [_p1, _sid, "RAISE"] call A38_fnc_flagRaise;
    sleep 7;
    [((A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == _sid })) select S_OWNER) != SIDE_W, "FLAG_NOT_RAISED_WITH_ENEMY_NEAR"] call A38QA_check;
    A38_OPS pushBack ["A38-FREE-QA", "MAIN", "COALITION_OBJECTIVE", "Флаг", "qa", _sid, +(_sector select S_POS), [], A38_NOW, A38_NOW + 21600, "ACTIVE", [],
        5, 4, "", "WCOM", [false, 0, [], "", false, "TAKE_A", 0, [], 0, []], 0];
    private _clear = {
        { if (side group _x != west && {side group _x != civilian}) then { _x setDamage 1; }; } forEach ((getPosATL _flag) nearEntities [["CAManBase", "LandVehicle"], 450]);
        _sid in A38_FLAG_OPEN
    };
    private _opened = [_clear, 90] call A38QA_until;
    [_opened, "FLAG_OPENS_WHEN_THE_ENEMY_IS_OUT", A38_FLAG_OPEN] call A38QA_check;
    [_p1, _sid, "RAISE"] call A38_fnc_flagRaise;
    private _taken = [{ ((_sector select S_OWNER) == SIDE_W) }, 15] call A38QA_until;
    [_taken && {(_sector select S_CONTROL) == 100}, "FLAG_TAKES_THE_DISTRICT", [_sector select S_OWNER, _sector select S_CONTROL]] call A38QA_check;
    private _done = [{ private _i = A38_OPS findIf { (_x select OP_ID) == "A38-FREE-QA" }; _i >= 0 && {((A38_OPS select _i) select OP_STATE) == "SUCCEEDED"} }, 60] call A38QA_until;
    [_done, "FLAG_CLOSES_THE_ORDER"] call A38QA_check;
    [(_flag getVariable ["A38_flagOwner", -9]) == SIDE_W, "FLAG_IN_NATO_COLOURS", flagTexture _flag] call A38QA_check;
    // An air target out of the fight without being dead to the engine
    private _at2 = [getPosATL _p1, 200, 600, 12, 0, 0.3, 0] call BIS_fnc_findSafePos;
    private _radar = ["O_Radar_System_02_F", east, _at2] call A38_fnc_sofAirSpawn;
    private _veh = _radar select 0;
    [!isNull _veh && {!([_veh] call A38_fnc_sofAirDown)}, "AIR_DOWN_FRESH_RADAR_WORKS", typeOf _veh] call A38QA_check;
    { _x setDamage 1; } forEach crew _veh;
    sleep 1;
    [alive _veh && {[_veh] call A38_fnc_sofAirDown}, "AIR_DOWN_DEAD_CREW_COUNTS", alive _veh] call A38QA_check;
    deleteVehicle _veh;
    private _tank = [selectRandom (A38_POOLS select (A38_POOLS findIf { (_x select 1) == SIDE_E })) select 6 select 0, east, _at2] call A38_fnc_sofAirSpawn;
    if (!isNull (_tank select 0)) then {
        (_tank select 0) setDamage 0.7;
        [alive (_tank select 0) && {[_tank select 0] call A38_fnc_sofAirDown}, "AIR_DOWN_DAMAGED_COUNTS", damage (_tank select 0)] call A38QA_check;
        { deleteVehicle _x; } forEach crew (_tank select 0);
        deleteVehicle (_tank select 0);
    };
};

A38QA_T0 = diag_tickTime;
if (A38QA_PHASE == "LOAD") then {
    ["LOADCHECK", A38QA_LOADCHECK, 180, true] call A38QA_section;
} else {
    ["BOOT", A38QA_BOOT, 180, true] call A38QA_section;
    ["JOIN", A38QA_JOIN, 90, true] call A38QA_section;
    ["REPORTS", A38QA_REPORTS, 300] call A38QA_section;
    ["PURE", A38QA_PURE, 120] call A38QA_section;
    ["STAGE1", A38QA_STAGE1, 150] call A38QA_section;
    ["STAGE2", A38QA_STAGE2, 330] call A38QA_section;
    ["STAGE3FACTS", A38QA_STAGE3FACTS, 30] call A38QA_section;
    ["SUPPORT", A38QA_SUPPORT, 720] call A38QA_section;
    ["STAGE3", A38QA_STAGE3, 240] call A38QA_section;
    ["STAGE4", A38QA_STAGE4, 240] call A38QA_section;
    ["LANDING", A38QA_LANDING, 180] call A38QA_section;
    ["REPORTER", A38QA_REPORTER, 180] call A38QA_section;
    ["DIRECTOR", A38QA_DIRECTOR, 120] call A38QA_section;
    ["REPORTS2", A38QA_REPORTS2, 120] call A38QA_section;
    ["AIRTASK", A38QA_AIRTASK, 300] call A38QA_section;
    ["MODS2", A38QA_MODS2, 30] call A38QA_section;
    ["FLAGS", A38QA_FLAGS, 200] call A38QA_section;
    ["ROADS", A38QA_ROADS, 480] call A38QA_section;
    ["SAVE", A38QA_SAVE, 60] call A38QA_section;
    ["FREEPLAY", A38QA_FREEPLAY, 90] call A38QA_section;
    ["EVACLAB", A38QA_EVACLAB, 240, false, true] call A38QA_section;
    ["ROADLAB", A38QA_ROADLAB, 120, false, true] call A38QA_section;
};
diag_log text format ["[A38][ACT1] SUMMARY phase %1 pass %2 fail %3 seconds %4", A38QA_PHASE, A38QA_NPASS, A38QA_NFAIL, round (diag_tickTime - A38QA_T0)];
diag_log text "[A38][ACT1] DONE";
