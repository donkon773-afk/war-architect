if (!hasInterface) exitWith {};
// «Южный крест · Фронт» — окно рации с частотами. Только клиент. Физика и частоты — net.sqf, эфир — radio.sqf и sx\broadcast.sqf.
// Слева частоты (МГц, уровень сигнала), в центре лента выбранной частоты и ведущие в эфире, снизу — ввод; сверху — рация, связь, перехват.
// Вызов: колёсико мыши → «Рация»; Ctrl+R (через CBA).
if (!isNil "NF_radioUiLoaded") exitWith {};
NF_radioUiLoaded = true;

NF_radioUi_cfg = createHashMapFromArray [
    ["feed", 40], ["chatGap", 3], ["chatLen", 170], ["key", 19], ["priority", 0.4],
    ["scanTime", 5],        // с: длительность сканирования
    ["scanActive", 600]     // с: передача на частоте была не раньше — сканер её находит
];

NF_radioFeed = createHashMap;      // ключ частоты → [[время, от кого, текст], ...]
NF_radioUnread = createHashMap;
NF_radioChatT = -100;
NF_rSel = "W_cmd";                 // выбранная строка
NF_rCasterSel = "";                // выбранный ведущий/корреспондент для «Вызвать на связь»
// известные частоты: свои военные, вещание, любительский и службы; остальное надо найти сканером или ввести вручную
NF_rKnown = ["W_cmd", "W_inf", "W_arm", "W_air", "W_art", "W_log", "W_hf", "W_sqd",
    "C_fm", "C_bcast", "C_news", "C_ham", "C_cb", "C_svc", "C_pol", "C_res", "C_atc", "C_guard", "C_mar"];
NF_rSig = createHashMap;           // чужие частоты, опознанные по содержанию (слышали речь)

// ключ частоты → это гражданская сеть?
NF_fnc_radioUiIsCiv = {
    params [["_k", "", [""]]];
    if (_k in ["", "INT", "LOCAL", "MINE"]) exitWith { false };
    private _r = _k call NF_fnc_netFreq;
    (_r isNotEqualTo []) && {(_r select 2) == ""}
};

// ключ частоты → подходящие записи SX_casterList: [[id, имя, роль, станция, канал], ...]
NF_fnc_radioUiCasters = {
    params [["_k", "", [""]]];
    if !([_k] call NF_fnc_radioUiIsCiv) exitWith { [] };
    private _raw = missionNamespace getVariable ["SX_casterList", []];
    if !(_raw isEqualType []) exitWith { [] };
    // сопоставляем канал ведущего (может быть "bcast"/"ham"/"svc"/"civ2"/… или прямой ключ "C_fm") с выбранной частотой
    private _grp = switch (_k) do {
        case "C_fm"; case "C_bcast"; case "C_news": { ["bcast", "civ", "civ2", "broadcast", "fm", "news"] };
        case "C_cb"; case "C_ham"; case "C_pmr":    { ["ham", "cb", "pmr", "amateur"] };
        case "C_pol"; case "C_res"; case "C_atc"; case "C_svc"; case "C_guard"; case "C_mar"; case "C_rc": {
            ["svc", "services", "pol", "res", "atc", "guard", "mar", "rc"]
        };
        default { [] };
    };
    private _exact = _raw select {
        _x isEqualType [] && {count _x >= 5} && {
            private _ch = _x select 4;
            if !(_ch isEqualType "") then { false } else {
                private _cl = toLower _ch;
                (_ch == _k) || {(["", _cl] call NF_fnc_radioNetKey) == _k} || {_cl in _grp}
            }
        }
    };
    if (_exact isNotEqualTo []) exitWith { _exact };
    // если в SX_casterList канал указан нестандартно — показываем всех гражданских ведущих, чтобы кнопка вызова была доступна
    _raw select { _x isEqualType [] && {count _x >= 4} }
};

NF_fnc_radioClock = {
    private _h = floor _this;
    private _m = floor ((_this - _h) * 60);
    format ["%1%2:%3%4", ["", "0"] select (_h < 10), _h, ["", "0"] select (_m < 10), _m]
};
// ключ → название сети для игрока: чужая сеть без опознания — «неизвестная сеть»
NF_fnc_radioUiChName = {
    if (_this == "INT") exitWith { "Радиоразведка" };
    private _r = _this call NF_fnc_netFreq;
    if (_r isEqualTo []) exitWith { _this };
    if ((_r select 2) == ((player call NF_fnc_sideStr) call NF_fnc_enemyOf) && {!(_this in NF_rSig)}) exitWith { "неизвестная сеть" };
    _r select 4
};
NF_fnc_radioUiCut = {
    params ["_s", "_n"];
    private _a = toArray _s;
    if (count _a <= _n) exitWith { _s };
    (toString (_a select [0, _n])) + "…"
};
NF_fnc_radioUiDisplay = { uiNamespace getVariable ["NF_radioDisplay", displayNull] };
// качество 0..1 → «▮▮▮▯»
NF_fnc_radioUiBars = {
    private _n = if (_this < (NF_net_cfg get "qMin")) then { 0 } else { ((ceil (_this * 4)) max 1) min 4 };
    (["", "|", "||", "|||", "||||"] select _n) + (["----", "---", "--", "-", ""] select _n)
};

// приём: [время, ключ, от кого, текст]
NF_fnc_radioUiAdd = {
    params [["_t", 0, [0]], ["_key", "W_cmd", [""]], ["_from", "", [""]], ["_text", "", [""]]];
    if !(_key in NF_radioFeed) then { NF_radioFeed set [_key, []] };
    private _list = NF_radioFeed get _key;
    _list pushBack [_t, _from, _text];
    private _max = NF_radioUi_cfg get "feed";
    if (count _list > _max) then { _list deleteRange [0, (count _list) - _max] };
    if (_from != "" && {_key != "INT"}) then {
        NF_rSig set [_key, true];
        NF_rKnown pushBackUnique _key;
    };
    private _open = !isNull (call NF_fnc_radioUiDisplay);
    if (_open && {_key == NF_rSel}) then {
        [] call NF_fnc_radioUiFeed;
    } else {
        NF_radioUnread set [_key, (NF_radioUnread getOrDefault [_key, 0]) + 1];
        if (_open) then {
            [] call NF_fnc_radioUiLabels;
            // открыта другая лента, а на вашей частоте говорят — показываем внизу окна
            if (_key == NF_rTuned) then { [[format ["%1: %2", _from, _text], 150] call NF_fnc_radioUiCut, true] call NF_fnc_radioUiNote };
        };
    };
    if (!_open && {_key == "INT" || {_key in NF_rMon} || {_key == NF_rTuned}} && {(time - NF_radioChatT) >= (NF_radioUi_cfg get "chatGap")}) then {
        NF_radioChatT = time;
        private _line = if (_from == "" || {(_text find _from) >= 0}) then { _text } else { format ["%1: %2", _from, _text] };
        private _r = _key call NF_fnc_netFreq;
        private _tag = if (_r isEqualTo []) then { _key call NF_fnc_radioUiChName } else { format ["%1 %2", (_r select 1) call NF_fnc_netMHz, _key call NF_fnc_radioUiChName] };
        systemChat format ["[%1] %2", _tag, [_line, NF_radioUi_cfg get "chatLen"] call NF_fnc_radioUiCut];
    };
};

// подписи строк: «> 46,250  Командная сеть  ||||  (3)»; > — настроена, * — дежурный приём
NF_fnc_radioUiLabels = {
    private _d = call NF_fnc_radioUiDisplay;
    if (isNull _d) exitWith {};
    private _lb = _d getVariable ["nf_chan", controlNull];
    // строки: сначала известные частоты по возрастанию, затем радиоразведка
    private _rows = [];
    { if ((_x select 0) in NF_rKnown) then { _rows pushBack [_x select 1, _x select 0] } } forEach NF_netFreqs;
    _rows sort true;
    private _keys = ["MINE","LOCAL"] + (_rows apply { _x select 1 }) + ["INT"];
    if (_keys isNotEqualTo (_d getVariable ["nf_keys", []])) then {
        _d setVariable ["nf_keys", _keys];
        _d setVariable ["nf_fill", true];
        lbClear _lb;
        { private _i = _lb lbAdd _x; _lb lbSetData [_i, _x] } forEach _keys;
        private _si = _keys find NF_rSel;
        if (_si >= 0) then { _lb lbSetCurSel _si };
        _d setVariable ["nf_fill", false];
    };
    private _bands = (NF_netDevices get NF_netDev) select 4;
    private _foe = (player call NF_fnc_sideStr) call NF_fnc_enemyOf;
    {
        private _k = _x;
        private _n = NF_radioUnread getOrDefault [_k, 0];
        private _mark = if (_k == NF_rTuned) then { "> " } else { ["   ", "* "] select (_k in NF_rMon) };
        private _cnt = if (_n > 0) then { format ["  (%1)", _n] } else { "" };
        private _col = [0.85, 0.9, 0.95, 1];
        private _lbl = "";
        if (_k in ["LOCAL","MINE"]) then {
            _lbl = if (_k == "MINE") then {"   Мои сообщения и ответы" + _cnt} else {"   Разговор вне рации"};
            _col = [1,0.87,0.59,1];
        } else {
        if (_k == "INT") then {
            _lbl = format ["   Радиоразведка штаба%1", _cnt];
            _col = [1, 0.8, 0.5, 1];
        } else {
            private _r = _k call NF_fnc_netFreq;
            private _ok = (_r select 3) in _bands;
            private _q = NF_netRx getOrDefault [_k, 0];
            _lbl = format ["%1%2  %3  %4%5", _mark, (_r select 1) call NF_fnc_netMHz, _k call NF_fnc_radioUiChName,
                if (_ok) then { _q call NF_fnc_radioUiBars } else { "нет диапазона" }, _cnt];
            if ((_r select 2) == _foe) then { _col = [1, 0.6, 0.55, 1] };
            if ((_r select 2) == "") then { _col = [0.7, 0.95, 0.75, 1] };
            if (!_ok) then { _col = [0.45, 0.45, 0.45, 1] };
        };
        };
        _lb lbSetText [_forEachIndex, _lbl];
        _lb lbSetColor [_forEachIndex, if (_n > 0 && {_k != NF_rSel}) then { [1, 0.85, 0.4, 1] } else { _col }];
    } forEach _keys;
    (_d getVariable ["nf_mon", controlNull]) ctrlSetText format ["Дежурный приём: %1 (%2/%3)", ["нет", "да"] select (NF_rSel in NF_rMon),
        count NF_rMon, (NF_netDevices get NF_netDev) select 5];
};

// обновить панель «Кто в эфире» и кнопку «Вызвать на связь» на гражданских каналах
NF_fnc_radioUiCasterBar = {
    private _d = call NF_fnc_radioUiDisplay;
    if (isNull _d) exitWith {};
    private _combo = _d getVariable ["nf_casters", controlNull];
    private _btn = _d getVariable ["nf_callBtn", controlNull];
    private _lbl = _d getVariable ["nf_castLbl", controlNull];
    private _grp = _d getVariable ["nf_feedGroup", controlNull];
    private _bg = _d getVariable ["nf_feedBg", controlNull];
    private _box = _d getVariable ["nf_feedBox", [0, 0, 0, 0]];
    _box params ["_xR", "_yTop", "_wR", "_hMid"];
    private _rowH = _d getVariable ["nf_rowH", 0.038 * safezoneH];
    private _pad = 0.008 * safezoneW;
    private _isCiv = [NF_rSel] call NF_fnc_radioUiIsCiv;
    { _x ctrlShow _isCiv } forEach [_combo, _btn, _lbl];
    private _yFeed = if (_isCiv) then { _yTop + _rowH + _pad * 0.5 } else { _yTop };
    private _hFeed = if (_isCiv) then { _hMid - _rowH - _pad * 0.5 } else { _hMid };
    _bg ctrlSetPosition [_xR, _yFeed, _wR, _hFeed];
    _bg ctrlCommit 0;
    _grp ctrlSetPosition [_xR, _yFeed, _wR, _hFeed];
    _grp ctrlCommit 0;
    if (!_isCiv) exitWith {};
    private _casters = [NF_rSel] call NF_fnc_radioUiCasters;
    _d setVariable ["nf_castFill", true];
    lbClear _combo;
    if (_casters isEqualTo []) then {
        private _i = _combo lbAdd "нет данных о ведущих в эфире";
        _combo lbSetData [_i, ""];
        _combo lbSetCurSel 0;
        NF_rCasterSel = "";
        _btn ctrlEnable false;
    } else {
        private _selIdx = 0;
        {
            _x params [["_cid", ""], ["_cName", ""], ["_cRole", ""], ["_cSta", ""]];
            private _idStr = if (_cid isEqualType "") then { _cid } else { str _cid };
            private _tag = [_cName, _cRole, _cSta] select { _x isEqualType "" && {_x != ""} };
            private _i = _combo lbAdd (_tag joinString " · ");
            _combo lbSetData [_i, _idStr];
            if (_idStr != "" && {_idStr == NF_rCasterSel}) then { _selIdx = _i };
        } forEach _casters;
        _combo lbSetCurSel _selIdx;
        NF_rCasterSel = _combo lbData _selIdx;
        _btn ctrlEnable (NF_rCasterSel != "");
    };
    _d setVariable ["nf_castFill", false];
};

// кнопка «Вызвать на связь»: отправить введённый текст выбранному ведущему через SX_fnc_casterCall
NF_fnc_radioCasterCall = {
    params ["_d"];
    if (isNull _d || {isNull player}) exitWith {};
    private _edit = _d getVariable ["nf_edit", controlNull];
    private _txt = trim (ctrlText _edit);
    if (_txt == "") exitWith { ["введите сообщение для вызова ведущего", false] call NF_fnc_radioUiNote; ctrlSetFocus _edit };
    private _combo = _d getVariable ["nf_casters", controlNull];
    private _idx = lbCurSel _combo;
    private _id = if (_idx >= 0) then { _combo lbData _idx } else { NF_rCasterSel };
    if (_id == "") exitWith { ["на этом канале сейчас никого нет на связи", false] call NF_fnc_radioUiNote };
    private _who = if (_idx >= 0) then { _combo lbText _idx } else { _id };
    [player, _id, _txt] remoteExecCall ["SX_fnc_casterCall", 2];
    _edit ctrlSetText "";
    [dayTime, NF_rSel, name player, format ["(вызов: %1) %2", _who, _txt]] call NF_fnc_radioUiAdd;
    [format ["вызов отправлен: %1", _who], true] call NF_fnc_radioUiNote;
    ctrlSetFocus _edit;
};

NF_fnc_radioUiFeed = {
    private _d = call NF_fnc_radioUiDisplay;
    if (isNull _d) exitWith {};
    [] call NF_fnc_radioUiCasterBar;
    private _ctrl = _d getVariable ["nf_feed", controlNull];
    private _local = NF_rSel == "LOCAL";
    private _list = if (_local) then {+(missionNamespace getVariable ["NF_rpLocalFeed",[]])}
        else {+(NF_radioFeed getOrDefault [NF_rSel,[]])};
    private _mine = NF_rSel == "MINE";
    if (_mine) then {
        _list = (missionNamespace getVariable ["NF_personalRows",[]]) apply {
            _x params ["_hour","_link","_who","_what","","_direction"];
            private _source = if (_link == "LOCAL") then {"рядом"} else {private _r = _link call NF_fnc_netFreq; if (_r isEqualTo []) then {_link} else {format ["%1 МГц",(_r select 1) call NF_fnc_netMHz]}};
            [_hour,format ["%1 · %2",["Вы",_who] select (_direction != 0),_source],_what]
        };
    };
    private _send = _d getVariable ["nf_send",controlNull];
    _send ctrlSetText (if (_local) then {"Сказать"} else {format ["В эфир %1",((NF_rTuned call NF_fnc_netFreq) param [1,0]) call NF_fnc_netMHz]});
    (_d getVariable ["nf_rp",controlNull]) ctrlSetText (if (_local) then {["Одному","Бойцам"] select (_d getVariable ["nf_all",false])} else {["Обычная","РП"] select (_d getVariable ["nf_roleplay",false])});
    if (!_local && {!_mine}) then {reverse _list};
    private _parts = [];
    private _r = NF_rSel call NF_fnc_netFreq;
    if (_r isNotEqualTo []) then {
        private _q = NF_netRx getOrDefault [NF_rSel, 0];
        _parts pushBack ((text format ["%1 МГц · %2 · %3 · %4 · приём %5 %6", (_r select 1) call NF_fnc_netMHz, (NF_netBands get (_r select 3)) select 0,
            NF_rSel call NF_fnc_radioUiChName, ["открытая речь", "шифр"] select ((_r select 5) == "enc"), round (_q * 100), "%"]) setAttributes ["color", "#9fd0ff"]);
        _parts pushBack lineBreak;
    };
    if (_local) then {
        _parts pushBack ((text "Личный чат · Слышно до 25 м. Назовите имя или специальность — ответит этот человек. «Бойцы, …» или кнопка «Одному/Бойцам» — всей группе рядом. Разговоры сохраняются в контрольной точке.") setAttributes ["color","#ffd28a"]);
        _parts pushBack lineBreak;
    };
    if (_mine) then {_parts pushBack (text "Личный журнал. Для вызова настройтесь на штаб или тыл и передайте «Нужна эвакуация вертолётом», «Пришлите БТР» или «Нужна поддержка». Ответ придёт на той же частоте."); _parts pushBack lineBreak};
    if (_list isEqualTo []) then {
        private _quiet = if (_local || {_mine}) then {"Пока нет реплик."} else {
            if (NF_rSel == NF_rTuned || {NF_rSel in NF_rMon} || {NF_rSel == "INT"}) then {"Пока тихо."}
            else {"Нажмите «Настроить» или включите дежурный приём."}
        };
        _parts pushBack ((text _quiet) setAttributes ["color","#808a96"]);
    };
    {
        _x params ["_t", "_from", "_text"];
        _parts pushBack ((text ((_t call NF_fnc_radioClock) + "  ")) setAttributes ["color", "#7f8a96"]);
        if (_from != "" && {(_text find _from) < 0}) then { _parts pushBack ((text (_from + ": ")) setAttributes ["color", "#9fd0ff"]) };
        _parts pushBack (text _text);
        _parts pushBack lineBreak;
    } forEach _list;
    _ctrl ctrlSetStructuredText (composeText _parts);
    private _w = (ctrlPosition _ctrl) select 2;
    _ctrl ctrlSetPosition [0, 0, _w, (ctrlTextHeight _ctrl) max 0.05];
    _ctrl ctrlCommit 0;
    if (_local || {_mine}) then {(_d getVariable ["nf_feedGroup",controlNull]) ctrlSetScrollValues [1,0]};
    NF_radioUnread set [NF_rSel, 0];
    [] call NF_fnc_radioUiLabels;
};

NF_fnc_radioUiStatus = {
    private _d = call NF_fnc_radioUiDisplay;
    if (isNull _d || {isNull player}) exitWith {};
    if (NF_rSel == "MINE") exitWith {
        private _r = NF_rTuned call NF_fnc_netFreq;
        (_d getVariable ["nf_status",controlNull]) ctrlSetStructuredText (text format ["Мои сообщения · передача на %1 МГц",(_r param [1,0]) call NF_fnc_netMHz]);
    };
    if (NF_rSel == "LOCAL") exitWith {
        private _near = call NF_fnc_rpLocalTarget;
        private _speaker = if (_d getVariable ["nf_all",false]) then {
            format ["бойцам рядом: %1",{!isPlayer _x && {(player distance _x) <= (NF_talk_cfg get "dist")} && {[_x,player] call NF_fnc_talkEligible}} count units group player]
        } else {
            if (isNull _near) then {"Рядом никого"} else {format ["%1, %2 м",_near getVariable ["NF_npcName",name _near],round (player distance _near)]}
        };
        (_d getVariable ["nf_status",controlNull]) ctrlSetStructuredText composeText [
            (text ("Личный чат  ·  " + _speaker)) setAttributes ["align","right","color","#ffd28a"]
        ];
    };
    private _ic = if (isNil "NF_fnc_interceptChance") then { 0 } else { (player call NF_fnc_sideStr) call NF_fnc_interceptChance };
    private _q = round (NF_netLinkQ * 100);
    private _comm = if (NF_netLinkQ >= (NF_net_cfg get "qMin")) then { format ["<t color='#8fd18f'>Штаб: %1 %3 через «%2»</t>", _q, NF_netVia, "%"] } else { "<t color='#ff8a8a'>Штаб: связи нет</t>" };
    (_d getVariable ["nf_status", controlNull]) ctrlSetStructuredText parseText format ["<t align='right' size='0.78'>Рация: %1    %2    Перехват: %3 %4</t>",
        (NF_netDevices get NF_netDev) select 0, _comm, round (_ic * 100), "%"];
};

NF_fnc_radioUiNote = {
    params [["_text", "", [""]], ["_ok", true, [true]]];
    private _d = call NF_fnc_radioUiDisplay;
    if (isNull _d) exitWith { systemChat format ["Рация: %1", _text] };
    private _c = _d getVariable ["nf_note", controlNull];
    _c ctrlSetText _text;
    _c ctrlSetTextColor ([[1, 0.6, 0.55, 1], [0.6, 0.85, 0.6, 1]] select _ok);
};

// настроить рацию на ключ
NF_fnc_radioTune = {
    params ["_k"];
    private _r = _k call NF_fnc_netFreq;
    if (_r isEqualTo []) exitWith {};
    if !((_r select 3) in ((NF_netDevices get NF_netDev) select 4)) exitWith {
        [format ["%1 не берёт диапазон %2", (NF_netDevices get NF_netDev) select 0, (NF_netBands get (_r select 3)) select 0], false] call NF_fnc_radioUiNote
    };
    NF_rTuned = _k;
    NF_rKnown pushBackUnique _k;
    NF_rSel = _k;
    [format ["настроено на %1 МГц", (_r select 1) call NF_fnc_netMHz], true] call NF_fnc_radioUiNote;
    [] call NF_fnc_radioUiFeed;
};

// сервер просит слушать частоту: ответ придёт на ней
NF_fnc_radioListen = {
    params [["_k", "", [""]]];
    if ((_k call NF_fnc_netFreq) isEqualTo [] || {isRemoteExecuted && {remoteExecutedOwner > 2}}) exitWith {};
    if !(_k in NF_rMon) then {
        private _max = (NF_netDevices get NF_netDev) select 5;
        if (count NF_rMon >= _max) then { NF_rMon resize ((_max - 1) max 0) };
        NF_rMon pushBack _k;
    };
};

// вышли из арсенала без рации (сохранённый комплект с TFAR её теряет) — выдаём носимую себе и бойцам рядом
NF_fnc_radioIssue = {
    if (isNull player) exitWith {};
    private _l = (units group player) select { alive _x && {local _x} && {_x distance player < 25} && {!(_x call NF_fnc_netHasHand)} };
    { _x linkItem "ItemRadio" } forEach _l;
    if (_l isNotEqualTo []) then { systemChat format ["Рация: выданы носимые рации, %1 шт.", count _l] };
};

// ручной ввод частоты «36,4»
NF_fnc_radioTuneManual = {
    params ["_d"];
    private _s = trim (ctrlText (_d getVariable ["nf_mhz", controlNull]));
    _s = (_s splitString ",") joinString ".";
    private _f = parseNumber _s;
    if (_f < 2 || {_f > 470}) exitWith { ["введите частоту от 2 до 470 МГц, например 36,4", false] call NF_fnc_radioUiNote };
    private _i = NF_netFreqs findIf { abs ((_x select 1) - _f) <= 0.013 };
    if (_i < 0) exitWith { [format ["%1 МГц: только шум", _f call NF_fnc_netMHz], false] call NF_fnc_radioUiNote };
    [(NF_netFreqs select _i) select 0] call NF_fnc_radioTune;
};

// сканирование эфира: находит частоты, где хороший приём и недавно была передача
NF_fnc_radioScan = {
    if (missionNamespace getVariable ["NF_rScanning", false]) exitWith {};
    NF_rScanning = true;
    [] spawn {
        ["сканирую диапазоны рации…", true] call NF_fnc_radioUiNote;
        uiSleep (NF_radioUi_cfg get "scanTime");
        private _bands = (NF_netDevices get NF_netDev) select 4;
        private _min = NF_net_cfg get "qMin";
        private _new = 0;
        private _weak = 0;
        {
            _x params ["_k", "_f", "_s", "_band"];
            if (_band in _bands && {!(_k in NF_rKnown)} && {isNil "WK_fnc_isHidden" || {!([_k, player call NF_fnc_sideStr] call WK_fnc_isHidden)}}) then {
                private _q = NF_netRx getOrDefault [_k, 0];
                private _act = (time - (NF_rActive getOrDefault [_k, -1e6])) < (NF_radioUi_cfg get "scanActive");
                if (_q >= _min && {_act || {_band == "FM"}}) then { NF_rKnown pushBack _k; _new = _new + 1 } else { if (_act) then { _weak = _weak + 1 } };
            };
        } forEach NF_netFreqs;
        NF_rScanning = false;
        [format ["сканирование: новых частот %1%2", _new, ["", ", есть слабые сигналы — поднимитесь выше или возьмите ранцевую рацию"] select (_weak > 0)], _new > 0] call NF_fnc_radioUiNote;
        [] call NF_fnc_radioUiLabels;
    };
};

NF_fnc_radioUiSend = {
    params ["_d"];
    if (isNull _d) exitWith {};
    private _edit = _d getVariable ["nf_edit", controlNull];
    private _txt = trim (ctrlText _edit);
    if (_txt == "") exitWith { ["пустое сообщение не отправлено", false] call NF_fnc_radioUiNote };
    if (NF_rSel == "LOCAL") exitWith {
        private _say = [_txt,_d getVariable ["nf_all",false]] call NF_fnc_rpLocalSay;
        if (_say select 1) then {_edit ctrlSetText ""};
        _say call NF_fnc_radioUiNote;
        ctrlSetFocus _edit;
    };
    private _r = NF_rTuned call NF_fnc_netFreq;
    if (_r isEqualTo []) exitWith { ["частота не настроена", false] call NF_fnc_radioUiNote };
    private _rp = _d getVariable ["nf_roleplay",false];
    private _contact = NF_rTuned call NF_fnc_rpContactOn;
    if (_rp && {_contact isEqualTo []} && {!(NF_rTuned in ["W_cmd","W_hf","W_log","W_air"] && {(_txt call NF_fnc_hqIntent) != ""})}) exitWith {["На настроенной частоте нет собеседника для РП.",false] call NF_fnc_radioUiNote};
    [player, NF_rTuned, _txt, _rp] remoteExec ["NF_fnc_netTx", 2];
    _edit ctrlSetText "";
    [format ["передаю на %1 МГц…", (_r select 1) call NF_fnc_netMHz], true] call NF_fnc_radioUiNote;
    ctrlSetFocus _edit;
};

NF_fnc_radioOpen = {
    if (!isNull (call NF_fnc_radioUiDisplay) || {isNull player}) exitWith {};
    private _parent = findDisplay 46;
    if (!isNull (findDisplay 312)) then { _parent = findDisplay 312 };
    if (isNull _parent) exitWith {};
    private _d = _parent createDisplay "RscDisplayEmpty";
    if (isNull _d) exitWith { systemChat "Рация: окно не открылось" };
    [_d] call NF_fnc_uiWheel;
    uiNamespace setVariable ["NF_radioDisplay", _d];
    _d displayAddEventHandler ["Unload", { uiNamespace setVariable ["NF_radioDisplay", displayNull] }];

    private _w = 0.72 * safezoneW;
    private _h = 0.66 * safezoneH;
    private _x0 = safezoneX + (safezoneW - _w) / 2;
    private _y0 = safezoneY + (safezoneH - _h) / 2;
    private _pad = 0.008 * safezoneW;
    private _row = 0.038 * safezoneH;
    private _wL = 0.27 * safezoneW;
    private _yTop = _y0 + _row + _pad * 1.5;
    private _hMid = _h - (_row + _pad * 1.5) - (2 * _row + _pad * 3);
    private _xR = _x0 + 2 * _pad + _wL;
    private _wR = _w - _wL - 3 * _pad;
    private _yIn = _yTop + _hMid + _pad;
    private _wBtn = 0.085 * safezoneW;

    private _mk = {
        params ["_cls", "_pos", ["_txt", ""], ["_bg", []], "_fn"];
        private _c = _d ctrlCreate [_cls, -1];
        _c ctrlSetPosition _pos;
        if (_txt != "") then { _c ctrlSetText _txt };
        if (_cls == "RscButtonMenu") then {_c ctrlSetFontHeight (0.026 * safezoneH)};
        if (_bg isNotEqualTo []) then { _c ctrlSetBackgroundColor _bg };
        if (!isNil "_fn") then { _c ctrlAddEventHandler ["ButtonClick", _fn] };
        _c ctrlCommit 0;
        _c
    };
    ["RscText", [_x0, _y0, _w, _h], "", [0.05, 0.07, 0.1, 0.94]] call _mk;
    (["RscText", [_x0 + _pad, _y0 + _pad * 0.5, _w * 0.25, _row], format ["Рация · группа %1", groupId (group player)]] call _mk) ctrlSetTextColor [0.75, 0.88, 1, 1];
    private _closeW = 0.038 * safezoneW;
    private _status = ["RscStructuredText", [_x0 + _w * 0.255, _y0 + _pad * 0.5 + _row * 0.12, _w * 0.745 - 2 * _pad - _closeW, _row]] call _mk;
    private _close = ["RscButtonMenu",[_x0 + _w - _pad - _closeW,_y0 + _pad * 0.5,_closeW,_row],"×",[],{
        (ctrlParent (_this select 0)) closeDisplay 2;
    }] call _mk;
    _close ctrlSetTooltip "Закрыть окно рации";

    // слева: частоты, под ними кнопки
    private _hList = _hMid - 3 * (_row + _pad * 0.5);
    private _lb = ["RscListBox", [_x0 + _pad, _yTop, _wL, _hList]] call _mk;
    _lb ctrlSetFontHeight (0.026 * safezoneH);
    private _yb = _yTop + _hList + _pad * 0.5;
    private _half = (_wL - _pad) / 2;
    ["RscButtonMenu", [_x0 + _pad, _yb, _half, _row], "Настроить", [], { if !(NF_rSel in ["INT","LOCAL","MINE"]) then { [NF_rSel] call NF_fnc_radioTune } }] call _mk;
    ["RscButtonMenu", [_x0 + 2 * _pad + _half, _yb, _half, _row], "Поиск", [], { [] call NF_fnc_radioScan }] call _mk;
    _yb = _yb + _row + _pad * 0.5;
    private _mon = ["RscButtonMenu", [_x0 + _pad, _yb, _wL, _row], "Дежурный приём", [], {
        if (NF_rSel in ["INT","LOCAL","MINE"]) exitWith {};
        if (NF_rSel in NF_rMon) then { NF_rMon = NF_rMon - [NF_rSel] } else {
            private _max = (NF_netDevices get NF_netDev) select 5;
            if (count NF_rMon >= _max) exitWith { [format ["ваша рация держит не больше %1 дежурных каналов", _max], false] call NF_fnc_radioUiNote };
            NF_rMon pushBack NF_rSel;
        };
        [] call NF_fnc_radioUiLabels;
    }] call _mk;
    _yb = _yb + _row + _pad * 0.5;
    private _mhz = ["RscEdit", [_x0 + _pad, _yb, _half * 0.8, _row], "", [0, 0, 0, 0.7]] call _mk;
    _mhz ctrlSetTooltip "Частота в МГц, например 36,4";
    ["RscButtonMenu", [_x0 + 1.5 * _pad + _half * 0.8, _yb, _half * 0.5, _row], "МГц", [], { [ctrlParent (_this select 0)] call NF_fnc_radioTuneManual }] call _mk;
    ["RscButtonMenu", [_x0 + 2 * _pad + _half * 1.3, _yb, _wL - _half * 1.3 - _pad, _row], "Покрытие", [], {
        [] call NF_fnc_netLayerNext;
        [format ["слой карты: %1", (NF_netLayers select NF_netLayer) select 0], true] call NF_fnc_radioUiNote;
    }] call _mk;

    // панель «Кто в эфире» для гражданских каналов (скрывается на военных каналах)
    private _wLbl = 0.075 * safezoneW;
    private _wCall = 0.125 * safezoneW;
    private _castLbl = ["RscText", [_xR, _yTop, _wLbl, _row], "Кто в эфире:", [0.08, 0.11, 0.15, 0.9]] call _mk;
    _castLbl ctrlSetTextColor [0.75, 0.92, 0.8, 1];
    private _casters = ["RscCombo", [_xR + _wLbl + _pad * 0.5, _yTop, _wR - _wLbl - _wCall - _pad * 1.5, _row], "", [0, 0, 0, 0.75]] call _mk;
    _casters ctrlSetFontHeight (0.025 * safezoneH);
    _casters ctrlAddEventHandler ["LBSelChanged", {
        params ["_c", "_i"];
        private _d = ctrlParent _c;
        if (_d getVariable ["nf_castFill", false]) exitWith {};
        NF_rCasterSel = if (_i >= 0) then { _c lbData _i } else { "" };
        (_d getVariable ["nf_callBtn", controlNull]) ctrlEnable (NF_rCasterSel != "");
    }];
    private _callBtn = ["RscButtonMenu", [_xR + _wR - _wCall, _yTop, _wCall, _row], "Вызвать на связь", [], {
        [ctrlParent (_this select 0)] call NF_fnc_radioCasterCall;
    }] call _mk;
    _callBtn ctrlSetTooltip "Отправить введённый внизу текст выбранному ведущему или дежурному в эфире";

    // лента
    private _feedBg = ["RscText", [_xR, _yTop, _wR, _hMid], "", [0, 0, 0, 0.55]] call _mk;
    private _grpClass = if (isClass (configFile >> "RscControlsGroupNoHScrollbars")) then { "RscControlsGroupNoHScrollbars" } else { "RscControlsGroup" };
    private _grp = [_grpClass, [_xR, _yTop, _wR, _hMid]] call _mk;
    private _feed = _d ctrlCreate ["RscStructuredText", -1, _grp];
    _feed ctrlSetPosition [0, 0, _wR - 0.012 * safezoneW, _hMid];
    _feed ctrlCommit 0;

    // ввод
    private _edit = ["RscEdit", [_x0 + _pad, _yIn, _w - 4 * _pad - 2 * _wBtn, _row], "", [0, 0, 0, 0.7]] call _mk;
    private _rp = ["RscButtonMenu", [_x0 + _w - 2 * _pad - 2 * _wBtn, _yIn, _wBtn, _row], "Обычная", [], {
        params ["_ctrl"];
        private _d = ctrlParent _ctrl;
        if (NF_rSel == "LOCAL") exitWith {
            private _all = !(_d getVariable ["nf_all",false]);
            _d setVariable ["nf_all",_all];
            _ctrl ctrlSetText (["Одному","Бойцам"] select _all);
            [["Говорите с одним человеком.","Говорите всем бойцам группы рядом: ответят по очереди."] select _all,true] call NF_fnc_radioUiNote;
            [] call NF_fnc_radioUiStatus;
        };
        private _rp = !(_d getVariable ["nf_roleplay",false]);
        _d setVariable ["nf_roleplay",_rp];
        _ctrl ctrlSetText (["Обычная","РП"] select _rp);
        private _contact = NF_rTuned call NF_fnc_rpContactOn;
        [if (!_rp) then {"Передачи идут по штатному маршруту."} else {
            if (_contact isEqualTo []) then {"Настройтесь на частоту собеседника из дневника."} else {format ["На связи: %1",_contact select 1]}
        },true] call NF_fnc_radioUiNote;
    }] call _mk;
    _rp ctrlSetTooltip "В эфире — обычная передача или разговор с персонажем. Вне рации — одному или всем бойцам рядом";
    private _send = ["RscButtonMenu", [_x0 + _w - _pad - _wBtn, _yIn, _wBtn, _row], "В эфир", [], { [ctrlParent (_this select 0)] call NF_fnc_radioUiSend }] call _mk;
    private _note = ["RscText", [_x0 + _pad, _yIn + _row + _pad * 0.5, _w - 2 * _pad, _row * 0.8],
        "> — настроено (сюда идёт передача) · * — дежурный приём · Enter — передать · Win+H — голосом · Esc — закрыть"] call _mk;
    _note ctrlSetTextColor [0.6, 0.6, 0.6, 1];
    _note ctrlSetFontHeight (0.026 * safezoneH);

    { _d setVariable _x } forEach [
        ["nf_chan", _lb], ["nf_mon", _mon], ["nf_feed", _feed], ["nf_feedGroup", _grp], ["nf_feedBg", _feedBg],
        ["nf_feedBox", [_xR, _yTop, _wR, _hMid]], ["nf_rowH", _row], ["nf_casters", _casters], ["nf_callBtn", _callBtn], ["nf_castLbl", _castLbl],
        ["nf_status", _status], ["nf_edit", _edit], ["nf_note", _note], ["nf_mhz", _mhz], ["nf_send", _send], ["nf_rp", _rp]
    ];

    _lb ctrlAddEventHandler ["LBSelChanged", {
        params ["_c", "_i"];
        private _d = ctrlParent _c;
        if (_d getVariable ["nf_fill", false]) exitWith {};
        private _k = _c lbData _i;
        if (_k == "" || {_k == NF_rSel}) exitWith {};
        NF_rSel = _k;
        if (_k in ["LOCAL","MINE"]) then {[player] remoteExecCall ["NF_fnc_rpHistory",2]};
        [] call NF_fnc_radioUiFeed;
        [] call NF_fnc_radioUiStatus;
    }];
    _lb ctrlAddEventHandler ["LBDblClick", { if !(NF_rSel in ["INT","LOCAL","MINE"]) then { [NF_rSel] call NF_fnc_radioTune } }];
    _edit ctrlAddEventHandler ["KeyDown", {
        params ["_c", "_key"];
        if (_key in [28, 156]) then { [ctrlParent _c] call NF_fnc_radioUiSend; true } else { false }
    }];
    _mhz ctrlAddEventHandler ["KeyDown", {
        params ["_c", "_key"];
        if (_key in [28, 156]) then { [ctrlParent _c] call NF_fnc_radioTuneManual; true } else { false }
    }];
    if (NF_rSel in ["LOCAL","MINE"]) then {[player] remoteExecCall ["NF_fnc_rpHistory",2]};
    [] call NF_fnc_radioUiFeed;
    [] call NF_fnc_radioUiStatus;
    ctrlSetFocus _edit;
    [_d] spawn {
        params ["_d"];
        while { !isNull _d } do {
            [] call NF_fnc_radioUiStatus;
            [] call NF_fnc_radioUiLabels;
            if ([NF_rSel] call NF_fnc_radioUiIsCiv) then { [] call NF_fnc_radioUiCasterBar };
            uiSleep 3;
        };
    };
};

NF_fnc_radioAction = {
    if (isNull player) exitWith {};
    private _old = missionNamespace getVariable ["NF_radioActUnit", objNull];
    if (!isNull _old && {!isNil "NF_radioActId"}) then { _old removeAction NF_radioActId };
    NF_radioActUnit = player;
    NF_radioActId = player addAction [
        "<t color='#9fd0ff'>Рация</t>", { [] call NF_fnc_radioOpen }, nil,
        NF_radioUi_cfg get "priority", false, true, "", "_this == _target && {vehicle _this == _this}", 3
    ];
    if (isNil { player getVariable "NF_radioRespawnEH" }) then {
        player setVariable ["NF_radioRespawnEH", player addEventHandler ["Respawn", { [] spawn { sleep 1; [] call NF_fnc_radioAction } }]];
    };
};

[] spawn {
    waitUntil { !isNull player && {time > 1} && {!isNil "NF_netDev"} && {!isNil "NF_rTuned"} };
    // оставляем в NF_rKnown только частоты, реально объявленные в net.sqf
    if (!isNil "NF_fnc_netFreq") then {
        NF_rKnown = NF_rKnown select { (_x call NF_fnc_netFreq) isNotEqualTo [] };
    };
    if ((player call NF_fnc_sideStr) == "EAST") then {
        NF_rKnown = NF_rKnown apply { if ((_x select [0, 2]) == "W_") then { "E_" + (_x select [2]) } else { _x } };
        NF_rMon = ["E_cmd", "E_log", "C_fm"];
        NF_rTuned = "E_cmd";
        NF_rSel = "E_cmd";
    };
    [] call NF_fnc_radioAction;
    if (!isNil "CBA_fnc_addEventHandler") then { ["ace_arsenal_displayClosed", { [] spawn { uiSleep 1; [] call NF_fnc_radioIssue } }] call CBA_fnc_addEventHandler };
    [missionNamespace, "arsenalClosed", { [] spawn { uiSleep 1; [] call NF_fnc_radioIssue } }] call BIS_fnc_addScriptedEventHandler;
    if (isClass (configFile >> "CfgPatches" >> "cba_keybinding") && {!isNil "CBA_fnc_addKeybind"}) then {
        ["Южный крест · Фронт", "nf_radio_open", ["Рация", "Открыть окно рации: частоты, сканер, связь со штабом"],
            { [] call NF_fnc_radioOpen; true }, {}, [NF_radioUi_cfg get "key", [false, true, false]]] call CBA_fnc_addKeybind;
    };
    if (!isNil "NF_radioPending") then {
        private _wait = NF_radioPending;
        NF_radioPending = [];
        { _x call NF_fnc_radioUiAdd } forEach _wait;
    };
    while { true } do {
        sleep 5;
        if (!isNull player && {player isNotEqualTo (missionNamespace getVariable ["NF_radioActUnit", objNull])}) then { [] call NF_fnc_radioAction };
        // рация слабее — лишние дежурные каналы отключаются
        private _max = (NF_netDevices get NF_netDev) select 5;
        if (_max > 0 && {count NF_rMon > _max}) then { NF_rMon resize _max };
    };
};
