if (!hasInterface) exitWith {};
params ["_event", "_display"];
if (isNull _display) exitWith {};
private _list = _display displayCtrl 38102;
private _freq = _display displayCtrl 38103;
private _input = _display displayCtrl 38104;
private _help = _display displayCtrl 38105;
private _button = _display displayCtrl 38106;
if (_event == "INIT") exitWith {
    {
        _x params ["_mode", "_label"];
        _list lbSetData [_list lbAdd _label, _mode];
    } forEach [
        ["ORDER","Приказ отряду"], ["REPORT","Донесение штабу"], ["SUPPORT","Запрос поддержки"], ["HQ","Операции штаба"],
        ["SUPPLY","Снабжение штаба"], ["LISTEN","Пассивный перехват"], ["PULSE","Активное зондирование"]
    ];
    _list lbSetCurSel 0;
    private _state = player getVariable ["A38_worldStatus", [0,"","","",0,""]];
    _state params ["_awareness", "", "_town", "_stance"];
    private _alert = if (_awareness >= 75) then {"РАЗЫСКИВАЮТ"} else {if (_awareness >= 40) then {"ЕСТЬ СЛЕД"} else {"СЛЕДОВ МАЛО"}};
    (_display displayCtrl 38101) ctrlSetText format ["ССО  /  %1%2", _alert, ["", "  /  " + _stance] select (_town != "")];
    ctrlSetFocus _input;
};
private _mode = _list lbData lbCurSel _list;
if (_event == "MODE") exitWith {
    _input ctrlEnable (_mode in ["ORDER", "REPORT", "SUPPORT"]);
    _button ctrlSetText (["Перехватить", "Передать"] select (_mode in ["ORDER", "REPORT", "SUPPORT", "HQ", "SUPPLY"]));
    private _guidance = switch (_mode) do {
        case "ORDER": {
            _freq ctrlSetText "78.6";
            "Пишите своими словами: LLM различает беседу и приказ. Без адресата — всему отряду. Примеры: «2, 3, держите позицию», «медик, ко мне», «идите в квадрат 054186». Для «туда» заранее наведитесь на точку.";
        };
        case "REPORT": {
            _freq ctrlSetText "79.4";
            "До 1 км хватит стороны света от вас: «юго-восток». Дальше координаты с карты, сверху и слева: «011 122», ошибка до 5 единиц не страшна. Пехоту называть не нужно, технику назовите: «танк», «БМП», «тяжёлая техника». Самолёт: свои координаты из GPS и «вижу самолёт». Пустое донесение снижает доверие.";
        };
        case "SUPPORT": {
            _freq ctrlSetText "79.4";
            "Что и куда: «артиллерия по квадрату 054186», «отделение ко мне». Решает штаб. Запас и сроки на планшете, вкладка «Штаб».";
        };
        case "HQ";
        case "SUPPLY": {
            _freq ctrlSetText "79.4";
            "Штаб отвечает в зоне ретранслятора НАТО или у узла связи.";
        };
        default {
            private _selected = missionNamespace getVariable ["A38_SELECTED_FREQ", 85.3];
            _freq ctrlSetText str _selected;
            if (_mode == "PULSE") then {"Выше дальность и риск пеленга. Диапазон 78–89 МГц."} else {"Низкий риск. Введите частоту пика на анализаторе, 78–89 МГц."};
        };
    };
    _help ctrlSetStructuredText parseText _guidance;
};
if (_event == "SEND") then {
    if (_mode == "ORDER" && {!isNil "JLC_fnc_rpRequest"} && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1}) exitWith {
        private _text = ctrlText _input;
        if (_text == "") exitWith {_help ctrlSetStructuredText parseText "Напишите фразу для отделения.";};
        [player, objNull, "SQUAD", _text, uiNamespace getVariable ["A38_RADIO_AIM", []], uiNamespace getVariable ["A38_RADIO_FOCUS", objNull]]
            remoteExecCall ["JLC_fnc_rpRequest", 2];
        closeDialog 0;
    };
    if (_mode in ["REPORT", "SUPPORT"] && {ctrlText _input == "" || {count (toArray ctrlText _input) > 180}}) exitWith {
        _help ctrlSetStructuredText parseText (["Опишите цель и точку, до 180 символов.", "Напишите, что нужно и куда, до 180 символов."] select (_mode == "SUPPORT"));
    };
    private _raw = (ctrlText _freq splitString ",") joinString ".";
    private _mhz = parseNumber _raw;
    if (_mhz < 78 || {_mhz > 89}) exitWith { _help ctrlSetStructuredText parseText "Укажите частоту от 78 до 89 МГц."; };
    if (_mode == "ORDER" && {ctrlText _input == "" || {count (toArray ctrlText _input) > 180}}) exitWith {
        _help ctrlSetStructuredText parseText "Введите приказ до 180 символов.";
    };
    if (_mode == "PULSE" && {([player] call A38_fnc_sofRadioKit) select 1}) then {
        missionNamespace setVariable ["#EM_Transmit", true];
        [] spawn { uiSleep 1.5; missionNamespace setVariable ["#EM_Transmit", false]; };
    };
    if (_mode in ["LISTEN", "PULSE"]) then { A38_SELECTED_FREQ = _mhz; };
    [player, _mode, _mhz, ctrlText _input, uiNamespace getVariable ["A38_RADIO_AIM", []], uiNamespace getVariable ["A38_RADIO_FOCUS", objNull]]
        remoteExecCall ["A38_fnc_sofRadioAction", 2];
    closeDialog 0;
};
