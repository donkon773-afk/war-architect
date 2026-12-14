// WarKit — РЭБ и FPV. Грузится на сервере и на клиенте после wk_comms.sqf. Включается параметром лобби WK_ew.
//  • Носимый РЭБ (рюкзак): включается и выключается в меню; глушит чужие дроны в радиусе cfg "packDrone" и чужую
//    связь в радиусе cfg "packRadio".
//  • Мобильный РЭБ (машина): ставится у игрока за очки инженерного пула, глушит дроны и связь на большем радиусе,
//    работает, пока цела и не выключена действием на машине.
//  • FPV-дрон игрока: за очки инженерного пула; подключение — терминалом БПЛА, подрыв — действием или при ударе.
// Связь: NF_fnc_netJam (net.sqf) дополняется помехами этих глушилок, поэтому качество канала WK_fnc_linkQ и вся
// модель связи учитывают их сами. Станции мода War Kit (bfw_warkit, BFW_ewOn / BFW_fnc_ewJam) уже учитываются в
// NF_fnc_netJam и сюда не дублируются; дроны с BFW_own этот модуль не трогает — их глушит сам War Kit.
if (!isNil "WK_ewLoaded") exitWith {};
WK_ewLoaded = true;

WK_ew_cfg = createHashMapFromArray [
    ["step",       3],       // с: шаг проверки дронов
    ["packDrone",  150],     // м: носимый РЭБ — дроны
    ["packRadio",  300],     // м: …связь
    ["packDb",     14],      // дБ помехи связи от носимого
    ["vehDrone",   800],     // м: мобильный РЭБ — дроны
    ["vehRadio",   1500],    // м: …связь
    ["vehDb",      22],
    ["costPack",   40],      // очки инженерного пула
    ["costVeh",    250],
    ["costFpv",    60],
    ["vehMax",     2],       // мобильных РЭБ на сторону
    ["fpvLife",    600],     // с: FPV без подключения удаляется
    ["vehCls",     createHashMapFromArray [
        ["WEST", ["B_Truck_01_box_F", "B_T_Truck_01_box_F", "B_MRAP_01_F"]],
        ["EAST", ["O_Truck_03_device_F", "O_Truck_02_box_F", "O_MRAP_02_F"]],
        ["GUER", ["I_Truck_02_box_F", "I_C_Van_01_transport_F", "I_MRAP_03_F"]]
    ]],
    ["fpvCls",     createHashMapFromArray [
        ["WEST", ["B_UAV_01_F"]], ["EAST", ["O_UAV_01_F"]], ["GUER", ["I_UAV_01_F"]]
    ]],
    ["termCls",    createHashMapFromArray [
        ["WEST", "B_UavTerminal"], ["EAST", "O_UavTerminal"], ["GUER", "I_UavTerminal"]
    ]]
];

WK_ewOn = (if (isNil "SX_fnc_param") then { 1 } else { ["WK_ew", 1] call SX_fnc_param }) == 1;
if (!WK_ewOn) exitWith { diag_log text "WK|EW|РЭБ выключен параметром WK_ew" };

if (isNil "WK_ewList") then { WK_ewList = [] };      // [[объект, сторона, радиус дронов, радиус связи, дБ, вид]]

// [позиция, сторона] → дБ помех от глушилок WarKit чужих сторон
WK_fnc_ewJamDb = {
    params ["_p", "_side"];
    private _db = 0;
    {
        _x params ["_o", "_s", "", "_rr", "_dbx"];
        if (!isNull _o && {alive _o} && {_s != _side} && {(_o getVariable ["WK_ewActive", true])} && {(_o distance2D _p) <= _rr}) then { _db = _db max _dbx };
    } forEach WK_ewList;
    _db
};
// обёртка NF_fnc_netJam: прежний расчёт + WarKit. Ставится один раз
if (!isNil "NF_fnc_netJam" && {isNil "WK_ewNetJamOrig"}) then {
    WK_ewNetJamOrig = NF_fnc_netJam;
    NF_fnc_netJam = {
        params ["_p", "_side"];
        ([_p, _side] call WK_ewNetJamOrig) + ([_p, _side] call WK_fnc_ewJamDb)
    };
};

// ================= сервер =================
if (isServer) then {
    WK_fnc_ewPublish = {
        WK_ewList = WK_ewList select { !isNull (_x select 0) && {alive (_x select 0)} };
        publicVariable "WK_ewList";
    };
    WK_fnc_ewCaller = {
        params ["_pl"];
        !isNull _pl && {alive _pl} && {isPlayer _pl} && {!isRemoteExecuted || {remoteExecutedOwner in [0, 2, owner _pl]}}
    };
    WK_fnc_ewPay = {
        params ["_pl", "_cost", "_what"];
        private _side = _pl call NF_fnc_sideStr;
        if (isNil "NF_fnc_poolGet") exitWith { true };
        if (([_side, "eng"] call NF_fnc_poolGet) < _cost) exitWith {
            ["РЭБ", format ["Не хватает очков инженерного пула: нужно %1.", _cost]] remoteExecCall ["NF_fnc_clientNotify", _pl];
            false
        };
        [_side, "eng", -_cost, _what] call NF_fnc_poolAdd;
        true
    };

    // носимый РЭБ: первый раз — покупка, дальше — включить/выключить
    WK_fnc_ewPack = {
        params [["_pl", objNull, [objNull]]];
        if !([_pl] call WK_fnc_ewCaller) exitWith {};
        private _side = _pl call NF_fnc_sideStr;
        private _i = WK_ewList findIf { (_x select 0) isEqualTo _pl };
        if (_i >= 0) exitWith {
            private _on = !(_pl getVariable ["WK_ewActive", true]);
            _pl setVariable ["WK_ewActive", _on, true];
            ["РЭБ", ["Носимый РЭБ выключен.", "Носимый РЭБ включён."] select _on] remoteExecCall ["NF_fnc_clientNotify", _pl];
        };
        if !([_pl, WK_ew_cfg get "costPack", "носимый РЭБ"] call WK_fnc_ewPay) exitWith {};
        _pl setVariable ["WK_ewActive", true, true];
        WK_ewList pushBack [_pl, _side, WK_ew_cfg get "packDrone", WK_ew_cfg get "packRadio", WK_ew_cfg get "packDb", "pack"];
        call WK_fnc_ewPublish;
        ["РЭБ", format ["Носимый РЭБ включён: дроны — %1 м, связь — %2 м.", WK_ew_cfg get "packDrone", WK_ew_cfg get "packRadio"]] remoteExecCall ["NF_fnc_clientNotify", _pl];
    };

    // мобильный РЭБ: машина у игрока
    WK_fnc_ewVeh = {
        params [["_pl", objNull, [objNull]]];
        if !([_pl] call WK_fnc_ewCaller) exitWith {};
        private _side = _pl call NF_fnc_sideStr;
        if ({ (_x select 1) == _side && {(_x select 5) == "veh"} } count WK_ewList >= (WK_ew_cfg get "vehMax")) exitWith {
            ["РЭБ", format ["У стороны уже %1 машины РЭБ.", WK_ew_cfg get "vehMax"]] remoteExecCall ["NF_fnc_clientNotify", _pl];
        };
        private _cls = [(WK_ew_cfg get "vehCls") getOrDefault [_side, []]] call NF_fnc_firstClass;
        if (_cls == "") exitWith { ["РЭБ", "Нет подходящей машины в загруженных модах."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        private _spot = (getPosATL _pl) findEmptyPosition [8, 60, _cls];
        if (_spot isEqualTo []) exitWith { ["РЭБ", "Рядом нет места для машины."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        if !([_pl, WK_ew_cfg get "costVeh", "машина РЭБ"] call WK_fnc_ewPay) exitWith {};
        private _v = createVehicle [_cls, _spot, [], 0, "NONE"];
        _v setDir (getDir _pl);
        _v setVariable ["WK_ewActive", true, true];
        _v setVariable ["WK_ewSide", _side, true];
        _v setVariable ["BFW_ewSide", _side call NF_fnc_sideObj, true];
        WK_ewList pushBack [_v, _side, WK_ew_cfg get "vehDrone", WK_ew_cfg get "vehRadio", WK_ew_cfg get "vehDb", "veh"];
        call WK_fnc_ewPublish;
        [_v, ["РЭБ: включить / выключить", {
            params ["_t"];
            _t setVariable ["WK_ewActive", !(_t getVariable ["WK_ewActive", true]), true];
            hint (["Станция РЭБ выключена.", "Станция РЭБ работает."] select (_t getVariable ["WK_ewActive", true]));
        }, nil, 1.5, false, true, "", "alive _target && {_this distance _target < 8}"]] remoteExec ["addAction", 0, _v];
        ["РЭБ", format ["Машина РЭБ рядом с вами: дроны — %1 м, связь — %2 м.", WK_ew_cfg get "vehDrone", WK_ew_cfg get "vehRadio"]] remoteExecCall ["NF_fnc_clientNotify", _pl];
    };

    // FPV-дрон игрока
    WK_fnc_ewFpv = {
        params [["_pl", objNull, [objNull]]];
        if !([_pl] call WK_fnc_ewCaller) exitWith {};
        private _side = _pl call NF_fnc_sideStr;
        private _cls = [(WK_ew_cfg get "fpvCls") getOrDefault [_side, []]] call NF_fnc_firstClass;
        if (_cls == "") exitWith { ["FPV", "Нет подходящего дрона в загруженных модах."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        if !([_pl, WK_ew_cfg get "costFpv", "FPV-дрон"] call WK_fnc_ewPay) exitWith {};
        private _d = createVehicle [_cls, (getPosATL _pl) getPos [3, getDir _pl], [], 0, "CAN_COLLIDE"];
        (_side call NF_fnc_sideObj) createVehicleCrew _d;
        _d setVariable ["WK_fpv", _pl, true];
        _d setVariable ["WK_fpvT", time];
        private _term = (WK_ew_cfg get "termCls") getOrDefault [_side, ""];
        if (_term != "" && {(assignedItems _pl) findIf { (toLower _x) find "uavterminal" >= 0 } < 0}) then { [_pl, _term] remoteExec ["linkItem", _pl] };
        [_d, ["<t color='#ff6040'>FPV: подрыв</t>", { params ["_t"]; [_t] remoteExec ["WK_fnc_ewBoom", 2] }, nil, 6, true, true, "", "alive _target && {!isNull ((UAVControl _target) select 0)}"]] remoteExec ["addAction", _pl];
        ["FPV", "Дрон рядом. Подключитесь терминалом БПЛА; подрыв — действием или ударом о цель."] remoteExecCall ["NF_fnc_clientNotify", _pl];
        WK_fpvs pushBack _d;
    };
    WK_fpvs = [];
    WK_fnc_ewBoom = {
        params [["_d", objNull, [objNull]]];
        if (isNull _d || {!alive _d} || {isNil { _d getVariable "WK_fpv" }}) exitWith {};
        if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])} && {remoteExecutedOwner != owner (_d getVariable ["WK_fpv", objNull])}) exitWith {};
        private _p = getPosATL _d;
        deleteVehicle _d;
        private _b = createVehicle ["DemoCharge_Remote_Ammo_Scripted", _p, [], 0, "CAN_COLLIDE"];
        _b setDamage 1;
    };

    // дроны под чужой глушилкой падают
    WK_fnc_ewDroneSide = { private _g = group _this; if (isNull _g) then { "" } else { _g call NF_fnc_sideStr } };
    [] spawn {
        while { true } do {
            sleep (WK_ew_cfg get "step");
            private _pub = false;
            if (WK_ewList findIf { isNull (_x select 0) || {!alive (_x select 0)} } >= 0) then { _pub = true };
            if (_pub) then { call WK_fnc_ewPublish };
            // FPV: удар о землю или цель — подрыв; без подключения долго — убрать
            WK_fpvs = WK_fpvs select { !isNull _x && {alive _x} };
            {
                private _d = _x;
                if ((getPosATL _d) select 2 < 1.5 && {speed _d > 25}) then { [_d] call WK_fnc_ewBoom } else {
                    if (isNull ((UAVControl _d) select 0) && {time - (_d getVariable ["WK_fpvT", time]) > (WK_ew_cfg get "fpvLife")}) then { deleteVehicleCrew _d; deleteVehicle _d };
                    if (!isNull ((UAVControl _d) select 0)) then { _d setVariable ["WK_fpvT", time] };
                };
            } forEach WK_fpvs;
            if (WK_ewList isNotEqualTo []) then {
                {
                    private _d = _x;
                    if (alive _d && {(getPosATL _d) select 2 > 2} && {!((group _d) getVariable ["BFW_own", false])}) then {
                        private _ds = _d call WK_fnc_ewDroneSide;
                        private _hit = WK_ewList findIf {
                            _x params ["_o", "_s", "_rd"];
                            !isNull _o && {alive _o} && {_o getVariable ["WK_ewActive", true]} && {_s != _ds} && {(_o distance2D _d) <= _rd}
                        };
                        if (_hit >= 0) then {
                            private _op = (UAVControl _d) select 0;
                            if (!isNull _op && {isPlayer _op}) then { ["РЭБ", "Связь с дроном потеряна: работает РЭБ противника."] remoteExecCall ["NF_fnc_clientNotify", _op] };
                            if (getMass _d < 50 || {!isNil { _d getVariable "WK_fpv" }} || {(toLower typeOf _d) find "fpv" >= 0}) then { _d setDamage 1 } else { [_d, 0] remoteExec ["setFuel", _d] };
                        };
                    };
                } forEach allUnitsUAV;
            };
        };
    };
};

// ================= клиент: меню =================
if (hasInterface && {!isNil "SX_menuRows"}) then {
    WK_fnc_ewMenuRows = {
        private _rows = [];
        private _mine = (missionNamespace getVariable ["WK_ewList", []]) findIf { (_x select 0) isEqualTo player } >= 0;
        _rows pushBack [if (_mine) then { format ["Носимый РЭБ: %1", ["выключен", "включён"] select (player getVariable ["WK_ewActive", true])] } else { format ["Носимый РЭБ (%1 очк. инж.)", WK_ew_cfg get "costPack"] },
            "wk_ewpack", "", format ["Глушит чужие дроны в %1 м и чужую связь в %2 м вокруг вас. Своих не трогает. Повторный выбор — включить или выключить.", WK_ew_cfg get "packDrone", WK_ew_cfg get "packRadio"]];
        _rows pushBack [format ["Мобильный РЭБ (%1 очк. инж.)", WK_ew_cfg get "costVeh"], "wk_ewveh", "",
            format ["Машина-станция рядом с вами: дроны в %1 м, связь в %2 м. Включается и выключается действием на машине. Не больше %3 на сторону.", WK_ew_cfg get "vehDrone", WK_ew_cfg get "vehRadio", WK_ew_cfg get "vehMax"]];
        _rows pushBack [format ["FPV-дрон (%1 очк. инж.)", WK_ew_cfg get "costFpv"], "wk_fpv", "",
            "Малый дрон рядом с вами. Подключение — терминалом БПЛА (выдаётся, если его нет), подрыв — действием «FPV: подрыв» или ударом о цель. Под чужим РЭБ падает."];
        _rows
    };
    SX_menuRows pushBack { call WK_fnc_ewMenuRows };
    SX_menuDo set ["wk_ewpack", { [player] remoteExec ["WK_fnc_ewPack", 2] }];
    SX_menuDo set ["wk_ewveh", { [player] remoteExec ["WK_fnc_ewVeh", 2] }];
    SX_menuDo set ["wk_fpv", { [player] remoteExec ["WK_fnc_ewFpv", 2] }];
};
