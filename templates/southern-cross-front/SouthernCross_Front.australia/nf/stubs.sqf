// «Южный крест · Фронт» — базовые переменные состояния, возрождение игроков и страховочные заглушки
// для старых модулей движка, где ещё могли остаться обращения к вырезанным файлам.
// Грузится на всех машинах сразу после sx\core.sqf.

// Гасим отладочный спам мода DrongosDroneTweaks на всех машинах
missionNamespace setVariable ["ddtDebug", false];

// Состояние миссии: война идёт с первой секунды, фаза 2
NF_phase = 2;
NF_startDone = true;
NF_startKey = "";
if (isNil "NF_winner") then { NF_winner = "" };
if (isNil "NF_saveRestoring") then { NF_saveRestoring = false };
if (isNil "NF_townHooks") then { NF_townHooks = [] };
if (isNil "NF_phaseHooks") then { NF_phaseHooks = [] };
if (isNil "NF_winHooks") then { NF_winHooks = [] };

// Заглушки ролевой части (на случай обращений из старых модулей)
NF_storyPublic = "";
NF_storyPeople = [];
NF_storySpecial = [];
NF_storyPremise = "";
NF_startLore = "";
NF_startList = [];

if (isNil "NF_fnc_rpPerson") then { NF_fnc_rpPerson = { createHashMap } };
if (isNil "NF_fnc_rpContactOn") then { NF_fnc_rpContactOn = { false } };

// Заглушки старых таблиц и переменных
if (isNil "NF_case") then { NF_case = createHashMap };
if (isNil "NF_caseItems") then { NF_caseItems = [] };
if (isNil "NF_caseRows") then { NF_caseRows = [] };
if (isNil "NF_intelEvidenceRev") then { NF_intelEvidenceRev = 0 };

if (isNil "NF_stBarrageAt") then { NF_stBarrageAt = 0 };
if (isNil "NF_stEnd") then { NF_stEnd = 0 };
if (isNil "NF_stHold") then { NF_stHold = false };
if (isNil "NF_stHuntAt") then { NF_stHuntAt = 0 };
if (isNil "NF_stMast") then { NF_stMast = objNull };
if (isNil "NF_stOut") then { NF_stOut = false };
if (isNil "NF_stPos") then { NF_stPos = [0, 0, 0] };
if (isNil "NF_stTower") then { NF_stTower = objNull };
if (isNil "NF_stWave") then { NF_stWave = 0 };

// Заглушки вырезанных функций (возвращают безопасные пустые значения нужного типа)
if (isNil "NF_fnc_caseContext") then { NF_fnc_caseContext = { "" } };
if (isNil "NF_fnc_caseDecide") then { NF_fnc_caseDecide = { false } };
if (isNil "NF_fnc_caseDeny") then { NF_fnc_caseDeny = { "" } };
if (isNil "NF_fnc_caseEsc") then { NF_fnc_caseEsc = {} };
if (isNil "NF_fnc_caseGuest") then { NF_fnc_caseGuest = { objNull } };
if (isNil "NF_fnc_caseItem") then { NF_fnc_caseItem = { objNull } };
if (isNil "NF_fnc_caseItemGone") then { NF_fnc_caseItemGone = { false } };
if (isNil "NF_fnc_caseLost") then { NF_fnc_caseLost = { false } };
if (isNil "NF_fnc_caseSave") then { NF_fnc_caseSave = { [] } };
if (isNil "NF_fnc_caseTell") then { NF_fnc_caseTell = {} };
if (isNil "NF_fnc_conAfterLoad") then { NF_fnc_conAfterLoad = {} };
if (isNil "NF_fnc_conKnows") then { NF_fnc_conKnows = { false } };
if (isNil "NF_fnc_conLead") then { NF_fnc_conLead = { "" } };
if (isNil "NF_fnc_conLeadBy") then { NF_fnc_conLeadBy = { "" } };
if (isNil "NF_fnc_escapeEquip") then { NF_fnc_escapeEquip = {} };
if (isNil "NF_fnc_escapeHeal") then { NF_fnc_escapeHeal = {} };
if (isNil "NF_fnc_evAdd") then { NF_fnc_evAdd = { false } };
if (isNil "NF_fnc_evHas") then { NF_fnc_evHas = { false } };
if (isNil "NF_fnc_huntsmanKit") then { NF_fnc_huntsmanKit = {} };
if (isNil "NF_fnc_intelGain") then { NF_fnc_intelGain = {} };
if (isNil "NF_fnc_siteProp") then { NF_fnc_siteProp = { objNull } };
if (isNil "NF_fnc_siteTown") then { NF_fnc_siteTown = { "" } };

// Группа игроков коалиции на старте сервера (определяется по первому игроку/слоту WEST)
if (isServer && {isNil "NF_playerGroup"}) then {
    NF_playerGroup = grpNull;
    private _westPlayers = (call NF_fnc_utilPlayers) select { side group _x == SX_sideW };
    if (_westPlayers isNotEqualTo []) then {
        NF_playerGroup = group (_westPlayers select 0);
    } else {
        private _playableWest = playableUnits select { side group _x == SX_sideW };
        if (_playableWest isNotEqualTo []) then {
            NF_playerGroup = group (_playableWest select 0);
        } else {
            if (!isMultiplayer && {!isNull player} && {side group player == SX_sideW}) then {
                NF_playerGroup = group player;
            };
        };
    };
    if (!isNull NF_playerGroup) then { publicVariable "NF_playerGroup" };
};

// [юнит, откудаПогиб] → сервер ставит бойца WEST к живому товарищу по группе или к базе/КШМ коалиции
NF_fnc_respawnPlace = {
    params [["_u", objNull, [objNull]], ["_from", [], [[]]]];
    if (!isServer || {isNull _u} || {!alive _u}) exitWith {};
    if (_u isKindOf "HeadlessClient_F") exitWith {};

    // Бойца коалиции держим в общей группе игроков NF_playerGroup
    private _sideStr = _u call NF_fnc_sideStr;
    if (_sideStr == "WEST" || {side group _u == SX_sideW}) then {
        private _pg = missionNamespace getVariable ["NF_playerGroup", grpNull];
        private _pgAlive = !isNull _pg && { ({ alive _x } count (units _pg)) > 0 };
        if (_pgAlive) then {
            if (group _u != _pg) then { [_u, "joinSilent", _pg] call NF_fnc_netCall };
        } else {
            if (!isNull (group _u)) then {
                NF_playerGroup = group _u;
                publicVariable "NF_playerGroup";
            };
        };
    };

    // 1. Живой товарищ по группе на суше/в пешем строю (или рядом с его машиной на земле)
    private _p = [];
    private _mates = (units group _u) select {
        _x != _u && {alive _x} && {!(surfaceIsWater (getPosATL _x))} && {((getPosATL (vehicle _x)) select 2) < 5}
    };
    if (_mates isNotEqualTo []) then {
        private _ref = getPosATL (vehicle (_mates select 0));
        private _empty = _ref findEmptyPosition [3, 25, typeOf _u];
        if (_empty isEqualTo []) then {
            _empty = [_ref, 25, 2, 0.35] call SX_fnc_landPos;
        };
        if (_empty isNotEqualTo []) then { _p = _empty };
    };

    // 2. Если живых товарищей нет — точка возрождения стороны (КШМ / главная база WEST)
    if (_p isEqualTo []) then {
        private _origin = if (_from isEqualType [] && {count _from >= 2}) then { _from } else { getPosATL _u };
        if (!isNil "NF_fnc_spawnPoint") then {
            private _sp = ["WEST", _origin] call NF_fnc_spawnPoint;
            if (_sp isEqualType [] && {count _sp >= 2}) then { _p = _sp };
        };
        if (_p isEqualTo []) then {
            _p = [("WEST" call NF_fnc_basePos), 120, 4, 0.3] call SX_fnc_landPos;
        };
        if (_p isEqualTo []) then {
            _p = "WEST" call NF_fnc_basePos;
        };
    };

    if (count _p >= 2) then {
        [_u, [_p select 0, _p select 1, _p param [2, 0]]] remoteExecCall ["setPosATL", _u];
    };
};

// Возрождение ИИ-ботов на игровых слотах в сетевой игре (у игроков срабатывает onPlayerRespawn.sqf)
if (isServer && {isMultiplayer} && {isNil "NF_stubsRespawnEH"}) then {
    NF_stubsRespawnEH = addMissionEventHandler ["EntityRespawned", {
        params ["_new", "_old"];
        if (isNull _new || {isPlayer _new} || {!(_new isKindOf "CAManBase")}) exitWith {};
        if (!(_new in playableUnits) && {!( [_new] call NF_fnc_isPlayerGroup )}) exitWith {};
        private _from = if (isNull _old) then { getPosATL _new } else { getPosATL _old };
        [_new, _from] spawn {
            params ["_u", "_from"];
            sleep 0.5;
            [_u, _from] call NF_fnc_respawnPlace;
        };
    }];
};
