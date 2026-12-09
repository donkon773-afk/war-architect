#include "..\..\a38_macros.hpp"
params [
    ["_unit", objNull, [objNull]], ["_mode", "", [""]], ["_frequency", 0, [0]],
    ["_text", "", [""]], ["_aim", [], [[]]], ["_focus", objNull, [objNull]]
];
if (!isServer || {isNil "A38_RADIO_COOLDOWN"} || {isNull _unit} || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west}) exitWith {};
if (isMultiplayer && {!isRemoteExecuted || {remoteExecutedOwner != owner _unit}}) exitWith {};
if !(_mode in ["ORDER","REPORT","SUPPORT","HQ","SUPPLY","LISTEN","PULSE","TALK"]) exitWith {};
private _uid = getPlayerUID _unit;
if (_uid == "" && {isMultiplayer}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _now = diag_tickTime;
if (_now < (A38_RADIO_COOLDOWN getOrDefault [_uid, 0])) exitWith {};
A38_RADIO_COOLDOWN set [_uid, _now + ([3, 12] select (_mode in ["LISTEN","PULSE"]))];
private _reply = { params ["_line"]; [_line] remoteExecCall ["A38_fnc_playerMessage", _unit]; };

if (_mode == "TALK") exitWith {
    if (isNull _focus || {!alive _focus} || {!(_focus isKindOf "CAManBase")} || {isPlayer _focus} || {_unit distance _focus > 7}) exitWith {
        ["Подойдите к собеседнику и наведите на него взгляд."] call _reply;
    };
    private _speaker = name _focus;
    private _line = "";
    // People the group evacuates walk in its ranks but stay civilians.
    if (_focus getVariable ["A38_sofEvac", false]) exitWith {
        [format ["%1: %2", _focus getVariable ["A38_sofEvacName", _speaker], selectRandom ["Скажите, когда идти. Мы готовы.", "Только не оставляйте нас здесь.", "Сколько ещё до базы?"]]] call _reply;
    };
    switch (side group _focus) do {
        case civilian: {
            ([_unit] call A38_fnc_sofWorldDisposition) params ["_town", "_stance", "_trust"];
            _line = switch (true) do {
                case (_trust <= -30): {selectRandom ["Уезжайте. Люди здесь помнят, кто разбил их дома.", "Я вас не знаю. И не спрашивайте про тех, кто был вчера."]};
                case (_trust >= 30): {selectRandom ["Поговорите с людьми у медпункта. Они знают, какая дорога ещё открыта.", "Мы видели ваши машины у школы. Спасибо, что не стреляли через дома."]};
                default {selectRandom ["Моё дело — семья и вода. Политикой я больше не интересуюсь.", "Я скажу только одно. После темноты на шоссе не оставайтесь."]};
            };
            if (_town != "") then { _speaker = format ["%1 (%2)", _speaker, _town]; };
        };
        case west: {
            _line = if (group _focus == group _unit) then {
                selectRandom ["Сержант, я проверил магазины. Готов выдвигаться.", "На прошлом маршруте было тихо. Это мне как раз и не нравится.", "Принял. Держу свой сектор и жду команды."]
            } else {
                selectRandom ["На планшете отмечают только подтверждённые операции.", "Если пойдёте на восток, запаситесь связью. Внизу ретрансляторы почти не слышно."]
            };
        };
        default { _line = "Собеседник отказывается говорить."; };
    };
    [format ["%1: %2", _speaker, _line]] call _reply;
};

([_unit] call A38_fnc_sofRadioKit) params ["_radio", "_spectrum"];
if (!_radio && {!_spectrum}) exitWith { ["Нужна рация или включённый анализатор спектра."] call _reply; };

// Reports and support requests go to the HQ queue; the point is resolved there, from the words or the look.
if (_mode in ["REPORT", "SUPPORT"]) exitWith {
    if (abs (_frequency - 79.4) > 0.18) exitWith { ["Для связи со штабом установите 79,4 МГц."] call _reply; };
    _text = toString ((toArray _text) select { _x >= 32 && {!(_x in [34,39,59,92,123,124,125])} });
    if (_text == "" || {count (toArray _text) > 180}) exitWith { ["Передайте штабу один текст длиной до 180 символов."] call _reply; };
    ([_text, _mode == "SUPPORT"] call A38_fnc_supportParse) params ["_parsed", "_kind"];
    private _keys = ["SQUAD", "ARMOR", "ARTY", "MLRS", "CAS", "INTERCEPT"];
    if (_mode == "REPORT") exitWith {
        if (_parsed in _keys && {_kind == ""}) exitWith { ["Перт: это запрос, а не донесение. Выберите «Запрос поддержки»."] call _reply; };
        [_unit, _kind, [], _text, "RADIO"] call A38_fnc_supportReport;
    };
    if (_parsed == "REPORT") exitWith { ["Перт: это донесение, а не запрос. Выберите «Донесение штабу» или назовите, что нужно."] call _reply; };
    if !(_parsed in _keys) exitWith {
        ["Перт: не понял, что нужно. Назовите: отделение, броня, артиллерия, РСЗО, штурмовик или перехватчик."] call _reply;
    };
    [_unit, _parsed, [], _text, "RADIO"] call A38_fnc_supportRequest;
};

if (_mode in ["LISTEN", "PULSE", "HQ", "SUPPLY"]) exitWith {
    if (_frequency < 78 || {_frequency > 89}) exitWith { ["Частота должна быть от 78 до 89 МГц."] call _reply; };
    private _linked = false;
    if (_mode in ["HQ", "SUPPLY"]) exitWith {
        _linked = (abs (_frequency - 79.4) <= 0.18) && {
            (A38_RADIO_PUBLIC findIf {(_x select 4) == SIDE_W && {_unit distance2D (_x select 3) < (_x select 2)}}) >= 0
            || {((missionNamespace getVariable ["A38_BUILT_PUBLIC", []]) findIf {
                (_x select 1) == "COMMS" && {_unit distance2D (_x select 2) < 8000}
            }) >= 0}
        };
        if (_linked) then {
            ["Перт: слышим, канал открыт."] call _reply;
            [["OPS", "BUY"] select (_mode == "SUPPLY")] remoteExecCall ["A38_fnc_terminal", _unit];
        } else {
            ["Перт не отвечает. Установите 79,4 МГц и выйдите в зону дружественного ретранслятора или центра связи."] call _reply;
        };
    };
    private _pulse = _mode == "PULSE";
    private _rangeFactor = [0.62, 1] select _spectrum;
    if (_pulse) then { _rangeFactor = _rangeFactor * 1.25; };
    private _best = [];
    private _signal = 0;
    {
        _x params ["_sid", "_freq", "_range", "_pos"];
        private _quality = 1 - (_unit distance2D _pos) / (_range * _rangeFactor);
        if (abs (_frequency - _freq) <= 0.18 && {_quality > _signal}) then {
            _signal = _quality;
            _best = _x;
        };
    } forEach A38_RADIO_PUBLIC;
    if (_best isEqualTo []) exitWith { ["В эфире шум. Смените частоту или подойдите ближе к передатчику."] call _reply; };
    _best params ["_sid", "_freq", "", "", "_owner", "_town"];
    private _seen = A38_RADIO_CAPTURES findIf {(_x select 0) == _uid && {(_x select 1) == _sid}};
    if (_seen < 0) then { A38_RADIO_CAPTURES pushBack [_uid, _sid, _now]; } else { (A38_RADIO_CAPTURES select _seen) set [2, _now]; };
    private _traffic = switch (_owner) do {
        case SIDE_W: {"Сеть НАТО передаёт сводку о состоянии дорог."};
        case SIDE_E: {"Сеть ОСПД подтверждает контроль маршрутов и смену караула."};
        case SIDE_G: {"ОРА предупреждает дозоры о движении чужих патрулей."};
        default {"Несколько разрозненных передач, принадлежность не подтверждена."};
    };
    [format ["Перехват %1 МГц, район %2. %3", _freq, _town, _traffic]] call _reply;
    private _risk = [[0.16, 0.05] select _spectrum, [0.55, 0.36] select _spectrum] select _pulse;
    if ((_owner != SIDE_W || {_pulse}) && {random 1 < _risk}) then {
        [_unit, [10, 24] select _pulse, ["радиопеленг", "активный радиопеленг"] select _pulse] spawn A38_fnc_sofWorldIntel;
        ["В эфире короткий ответный импульс. Возможно, вас запеленговали."] call _reply;
    };
};

if (leader group _unit != _unit) exitWith { ["Приказы по этой сети отдаёт командир своего отряда."] call _reply; };
if (abs (_frequency - 78.6) > 0.18) exitWith { ["Для приказов отряду установите 78,6 МГц."] call _reply; };
if (_text == "" || {count (toArray _text) > 180}) exitWith { ["Введите один приказ длиной до 180 символов."] call _reply; };
_text = toString ((toArray _text) select { _x >= 32 && {!(_x in [34,39,59,92,123,124,125])} });
if (count _text == 0) exitWith {};
if (count _aim != 3 || {_aim findIf {!(_x isEqualType 0) || {!finite _x}} >= 0}
    || {(_aim select 0) < 0 || {(_aim select 0) > worldSize} || {(_aim select 1) < 0} || {(_aim select 1) > worldSize}}
    || {_aim distance2D _unit > 750}) then {
    _aim = _unit getPos [35, getDir _unit];
};
_aim = [_aim select 0, _aim select 1, 0];
if (!isNull _focus && {!(_focus isKindOf "LandVehicle" || {_focus isKindOf "Air"} || {_focus isKindOf "Ship"})}) then { _focus = objNull; };
private _roster = (units group _unit) select {alive _x && {!isPlayer _x} && {!(_x getVariable ["A38_sofEvac", false])}};
([_unit, _text, _roster, _aim] call A38_fnc_sofRadioResolve) params ["_members", "_boundAim", "_problem"];
if (_problem != "") exitWith { [_problem] call _reply; };
_aim = _boundAim;
private _intent = [_text] call A38_fnc_sofRadioParse;
private _serial = (_unit getVariable ["A38_orderSerial", 0]) + 1;
_unit setVariable ["A38_orderSerial", _serial];
if (A38_RADIO_LLM && {_uid in A38_RADIO_PENDING}) then {
    private _old = A38_RADIO_PENDING get _uid;
    A38_RADIO_PENDING deleteAt _uid;
    ["deleteKey", ["A38_radio_out", _old select 0]] call (A38_RADIO_DB select 0);
    ["deleteKey", ["A38_radio_in", _old select 0]] call (A38_RADIO_DB select 1);
};
if (_intent != "NONE") exitWith {
    [_unit, _intent, _aim, _focus, _members] call A38_fnc_sofRadioDispatch;
};
private _terms = (toLower _text) splitString " ,.!?:-";
if ((_text find "?") >= 0 || {(_terms findIf {_x in ["не","нельзя","если","когда","потом","затем","вижу","наблюдаю","противник","контакт"]}) >= 0}) exitWith {
    ["Принял сообщение. Для действия передайте один текущий приказ отдельно."] call _reply;
};
if (!A38_RADIO_LLM || {count A38_RADIO_PENDING >= 8}) exitWith {
    ["Рация: приказ не распознан. Попробуйте «держите позицию», «за мной» или «доложите»."] call _reply;
};
A38_RADIO_SEQ = A38_RADIO_SEQ + 1;
private _id = format ["a38r_%1_%2", A38_RADIO_SESSION, A38_RADIO_SEQ];
private _ok = ["write", ["A38_radio_out", _id, ["request", [2, _id, _text, systemTimeUTC]]]] call (A38_RADIO_DB select 0);
if (_ok isEqualTo true) then {
    A38_RADIO_PENDING set [_uid, [_id, _unit, group _unit, _aim, _focus, _intent, _now + 30, _members, _serial]];
    ["Рация: уточняем приказ."] call _reply;
} else {
    ["Рация: разбор недоступен. Сформулируйте один короткий приказ."] call _reply;
};
