/*
    A38_fnc_operationsUpdate — advances every active operation from the state of the world.

    Operations end by what happens in the war, with or without a player:
    a defended sector held or lost, a target captured, intelligence gathered,
    supply restored. Player presence (accepted or not) counts where it matters:
    reconnaissance, evacuation, negotiations, defection, aerial reconnaissance.
    Players who accepted a successful operation earn service points. SOF_EVAC, SOF_HOLD, SOF_HUNT and
    SOF_CORRIDOR pay those who stood near the scene at the end (OP_DATA[9], written by A38_fnc_sofOpsScene);
    the other SOF kinds pay the one who did the action (OP_DATA[3]).

    Params:
        0: ARRAY  operations (modified in place)
        1: ARRAY  sectors
        2: ARRAY  formations
        3: ARRAY  story
        4: NUMBER campaign time
        5: ARRAY  [ground sector ids with a West player present, sector ids overflown by a West player]
        6: NUMBER simulated seconds since the previous update
    Returns: [operations, effects, rewards [[opId, points, [uids]]], events]
*/
#include "..\..\a38_macros.hpp"
params ["_ops", "_sectors", "_forms", "_story", "_now", "_presence", "_dt"];
_presence params ["_ground", "_air"];

private _effects = [];
private _rewards = [];
private _events = [];
private _ids = _sectors apply { _x select S_ID };

{
    private _op = _x;
    if ((_op select OP_STATE) == "ACTIVE") then {
        private _sid = _op select OP_SECTOR;
        private _j = _ids find _sid;
        private _sec = if (_j >= 0) then { _sectors select _j } else { [] };
        private _owner = if (_j >= 0) then { _sec select S_OWNER } else { -2 };
        private _data = _op select OP_DATA;
        private _here = _sid in _ground;
        private _result = "";
        private _text = "";
        private _expired = _now >= (_op select OP_DEADLINE);

        switch (_op select OP_KIND) do {
            case "COALITION_HOLD": {
                switch (true) do {
                    case ((_data param [0, 1]) == 2): {
                        _result = "SUCCEEDED";
                        _text = "В Перт дошла только часть сил НАТО. В союзе спорят о вводе войск, европейские правительства держат боеспособные части дома из-за угрозы РФ, срок следующей волны не подтверждён.";
                    };
                    case ((_sectors findIf { (_x select S_OWNER) == SIDE_W }) < 0): {
                        _result = "FAILED";
                        _text = "НАТО потеряло все районы. Высадка невозможна до возвращения Перта.";
                    };
                };
            };
            case "COALITION_OBJECTIVE": {
                if (_owner == SIDE_W && {(_sec select S_CONTROL) >= 50} && {!((_sec select S_STATE) in ["SKIRMISH", "FIGHTING", "CONTESTED"])}) then {
                    _result = "SUCCEEDED";
                    _text = "Сектор перешёл под устойчивый контроль НАТО.";
                };
            };
            case "DEFEND": {
                switch (true) do {
                    case (_owner != SIDE_W): { _result = "FAILED"; _text = "Сектор потерян."; };
                    case ((_sec select S_STATE) in ["STABLE", "RESTORING", "CONSOLIDATING"] && {(_sec select S_THREAT) < 30} && {_now - (_op select OP_START) >= 900}): { _result = "SUCCEEDED"; _text = "Угроза снята, сектор удержан."; };
                    case (_expired): { _result = "SUCCEEDED"; _text = "Сектор удержан до конца операции."; };
                };
            };
            case "ATTACK": {
                private _alive = (_op select OP_UNITS) findIf {
                    private _fid = _x;
                    private _i = _forms findIf { (_x select F_ID) == _fid };
                    _i >= 0 && {((_forms select _i) select F_ALIVE)} && {((_forms select _i) select F_ORDER) == "ATTACK"}
                };
                switch (true) do {
                    case (_owner == SIDE_W): { _result = "SUCCEEDED"; _text = "Цель занята."; };
                    case (_alive < 0): { _result = "FAILED"; _text = "Наступление остановлено."; };
                    case (_expired): { _result = "EXPIRED"; _text = "Наступление затянулось."; };
                };
            };
            case "RECON": {
                switch (true) do {
                    case (_here): { _result = "SUCCEEDED"; _text = "Район осмотрен лично."; _effects pushBack ["INTEL", _sid, 100]; };
                    case (_j >= 0 && {((_sec select S_INTEL) select SIDE_W) >= 60}): { _result = "SUCCEEDED"; _text = "Сведения получены разведкой."; };
                    case (_expired): { _result = "EXPIRED"; _text = "Разведка не проведена."; };
                };
            };
            case "AIRRECON": {
                switch (true) do {
                    case (_sid in _air): { _result = "SUCCEEDED"; _text = "Район вскрыт с воздуха."; _effects pushBack ["INTEL", _sid, 100]; };
                    case (_expired): { _result = "EXPIRED"; _text = "Вылет не выполнен."; };
                };
            };
            case "CONVOY": {
                switch (true) do {
                    case (_owner != SIDE_W): { _result = "FAILED"; _text = "Сектор потерян."; };
                    case (_data param [3, false]): {
                        private _cargo = _data param [1, "FOOD"];
                        private _route = _data param [2, "FAST"];
                        private _supplyGain = 25;
                        private _civGain = 4;
                        private _civilPolitics = 1;
                        switch (_cargo) do {
                            case "MEDICAL": { _supplyGain = 15; _civGain = 8; _civilPolitics = 2; _text = "Медицинский груз доставлен; снабжение и доверие жителей улучшились."; };
                            case "AMMO": { _supplyGain = 40; _civGain = 0; _civilPolitics = 0; _text = "Боеприпасы доставлены; боевой запас района восстановлен."; };
                            default { _text = "Продовольствие доставлено; район получил снабжение и помощь."; };
                        };
                        if (_route == "SAFE") then { _supplyGain = _supplyGain - 5; _civGain = _civGain + 3; _civilPolitics = _civilPolitics + 1; };
                        _effects append [["SUPPLY", _sid, _supplyGain], ["CIVGOV", _sid, _civGain]];
                        if (_civilPolitics != 0) then { _effects pushBack ["POLITICS", P_CIVIL, _civilPolitics]; };
                        _result = "SUCCEEDED";
                    };
                    case (_expired): {
                        _result = "EXPIRED";
                        if ((_data param [1, ""]) in ["MEDICAL", "FOOD", "AMMO"]) then {
                            _text = "Конвой не достиг района: поставка и гуманитарная помощь потеряны.";
                            _effects append [["SUPPLY", _sid, -8], ["CIVGOV", _sid, -2], ["POLITICS", P_CIVIL, -1]];
                        } else {
                            _text = "Снабжение не восстановлено.";
                        };
                    };
                };
            };
            case "EVAC": {
                if (_here) then { _data set [0, (_data select 0) + _dt]; };
                switch (true) do {
                    case (_owner in [SIDE_E, SIDE_G]): { _result = "FAILED"; _text = "Район занят противником."; };
                    case ((_data select 0) >= 120): { _result = "SUCCEEDED"; _text = "Гражданские эвакуированы."; _effects append [["CIVGOV", _sid, 10], ["POLITICS", P_CIVIL, 3]]; };
                    case (_expired): { _result = "EXPIRED"; _text = "Помощь не оказана."; _effects pushBack ["POLITICS", P_CIVIL, -2]; };
                };
            };
            case "EVIDENCE": {
                private _item = (_story select ST_EVIDENCE) select (_data select 0);
                switch (true) do {
                    case (_item select 2): { _result = "SUCCEEDED"; _text = ["Документы оказались подделкой.", "Документы подлинные."] select (_item select 1); };
                    case (_expired): { _result = "EXPIRED"; _text = "Свидетельства не найдены."; };
                };
            };
            case "NEGOTIATE": {
                if (_here && {!((_sec select S_STATE) in ["FIGHTING", "SKIRMISH"])}) then { _data set [0, (_data select 0) + _dt]; };
                switch (true) do {
                    case (_owner != SIDE_G): { _result = "EXPIRED"; _text = "Гарнизон больше не контролирует район."; };
                    case ((_data select 0) >= 90): { _result = "SUCCEEDED"; _text = "Гарнизон вышел из войны."; _effects append [["NEUTRALIZE", _sid], ["POLITICS", P_NEGOT, 8], ["POLITICS", P_SEPSUP, -3]]; };
                    case (_expired): { _result = "EXPIRED"; _text = "Переговоры не состоялись."; };
                };
            };
            case "DEFECTOR": {
                private _fid = (_op select OP_UNITS) select 0;
                private _i = _forms findIf { (_x select F_ID) == _fid };
                private _alive = _i >= 0 && {((_forms select _i) select F_ALIVE)} && {((_forms select _i) select F_SIDE) != SIDE_W};
                if (_alive && {(((_forms select _i) select F_SECTOR)) in _ground}) then { _data set [0, (_data select 0) + _dt]; };
                switch (true) do {
                    case (!_alive): { _result = "FAILED"; _text = "Подразделение уничтожено или ушло."; };
                    case ((_data select 0) >= 60): { _result = "SUCCEEDED"; _text = "Подразделение перешло на сторону НАТО."; _effects pushBack ["DEFECT", _fid, SIDE_W]; };
                    case (_expired): { _result = "EXPIRED"; _text = "Контакт потерян."; };
                };
            };
            case "AIR_RADAR";
            case "AIR_INTERCEPT";
            case "AIR_BOMBER": {
                private _kind = _op select OP_KIND;
                switch (true) do {
                    case (_data param [4, false]): {
                        _result = "FAILED";
                        if (_kind == "AIR_BOMBER") then {
                            _text = "Ту‑95 отстрелялся по району.";
                            _effects append [["SUPPLY", _sid, -20], ["POLITICS", P_CIVIL, -3]];
                        } else {
                            _text = "Штурмовики отработали по району.";
                            _effects pushBack ["SUPPLY", _sid, -10];
                        };
                    };
                    case (_data param [0, false]): {
                        _result = "SUCCEEDED";
                        switch (_kind) do {
                            case "AIR_RADAR": {
                                _text = "РЛС уничтожена, район без прикрытия радаром.";
                                _effects append [["INTEL", _sid, 100], ["SUPPLY", _sid, -10]];
                            };
                            case "AIR_BOMBER": {
                                _text = "Ту‑95 сбит до рубежа пуска.";
                                _effects pushBack ["POLITICS", P_WUNITY, 5];
                            };
                            default { _text = "Штурмовики сбиты."; };
                        };
                    };
                    case (_expired): { _result = "EXPIRED"; _text = "Вылет не выполнен."; };
                };
            };
            case "SOF_INTEL";
            case "SOF_DEMOLISH";
            case "SOF_RECON";
            case "SOF_ESCORT";
            case "SOF_AID";
            case "SOF_INTERCEPT";
            case "SOF_EVAC";
            case "SOF_HOLD";
            case "SOF_HUNT";
            case "SOF_CORRIDOR": {
                if (_data param [4, false]) then {
                    _result = "FAILED";
                    _text = switch (_op select OP_KIND) do {
                        case "SOF_EVAC": { "Человек, за которым шла группа, погиб. Вывоз сорван." };
                        case "SOF_HOLD": { "Застава пала, дорога открыта." };
                        case "SOF_HUNT": {
                            _effects pushBack ["SUPPLY", _sid, -15];
                            "Диверсанты закончили работу у объекта. Район теряет снабжение."
                        };
                        case "SOF_CORRIDOR": { "Машины сгорели, коридор сорван." };
                        default { "Проводник погиб, точка вывоза отменена." };
                    };
                } else {
                    if (_data param [0, false]) then {
                        _result = "SUCCEEDED";
                        _text = switch (_op select OP_KIND) do {
                            case "SOF_ESCORT": {
                                _effects append [["CIVGOV", _sid, 6], ["POLITICS", P_CIVIL, 2]];
                                "Проводник доставлен в точку вывоза."
                            };
                            case "SOF_AID": {
                                _effects append [["CIVGOV", _sid, 10], ["SUPPLY", _sid, 5], ["POLITICS", P_CIVIL, 3]];
                                "Медицинские наборы переданы."
                            };
                            case "SOF_DEMOLISH": {
                                _effects pushBack ["SUPPLY", _sid, -10];
                                "Аппаратура выведена из строя."
                            };
                            case "SOF_INTERCEPT": { _effects pushBack ["INTEL", _sid, 100]; "Запись эфира сверена штабом." };
                            case "SOF_RECON": { _effects pushBack ["INTEL", _sid, 100]; "Пост осмотрен, донесение принято." };
                            case "SOF_EVAC": {
                                private _lost = _data param [8, 0];
                                if (_lost > 0) then { format ["Людей довезли, но не всех. Погибших: %1.", _lost] } else { "Людей довезли, все живы." }
                            };
                            case "SOF_HOLD": { "Застава устояла, смена подошла." };
                            case "SOF_HUNT": { "Диверсанты остановлены, объект цел." };
                            case "SOF_CORRIDOR": { "Коридор отработал, люди дошли." };
                            default { "Архив получен, контрольная сумма совпала." };
                        };
                        switch (_data param [5, ""]) do {
                            case "DISCLOSE": {
                                _effects append [["POLITICS", P_NEGOT, 8], ["POLITICS", P_CIVIL, 5]];
                                _text = "Комиссия опубликовала протокол. Открылась возможность переговоров.";
                            };
                            case "DENY": {
                                _effects append [["SUPPLY", _sid, -8], ["POLITICS", P_ESCAL, -5]];
                                _text = "Аппаратура отключена. Подготовленная очередь ударов сорвана.";
                            };
                            case "REPORTER_3": {
                                _effects pushBack ["POLITICS", P_WUNITY, 10];
                                _text = "Запись из Кубер-Педи у штаба. Теперь её увидят те, кто решает, отправлять ли войска.";
                            };
                        };
                    } else {
                        if (_expired) then { _result = "EXPIRED"; _text = "Окно операции закрыто."; };
                    };
                };
            };
            default { if (_expired) then { _result = "EXPIRED"; _text = "Срок истёк."; }; };
        };

        if (_result != "") then {
            _op set [OP_STATE, _result];
            _op set [OP_RESULT, _text];
            _op set [OP_DEADLINE, _now];
            _events pushBack ["OP_DONE", _sid, [_op select OP_ID, _result, _op select OP_TITLE, _text], SIDE_W];
            if (_result == "SUCCEEDED") then {
                private _uids = ((_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 };
                if (((_op select OP_KIND) select [0, 4]) == "SOF_" && {(_op select OP_CAT) in ["MAIN", "SOF"]}) then {
                    if ((_op select OP_KIND) in ["SOF_EVAC", "SOF_HOLD", "SOF_HUNT", "SOF_CORRIDOR"]) then {
                        private _nearby = _data param [9, []];
                        _uids = _uids select { _x in _nearby };
                    } else {
                        _uids = _uids select { _x == (_data param [3, ""]) };
                    };
                };
                if (count _uids > 0) then { _rewards pushBack [_op select OP_ID, 20 * (_op select OP_IMPORTANCE) + 10 * (_op select OP_DIFFICULTY), _uids]; };
            };
        };
    };
} forEach _ops;

[_ops, _effects, _rewards, _events]
