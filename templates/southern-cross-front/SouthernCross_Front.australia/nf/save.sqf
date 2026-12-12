// Контрольные точки «Южный крест · Фронт». Только данные войны и мира; идентификаторы движка в профиль не попадают.
NF_fnc_savePlayerGroup = {
    private _pg = missionNamespace getVariable ["SX_playerGroup", grpNull];
    if (!isNull _pg) exitWith {_pg};
    private _players = call NF_fnc_utilPlayers;
    if (_players isNotEqualTo []) exitWith {group (_players select 0)};
    grpNull
};
NF_fnc_saveMapRows = {
    private _map = _this;
    private _keys = keys _map;
    _keys sort true;
    _keys apply {[_x,_map get _x]}
};
NF_fnc_saveGearOk = {
    if (_this isEqualType []) exitWith {_this findIf {!(_x call NF_fnc_saveGearOk)} < 0};
    if !(_this isEqualType "") exitWith {true};
    _this == "" || {["CfgWeapons","CfgMagazines","CfgVehicles","CfgGlasses"] findIf {isClass (configFile >> _x >> _this)} >= 0}
};
NF_fnc_savePutMan = {
    params ["_u","_data",["_veh",objNull]];
    if (isNull _u || {!local _u} || {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    _data params ["_cls","_pos","_dir","_damage","_loadout","_seat","_captive"];
    if (vehicle _u != _u) then {moveOut _u};
    if (_seat != -1 && {isNull _veh}) then {
        _pos = +_pos;
        _pos set [2,0];
        if (surfaceIsWater _pos) then {
            private _shore = [_pos,0,2500,2,0,0.35,0,[],["WEST" call NF_fnc_basePos,"WEST" call NF_fnc_basePos]] call BIS_fnc_findSafePos;
            _pos = [_shore select 0,_shore select 1,0];
        };
    };
    _u setPosATL _pos;
    _u setDir _dir;
    _u setCaptive _captive;
    if (_loadout call NF_fnc_saveGearOk) then {_u setUnitLoadout _loadout} else {
        private _fallback = getUnitLoadout _u;
        private _restored = +_fallback;
        {
            private _i = _forEachIndex;
            if (_x call NF_fnc_saveGearOk) then {_restored set [_i,_x]} else {
                if (_i in [3,4,5] && {_x isEqualType []} && {count _x == 2}) then {
                    private _container = _x select 0;
                    private _cargo = (_x select 1) select {_x call NF_fnc_saveGearOk};
                    if !(_container call NF_fnc_saveGearOk) then {_container = (_fallback select _i) param [0,""]};
                    if (_container != "") then {_restored set [_i,[_container,_cargo]]};
                };
            };
        } forEach _loadout;
        _u setUnitLoadout _restored;
        private _mag = (primaryWeaponMagazine _u) param [0,""];
        if (_mag != "" && {!(_mag in magazines _u)}) then {_u addMagazines [_mag,2]};
    };
    _u setDamage (_damage min 0.89);
    if (!isNull _veh) then {
        _u moveInAny _veh;
        if (vehicle _u == _u && {(_pos select 2) > 15}) then {
            _pos = +_pos; _pos set [2,0];
            if (surfaceIsWater _pos) then {_pos = "WEST" call NF_fnc_basePos};
            _u setPosATL _pos;
        };
    };
};

NF_fnc_saveView = {
    if (!hasInterface || {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    params ["_rows","_mode","_message"];
    private _display = uiNamespace getVariable ["NF_saveDisplay",displayNull];
    if (isNull _display) exitWith {if (_message != "") then {systemChat _message}};
    private _list = _display getVariable ["slots",controlNull];
    private _selection = (lbCurSel _list) max 0;
    lbClear _list;
    {
        _x params ["_slot","_title","_loadable","_stamp"];
        private _i = _list lbAdd _title;
        _list lbSetValue [_i,_slot];
        _list lbSetData [_i,_stamp];
        if (!_loadable) then {_list lbSetColor [_i,[0.58,0.64,0.73,1]]};
    } forEach _rows;
    _list lbSetCurSel (_selection min ((count _rows - 1) max 0));
    private _curVal = _list lbValue (lbCurSel _list);
    private _curData = _list lbData (lbCurSel _list);
    (_display getVariable ["save",controlNull]) ctrlEnable (_mode in ["save","both"] && {_curVal > 0});
    _display setVariable ["mode",_mode];
    (_display getVariable ["load",controlNull]) ctrlEnable (_mode in ["load","both"] && {!(_curData in ["","invalid"])});
    (_display getVariable ["note",controlNull]) ctrlSetText _message;
    _display setVariable ["confirm",-1];
    if (_mode == "chosen") then {_display closeDisplay 1};
};
NF_fnc_saveOpen = {
    if (!hasInterface || {isNull player} || {!isNull (uiNamespace getVariable ["NF_saveDisplay",displayNull])}) exitWith {};
    private _parent = findDisplay 46;
    if (isNull _parent) exitWith {};
    private _d = _parent createDisplay "RscDisplayEmpty";
    if (isNull _d) exitWith {};
    [_d] call NF_fnc_uiWheel;
    uiNamespace setVariable ["NF_saveDisplay",_d];
    _d displayAddEventHandler ["Unload",{uiNamespace setVariable ["NF_saveDisplay",displayNull]}];
    private _x = safezoneX + 0.16 * safezoneW;
    private _y = safezoneY + 0.21 * safezoneH;
    private _w = 0.68 * safezoneW;
    private _h = 0.49 * safezoneH;
    private _p = 0.012 * safezoneW;
    private _row = 0.045 * safezoneH;
    private _mk = {
        params ["_class","_box","_text"];
        private _c = _d ctrlCreate [_class,-1];
        _c ctrlSetPosition _box;
        _c ctrlSetText _text;
        _c ctrlCommit 0;
        _c
    };
    (["RscText",[_x,_y,_w,_h],""] call _mk) ctrlSetBackgroundColor [0.05,0.07,0.1,0.97];
    (["RscText",[_x + _p,_y + _row * 0.18,_w - 2 * _p,_row],"Контрольные точки · Южный крест"] call _mk) ctrlSetTextColor [1,0.83,0.55,1];
    private _list = ["RscListBox",[_x + _p,_y + 1.4 * _row,_w - 2 * _p,_h - 4.65 * _row],""] call _mk;
    private _note = ["RscText",[_x + _p,_y + _h - 3.04 * _row,_w - 2 * _p,0.9 * _row],"Получаю список с сервера…"] call _mk;
    _note ctrlSetFontHeight (0.026 * safezoneH);
    private _load = ["RscButtonMenu",[_x + _p,_y + _h - 1.78 * _row,_w * 0.25,_row],"Продолжить"] call _mk;
    private _save = ["RscButtonMenu",[_x + 2 * _p + _w * 0.25,_y + _h - 1.78 * _row,_w * 0.4,_row],"Сохранить в слот"] call _mk;
    private _close = ["RscButtonMenu",[_x + _w * 0.77,_y + _h - 1.78 * _row,_w * 0.21,_row],"Закрыть"] call _mk;
    {_d setVariable _x} forEach [["slots",_list],["note",_note],["save",_save],["load",_load]];
    _save ctrlEnable false;
    _load ctrlEnable false;
    _load ctrlAddEventHandler ["ButtonClick", {
        private _list = (ctrlParent (_this select 0)) getVariable "slots";
        if (lbCurSel _list >= 0) then {[player,"load",_list lbValue (lbCurSel _list),_list lbData (lbCurSel _list)] remoteExecCall ["NF_fnc_saveRequest",2]};
    }];
    _save ctrlAddEventHandler ["ButtonClick", {
        private _d = ctrlParent (_this select 0);
        private _list = _d getVariable "slots";
        private _i = lbCurSel _list;
        if (_i < 0) exitWith {};
        private _slot = _list lbValue _i;
        if (_slot == 0) exitWith {(_d getVariable "note") ctrlSetText "В этом слоте сохраняется автоматическая контрольная точка."};
        private _stamp = _list lbData _i;
        if (_stamp != "" && {(_d getVariable ["confirm",-1]) != _slot}) exitWith {
            _d setVariable ["confirm",_slot];
            (_d getVariable "note") ctrlSetText "Нажмите ещё раз, чтобы записать новую версию выбранного слота.";
        };
        [player,"save",_slot,_stamp] remoteExecCall ["NF_fnc_saveRequest",2];
        (_d getVariable "note") ctrlSetText "Записываю контрольную точку…";
    }];
    _list ctrlAddEventHandler ["LBSelChanged",{
        params ["_c","_i"];
        private _d = ctrlParent _c;
        private _m = _d getVariable ["mode",""];
        _d setVariable ["confirm",-1];
        (_d getVariable "save") ctrlEnable (_m in ["save","both"] && {_i >= 0} && {(_c lbValue _i) > 0});
        (_d getVariable "load") ctrlEnable (_m in ["load","both"] && {_i >= 0} && {!((_c lbData _i) in ["","invalid"])});
    }];
    _close ctrlAddEventHandler ["ButtonClick",{(ctrlParent (_this select 0)) closeDisplay 2}];
    [player,"list",-1,""] remoteExecCall ["NF_fnc_saveRequest",2];
};
if (hasInterface) then {
    [] spawn {
        private _last = objNull;
        waitUntil {sleep 1; !isNull player};
        while {true} do {
            if (_last isNotEqualTo player) then {
                _last = player;
                player addAction ["Контрольные точки",{call NF_fnc_saveOpen},nil,0.7,false,true,"",
                    "isServer || {serverCommandAvailable '#kick'}"];
            };
            sleep 3;
        };
    };
};

if (!isServer) exitWith {};
NF_saveFormat = 1;
NF_saveBuild = "1";
NF_saveBusy = false;
NF_saveRestoring = false;
NF_saveSelected = [];
NF_saveReductions = 0;
NF_saveMembers = [];
NF_saveApplied = [];
NF_saveAssetObjects = [];
NF_saveGenPending = [];

NF_fnc_saveModSig = {
    if (isNil "NF_saveCachedModSig") then {
        private _addons = activatedAddons;
        _addons sort true;
        NF_saveCachedModSig = hashValue _addons;
    };
    NF_saveCachedModSig
};
NF_fnc_saveValid = {
    private _row = _this;
    if !(_row isEqualType [] && {count _row == 9}) exitWith {false};
    _row params ["_magic","_format","_map","_seq","_clock","_build","_mods","_digest","_body"];
    if !(_magic isEqualTo "SX_Front_v1" && {_map isEqualTo worldName} && {_format isEqualTo NF_saveFormat} &&
        {_seq isEqualType 0} && {_clock isEqualType []} && {count _clock >= 5} && {_clock isEqualTypeAll 0} &&
        {_build isEqualType ""} && {_mods isEqualType ""} && {_digest isEqualType ""} && {_body isEqualType []}) exitWith {false};
    if (_body findIf {!(_x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""})} >= 0) exitWith {false};
    if (_digest != hashValue _body) exitWith {false};
    private _b = createHashMapFromArray _body;
    (_b getOrDefault ["date",[]]) isEqualTypeAll 0 && {count (_b getOrDefault ["date",[]]) == 5} &&
        {(_b getOrDefault ["roster",[]]) isEqualType []} && {(_b getOrDefault ["front",[]]) isEqualType []}
};
NF_fnc_saveKey = {format ["SX_Front_v1_slot_%1",_this]};
NF_fnc_saveEntries = {
    private _raw = profileNamespace getVariable [_this call NF_fnc_saveKey,[]];
    if !(_raw isEqualType []) exitWith {[]};
    // тело записи хранится строкой: массив занимал в профиле 1,5 МБ на запись. Прежние записи — массивом, они читаются как есть
    _raw apply {
        if (_x isEqualType [] && {count _x == 9} && {(_x select 8) isEqualType ""}) then {
            private _row = +_x;
            private _text = _row select 8;
            if ((_row select 7) == hashValue _text) then {
                private _body = parseSimpleArray _text;
                _row set [8,_body];
                _row set [7,hashValue _body];
            };
            _row
        } else {_x}
    }
};
NF_fnc_saveRead = {
    private _entries = _this call NF_fnc_saveEntries;
    private _i = _entries findIf {_x call NF_fnc_saveValid};
    if (_i < 0) then {[[],_entries isNotEqualTo []]} else {[_entries select _i,_i > 0]}
};
NF_fnc_saveLabel = {
    params ["_slot","_row","_backup","_mods"];
    private _label = if (_slot == 0) then {"Авто"} else {format ["Слот %1",_slot]};
    if (_row isEqualTo []) exitWith {[_label + ([" · пусто"," · повреждён или из другой версии"] select _backup),false,["","invalid"] select _backup]};
    _row params ["","","","_seq","_when","_build","_signature"];
    private _b = createHashMapFromArray (_row select 8);
    _when params ["_yy","_mm","_dd","_hh","_min"];
    private _pad = {if (_this < 10) then {"0" + str _this} else {str _this}};
    private _dayNo = _b getOrDefault ["dayNo",1];
    private _title = _b getOrDefault ["title","Фронт"];
    private _entry = format ["%1 · %2.%3.%4 %5:%6 · день %7 · %8",
        _label,_dd call _pad,_mm call _pad,_yy,_hh call _pad,_min call _pad,_dayNo,_title];
    if (_backup) then {_entry = _entry + " · копия"};
    if (_build != NF_saveBuild) then {_entry = _entry + " · сборка " + _build};
    if (_signature != _mods) then {_entry = _entry + " · другие моды"};
    [_entry,true,format ["%1/%2",_seq,_row select 7]]
};
NF_fnc_saveCanLoad = {!NF_saveRestoring && {NF_saveSelected isEqualTo []} && {time < 180}};
NF_fnc_saveSend = {
    params ["_pl",["_message",""],["_mode",""]];
    if (isNull _pl) exitWith {};
    private _mod = call NF_fnc_saveModSig;
    private _rows = [];
    for "_slot" from 0 to 5 do {
        (_slot call NF_fnc_saveRead) params ["_rec","_backup"];
        _rows pushBack ([_slot] + ([_slot,_rec,_backup,_mod] call NF_fnc_saveLabel));
    };
    if (_mode == "") then {_mode = if (call NF_fnc_saveCanLoad) then {"both"} else {"save"}};
    if (_message == "") then {
        _message = if (_mode == "both") then {
            if (_rows findIf {_x select 2} < 0) then {"Читаемых записей пока нет. Можно сохранить текущий ход войны в слот 1–5."} else {"В первые минуты сессии можно загрузить запись или сохранить текущее положение."}
        } else {
            "Выберите слот 1–5 для сохранения. Загрузка записи доступна в первые минуты новой сессии."
        };
    };
    [_rows,_mode,_message] remoteExecCall ["NF_fnc_saveView",_pl];
};

NF_fnc_saveMan = {
    params ["_u","_assets"];
    private _v = vehicle _u;
    [typeOf _u,getPosATL _u,getDir _u,damage _u,getUnitLoadout _u,if (_v getVariable ["NF_hqTransport",false]) then {-3} else {_assets find _v},captive _u,
        ["NF_npcId","NF_npcName","NF_npcRole","NF_npcJob","NF_npcTown","NF_npcAge","NF_npcSex","NF_mood"] apply
            {[_x,_u getVariable [_x,""]]}]
};
NF_fnc_saveCar = {
    private _v = _this;
    private _substitute = switch (true) do {
        case (_v isKindOf "Ship"): {"B_Boat_Transport_01_F"};
        case (_v isKindOf "Helicopter"): {"B_Heli_Transport_01_F"};
        case (_v isKindOf "Plane"): {"B_Plane_CAS_01_F"};
        case (_v isKindOf "StaticWeapon"): {"B_HMG_01_high_F"};
        case (_v isKindOf "Tank"): {"B_APC_Tracked_01_rcws_F"};
        case (_v isKindOf "Car"): {"B_Truck_01_transport_F"};
        default {""};
    };
    [typeOf _v,getPosATL _v,getDir _v,damage _v,fuel _v,velocity _v,isEngineOn _v,
        _v getVariable ["NF_shopKey",""],_v getVariable ["A3W_price",0],
        getAllPylonsInfo _v apply {_x select [0,5]},[getWeaponCargo _v,getMagazineCargo _v,getItemCargo _v,getBackpackCargo _v],_substitute]
};
NF_fnc_saveCargo = {
    params ["_v","_cargo"];
    clearWeaponCargoGlobal _v;
    clearMagazineCargoGlobal _v;
    clearItemCargoGlobal _v;
    clearBackpackCargoGlobal _v;
    {
        private _kind = _forEachIndex;
        _x params ["_cls","_number"];
        {
            private _qty = _number select _forEachIndex;
            if (_x call NF_fnc_saveGearOk) then {
                switch (_kind) do {
                    case 0: {_v addWeaponCargoGlobal [_x,_qty]};
                    case 1: {_v addMagazineCargoGlobal [_x,_qty]};
                    case 2: {_v addItemCargoGlobal [_x,_qty]};
                    case 3: {_v addBackpackCargoGlobal [_x,_qty]};
                };
            } else {NF_saveReductions = NF_saveReductions + 1};
        } forEach _cls;
    } forEach _cargo;
};
NF_fnc_saveMakeCar = {
    params ["_data",["_fallback",[]]];
    _data params ["_cls","_pos","_dir","_damage","_fuel","_velocity","_engine","_shop","_price","_pylons","_cargo"];
    private _installed = isClass (configFile >> "CfgVehicles" >> _cls);
    if (!_installed) then {
        private _item = _shop call NF_fnc_shopItem;
        if (_item isNotEqualTo []) then {_fallback append ((_item select 6) select 0)};
        _fallback = +_fallback;
        private _sameKind = _data param [11,""];
        if (_sameKind != "") then {_fallback pushBackUnique _sameKind};
        _cls = [_fallback] call NF_fnc_firstClass;
        NF_saveReductions = NF_saveReductions + 1;
    };
    if (_cls == "") exitWith {objNull};
    private _v = createVehicle [_cls,_pos,[],0,["CAN_COLLIDE","FLY"] select (_cls isKindOf "Air" && {(_pos select 2) > 15})];
    if (isNull _v) exitWith {NF_saveReductions = NF_saveReductions + 1; objNull};
    _v setDir _dir;
    _v setPosATL _pos;
    _v setFuel _fuel;
    _v setDamage (_damage min 0.98);
    _v engineOn _engine;
    _v setVelocity _velocity;
    _v setVariable ["NF_shopKey",_shop];
    _v setVariable ["A3W_price",_price];
    if (!isNil "NF_fnc_rpRestorePylons") then {[_v,_pylons] call NF_fnc_rpRestorePylons};
    [_v,_cargo] call NF_fnc_saveCargo;
    _v
};

NF_fnc_saveCapture = {
    private _pg = call NF_fnc_savePlayerGroup;
    private _army = values (missionNamespace getVariable ["A3W_groups",createHashMap]);
    private _groups = (missionNamespace getVariable ["NF_mySquads",[]]) + _army;
    _groups = (_groups arrayIntersect _groups) select {!isNull _x && {alive leader _x} && {_x != _pg}};
    private _stationary = (missionNamespace getVariable ["NF_netMobiles",[]]) select {!(_x getOrDefault ["auto",false]) && {alive (_x get "obj")}};
    private _assets = _stationary apply {_x get "obj"};
    _assets append (vehicles select {alive _x && {_x getVariable ["NF_shopKey",""] != ""}});
    private _scanGroups = +_groups;
    if (!isNull _pg) then {_scanGroups pushBack _pg};
    {
        {private _v = vehicle _x; if (_v != _x && {alive _v}) then {_assets pushBackUnique _v}} forEach units _x;
    } forEach _scanGroups;
    _assets = (_assets arrayIntersect _assets) select {!(_x getVariable ["NF_hqTransport",false])};
    private _pUnits = if (isNull _pg) then {call NF_fnc_utilPlayers} else {units _pg};
    private _roster = _pUnits apply {
        [_x getVariable ["NF_saveSlot",""],if (isPlayer _x) then {if (isNil "NF_fnc_rpPlayerKey") then {getPlayerUID _x} else {_x call NF_fnc_rpPlayerKey}} else {""},
            alive _x,[_x,_assets] call NF_fnc_saveMan]
    };
    {
        private _key = _x select 1;
        if (_key != "" && {_roster findIf {(_x select 1) == _key} < 0}) then {
            private _r = +_x;
            private _man = _r select 3;
            private _oldIx = _man select 5;
            if (_oldIx >= 0) then {
                private _v = NF_saveAssetObjects param [_oldIx,objNull];
                if (!isNull _v && {alive _v} && {!(_v getVariable ["NF_hqTransport",false])}) then {_assets pushBackUnique _v; _man set [5,_assets find _v]} else {_man set [5,-1]};
            };
            _roster pushBack _r;
        };
    } forEach NF_saveMembers;
    private _groupRows = _groups apply {
        private _g = _x;
        [_g getVariable ["A3W_gen",""],side _g call NF_fnc_sideStr,groupId _g,
            _g getVariable ["A3W_cat","infantry"],_g getVariable ["A3W_task","idle"],
            _g in NF_mySquads,((waypoints _g) select [currentWaypoint _g,5]) apply {[waypointPosition _x,waypointType _x]},
            (units _g select {alive _x}) apply {[_x,_assets] call NF_fnc_saveMan}]
    };
    {
        private _row = +_x;
        _row set [7,(_row select 7) apply {
            private _man = +_x;
            private _ix = _man select 5;
            if (_ix >= 0) then {
                private _v = NF_saveAssetObjects param [_ix,objNull];
                if (!isNull _v) then {_assets pushBackUnique _v; _man set [5,_assets find _v]} else {_man set [5,-1]};
            };
            _man
        }];
        _groupRows pushBack _row;
    } forEach NF_saveGenPending;
    private _citizens = createHashMapFromArray (+((missionNamespace getVariable ["NF_civ_retired",createHashMap]) call NF_fnc_saveMapRows));
    {
        if (!isNull _x && {alive _x} && {(_x getVariable ["NF_npcId",""]) != ""}) then {
            private _u = _x;
            private _town = _u getVariable ["NF_town",""];
            private _cards = _citizens getOrDefault [_town,[],true];
            _cards pushBack (["NF_npcId","NF_npcName","NF_npcRole","NF_npcJob","NF_npcTown","NF_npcAge","NF_npcSex","NF_mood"] apply {[_x,_u getVariable [_x,""]]});
        };
    } forEach (missionNamespace getVariable ["NF_civ_peds",[]]);
    private _activeJobs = [];
    {
        private _j = _y;
        private _actor = _j get "actor";
        if (isNull _actor && {(_j get "mode") in ["escort","parcel","vehicle","operation"]}) then {continue};
        private _offer = +(_j get "offer");
        _offer set [9,((_offer select 9) - time) max 0];
        _activeJobs pushBack [_x,_offer,_j get "mode",_j get "step",_j get "next",_j get "dest",
            if (isNull _actor) then {[]} else {[typeOf _actor,getPosATL _actor,getDir _actor,damage _actor,isNull (group _actor),_actor getVariable ["NF_npcId",""]]}];
    } forEach (missionNamespace getVariable ["NF_jobOpen",createHashMap]);
    private _share = missionNamespace getVariable ["NF_frontShare",[0.5,0.5]];
    private _leadPos = if (!isNull _pg && {!isNull leader _pg}) then {getPosATL leader _pg} else {"WEST" call NF_fnc_basePos};
    private _title = format ["Коалиция %1%% · %2", round ((if (_share isEqualType createHashMap) then {_share getOrDefault ["WEST",0.5]} else {_share param [0,0.5]}) * 100), [_leadPos] call SX_fnc_placeText];
    [
        ["title",_title],
        ["date",date],
        ["wxState",missionNamespace getVariable ["WX_state","clear"]],
        ["dayNo",missionNamespace getVariable ["SX_dayNo",1]],
        ["roster",_roster],["assets",_assets apply {_x call NF_fnc_saveCar}],["groups",_groupRows],
        ["stations",_stationary apply {[_assets find (_x get "obj"),_x get "kind",_x get "side",_x get "name",_x get "deployed"]}],
        ["towerStates",(missionNamespace getVariable ["NF_towers",[]]) apply {[_x get "id",_x get "side",_x get "alive"]}],
        ["depots",(missionNamespace getVariable ["NF_depots",[]]) apply {[_x get "side",_x get "pos",_x get "alive",_x get "main"]}],
        ["front",+(missionNamespace getVariable ["NF_gOwner",[]])],["towns",(missionNamespace getVariable ["NF_frontTowns",createHashMap]) call NF_fnc_saveMapRows],
        ["pools",["WEST","EAST"] apply {[_x,((missionNamespace getVariable ["NF_pools",createHashMap]) getOrDefault [_x,createHashMap]) call NF_fnc_saveMapRows]}],
        ["bonus",NF_econ get "bonus"],["ops",if (isNil "NF_fnc_liveSave") then {[]} else {call NF_fnc_liveSave}],
        ["rep",missionNamespace getVariable ["NF_rep",0]],["serial",missionNamespace getVariable ["NF_jobSerial",0]],["jobs",_activeJobs],
        ["auto",(missionNamespace getVariable ["NF_logAuto",createHashMap]) call NF_fnc_saveMapRows],["queues",["WEST","EAST"] apply {
            private _s = (missionNamespace getVariable ["NF_supply",createHashMap]) getOrDefault [_x,createHashMap];
            private _q = +(_s getOrDefault ["queue",[]]);
            private _f = _s getOrDefault ["flight",createHashMap];
            if ((_f getOrDefault ["state",""]) in ["inbound","landing","unloading"]) then {
                private _rq = _f getOrDefault ["key",""];
                if (_rq in (NF_econ get "limitPools") + (NF_econ get "ammoPools")) then {_q insert [0,[[_f get "gen",_rq]]]};
            };
            [_x,_q]
        }],
        ["hqPending",(values (missionNamespace getVariable ["NF_hqRuns",createHashMap])) apply {_x get "kind"}],
        ["rpPlaces",(missionNamespace getVariable ["NF_rpPlaces",createHashMap]) call NF_fnc_saveMapRows],
        ["events",+(missionNamespace getVariable ["NF_rpEvents",[]])],
        ["journal",(missionNamespace getVariable ["NF_rpJournal",createHashMap]) call NF_fnc_saveMapRows],
        ["dialogue",(missionNamespace getVariable ["NF_rpMemory",createHashMap]) call NF_fnc_saveMapRows],
        ["npcSeq",(missionNamespace getVariable ["NF_talk_counters",createHashMap]) call NF_fnc_saveMapRows],
        ["kills",(missionNamespace getVariable ["NF_talk_kills",createHashMap]) call NF_fnc_saveMapRows],
        ["killsAll",missionNamespace getVariable ["NF_talk_killsAll",0]],
        ["mood",(missionNamespace getVariable ["NF_civ_moodAdj",createHashMap]) call NF_fnc_saveMapRows],
        ["citizens",_citizens call NF_fnc_saveMapRows],
        ["setup",+(missionNamespace getVariable ["SX_setupArr",[]])],
        ["sx",(missionNamespace getVariable ["SX_saveHooks",[]]) apply {
            private _v = call (missionNamespace getVariable [_x select 1,{[]}]);
            [_x select 0,if (isNil "_v") then {[]} else {_v}]
        }]
    ]
};
// стартовый выбор записи совпадает с текущим? (стороны и фракции; погода, час и место базы не важны)
SX_fnc_saveSetupSame = {
    params ["_body"];
    private _was = createHashMapFromArray (_body getOrDefault ["setup",[]]);
    if (count _was == 0) exitWith {true};
    private _now = missionNamespace getVariable ["SX_setup",createHashMap];
    (["sideW","sideE","sideG","facP","facA","facE","facC","mode"] findIf {(_was getOrDefault [_x,""]) isNotEqualTo (_now getOrDefault [_x,""])}) < 0
};

NF_fnc_saveWrite = {
    params ["_slot",["_pl",objNull]];
    // признак «удалённо» наследуется от кнопки: отсекаем только не-хоста и не-администратора
    if (isRemoteExecuted && {remoteExecutedOwner > 2} && {admin remoteExecutedOwner != 2}) exitWith {false};
    // после поражения ЧВК (sx\pmc.sqf) не пишем: иначе откат вернул бы в уже проигранное положение
    if (NF_saveRestoring || {(missionNamespace getVariable ["NF_winner",""]) != ""} || {missionNamespace getVariable ["SX_defeat",false]}) exitWith {false};
    if ((missionNamespace getVariable ["NF_shopActive",0]) > 0 ||
        {(missionNamespace getVariable ["NF_buyNow",[]]) isNotEqualTo []}) exitWith {false};
    private _started = diag_tickTime;
    private _saved = _slot call NF_fnc_saveRead;
    private _previous = _saved select 0;
    private _body = [];
    isNil {_body = +(call NF_fnc_saveCapture)};
    private _row = ["SX_Front_v1",NF_saveFormat,worldName,(_previous param [3,0]) + 1,systemTime,NF_saveBuild,
        call NF_fnc_saveModSig,hashValue _body,_body];
    if !(_row call NF_fnc_saveValid) exitWith {false};
    private _key = _slot call NF_fnc_saveKey;
    private _pack = {
        private _r = +_this;
        private _text = str (_r select 8);
        _r set [8,_text];
        _r set [7,hashValue _text];
        _r
    };
    private _next = if (_previous isEqualTo []) then {[_row call _pack]} else {[_row call _pack,_previous call _pack]};
    profileNamespace setVariable [_key,_next];
    saveProfileNamespace;
    ["SAVE",format ["Слот %1 · день %2 · сверка версии %3 · %4 мс",
        _slot,missionNamespace getVariable ["SX_dayNo",1],_row select 3,round (1000 * (diag_tickTime - _started))]] call NF_fnc_log;
    true
};
NF_fnc_saveRequest = {
    params [["_pl",objNull,[objNull]],["_op","",[""]],["_slot",-1,[0]],["_stamp","",[""]]];
    if !([_pl] call NF_fnc_rpOwn) exitWith {};
    if (isMultiplayer && {if (isDedicated || {_pl != player}) then {admin (owner _pl) != 2} else {false}}) exitWith {
        [[],"","Сохранениями управляет хост или администратор сервера."] remoteExecCall ["NF_fnc_saveView",_pl];
    };
    if (_op == "list") exitWith {[_pl] call NF_fnc_saveSend};
    if (_slot < 0 || {_slot > 5} || {_slot != floor _slot}) exitWith {};
    [_pl,_op,_slot,_stamp] spawn {
        params ["_pl","_op","_slot","_stamp"];
        if (NF_saveBusy) exitWith {[_pl,"Другая операция со слотами ещё выполняется."] call NF_fnc_saveSend};
        NF_saveBusy = true;
        private _error = "";
        try {
            (_slot call NF_fnc_saveRead) params ["_row","_backup"];
            private _label = [_slot,_row,_backup,call NF_fnc_saveModSig] call NF_fnc_saveLabel;
            if (_stamp != (_label select 2)) then {throw "Список изменился. Повторите выбор."};
            if (_op == "load") then {
                if !(call NF_fnc_saveCanLoad) then {throw "Загрузка доступна только в первые минуты новой сессии."};
                if (_row isEqualTo []) then {throw "В этом слоте нет читаемой записи."};
                if !([createHashMapFromArray (_row select 8)] call SX_fnc_saveSetupSame) then {throw "Запись сделана при другом выборе сторон или фракций. Начните новую войну с тем же выбором."};
                NF_saveSelected = +_row;
                NF_saveRestoring = true;
                [_pl,"Восстанавливаю контрольную точку…","chosen"] call NF_fnc_saveSend;
                [createHashMapFromArray (_row select 8)] call NF_fnc_saveRestore;
            };
            if (_op == "save") then {
                if (_slot == 0 || {NF_saveRestoring} || {(missionNamespace getVariable ["NF_winner",""]) != ""}) then {throw "Сейчас запись недоступна."};
                // выдача техники короткая: подождём её, а не отказываем сразу; очередь на это время замирает
                NF_saveHold = true;
                private _until = time + 25;
                waitUntil {sleep 0.3; time > _until || {(missionNamespace getVariable ["NF_shopActive",0]) == 0 && {(missionNamespace getVariable ["NF_buyNow",[]]) isEqualTo []}}};
                private _written = [_slot,_pl] call NF_fnc_saveWrite;
                NF_saveHold = false;
                if (!_written) then {["SAVE",format ["Слот %1 НЕ записан: магазин %2, выдача %3",_slot,missionNamespace getVariable ["NF_shopActive",0],count (missionNamespace getVariable ["NF_buyNow",[]])]] call NF_fnc_log; throw (if ((missionNamespace getVariable ["NF_shopActive",0]) > 0 || {(missionNamespace getVariable ["NF_buyNow",[]]) isNotEqualTo []}) then {"Слот не записан: ещё идёт выдача техники. Попробуйте через минуту."} else {"Слот не записан: снимок состояния не собрался (ошибка скрипта, подробности в RPT сервера)."})};
                [_pl,"Контрольная точка записана."] call NF_fnc_saveSend;
            };
        } catch {_error = _exception};
        NF_saveHold = false;
        NF_saveBusy = false;
        if (_error != "") then {[_pl,_error] call NF_fnc_saveSend};
    };
};


NF_fnc_saveMakeMan = {
    params ["_g","_data"];
    private _cls = _data select 0;
    if !(_cls isKindOf "CAManBase") then {
        _cls = ["B_Soldier_F","O_Soldier_F"] select (side _g == SX_sideE);
        NF_saveReductions = NF_saveReductions + 1;
    };
    private _u = [_g,[_cls,_data select 1,[],0,"NONE"]] call NF_fnc_utilCreateMan;
    if (isNull _u) exitWith {objNull};
    {if !((_x select 1) isEqualTo "") then {_u setVariable [_x select 0,_x select 1,true]}} forEach (_data param [7,[]]);
    if !((_data select 4) call NF_fnc_saveGearOk) then {NF_saveReductions = NF_saveReductions + 1};
    private _ix = _data select 5;
    private _v = if (_ix < 0) then {objNull} else {NF_saveAssetObjects param [_ix,objNull]};
    if (local _u && {local _g}) then {
        [_u,_data,_v] call NF_fnc_savePutMan;
    } else {
        // боец только что перешёл к владельцу группы — дождаться передачи и снарядить там
        [_u,_data,_v,_g] spawn {
            params ["_u","_data","_v","_g"];
            private _until = time + 10;
            waitUntil {sleep 0.2; time > _until || {isNull _u} || {owner _u == groupOwner _g}};
            if (!isNull _u) then {[_u,_data,_v] remoteExecCall ["NF_fnc_savePutMan",_u]};
        };
    };
    _u
};
NF_fnc_saveGroup = {
    params ["_row"];
    _row params ["_gen","_side","_name","_cat","_task","_mine","_waypoints","_crew"];
    private _g = createGroup [_side call NF_fnc_sideObj,true];
    if (isNull _g) exitWith {grpNull};
    {
        [_g,_x] call NF_fnc_saveMakeMan;
        sleep 0.04;
    } forEach _crew;
    if (units _g isEqualTo []) exitWith {deleteGroup _g; grpNull};
    _g setGroupIdGlobal [_name];
    _g enableDynamicSimulation true;
    if (_mine) then {_g setVariable ["NF_mine",true,true]; NF_mySquads pushBack _g};
    if (_gen != "") then {
        private _p = 0;
        private _v = vehicle leader _g;
        if (_v != leader _g) then {_p = _v getVariable ["A3W_price",0]};
        if ([_gen,_g,_cat,_p] call NF_fnc_shopToGen) then {_g setVariable ["A3W_task",_task,true]} else {
            NF_saveReductions = NF_saveReductions + 1;
        };
    };
    {_x params ["_pos","_type"]; if (_pos distance2D [0,0,0] > 1) then {
        private _w = _g addWaypoint [_pos,0];
        _w setWaypointType _type;
    }} forEach _waypoints;
    _g
};

NF_fnc_saveApplyPlayer = {
    params ["_u"];
    if (isNull _u || {!alive _u} || {!isPlayer _u}) exitWith {};
    private _uid = if (isNil "NF_fnc_rpPlayerKey") then {getPlayerUID _u} else {_u call NF_fnc_rpPlayerKey};
    if (_uid in NF_saveApplied) exitWith {};
    private _i = NF_saveMembers findIf {(_x select 1) == _uid && {_x select 2}};
    if (_i < 0) exitWith {};
    private _data = (NF_saveMembers select _i) select 3;
    private _ix = _data select 5;
    private _v = if (_ix < 0) then {objNull} else {NF_saveAssetObjects param [_ix,objNull]};
    if (!((_data select 4) call NF_fnc_saveGearOk)) then {
        NF_saveReductions = NF_saveReductions + 1;
    };
    [_u,_data,_v] remoteExecCall ["NF_fnc_savePutMan",_u];
    NF_saveApplied pushBack _uid;
    if (!isNil "NF_fnc_rpHistory") then {[_u] call NF_fnc_rpHistory};
};

NF_fnc_saveJobRestore = {
    params ["_r"];
    _r params ["_slot","_offer","_mode","_step","_next","_dest","_data"];
    private _ref = objNull;
    private _actor = objNull;
    private _resume = true;
    switch _mode do {
        case "tower": {
            private _i = NF_towers findIf {(_x get "pos") distance2D _dest < 30};
            if (_i >= 0) then {_ref = NF_towers select _i} else {_resume = false};
        };
        case "depot": {
            private _i = NF_depots findIf {(_x get "pos") distance2D _dest < 35};
            if (_i >= 0) then {_ref = NF_depots select _i} else {_resume = false};
        };
        case "flight": {_ref = "WEST" call NF_fnc_supplyPlane};
        default {
            if (_mode find "x_" == 0) exitWith {};          // боевое задание разворачивается заново ниже

            if (_data isNotEqualTo []) then {
                _data params ["_cls","_pos","_dir","_damage","_object","_npcId"];
                if (!isClass (configFile >> "CfgVehicles" >> _cls)) then {
                    _cls = switch _mode do {case "escort": {"C_man_polo_1_F"}; case "vehicle": {"C_Offroad_01_F"}; default {if (_object) then {"Land_Suitcase_F"} else {"C_man_polo_1_F"}}};
                    NF_saveReductions = NF_saveReductions + 1;
                };
                if (_object) then {_actor = createVehicle [_cls,_pos,[],0,"CAN_COLLIDE"]} else {
                    _actor = (createGroup [civilian,true]) createUnit [_cls,_pos,[],0,"NONE"];
                };
                if (!isNull _actor) then {
                    _actor setDir _dir;
                    _actor setDamage (_damage min 0.88);
                    if (_npcId != "") then {_actor setVariable ["NF_npcId",_npcId,true]};
                    if (!_object) then {
                        _actor setVariable ["NF_npcRole","witness",true];
                        _actor setCaptive true;
                        private _pg = call NF_fnc_savePlayerGroup;
                        if (_step == 2 && {!isNull _pg}) then {[_actor] joinSilent _pg};
                    };
                } else {_resume = false};
            };
        };
    };
    if (!_resume) exitWith {NF_saveReductions = NF_saveReductions + 1};
    private _o = +_offer;
    _o set [9,time + (_offer select 9)];
    private _id = _o select 0;
    [SX_sideW,_id,[_o select 3,_o select 2,""],_dest,"ASSIGNED",2,false,"meet",true] call BIS_fnc_taskCreate;
    private _op = createHashMap;
    if (_mode find "x_" == 0) then {_op = [_o] call NF_fnc_opStart};
    if (_mode find "x_" == 0 && {count _op == 0}) exitWith {[_id] call BIS_fnc_deleteTask; NF_saveReductions = NF_saveReductions + 1};
    NF_jobOpen set [_slot,createHashMapFromArray [["op",_op],["offer",_o],["mode",_mode],["step",_step],["next",_next],
        ["dest",_dest],["actor",_actor],["ref",_ref],["attended",false],["restoreFlight",time + 1200]]];
};
NF_fnc_saveRestore = {
    params ["_body"];
    NF_saveRestoring = true;
    NF_saveReductions = 0;
    NF_saveApplied = [];
    NF_saveAssetObjects = [];
    NF_saveGenPending = [];
    // Дата, день и состояние погоды выставляются сразу, чтобы при старте weather.sqf подхватил WX_resumeDate и WX_state
    WX_resumeDate = +(_body get "date");
    WX_state = _body getOrDefault ["wxState","clear"];
    SX_dayNo = _body getOrDefault ["dayNo",1];
    publicVariable "SX_dayNo";
    setDate WX_resumeDate;
    if (!isNil "WX_fnc_values" && {!isNil "WX_fnc_apply"}) then {
        private _wv = [WX_state] call WX_fnc_values;
        [[_wv select 0, _wv select 1, _wv select 2, _wv select 3, _wv select 4], 0, missionNamespace getVariable ["WX_windDir", 230], _wv select 5] call WX_fnc_apply;
        forceWeatherChange;
        if (!isNil "WX_fnc_publish") then {[WX_state, _wv] call WX_fnc_publish};
    };
    NF_rpPlaces = createHashMapFromArray (_body getOrDefault ["rpPlaces",[]]);
    NF_rpEvents = +(_body getOrDefault ["events",[]]);
    NF_rpJournal = createHashMapFromArray (_body getOrDefault ["journal",[]]);
    NF_rpMemory = createHashMapFromArray (_body getOrDefault ["dialogue",[]]);
    NF_talk_counters = createHashMapFromArray (_body getOrDefault ["npcSeq",[]]);
    NF_talk_kills = createHashMapFromArray (_body getOrDefault ["kills",[]]);
    NF_talk_killsAll = _body getOrDefault ["killsAll",0];
    NF_civ_moodAdj = createHashMapFromArray (_body getOrDefault ["mood",[]]);
    NF_civ_retired = createHashMapFromArray (_body getOrDefault ["citizens",[]]);
    NF_rep = _body getOrDefault ["rep",10];
    publicVariable "NF_rep";
    NF_jobSerial = _body getOrDefault ["serial",0];
    {
        _x params ["_id","_side","_alive"];
        private _i = NF_towers findIf {(_x get "id") == _id};
        if (_i < 0) then {continue};
        private _t = NF_towers select _i;
        _t set ["side",_side];
        _t set ["alive",_alive];
        if (!_alive && {alive (_t get "obj")}) then {(_t get "obj") setDamage 1};
        _t call NF_fnc_radioTowerMark;
    } forEach (_body getOrDefault ["towerStates",[]]);
    private _front = _body get "front";
    if (count _front == count NF_gOwner && {_front findIf {!(_x in [0,1,2,3])} < 0}) then {
        NF_gOwner = +_front;
        call NF_fnc_frontRefresh;
        publicVariable "NF_frontShare";
    } else {NF_saveReductions = NF_saveReductions + 1};
    {
        if (_y in ["WEST","EAST","GUER"]) then {NF_frontTowns set [_x,_y]};
    } forEach createHashMapFromArray (_body getOrDefault ["towns",[]]);
    NF_gWarT0 = -1;
    {
        _x params ["_side","_values"];
        private _map = NF_pools getOrDefault [_side,createHashMap];
        // запись сделана до прибавки очков — добавить её при загрузке
        private _add = [NF_econ get "bonus",0] select ("bonus" in _body);
        {_x params ["_k","_n"]; if (_k in _map) then {_map set [_k,((_n max 0) + _add) min ((NF_econ get "max") get _k)]}} forEach _values;
    } forEach (_body getOrDefault ["pools",[]]);
    {
        private _def = NF_hqFleet getOrDefault [_x,[]];
        if (_def isNotEqualTo []) then {
            ["WEST",_def select 1,_def select 2,"возврат за незавершённую заявку из сохранения"] call NF_fnc_poolAdd;
            ["",format ["Диспетчер снял незавершённую заявку (%1) из контрольной точки и вернул резерв.",_def select 0]] call NF_fnc_rpEvent;
        };
    } forEach ((_body getOrDefault ["hqPending",[]]) select [0,2]);
    publicVariable "NF_pools";
    call NF_fnc_econSync;
    private _depots = _body getOrDefault ["depots",[]];
    if (_depots isNotEqualTo []) then {
        {
            private _mark = _x get "marker";
            if (_mark != "") then {deleteMarker _mark};
            {if (!isNull _x) then {deleteVehicle _x}} forEach (_x get "objs");
        } forEach NF_depots;
        NF_depots = [];
        {
            _x params ["_side","_pos","_alive","_main"];
            private _d = [_side,_pos,_main] call NF_fnc_depotMake;
            if (!_alive) then {[_d] call NF_fnc_depotKill};
            sleep 0.05;
        } forEach _depots;
    };
    NF_logAuto = createHashMapFromArray (_body getOrDefault ["auto",[]]);
    publicVariable "NF_logAuto";
    { _x params ["_side","_q"]; if (!isNil "NF_supply" && {_side in NF_supply}) then {(NF_supply get _side) set ["queue",_q]} } forEach (_body getOrDefault ["queues",[]]);
    NF_saveMembers = +(_body get "roster");
    // При загрузке в уже стартовавшей сессии очищаем прежние подчинённые отряды игрока
    {
        if (!isNull _x) then {
            {if (!isPlayer _x) then {deleteVehicle _x}} forEach units _x;
            if (units _x isEqualTo []) then {deleteGroup _x};
        };
    } forEach (missionNamespace getVariable ["NF_mySquads",[]]);
    NF_mySquads = [];
    {
        NF_saveAssetObjects pushBack ([_x] call NF_fnc_saveMakeCar);
        sleep 0.04;
    } forEach (_body getOrDefault ["assets",[]]);
    {
        _x params ["_i","_kind","_side","_name","_on"];
        if (_i < 0) then {continue};
        private _v = NF_saveAssetObjects param [_i,objNull];
        if (isNull _v) then {continue};
        private _rec = [_kind,_side,_v,_name] call NF_fnc_netAdd;
        _rec set ["deployed",_on];
        if (_kind == "hq") then {
            _v setVariable ["NF_hq",true,true];
            _v setVariable ["NF_hqOn",_on,true];
            _v setVariable ["NF_hqSide",_side,true];
            NF_hqs pushBack _v;
            if (_on) then {
                _v setVariable ["NF_hqResp",[missionNamespace,_v,_name] call BIS_fnc_addRespawnPosition];
                _v lock 2;
            };
        };
    } forEach (_body getOrDefault ["stations",[]]);
    publicVariable "NF_hqs";
    [] call NF_fnc_netRebuild;
    // При загрузке в работающую войну убираем прежние группы генералов перед развёртыванием сохранённых
    if (call NF_fnc_warOn) then {
        {
            private _oldG = _y;
            if (!isNull _oldG && {(units _oldG findIf {isPlayer _x}) < 0}) then {
                {
                    private _veh = vehicle _x;
                    if (_veh != _x && {!(_veh in NF_saveAssetObjects)} && {!(_veh getVariable ["NF_hq",false])}) then {deleteVehicle _veh};
                    deleteVehicle _x;
                } forEach units _oldG;
                deleteGroup _oldG;
            };
        } forEach +(missionNamespace getVariable ["A3W_groups",createHashMap]);
        A3W_groups = createHashMap;
    };
    {
        if ((_x select 0) == "") then {
            [_x] call NF_fnc_saveGroup;
        } else {NF_saveGenPending pushBack _x};
    } forEach (_body getOrDefault ["groups",[]]);
    NF_mySeq = count NF_mySquads;
    publicVariable "NF_mySquads";
    private _pg = call NF_fnc_savePlayerGroup;
    if (!isNull _pg) then {
        {
            private _u = _x;
            if (isPlayer _u) then {[_u] call NF_fnc_saveApplyPlayer} else {
                private _tag = _u getVariable ["NF_saveSlot",""];
                private _i = NF_saveMembers findIf {(_x select 0) == _tag && {(_x select 1) == ""}};
                if (_i >= 0) then {
                    private _saved = NF_saveMembers select _i;
                    if (_saved select 2) then {
                        private _data = _saved select 3;
                        private _ix = _data select 5;
                        private _v = if (_ix < 0) then {objNull} else {NF_saveAssetObjects param [_ix,objNull]};
                        [_u,_data,_v] remoteExecCall ["NF_fnc_savePutMan",_u];
                    } else {
                        [_u,1] remoteExecCall ["setDamage",_u];
                    };
                };
            };
        } forEach units _pg;
        {
            if ((_x select 0) == "" && {(_x select 1) == ""} && {_x select 2}) then {
                [_pg,_x select 3] call NF_fnc_saveMakeMan;
                sleep 0.04;
            };
        } forEach NF_saveMembers;
    } else {
        {[_x] call NF_fnc_saveApplyPlayer} forEach (call NF_fnc_utilPlayers);
    };
    private _until = time + 30;
    waitUntil {sleep 0.2; (!isNil "NF_jobHQ" && {!isNull NF_jobHQ}) || {time >= _until}};
    {[_x] call NF_fnc_saveJobRestore} forEach (_body getOrDefault ["jobs",[]]);
    if (!isNil "NF_fnc_liveRestore") then {(_body getOrDefault ["ops",[]]) call NF_fnc_liveRestore};
    // модули слоя SX (ЧВК, ГУР, опорные пункты …): каждый получает своё значение; ошибка одного не мешает остальным
    private _sx = createHashMapFromArray (_body getOrDefault ["sx",[]]);
    {
        _x params ["_key","","_load"];
        if (_key in _sx) then {
            private _v = _sx get _key;
            private _fn = missionNamespace getVariable [_load,{}];
            isNil {[_v] call _fn};
        };
    } forEach (missionNamespace getVariable ["SX_saveHooks",[]]);
    ["SAVE",format ["Восстановлен день %1 (%2); записей диалогов %3; замен или пропусков %4.",
        SX_dayNo,WX_state,count NF_rpJournal,NF_saveReductions]] call NF_fnc_log;
    ["Контрольная точка",if (NF_saveReductions > 0) then {format ["Прогресс восстановлен. Объектов или комплектов без исходного класса: %1.",NF_saveReductions]} else {"Прогресс восстановлен."}] call NF_fnc_notify;
    NF_saveRestoring = false;
};
[] spawn {
    waitUntil {sleep 1; time > 5};
    private _next = time + 300;          // автосохранение раз в 5 минут (как в ЮК)
    while {(missionNamespace getVariable ["NF_winner",""]) == ""} do {
        if (NF_saveSelected isNotEqualTo [] && {!NF_saveRestoring}) then {
            {[_x] call NF_fnc_saveApplyPlayer} forEach (call NF_fnc_utilPlayers);
        };
        if ((call NF_fnc_warOn) && {NF_saveGenPending isNotEqualTo []}) then {
            private _row = NF_saveGenPending deleteAt 0;
            [_row] call NF_fnc_saveGroup;
        };
        if (time >= _next && {!NF_saveBusy} && {allPlayers findIf {isPlayer _x && {!(_x isKindOf "HeadlessClient_F")}} >= 0}) then {
            NF_saveBusy = true;
            private _auto = [0] call NF_fnc_saveWrite;
            NF_saveBusy = false;
            _next = time + ([15,300] select _auto);          // не вышло (идёт выдача техники) — повторить скоро, а не через 10 минут
        };
        sleep 2;
    };
};
