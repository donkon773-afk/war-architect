/* Low-frequency director. Per-player reports and shared event budgets use real seconds. */
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted} || {isNil "A38_WORLD_NEXT_TICK"}) exitWith {};
private _now = diag_tickTime;
if (_now < A38_WORLD_NEXT_TICK) exitWith {};
A38_WORLD_NEXT_TICK = _now + 12;

private _human = allPlayers select {alive _x && {!(_x isKindOf "HeadlessClient_F")}};
private _players = _human select {side group _x == west};
private _rels = A38_POLITICS select P_RELATIONS;
private _eastHostile = REL(_rels,SIDE_W,SIDE_E) < 0;
private _visible = {
    params ["_witness", "_target"];
    private _a = eyePos _witness;
    private _b = eyePos _target;
    !terrainIntersectASL [_a, _b] && {!lineIntersects [_a, _b, vehicle _witness, vehicle _target]}
};

A38_WORLD_ASSETS = A38_WORLD_ASSETS select {
    _x params ["_kind", "_veh", "_group", "_crew", "_born", "_expires", "_anchor", ["_support", false]];
    private _air = _kind in ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"];
    private _vehiclePlayers = !isNull _veh && {crew _veh findIf {isPlayer _x} >= 0};
    private _position = if (!isNull _veh) then {getPosATL _veh} else {
        if (!isNull _group && {!isNull leader _group}) then { getPosATL leader _group } else { _anchor }
    };
    private _limit = if (_air) then { 5800 } else { 1700 };
    // Support aircraft fly to a point no player may be near, so only their expiry removes them.
    private _far = !_support && {(_human findIf { _x distance2D _position < _limit }) < 0};
    private _offscreen = (_human findIf { _x distance2D _position < 1050 }) < 0;
    private _tooOld = (_now >= _expires && {_offscreen}) || {_far && {_now - _born > 85}};
    if (!_vehiclePlayers && {_tooOld}) then {
        { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach _crew;
        if (!isNull _veh) then { deleteVehicle _veh; };
        if (!isNull _group && {count units _group == 0}) then { deleteGroup _group; };
        false
    } else { true }
};

if (A38_DEBUG && {_now >= A38_WORLD_NEXT_DIAG}) then {
    A38_WORLD_NEXT_DIAG = _now + 60;
    private _airKinds = ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"];
    private _air = {(_x select 0) in _airKinds} count A38_WORLD_ASSETS;
    ["WORLD", ["air=%1 ground=%2 civilians=%3 players=%4",
        _air, count A38_WORLD_ASSETS - _air, count (missionNamespace getVariable ["A38_CIVS", []]), count _players
    ]] call A38_fnc_log;
};

private _state = A38_EXT get "WORLD";
private _seen = _state select 2;
{
    private _op = _x;
    private _kind = _op select OP_KIND;
    private _id = _op select OP_ID;
    if ((_op select OP_STATE) == "SUCCEEDED" && {_kind in ["CONVOY", "EVAC", "NEGOTIATE", "SOF_AID", "SOF_ESCORT", "SOF_EVAC", "SOF_CORRIDOR"]}
        && {!(_id in _seen)} && {A38_NOW - (_op select OP_DEADLINE) < 600}) then {
        _seen pushBack _id;
        private _sid = _op select OP_SECTOR;
        private _helpers = (_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" };
        if (count _helpers > 0 && {_kind != "CONVOY" || {((_op select OP_DATA) param [1, "FOOD"]) != "AMMO"}}) then {
            [_sid, "", [7, 8] select (_kind == "SOF_CORRIDOR"), 0] call A38_fnc_sofWorldTrust;
            { [_sid, _x select 0, 0, 14] call A38_fnc_sofWorldTrust; } forEach _helpers;
        };
    };
} forEach A38_OPS;
if (count _seen > 120) then { _seen deleteRange [0, count _seen - 120]; };
if (count _players == 0) exitWith {};

private _activeUids = _players apply { getPlayerUID _x };
if (!isMultiplayer) then { _activeUids pushBackUnique "_SP_PLAYER_"; };
{
    if (!(_x in _activeUids) && {_now - ((A38_WORLD_INTEL get _x) select 2) > 1800}) then {
        A38_WORLD_INTEL deleteAt _x;
        A38_WORLD_DWELL deleteAt _x;
        A38_WORLD_SPOTTED deleteAt _x;
    };
} forEach (keys A38_WORLD_INTEL);

private _strike = [];
private _highest = 0;
{
    private _unit = _x;
    private _uid = getPlayerUID _unit;
    if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
    if (_uid != "") then {
        private _sec = A38_SECTORS findIf { _unit distance2D (_x select S_POS) <= ((_x select S_RADIUS) + 250) };
        private _sid = if (_sec < 0) then { "" } else { (A38_SECTORS select _sec) select S_ID };
        private _disposition = [_unit, _sid] call A38_fnc_sofWorldDisposition;
        private _trust = _disposition select 2;
        private _ground = !((vehicle _unit) isKindOf "Air" && {((getPosATL vehicle _unit) select 2) > 30});
        private _intel = A38_WORLD_INTEL getOrDefault [_uid, [0, [], -1000, "", -1000]];
        private _dwell = A38_WORLD_DWELL getOrDefault [_uid, ["", _now, -1000]];
        if ((_dwell select 0) != _sid) then { _dwell set [0, _sid]; _dwell set [1, _now]; };
        A38_WORLD_DWELL set [_uid, _dwell];
        private _seenByEnemy = false;
        if (_ground && {_eastHostile} && {!A38_QA}) then {
            private _observers = _unit nearEntities [["CAManBase", "LandVehicle"], 560];
            _seenByEnemy = (_observers findIf {
                alive _x && {side group effectiveCommander _x == east}
                && {_x knowsAbout _unit > 1.1 || {_x knowsAbout (vehicle _unit) > 1.35}}
                && {[effectiveCommander _x, _unit] call _visible}
            }) >= 0;
            if (_seenByEnemy) then { [_unit, 15, "Визуальный контакт"] call A38_fnc_sofWorldIntel; };
            if (_sid != "" && {_trust <= -30} && {_now - (_dwell select 1) > 32}
                && {_now > (_dwell select 2)}) then {
                _dwell set [2, _now + 100 + random 45];
                private _witnesses = missionNamespace getVariable ["A38_CIVS", []];
                private _witness = _witnesses findIf {
                    alive _x && {_unit distance2D _x < 225}
                    && {(_x getVariable ["A38_civSector", ""]) == _sid}
                    && {[_x, _unit] call _visible}
                };
                if (_witness >= 0 && {random 100 < (-_trust * 0.7)}) then {
                    [_unit, 35, "Донос местного жителя"] call A38_fnc_sofWorldIntel;
                    A38_WORLD_SPOTTED set [_uid, _now + 90];
                    ["INTEL", "Местный источник", format ["В районе «%1» вас узнали. Один из жителей передал сведения о вашем отряде.", _disposition select 0], [_unit]] call A38_fnc_radioSay;
                };
            };
        };
        _intel = A38_WORLD_INTEL getOrDefault [_uid, _intel];
        private _age = _now - (_intel select 2);
        if (_age > 10 && {!_seenByEnemy}) then {
            private _decay = [4, 1] select ((A38_WORLD_SPOTTED getOrDefault [_uid, 0]) > _now);
            _intel set [0, ["ALERT", _intel select 0, -_decay] call A38_fnc_sofWorldRules];
        };
        A38_WORLD_INTEL set [_uid, _intel];
        private _alert = _intel select 0;
        private _status = [round _alert, _sid] + _disposition + [["", _intel select 3] select (_alert > 0)];
        if !(_status isEqualTo (_unit getVariable ["A38_worldStatus", []])) then {
            _unit setVariable ["A38_worldStatus", _status, true];
        };
        private _fromWitness = (A38_WORLD_SPOTTED getOrDefault [_uid, 0]) > _now;
        private _gate = [58, 34] select _fromWitness;
        if (_ground && {_alert >= _gate} && {_alert > _highest} && {_age < 100}
            && {count (_intel select 1) == 3} && {_now - (_intel select 4) > 520}) then {
            _highest = _alert;
            _strike = [_unit, _intel, _age, _fromWitness];
        };
    };
} forEach _players;

if (A38_QA || {A38_ACTIVITY <= 0}) exitWith {};
if (_eastHostile && {count _strike > 0} && {_now >= A38_WORLD_NEXT_STRIKE}) exitWith {
    _strike params ["_unit", "_intel", "_age", "_fromWitness"];
    // A NATO interceptor over the point keeps strike aircraft away from it.
    private _cover = missionNamespace getVariable ["A38_SUPPORT_CAP", []];
    if (count _cover == 2 && {_now < (_cover select 1)} && {((_intel select 1) distance2D (_cover select 0)) < 3000}) exitWith {};
    private _airKinds = ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"];
    private _airCap = [2, 3, 4] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
    if ({ (_x select 0) in _airKinds } count A38_WORLD_ASSETS >= _airCap) exitWith {};
    private _cruise = _highest >= 79 && {count A38_WORLD_BOMBERS > 0} && {!isNil "rhs_fnc_tu95_AI_launch"}
        && {A38_NOW >= (A38_EXT getOrDefault ["SOF_STRIKE_DENIED_UNTIL", 0])};
    private _shot = ["CAS", "CRUISE"] select _cruise;
    private _report = +(_intel select 1);
    private _recipients = _players select { _x distance2D _report < 3000 || {_x == _unit} };
    A38_WORLD_NEXT_STRIKE = _now + ([330, 560] select _cruise) + random 55;
    _intel set [4, _now];
    [_shot, _report, _highest, _age, _recipients] spawn A38_fnc_sofWorldStrike;
};
if (_now < A38_WORLD_NEXT_EVENT) exitWith {};
A38_WORLD_NEXT_EVENT = _now + ([125, 90] select (A38_ACTIVITY > 1)) + random 55;
A38_WORLD_EVENT_SLOT = (A38_WORLD_EVENT_SLOT + 1) mod count _players;
private _anchor = _players select A38_WORLD_EVENT_SLOT;
private _centre = getPosATL _anchor;
_centre set [2, 0];
private _status = _anchor getVariable ["A38_worldStatus", [0, "", "Вне населённых районов", "Нейтралитет", 0, ""]];
private _sid = _status select 1;
private _trust = _status select 4;
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
private _town = if (_j < 0) then { [] } else { A38_SECTORS select _j };
private _hot = count _town > 0 && {(_town select S_THREAT) >= 28 || {(_town select S_OWNER) == SIDE_E}};
private _kinds = ["FLIGHT", "FLIGHT", "PATROL", "BREAKDOWN", "CHAT", "CHAT"];
if (_trust >= 30) then { _kinds pushBack "RELIEF"; };
if (_eastHostile) then {
    _kinds pushBack "DOGFIGHT";
    if (_hot || {_trust < -30}) then { _kinds append ["ARMOR", "ARMOR", "DOGFIGHT", "PATROL"]; };
};
if (_sid == "" || {_now < (A38_WORLD_EVENT_TOWNS getOrDefault [_sid, 0])}) then {
    _kinds = _kinds - ["CHAT", "BREAKDOWN", "RELIEF"];
};
private _kind = selectRandom _kinds;
private _audience = _players select { _x distance2D _centre < 2800 };
private _say = { params ["_speaker", "_text"]; ["INTEL", _speaker, _text, _audience] call A38_fnc_radioSay; };
private _hostileLocal = _eastHostile && {_anchor distance2D getMarkerPos "A38_base" > 1600}
    && {_hot || {_trust < -30}};
switch (_kind) do {
    case "CHAT": {
        private _civs = missionNamespace getVariable ["A38_CIVS", []];
        if (_civs findIf { alive _x && {_x distance2D _anchor < 420} && {(_x getVariable ["A38_civSector", ""]) == _sid} } >= 0) then {
            private _lines = if (_trust <= -30) then {
                ["К чужим здесь разговор короткий. К ночи уходите с дороги.", "Не светите эмблемами. В городе уже спрашивают, кто вы."]
            } else { if (_trust >= 30) then {
                ["Если нужен ночлег, в старой мастерской вас пустят. Скажите, что от дорожной бригады.", "Спасибо, что держите дорогу. Дети наконец снова ездят в школу."]
            } else {
                ["Здесь людям бы воды и дизеля. Остальное они давно перестали обсуждать.", "До рынка лучше добираться засветло. Местные после заката запирают двери."]
            } };
            ["Местные", selectRandom _lines] call _say;
            A38_WORLD_EVENT_TOWNS set [_sid, _now + 240];
        };
    };
    case "BREAKDOWN": {
        private _row = ["BREAKDOWN", 3, _centre] call A38_fnc_sofWorldSpawn;
        if (!isNull (_row select 0)) then {
            ["Дорожная служба", "На обочине поблизости оставили сломанный гражданский автомобиль. Люди ушли пешком."] call _say;
            A38_WORLD_EVENT_TOWNS set [_sid, _now + 240];
        };
    };
    case "RELIEF": {
        private _box = (["RELIEF", 3, _centre] call A38_fnc_sofWorldSpawn) select 0;
        if (!isNull _box) then {
            ["Местные", format ["Оставили вам перевязочные средства. Около %1 м, азимут %2°.",
                round (_centre distance2D _box), round (_centre getDir _box)
            ]] call _say;
            A38_WORLD_EVENT_TOWNS set [_sid, _now + 240];
        };
    };
    case "PATROL": {
        private _row = ["PATROL", [SIDE_W, SIDE_E] select _hostileLocal, _centre] call A38_fnc_sofWorldSpawn;
        if (!isNull (_row select 1)) then {
            ["Наблюдатель", ["Свой патруль работает на подходе. Проверьте опознавание.", "Возле дороги замечен патруль ОСПД."] select _hostileLocal] call _say;
        };
    };
    case "ARMOR": {
        if (_hostileLocal) then {
            private _enemy = ["ARMOR", SIDE_E, _centre, random 360] call A38_fnc_sofWorldSpawn;
            if (!isNull (_enemy select 0)) then {
                ["ARMOR", SIDE_W, _centre, random 360] call A38_fnc_sofWorldSpawn;
                ["Разведка", "Слышны гусеницы. В район входит вражеская бронетехника."] call _say;
            };
        };
    };
    case "FLIGHT": {
        private _enemy = _eastHostile && {random 1 < 0.36};
        private _row = ["FLIGHT", [SIDE_W, SIDE_E] select _enemy, _centre] call A38_fnc_sofWorldSpawn;
        if (!isNull (_row select 0)) then {
            ["Пост ПВО", ["Дружественная авиация проходит над районом.", "Воздушная разведка ОСПД на проходе. Пока признаков атаки нет."] select _enemy] call _say;
        };
    };
    case "DOGFIGHT": {
        private _airKinds = ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"];
        private _cap = [2, 3, 4] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
        if ({ (_x select 0) in _airKinds } count A38_WORLD_ASSETS <= _cap - 2) then {
            private _heading = random 360;
            private _east = (["DOGFIGHT", SIDE_E, _centre, _heading] call A38_fnc_sofWorldSpawn) select 0;
            private _west = (["DOGFIGHT", SIDE_W, _centre, (_heading + 180) mod 360] call A38_fnc_sofWorldSpawn) select 0;
            if (!isNull _east && {!isNull _west}) then {
                (driver _east) reveal [_west, 4];
                (driver _west) reveal [_east, 4];
                (driver _east) doTarget _west;
                (driver _west) doTarget _east;
                ["Пост ПВО", "В районе воздушный перехват. Истребители НАТО и ОСПД вступают в бой."] call _say;
            } else {
                // A failed second spawn never leaves a single strike aircraft as a phantom dogfight.
                {
                    if (!isNull _x) then {
                        private _failed = _x;
                        private _i = A38_WORLD_ASSETS findIf {(_x select 1) == _failed};
                        if (_i >= 0) then {
                            private _asset = A38_WORLD_ASSETS deleteAt _i;
                            { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach (_asset select 3);
                            deleteVehicle _failed;
                            private _group = _asset select 2;
                            if (!isNull _group && {count units _group == 0}) then { deleteGroup _group; };
                        };
                    };
                } forEach [_east, _west];
            };
        };
    };
};
