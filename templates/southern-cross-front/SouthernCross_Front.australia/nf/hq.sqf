// Штабная заявка проходит через обычную передачу в net.sqf. Сервер повторяет проверку перед выдачей.
NF_fnc_hqIntent = {
    private _s = trim (_this call NF_fnc_talkLower);
    if (["не нужна","отмените","не надо","отмена"] findIf {_s find _x >= 0} >= 0) exitWith {if (_s find "отмен" >= 0) then {"cancel"} else {""}};
    if (["глушил","поставь помех","постановка помех"] findIf {_s find _x >= 0} >= 0) exitWith {"jammer"};
    // FPV и флот — раньше огня: «FPV по миномёту» и «корабельный огонь по артиллерии» — заявки FPV и флоту
    if (["fpv","удар дроном","удар беспилот"] findIf {_s find _x >= 0} >= 0) exitWith {"fpv"};
    if (["морской десант","десант с моря","высадка с моря"] findIf {_s find _x >= 0} >= 0) exitWith {"navalLanding"};
    if (["огонь флота","корабельный огонь","поддержка флота"] findIf {_s find _x >= 0} >= 0) exitWith {"navalFire"};
    // огонь — только вместе с просьбой: доклад «у противника миномёт» заявкой не считается
    private _fireAsk = ["огонь","огня","удар","залп","накр","обстрел","нуж","запрос","дай","пришл","поддерж","работа"] findIf {_s find _x >= 0} >= 0;
    if (_fireAsk && {["миномёт","миномет"] findIf {_s find _x >= 0} >= 0}) exitWith {"mortar"};
    if (_fireAsk && {["рсзо","реактивн"] findIf {_s find _x >= 0} >= 0}) exitWith {"mlrs"};
    if (_fireAsk && {["артилл","гаубиц"] findIf {_s find _x >= 0} >= 0}) exitWith {"arty"};
    if (_s find "авиаудар" >= 0 || {_fireAsk && {["удар авиац","штурмовик"] findIf {_s find _x >= 0} >= 0}}) exitWith {"cas"};
    if (["высад","достав","переброс"] findIf {_s find _x >= 0} >= 0 && {["вертол","борт","воздух"] findIf {_s find _x >= 0} >= 0}) exitWith {"airInsert"};
    if (["статус заявки","где транспорт","где машина","где вертол","где поддержка"] findIf {_s find _x >= 0} >= 0) exitWith {"status"};
    if (["эвак","вывоз","вывез","забер","забрат","запрос","пришл","нуж","поддерж","подкреп","подвоз","подбер","вышл","транспорт"] findIf {_s find _x >= 0} < 0) exitWith {""};
    if (["вертол","борт","воздух"] findIf {_s find _x >= 0} >= 0) exitWith {
        if (["высад","достав","переброс"] findIf {_s find _x >= 0} >= 0) then {"airInsert"} else {"heli"}
    };
    if (_s find "бмп" >= 0) exitWith {"ifv"};
    if (_s find "бтр" >= 0 || {_s find "бронетранспорт" >= 0}) exitWith {"apc"};
    if (["машин","автомоб","автобус","джип"] findIf {_s find _x >= 0} >= 0) exitWith {"car"};
    if (["поддерж","подкреп"] findIf {_s find _x >= 0} >= 0) exitWith {"escort"};
    if (["эвак","транспорт","вывоз","вывез","забер","подберите"] findIf {_s find _x >= 0} >= 0) exitWith {"auto"};
    ""
};
NF_fnc_hqBoardAI = {
    params ["_v","_party"];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    {if (local _x && {!isPlayer _x} && {alive _x} && {alive _v}) then {_x assignAsCargo _v; [_x] orderGetIn true}} forEach _party;
};
NF_fnc_hqDisembark = {
    params ["_u"];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (local _u && {!isPlayer _u}) then {unassignVehicle _u; [_u] orderGetIn false; doGetOut _u};
};
if (!isServer) exitWith {};
NF_hqFleet = createHashMapFromArray [
    ["heli",["вертолёт","air",180,["CUP_B_UH60M_US","B_Heli_Transport_01_F","B_Heli_Transport_03_unarmed_F"]]],
    ["ifv",["БМП","heavy",135,["CUP_B_M2Bradley_USA_W","B_APC_Tracked_01_rcws_F"]]],
    ["apc",["БТР","light",95,["CUP_B_LAV25_green","B_APC_Wheeled_01_cannon_F"]]],
    ["car",["автомобиль","eng",55,["B_GEN_Van_02_transport_F","CUP_B_MTVR_USMC","B_Truck_01_transport_F"]]],
    ["escort",["патруль поддержки","man",90,["B_MRAP_01_hmg_F","B_MRAP_01_F"]]]
];
NF_hqRunSeq = 0;
NF_hqRuns = createHashMap;
NF_hqNext = createHashMap;
NF_fnc_hqSay = {
    params ["_pl","_link","_what"];
    if (isNull _pl) exitWith {};
    private _r = _link call NF_fnc_netFreq;
    if (_r isEqualTo []) exitWith {};
    private _ticket = [_pl,_link,"Штаб · диспетчер","hqdesk"] call NF_fnc_personalTicket;
    ["WEST",_r select 6,"Штаб · диспетчер",_what,"",_link,_ticket] call NF_fnc_radioEmit;
};
NF_fnc_hqCheck = {
    params ["_pl","_kind"];
    if (!isServer || {isNull _pl} || {!alive _pl} || {side group _pl != SX_sideW}) exitWith {[false,"Нет связи со штабом. Проверьте, что вы живы и находитесь в группе коалиции."]};
    private _uid = _pl call NF_fnc_rpPlayerKey;
    // Транспорт — из NF_hqFleet (с классами машин), остальные службы — без машин. params стоит на уровне функции:
    // внутри блока then он создал бы новые локальные переменные, и снаружи остались бы пустые цена и пул.
    private _def = NF_hqFleet getOrDefault [_kind,[]];
    if (_def isEqualTo []) then {
        _def = switch (_kind) do {
            case "airInsert": {["вертолётный десант","air",180]};
            case "navalFire": {["огонь флота","arty",90]};
            case "navalLanding": {["морской десант","man",90]};
            case "fpv": {["удар FPV","mlrs",55]};
            case "jammer": {["глушилка","eng",55]};
            default {[]};
        };
    };
    if (_def isEqualTo []) exitWith {[false,"Штаб не располагает такой службой."]};
    _def params ["_label","_pool","_cost",["_types",[]]];
    private _cash = ["WEST",_pool] call NF_fnc_poolGet;
    {
        private _general = (missionNamespace getVariable ["A3W_gens",createHashMap]) getOrDefault [_x select 0,createHashMap];
        if ((_x select 4) == _pool && {(_general getOrDefault ["sideStr",""]) == "WEST"}) then {_cash = _cash - (_x select 5)};
    } forEach ((missionNamespace getVariable ["NF_buyQ",[]]) + (missionNamespace getVariable ["NF_buyNow",[]]));
    if (_cash < _cost) exitWith {[false,format ["Для заявки «%1» нужно %2 очков из пула «%3», доступно %4.",_label,_cost,_pool call NF_fnc_econName,floor _cash]]};
    private _seats = if (_kind == "escort") then {0} else {{alive _x && {_x distance2D _pl < 150}} count units group _pl};
    private _cls = "";
    {private _cfg = configFile >> "CfgVehicles" >> _x;
        if (isClass _cfg && {getNumber (_cfg >> "transportSoldier") >= _seats}) exitWith {_cls = _x};
    } forEach _types;
    if (_cls == "") then {_cls = _types param [0,""]};
    [true,format ["Заявка «%1» принята к проверке. Стоимость %2, доступно %3.",_label,_cost,floor _cash],_cls,_pool,_cost]
};
NF_fnc_hqFinish = {
    if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith {};
    params ["_uid","_rec","_result","_success"];
    if (((NF_hqRuns getOrDefault [_uid,createHashMap]) getOrDefault ["id",-1]) != (_rec get "id")) exitWith {};
    NF_hqRuns deleteAt _uid;
    NF_hqNext set [_uid,time + ([40,155] select _success)];
    if (!_success) then {["WEST",_rec get "pool",_rec get "cost","возврат за незавершённую заявку штаба"] call NF_fnc_poolAdd};
    [_rec get "player",_rec get "link",_result] call NF_fnc_hqSay;
    ["",_result] call NF_fnc_rpEvent;
    private _car = _rec getOrDefault ["vehicle",objNull];
    {if (!isNull _x) then {deleteVehicle _x}} forEach (_rec getOrDefault ["pads",[]]);
    if (!isNull _car) then {
        [_car,_rec getOrDefault ["crew",[]]] spawn {
            params ["_v","_crew"];
            waitUntil {sleep 5; isNull _v || {(crew _v) findIf {!(_x in _crew)} < 0}};
            if (!isNull _v) then {{if (!isNull _x) then {if (vehicle _x == _v) then {_v deleteVehicleCrew _x} else {deleteVehicle _x}}} forEach _crew; deleteVehicle _v};
        };
    };
};
NF_fnc_hqTransportSpot = {
    params ["_center","_type","_air","_home"];
    private _p = [];
    if (!_air) then {
        private _roads = (_center nearRoads 140) apply {[_center distance2D _x,getPosATL _x]};
        _roads sort true;
        {
            private _at = (_x select 1) findEmptyPosition [0,16,_type];
            if (_at isNotEqualTo [] && {!surfaceIsWater _at} && {((surfaceNormal _at) select 2) > 0.93}) exitWith {_p = _at};
        } forEach (_roads select [0,8]);
    };
    if (_p isEqualTo []) then {_p = [_center,_type,[12,20] select _home,[110,155] select _home] call NF_fnc_shopSpot};
    _p
};
NF_fnc_hqDrive = {
    if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith {};
    params ["_uid","_rec","_cls"];
    private _pl = _rec get "player";
    if (isNull _pl || {!alive _pl}) exitWith {[_uid,_rec,"Связь с заявителем потеряна. Очки возвращены.",false] call NF_fnc_hqFinish};
    private _kind = _rec get "kind";
    private _base = "WEST" call NF_fnc_basePos;
    private _air = _kind == "heli";
    private _pickup = [getPosATL _pl,_cls,_air,false] call NF_fnc_hqTransportSpot;
    private _home = [_base,_cls,_air,true] call NF_fnc_hqTransportSpot;
    if (_pickup isEqualTo [] || {_home isEqualTo []}) exitWith {[_uid,_rec,"Диспетчер отменил рейс. Подходящей площадки нет, очки возвращены.",false] call NF_fnc_hqFinish};
    private _start = +_home;
    if (_air) then {_start set [2,70]};
    private _v = createVehicle [_cls,_start,[],0,["NONE","FLY"] select _air];
    if (isNull _v) exitWith {[_uid,_rec,"Транспорт не вышел из парка. Очки возвращены.",false] call NF_fnc_hqFinish};
    _v setVariable ["NF_hqTransport",true];
    _rec set ["vehicle",_v];
    [_v, "allowDamage", false] call NF_fnc_netCall;
    createVehicleCrew _v;
    private _g = group (driver _v);
    if (isNull driver _v) then {
        _g = if (crew _v isEqualTo []) then {createGroup [SX_sideW,true]} else {group ((crew _v) select 0)};
        private _class = if (_air) then {"B_Helipilot_F"} else {"B_crew_F"};
        private _driver = [_g, [_class,_home,[],2,"NONE"]] call NF_fnc_utilCreateMan;
        if (!isNull _driver) then {[_driver, "assignAsDriver", _v] call NF_fnc_netCall; [_driver, "moveInDriver", _v] call NF_fnc_netCall};
    };
    [_v] spawn {params ["_vehicle"]; sleep 2; if (!isNull _vehicle) then {[_vehicle, "allowDamage", true] call NF_fnc_netCall}};
    private _team = +crew _v;
    _rec set ["crew",_team];
    if (isNull (driver _v) || {isNull _g}) exitWith {[_uid,_rec,"Не удалось выделить экипаж. Очки возвращены.",false] call NF_fnc_hqFinish};
    if (_air) then {
        private _pads = [_pickup,_home] apply {createVehicle ["Land_HelipadEmpty_F",_x,[],0,"CAN_COLLIDE"]};
        _rec set ["pads",_pads];
    };
    [_g, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_g, "setCombatMode", "BLUE"] call NF_fnc_netCall;
    private _move = {
        params ["_pos","_limit","_leg"];
        private _pad = (_rec getOrDefault ["pads",[]]) param [_leg,objNull];
        [_v, "engineOn", true] call NF_fnc_netCall;
        if (_air) then {[_v, "land", "NONE"] call NF_fnc_netCall; [_v, "flyInHeight", 65] call NF_fnc_netCall};
        private _wp = _g addWaypoint [_pos,0];
        _wp setWaypointType "MOVE"; _wp setWaypointCompletionRadius 20; [_g, "setCurrentWaypoint", _wp] call NF_fnc_netCall;
        [(driver _v), "doMove", _pos] call NF_fnc_netCall;
        private _retry = time + 25;
        private _last = getPosATL _v;
        private _end = time + _limit;
        private _land = false;
        waitUntil {
            sleep 2;
            if (_land && {((_v getVariable ["NF_utilLanding", []]) param [2, -1]) != owner _v}) then {_land = false};
            if (_air && {!_land} && {_v distance2D _pos < 220} && {!isNull _pad}) then {
                private _landing = [_pad,"GetIn",180];
                private _result = _v getVariable ["NF_utilLanding", []];
                _land = count _result == 3 && {(_result select 0) isEqualTo _landing} && {_result select 1} && {(_result select 2) == owner _v};
                if (!_land) then {[_v, "landAt", _landing] call NF_fnc_netCall};
            };
            if (time >= _retry && {!_land} && {_v distance2D _pos > 45}) then {
                if (_v distance2D _last < 5 && {alive driver _v}) then {[(driver _v), "doMove", _pos] call NF_fnc_netCall};
                _last = getPosATL _v; _retry = time + 25;
            };
            isNull _v || {!alive _v} || {!alive driver _v} || {_rec getOrDefault ["cancel",false]} || {time >= _end} ||
            {_v distance2D _pos < ([42,90] select _air) && {!_air || {isTouchingGround _v || {(getPosATL _v select 2) < 2}}}}
        };
        private _arrived = alive _v && {alive driver _v} && {!(_rec getOrDefault ["cancel",false])} && {time < _end};
        if (!_arrived) then {["HQ", format ["Рейс %1: машина %2, водитель %3, расстояние до точки %4 м",_kind,alive _v,alive driver _v,round (_v distance2D _pos)]] call NF_fnc_log};
        _arrived
    };
    private _rendezvous = format ["Пункт сбора — квадрат %1, в %2 м от места вызова.",mapGridPosition _pickup,round (_pl distance2D _pickup)];
    _rec set ["status","Экипаж выдвинулся. " + _rendezvous];
    [_pl,_rec get "link",_rendezvous] call NF_fnc_hqSay;
    if !([_pickup,570,0] call _move) exitWith {[_uid,_rec,"Экипаж не достиг пункта сбора. Незавершённая заявка снята, очки возвращены.",false] call NF_fnc_hqFinish};
    if (_kind == "escort") exitWith {
        [_g, "setBehaviour", "AWARE"] call NF_fnc_netCall; [_g, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
        [_pl,_rec get "link","Патруль прибыл к вашей группе. Берём район сбора под охрану."] call NF_fnc_hqSay;
        _rec set ["status","Патруль находится у точки сбора."];
        private _until = time + 180;
        waitUntil {sleep 3; time >= _until || {!alive _v} || {_rec getOrDefault ["cancel",false]}};
        private _done = alive _v && {!(_rec getOrDefault ["cancel",false])};
        [_uid,_rec,["Дежурство прервано. Очки возвращены.","Патруль завершил дежурство у точки сбора."] select _done,_done] call NF_fnc_hqFinish
    };
    _rec set ["status","Идёт посадка. " + _rendezvous];
    [_pl,_rec get "link","Транспорт на месте. Занимайте пассажирские места. Экипаж доставит группу к пункту назначения."] call NF_fnc_hqSay;
    private _party = units group _pl select {alive _x && {_x distance2D _pl < 150}};
    {if (!isPlayer _x) then {[_x, "assignAsCargo", _v] call NF_fnc_netCall; [[_x], "orderGetIn", true] call NF_fnc_netCall}} forEach _party;

    private _until = time + 165;
    waitUntil {sleep 2; !alive _v || {!alive _pl} || {_rec getOrDefault ["cancel",false]} || {time >= _until} ||
        {vehicle _pl == _v && {_party findIf {alive _x && {vehicle _x != _v}} < 0}}};
    if (!alive _v || {!alive _pl} || {vehicle _pl != _v} || {_party findIf {alive _x && {vehicle _x != _v}} >= 0} || {_rec getOrDefault ["cancel",false]}) exitWith {[_uid,_rec,"Посадка отменена. Группа не отправлена, очки возвращены.",false] call NF_fnc_hqFinish};
    _rec set ["status","Группа на борту. Экипаж направляется к пункту назначения."];
    if !([_home,660,1] call _move) exitWith {[_uid,_rec,"Рейс прерван до прибытия. Очки возвращены.",false] call NF_fnc_hqFinish};
    {if (!isPlayer _x) then {[_x, "unassignVehicle", []] call NF_fnc_netCall; [[_x], "orderGetIn", false] call NF_fnc_netCall; [_x] remoteExecCall ["NF_fnc_hqDisembark",_x]}} forEach (_party select {vehicle _x == _v});
    [_uid,_rec,"Штаб: транспорт прибыл к пункту назначения. Можно выходить.",true] call NF_fnc_hqFinish;
};
NF_fnc_hqCommit = {
    params ["_pl","_link","_kind"];
    if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith {"Заявка отклонена."};
    private _uid = _pl call NF_fnc_rpPlayerKey;
    private _record = createHashMap;
    private _check = [];
    isNil {
        _check = [_pl,_kind] call NF_fnc_hqCheck;
        if (_check select 0) then {
            private _pool = _check select 3;
            private _cost = _check select 4;
            NF_hqRunSeq = NF_hqRunSeq + 1;
            _record = createHashMapFromArray [["id",NF_hqRunSeq],["player",_pl],["link",_link],["kind",_kind],["pool",_pool],["cost",_cost],["status","Выделяем экипаж."]];
            NF_hqRuns set [_uid,_record];
            ["WEST",_pool,-_cost,"заявка штаба"] call NF_fnc_poolAdd;
        };
    };
    if !(_check select 0) exitWith {_check select 1};
    [_uid,_record,_check select 2] spawn NF_fnc_hqDrive;
    format ["Заявка принята. %1",_check select 1]
};
NF_fnc_hqDecision = {
    params ["_p","_words",["_fallback",false]];
    if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith {"server only"};
    private _pl = _p get "player";
    private _kind = _p get "hq";
    private _link = _p get "link";
    private _answer = (trim _words) call NF_fnc_talkLower;
    private _yes = _fallback || {_answer find "[да]" == 0};
    private _say = if (_yes) then {[_pl,_link,_kind] call NF_fnc_hqCommit} else {
        if (_answer find "[нет]" == 0) then {"Отказ штаба. " + (trim (_words select [5]))} else {"Диспетчер не подтвердил выделение экипажа."}
    };
    if (_fallback) then {_say = "Дежурный диспетчер. " + _say} else {NF_talkAlive = time};
    [_pl,_link,_say] call NF_fnc_hqSay;
    "ok"
};
NF_fnc_hqRequest = {
    params ["_pl","_link","_words"];
    if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}} || {!alive _pl} || {side group _pl != SX_sideW}) exitWith {};
    private _kind = _words call NF_fnc_hqIntent;
    private _uid = _pl call NF_fnc_rpPlayerKey;
    private _rec = NF_hqRuns getOrDefault [_uid,createHashMap];
    if (_kind == "status") exitWith {
        private _status = _rec getOrDefault ["status","Открытой заявки нет."];
        private _heliJob = "";
        if (!isNil "SX_airJobs" && {(_rec getOrDefault ["kind",""]) in ["airInsert","heli"]}) then {
            private _jobs = values SX_airJobs;
            private _job = _jobs select {(_x getOrDefault ["by",""]) isEqualTo _pl};
            if (_job isNotEqualTo []) then {
                private _heli = (_job select 0) getOrDefault ["heli",objNull];
                if (!isNull _heli && {!isNil "SX_fnc_airStatus"}) then {_heliJob = [_heli,getPosATL _pl] call SX_fnc_airStatus};
            };
        };
        if (_heliJob != "") then {_status = _heliJob};
        [_pl,_link,_status] call NF_fnc_hqSay
    };
    if (_kind == "cancel") exitWith {
        if (count _rec > 0 && {(_rec get "status") find "Группа на борту" != 0}) then {_rec set ["cancel",true]};
        [_pl,_link,if (count _rec == 0) then {"Открытой заявки нет."} else {if (_rec getOrDefault ["cancel",false]) then {"Отмену принял диспетчер."} else {"Группа уже на борту. Завершаем обратный рейс."}}] call NF_fnc_hqSay
    };
    if (_kind == "auto") then {
        _kind = "car";
        {if (([_pl,_x] call NF_fnc_hqCheck) select 0) exitWith {_kind = _x}} forEach ["car","apc","heli","ifv"];
    };
    private _id = [_pl,"hqdesk"] call NF_fnc_rpTalkSlot;
    if (_id == "") exitWith {[_pl,_link,"Ваш предыдущий запрос ещё рассматривается."] call NF_fnc_hqSay};
    // Миномёт, артиллерия, РСЗО, авиаудар — тот же исполнитель, что у меню огня (sx\firemenu.sqf): цена, дальность,
    // отказ при своих у точки удара. Цель — ближайший противник, о котором знает группа заявителя.
    if (_kind in ["mortar","arty","mlrs","cas"]) exitWith {
        if (isNil "SX_fnc_fireServe") exitWith {[_pl,_link,"Нет связи с огневыми средствами."] call NF_fnc_hqSay};
        private _foes = (allUnits select {alive _x && {side group _x == SX_sideE} && {_x distance2D _pl < 5000} && {((group _pl) knowsAbout _x) > 1}}) apply {[_x distance2D _pl,_x]};
        _foes sort true;
        if (_foes isEqualTo []) exitWith {[_pl,_link,"Нет известной цели в 5 км. Укажите точку через меню «Южный крест»."] call NF_fnc_hqSay};
        private _r = [_pl,_kind,getPosATL ((_foes select 0) select 1),"pool"] call SX_fnc_fireServe;
        [_pl,_link,_r param [1,"Заявка не принята."]] call NF_fnc_hqSay;
    };
    if (_kind in ["airInsert","navalFire","navalLanding","fpv","jammer"]) exitWith {
        private _check = [_pl,_kind] call NF_fnc_hqCheck;
        if !(_check select 0) exitWith {[_pl,_link,_check select 1] call NF_fnc_hqSay};
        private _pos = getPosATL _pl;
        private _result = [];
        private _answer = "";
        switch (_kind) do {
            case "airInsert": {
                if (!isNil "SX_fnc_airRequest") then {
                    _result = ["WEST",group _pl,_pos,"insert",_pl] call SX_fnc_airRequest;
                } else {_answer = "Нет связи с воздушной службой."};
            };
            case "navalFire": {
                if (!isNil "SX_fnc_navalRequest") then {
                    _result = ["WEST",_pos,"auto",name _pl] call SX_fnc_navalRequest;
                } else {_answer = "Нет связи с флотом."};
            };
            case "navalLanding": {
                if (!isNil "SX_fnc_navalLanding") then {
                    _result = ["WEST",group _pl,_pos] call SX_fnc_navalLanding;
                } else {_answer = "Нет связи со службой морского десанта."};
            };
            case "fpv": {
                private _near = (allUnits select {alive _x && {side group _x == SX_sideE} && {_x distance2D _pl < 5000} && {((group _pl) knowsAbout _x) > 1}}) apply {[_x distance2D _pl,_x]};
                _near sort true;
                private _target = (_near param [0,[0,objNull]]) select 1;
                if (isNull _target) then {
                    _answer = "В радиусе 5 км нет известной цели для удара.";
                } else {
                    if (!isNil "SX_fnc_fpvStrike") then {
                        _result = ["WEST",_pos,_target] call SX_fnc_fpvStrike;
                    } else {_answer = "Нет связи со службой ударных беспилотников."};
                };
            };
            case "jammer": {
                if (!isNil "SX_fnc_jammerPlace") then {
                    _result = ["WEST",_pos] call SX_fnc_jammerPlace;
                } else {_answer = "Нет связи со службой радиоэлектронной борьбы."};
            };
        };
        if (_answer == "") then {
            private _failed = _result isEqualTo [];
            if (_result isEqualType []) then {
                if ((_result param [0,""]) isEqualType "" && {(_result param [0,""]) == "error"}) then {_failed = true};
                if ((_result param [0,""]) isEqualType "" && {(_result param [0,""]) == "ok"}) then {_failed = false};
                _answer = _result param [1,""];
            } else {
                if (_result isEqualType "") then {_failed = _result == ""; _answer = _result};
                if (_result isEqualType true) then {_failed = !_result};
                if (_result isEqualType objNull) then {_failed = isNull _result};
            };
            if (_failed) then {
                _answer = if (_answer == "") then {"Служба не смогла принять заявку. Очки не списаны."} else {_answer};
            } else {
                ["WEST",_check select 3,-(_check select 4),"заявка штаба"] call NF_fnc_poolAdd;
                if (_answer == "") then {_answer = "Заявка принята. Штаб уточнит положение подразделения."};
            };
        };
        [_pl,_link,_answer] call NF_fnc_hqSay;
    };
    private _check = [_pl,_kind] call NF_fnc_hqCheck;
    if !(_check select 0) exitWith {[_pl,_link,_check select 1] call NF_fnc_hqSay};
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    private _pending = createHashMapFromArray [["id",_id],["seq",_seq],["unit",objNull],["player",_pl],["npc","hqdesk"],["link",_link],["hq",_kind],["text",_words],["t",time],["done",false]];
    NF_talk_pending set [_id,_pending];
    if (time - (missionNamespace getVariable ["NF_talkAlive",-1e6]) >= 60) exitWith {[_id,_seq,"",[],true] call NF_fnc_talkReply};
    private _facts = [_check select 1,format ["Действующих рейсов %1 из 2. Фаза %2. Погода: туман %3 процентов. Территория пункта сбора %4.",count NF_hqRuns,NF_phase,round (100*fog),(getPosATL _pl) call NF_fnc_ownerAt],
        "Ты дежурный штаба в игре Arma 3. Рассмотри запрос по состоянию коалиции. Начни поле say точным [ДА] для выделения ресурса либо [НЕТ] и короткой причиной отказа. Результат подтверждает диспетчер."];
    private _json = [["id",_id],["seq",_seq],["t",round time],["game",NF_talk_game],["player",name _pl],["text",_words],["npc",createHashMapFromArray [["name","Дежурный штаба"],["role","soldier"],["job","диспетчер коалиции"],["side","WEST"],["town",""],["mood",0]]],["facts",_facts],["phase",NF_phase],["can",[]],["items",[]],["marks",0]] call NF_fnc_jsonPairs;
    [_id,_seq,_json] call NF_fnc_talkEmit;
    [_id,_seq] spawn {params ["_id","_seq"]; sleep 40; [_id,_seq,"",[],true] call NF_fnc_talkReply};
};
