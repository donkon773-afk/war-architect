/*
    A38_fnc_operationsGenerate — military operations of the West coalition derived from the war.

    Every operation is tied to something that exists in the simulation:
      DEF  / DEFEND     own sector under attack or threat (participants: formations holding it)
      OFF  / ATTACK     an offensive the West command has already launched (its formations)
      RECON/ RECON      a hostile sector next to the front that intelligence does not see
      AIR  / AIRRECON   aerial reconnaissance of a deep hostile sector (pilots, rank 4+)
      LOG  / CONVOY     an own sector short of supply
      HUM  / EVAC       a sector whose infrastructure and population suffer
      SPEC / EVIDENCE   evidence of the Port Lincoln shelling (story chain 4)
      SPEC / NEGOTIATE  a separatist garrison after the split (chain 3, liaison officers, rank 5+)
      SPEC / DEFECTOR   an enemy formation close to breaking that may change sides
    Routine operations are kept 30 minutes for the report. Coalition milestones and Act I operations are
    kept as campaign history, and Act I operations take up no places of the limit of 12 active operations.

    Params: 0 sectors, 1 formations, 2 operations, 3 politics, 4 story, 5 campaign time, 6 next id,
            7 BOOL no DEF and OFF (the GUR line on stages 1-2), 8 ARRAY sectors that get no DEFEND (A38_ACT_FORBIDDEN)
    Returns: [operations, next id]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_ops", "_politics", "_story", "_now", "_nextId", ["_noCombat", false], ["_forbidden", []]];

private _ids = _sectors apply { _x select S_ID };
private _rels = _politics select P_RELATIONS;
private _isAct = { ((_this select OP_ID) select [0, 8]) == "A38-ACT-" };
private _list = _ops select { (_x select OP_STATE) == "ACTIVE" || {_now - (_x select OP_DEADLINE) < 1800} || {((_x select OP_ID) select [0, 14]) == "A38-COALITION-"} || {_x call _isAct} };
private _active = { params ["_cat"]; { (_x select OP_STATE) == "ACTIVE" && {(_x select OP_CAT) == _cat} } count _list };
private _exists = { params ["_kind", "_sid"]; (_list findIf { (_x select OP_STATE) == "ACTIVE" && {(_x select OP_KIND) == _kind} && {(_x select OP_SECTOR) == _sid} }) >= 0 };
private _ownerOf = { params ["_sid"]; private _j = _ids find _sid; if (_j < 0) then { -2 } else { (_sectors select _j) select S_OWNER } };
private _nearWest = { params ["_sec"]; ((_sec select S_LINKS) findIf { ([_x] call _ownerOf) == SIDE_W }) >= 0 };
private _add = {
    params ["_cat", "_kind", "_title", "_desc", "_sec", "_units", "_duration", "_importance", "_difficulty", "_data", ["_rank", 0]];
    _list pushBack [format ["OP-%1", _nextId], _cat, _kind, _title, _desc, _sec select S_ID, +(_sec select S_POS), _units, _now, _now + _duration, "ACTIVE", [],
        (_importance max 1) min 5, (_difficulty max 1) min 5, "", "WCOM", _data, _rank];
    _nextId = _nextId + 1;
};
private _westHere = { params ["_sid"]; (_forms select { (_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} && {(_x select F_SECTOR) == _sid} && {(_x select F_DEST) == ""} }) apply { _x select F_ID } };

if (({ (_x select OP_STATE) == "ACTIVE" && {!(_x call _isAct)} } count _list) < 12) then {
    {
        private _sec = _x;
        private _sid = _sec select S_ID;
        private _name = _sec select S_NAME;
        private _owner = _sec select S_OWNER;
        private _intel = (_sec select S_INTEL) select SIDE_W;

        if (!_noCombat && {!(_sid in _forbidden)} && {_owner == SIDE_W} && {(_sec select S_STATE) in ["FIGHTING", "SKIRMISH", "CONTESTED"] || {(_sec select S_THREAT) >= 50}} && {!(["DEFEND", _sid] call _exists)}) then {
            ["DEF", "DEFEND", format ["Оборона: %1", _name],
             format ["Район %1 под угрозой (угроза %2, состояние %3). Усилить гарнизон и удержать сектор до снятия угрозы.", _name, _sec select S_THREAT, _sec select S_STATE],
             _sec, [_sid] call _westHere, 3600, ceil ((_sec select S_VALUE) / 2), ceil ((_sec select S_THREAT) / 25), []] call _add;
        };
        if (_owner != SIDE_W && {_intel < 40} && {[_sec] call _nearWest} && {(["RECON"] call _active) < 2} && {!(["RECON", _sid] call _exists)}) then {
            ["RECON", "RECON", format ["Разведка: %1", _name],
             format ["О районе %1 почти ничего не известно (разведка %2). Выйти в район и установить силы противника.", _name, round _intel],
             _sec, [], 3600, 2, 2, [_intel]] call _add;
        };
        if (_owner == SIDE_W && {(_sec select S_SUPPLY) < 40} && {(["LOG"] call _active) < 1} && {!(["CONVOY", _sid] call _exists)}) then {
            ["LOG", "CONVOY", format ["Конвой снабжения: %1", _name],
             format ["Снабжение района %1 упало до %2. Доставить грузовик снабжения со штаба или дождаться восстановления линий.", _name, round (_sec select S_SUPPLY)],
             _sec, [], 3600, 3, 2, [_sec select S_SUPPLY]] call _add;
        };
        if (_owner in [SIDE_W, -1] && {(_sec select S_INFRA) < 50 || {(_sec select S_STATE) in ["CAPTURED", "CONSOLIDATING"]}} && {(["HUM"] call _active) < 1} && {!(["EVAC", _sid] call _exists)}) then {
            ["HUM", "EVAC", format ["Помощь населению: %1", _name],
             format ["Инфраструктура района %1 разрушена (%2%3). Обеспечить безопасность медиков и эвакуацию: находиться в районе 2 минуты.", _name, round (_sec select S_INFRA), "%"],
             _sec, [], 3600, 2, 2, [0]] call _add;
        };
    } forEach _sectors;

    // Offensives already launched by the West command
    private _targets = [];
    if (!_noCombat) then {
        { if ((_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} && {(_x select F_ORDER) == "ATTACK"} && {(_x select F_DEST) != ""}) then { _targets pushBackUnique (_x select F_DEST); }; } forEach _forms;
    };
    {
        private _tid = _x;
        private _j = _ids find _tid;
        if (_j >= 0 && {!(["ATTACK", _tid] call _exists)}) then {
            private _sec = _sectors select _j;
            private _units = (_forms select { (_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} && {(_x select F_ORDER) == "ATTACK"} && {(_x select F_DEST) == _tid} }) apply { _x select F_ID };
            ["OFF", "ATTACK", format ["Наступление: %1", _sec select S_NAME],
             format ["Командование НАТО наступает на %1 силами %2 подразделений. Поддержать наступление и закрепиться.", _sec select S_NAME, count _units],
             _sec, _units, 5400, ceil ((_sec select S_VALUE) / 2), 3, []] call _add;
        };
    } forEach _targets;

    // Aerial reconnaissance needs a West aircraft and an own airfield
    private _hasAir = (_forms findIf { (_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} && {(_x select F_TYPE) == "AIR"} }) >= 0;
    if (_hasAir && {(["AIR"] call _active) < 1}) then {
        private _best = -1;
        { if ((_x select S_OWNER) in [SIDE_E, SIDE_G] && {((_x select S_INTEL) select SIDE_W) < 60} && {_best < 0 || {(_x select S_VALUE) > ((_sectors select _best) select S_VALUE)}}) then { _best = _forEachIndex; }; } forEach _sectors;
        if (_best >= 0) then {
            private _sec = _sectors select _best;
            ["AIR", "AIRRECON", format ["Воздушная разведка: %1", _sec select S_NAME],
             format ["Пролететь над районом %1 и вскрыть группировку противника. Требуется допуск пилота.", _sec select S_NAME],
             _sec, [], 2400, 3, 4, [], 4] call _add;
        };
    };

    // Story: evidence of the Port Lincoln shelling
    {
        _x params ["_esid", "_genuine", "_found"];
        private _j = _ids find _esid;
        if (!_found && {_j >= 0} && {!(["EVIDENCE", _esid] call _exists)} && {(_list findIf { (_x select OP_KIND) == "EVIDENCE" && {(_x select OP_SECTOR) == _esid} }) < 0}) then {
            private _sec = _sectors select _j;
            ["SPEC", "EVIDENCE", format ["Расследование: свидетельства у %1", _sec select S_NAME],
             format ["По данным прокуратуры, в районе %1 находятся документы, связанные с обстрелом Порт-Линкольна. Найти и изучить их. Подлинность не гарантирована.", _sec select S_NAME],
             _sec, [], 14400, 4, 4, [_forEachIndex]] call _add;
        };
    } forEach (_story select ST_EVIDENCE);

    // Story: negotiations with a separatist garrison after the split
    private _split = (_story select ST_CHAINS) findIf { (_x select 0) == "SEPSPLIT" && {(_x select 1) >= 2} };
    if (_split >= 0 && {REL(_rels, SIDE_E, SIDE_G) >= 0} && {({ (_x select OP_KIND) == "NEGOTIATE" && {(_x select OP_STATE) == "ACTIVE"} } count _list) == 0}) then {
        private _best = -1;
        { if ((_x select S_OWNER) == SIDE_G && {[_x] call _nearWest} && {_best < 0 || {(_x select S_CONTROL) < ((_sectors select _best) select S_CONTROL)}}) then { _best = _forEachIndex; }; } forEach _sectors;
        if (_best >= 0) then {
            private _sec = _sectors select _best;
            ["SPEC", "NEGOTIATE", format ["Переговоры: гарнизон %1", _sec select S_NAME],
             format ["Командир гарнизона %1 готов обсуждать выход из войны. Прибыть в центр района и провести переговоры (90 секунд без боя). Требуется допуск офицера связи.", _sec select S_NAME],
             _sec, [], 7200, 4, 3, [0], 5] call _add;
        };
    };

    // An enemy formation close to breaking may change sides
    if ((["SPEC"] call _active) < 3 && {({ (_x select OP_KIND) == "DEFECTOR" && {(_x select OP_STATE) == "ACTIVE"} } count _list) == 0}) then {
        private _cand = _forms findIf {
            (_x select F_ALIVE) && {(_x select F_SIDE) in [SIDE_E, SIDE_G]} && {!(_x select F_PHYS)} && {(_x select F_MORALE) < 30} && {(_x select F_DEST) == ""}
            && {private _j = _ids find (_x select F_SECTOR); _j >= 0 && {[_sectors select _j] call _nearWest} && {(((_sectors select _j) select S_INTEL) select SIDE_W) >= 40}}
        };
        if (_cand >= 0) then {
            private _f = _forms select _cand;
            private _sec = _sectors select (_ids find (_f select F_SECTOR));
            ["SPEC", "DEFECTOR", format ["Контакт: подразделение у %1 готово перейти", _sec select S_NAME],
             format ["Деморализованное подразделение противника в районе %1 вышло на связь. Прибыть в район и обеспечить переход (60 секунд).", _sec select S_NAME],
             _sec, [_f select F_ID], 3600, 3, 3, [0]] call _add;
        };
    };
};

[_list, _nextId]
