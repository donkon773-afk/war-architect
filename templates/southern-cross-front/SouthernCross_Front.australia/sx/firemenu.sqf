// «Южный крест» · слой SX — меню огневой поддержки (таблица переноса, строка 12).
// Грузится на КАЖДОЙ машине: заявка, оплата и удар — на сервере, строки меню и щелчок по карте — у клиента.
//
// Заявка текстом в штаб (nf\hq.sqf, NF_fnc_hqRequest) остаётся. Меню — быстрый доступ: «миномёт», «артиллерия», «РСЗО», «FPV»,
// «авиаудар» → щелчок по карте → сервер. Цена и проверки — как у текстовой заявки (NF_fnc_hqCheck): игрок жив и на стороне
// игроков, есть связь со штабом, хватает пула за вычетом обещанного генералам. Оплата — пулом стороны или личными очками
// (sx\score.sqf, способ — SX_payMode).
//   FPV — тот же исполнитель, что у текстовой заявки (SX_fnc_fpvStrike из sx\newmods.sqf, вылет от игрока), цель — противник у точки.
//   Миномёт, артиллерия, РСЗО, авиаудар — в nf\hq.sqf таких видов заявки НЕТ, поэтому исполнитель здесь: SX_fnc_fireServe.
//   Его же может звать штаб для текстовой заявки (фрагмент для hq.sqf — в отчёте модуля), тогда у текста и меню путь один.
//
// Что даёт другим модулям (только сервер):
//   [игрок, вид, [x,y], "pool"|"own"] call SX_fnc_fireServe → ["ok"|"error", текст для игрока]
//       вид: "mortar" | "arty" | "mlrs" | "fpv" | "cas". Проверяет, списывает, запускает удар; при сбое удара очки возвращаются.
//   [игрок, вид, [x,y], способ] remoteExecCall ["SX_fnc_fireRequest", 2] — то же с клиента, ответ приходит игроку.
// Нужны sx\score.sqf (оплата) и, для FPV, sx\newmods.sqf. Лагеря sx\camps.sqf — точки выхода огня, если загружены.

if (!isNil "SX_fireLoaded") exitWith {};
SX_fireLoaded = true;

SX_fire_cfg = createHashMapFromArray [
    ["gap",       90],      // с между заявками одного игрока
    ["fpvSearch", 300],     // м: FPV ищет цель вокруг точки
    ["casTime",   240],     // с: предел захода самолёта
    // самолёт для авиаудара по номеру стороны игроков (0 восток, 1 запад, 2 независимые)
    ["casPlanes", [["O_Plane_CAS_02_F", "B_Plane_CAS_01_F"], ["B_Plane_CAS_01_F", "O_Plane_CAS_02_F"], ["I_Plane_Fighter_03_CAS_F", "B_Plane_CAS_01_F"]]]
];

// вид → [название, пул, цена в пуле, цена личными, дальность от точки выхода (м), выстрелов, разброс (м), снаряд, опасная близость своих (м)]
// цены в пуле — порядок цен NF_fnc_hqCheck (FPV — ровно как там); цены личными и дальности — из ЮК (acw\war\config.sqf)
SX_fireKinds = createHashMapFromArray [
    ["mortar", ["миномёт",    "arty", 40,  70,  4500,  6,  45,  "Sh_82mm_AMOS",  120]],
    ["arty",   ["артиллерия", "arty", 90,  150, 18000, 8,  70,  "Sh_155mm_AMOS", 200]],
    ["mlrs",   ["РСЗО",       "mlrs", 150, 280, 32000, 12, 150, "Sh_155mm_AMOS", 350]],
    ["fpv",    ["удар FPV",   "mlrs", 55,  60,  0,     0,  0,   "",              0]],
    ["cas",    ["авиаудар",   "air",  180, 240, 0,     0,  0,   "",              250]]
];
SX_fireOrder = ["mortar", "arty", "mlrs", "fpv", "cas"];

// ================= сервер =================
if (isServer) then {
    SX_fireNext = createHashMap;     // ключ игрока → time следующей заявки

    // [x,y] → [точка выхода огня, её название] — ближайшая своя: база, развёрнутая КШМ, лагерь
    SX_fnc_fireOrigin = {
        params ["_pos"];
        private _best = "WEST" call NF_fnc_basePos;
        private _name = "главная база";
        private _bd = _best distance2D _pos;
        {
            if (!isNull _x && {_x call NF_fnc_hqDeployed} && {(_x distance2D _pos) < _bd}) then { _bd = _x distance2D _pos; _best = getPosATL _x; _name = "КШМ" };
        } forEach (missionNamespace getVariable ["NF_hqs", []]);
        {
            private _cp = _x select 2;
            if ((_cp distance2D _pos) < _bd) then { _bd = _cp distance2D _pos; _best = [_cp select 0, _cp select 1, 0]; _name = _x select 1 };
        } forEach (missionNamespace getVariable ["SX_campsPub", []]);
        [_best, _name]
    };

    // залп: снаряды падают сверху (без настоящей батареи: она не помещается у каждого лагеря и не достаёт с базы)
    SX_fnc_fireBarrage = {
        params ["_pos", "_kind", "_from", "_pl"];
        (SX_fireKinds get _kind) params ["_label", "", "", "", "", "_rounds", "_spread", "_ammo"];
        private _fly = ((_from distance2D _pos) / 300) max 8 min 45;
        sleep _fly;
        for "_i" from 1 to _rounds do {
            private _p = _pos getPos [random _spread, random 360];
            private _s = createVehicle [_ammo, [_p select 0, _p select 1, 250], [], 0, "CAN_COLLIDE"];
            if (!isNull _s) then { _s setVelocity [0, 0, -150] };
            if (_i == 1) then {
                ["strike", _pos, format ["%1 стороны коалиции наносит удар по району %2", _label, [_pos] call SX_fnc_placeText],
                    [["side", "WEST"], ["scale", 1], ["data", ["sxfire", _kind]]]] call SX_fnc_event;
            };
            sleep (0.5 + random 1.5);
        };
        ["FIRE", format ["%1: выпущено %2 по %3", _label, _rounds, mapGridPosition _pos]] call SX_fnc_log;
    };

    // авиаудар: штатный модуль CAS (как в ЮК), экипаж — в группу стороны игроков; не долетел или не стрелял — очки назад
    SX_fnc_fireCas = {
        params ["_pos", "_from", "_chk", "_pl"];
        private _fn = missionNamespace getVariable ["BIS_fnc_moduleCAS", missionNamespace getVariable ["A3_Modules_F_Curator_fnc_moduleCAS", {}]];
        private _row = (SX_fire_cfg get "casPlanes") param [(missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["sideW", 1], []];
        private _cls = [_row + ["B_Plane_CAS_01_F", "O_Plane_CAS_02_F"]] call NF_fnc_firstClass;
        private _fail = {
            params ["_why"];
            [_chk] call SX_fnc_scoreRefund;
            if (!isNull _pl) then { [false, "Авиаудар отменён: " + _why + ". Очки возвращены."] remoteExec ["NF_fnc_shopReply", _pl] };
            ["FIRE", "авиаудар отменён: " + _why] call SX_fnc_log;
        };
        if (_cls == "") exitWith { ["нет самолёта в загруженных модах"] call _fail };
        private _lg = createGroup [sideLogic, true];
        private _logic = _lg createUnit ["Logic", [_pos select 0, _pos select 1, 0], [], 0, "NONE"];
        if (isNull _logic) exitWith { ["не создан модуль удара"] call _fail };
        _logic setVariable ["vehicle", _cls];
        _logic setVariable ["type", 2];                  // пушка и ракеты
        _logic setDir (_from getDir _pos);
        private _h = [_logic, [], true] spawn _fn;
        private _until = time + 20;
        waitUntil { sleep 0.5; !isNull (_logic getVariable ["plane", objNull]) || {scriptDone _h} || {time > _until} };
        private _plane = _logic getVariable ["plane", objNull];
        if (isNull _plane) exitWith {
            if (!scriptDone _h) then { terminate _h };
            if (!isNull _logic) then { deleteVehicle _logic };
            ["вылет не сформирован"] call _fail;
        };
        if ((crew _plane) isNotEqualTo [] && {side group ((crew _plane) select 0) != SX_sideW}) then {
            private _cg = createGroup [SX_sideW, true];
            (crew _plane) joinSilent _cg;
        };
        private _shots = [0];
        _plane setVariable ["SX_fireShots", _shots];
        _plane addEventHandler ["Fired", { private _s = (_this select 0) getVariable ["SX_fireShots", [0]]; _s set [0, (_s select 0) + 1] }];
        private _end = time + (SX_fire_cfg get "casTime");
        waitUntil { sleep 2; scriptDone _h || {time > _end} };
        if (!scriptDone _h) then {
            terminate _h;
            if (!isNull _plane) then { { _plane deleteVehicleCrew _x } forEach (crew _plane); deleteVehicle _plane };
        };
        if (!isNull _logic) then { deleteVehicle _logic };
        if ((_shots select 0) == 0) exitWith { ["самолёт не применил оружие"] call _fail };
        ["strike", _pos, format ["Авиация коалиции нанесла удар по району %1", [_pos] call SX_fnc_placeText],
            [["side", "WEST"], ["scale", 2], ["data", ["sxfire", "cas"]]]] call SX_fnc_event;
        ["FIRE", format ["авиаудар %1 по %2: выстрелов %3", _cls, mapGridPosition _pos, _shots select 0]] call SX_fnc_log;
    };

    // [игрок, вид, [x,y], способ] → ["ok"|"error", текст]. Общий исполнитель для меню и (по желанию) текстовой заявки штаба.
    SX_fnc_fireServe = {
        params [["_pl", objNull, [objNull]], ["_kind", "", [""]], ["_at", [], [[]]], ["_how", "pool", [""]]];
        if (isNull _pl || {!alive _pl} || {side group _pl != SX_sideW}) exitWith { ["error", "Нет связи со штабом. Проверьте, что вы живы и находитесь в группе коалиции."] };
        if ((missionNamespace getVariable ["NF_winner", ""]) != "") exitWith { ["error", "Война окончена."] };
        if !(_kind in SX_fireKinds) exitWith { ["error", "Штаб не располагает такой службой."] };
        if (count _at < 2 || {!((_at select 0) isEqualType 0)} || {!((_at select 1) isEqualType 0)}) exitWith { ["error", "Не указана точка."] };
        private _pos = [_at select 0, _at select 1, 0];
        (SX_fireKinds get _kind) params ["_label", "_pool", "_pc", "_oc", "_range", "", "", "", "_danger"];
        if (!isNil "NF_fnc_commOk" && {!(_pl call NF_fnc_commOk)}) exitWith { ["error", "Нет связи со штабом: нужна рация в зоне покрытия."] };
        private _k = _pl call NF_fnc_rpPlayerKey;
        private _wait = (SX_fireNext getOrDefault [_k, 0]) - time;
        if (_wait > 0) exitWith { ["error", format ["Огневые средства заняты. Повторите через %1 с.", ceil _wait]] };
        // опасная близость: свои у цели
        if (_danger > 0 && {(allUnits findIf { alive _x && {side group _x == SX_sideW} && {(_x distance2D _pos) < _danger} }) >= 0}) exitWith {
            ["error", format ["Отказ: свои ближе %1 м от точки удара.", _danger]]
        };
        ([_pos] call SX_fnc_fireOrigin) params ["_from", "_fromName"];
        if (_range > 0 && {(_from distance2D _pos) > _range}) exitWith {
            ["error", format ["%1 не достаёт: до цели %2 км от ближайшей своей точки (%3), предел %4 км.", _label, round ((_from distance2D _pos) / 1000), _fromName, round (_range / 1000)]]
        };
        // FPV: тот же исполнитель, что у текстовой заявки (SX_fnc_fpvStrike), цель — противник у точки; служба отказала — очки возвращаются, как в hq.sqf
        if (_kind == "fpv") exitWith {
            if (isNil "SX_fnc_fpvStrike") exitWith { ["error", "Нет связи со службой ударных беспилотников."] };
            private _near = (_pos nearEntities [["CAManBase", "LandVehicle", "StaticWeapon"], SX_fire_cfg get "fpvSearch"]) select { alive _x && {side _x == SX_sideE} };
            if (_near isEqualTo []) exitWith { ["error", format ["В %1 м от точки нет известной цели для удара.", SX_fire_cfg get "fpvSearch"]] };
            _near = _near apply { [_x distance2D _pos, _x] };
            _near sort true;
            private _target = (_near select 0) select 1;
            private _pay = [_pl, _how, _pool, _pc, _oc, "заявка: " + _label] call SX_fnc_scorePay;
            if !(_pay select 0) exitWith { ["error", format ["Для заявки «%1» не хватает очков: %2.", _label, _pay select 1]] };
            private _ok = ["WEST", getPosATL _pl, _target] call SX_fnc_fpvStrike;
            if !(_ok isEqualTo true) exitWith { [_pay select 2] call SX_fnc_scoreRefund; ["error", "Служба не смогла принять заявку: все FPV в воздухе. Очки не списаны."] };
            SX_fireNext set [_k, time + (SX_fire_cfg get "gap")];
            ["FIRE", format ["%1: FPV по %2 (%3)", name _pl, typeOf _target, mapGridPosition _pos]] call SX_fnc_log;
            ["ok", format ["Заявка принята: FPV вылетел к цели у квадрата %1, %2.", mapGridPosition _pos, _pay select 1]]
        };
        private _pay = [_pl, _how, _pool, _pc, _oc, "заявка: " + _label] call SX_fnc_scorePay;
        if !(_pay select 0) exitWith { ["error", format ["Для заявки «%1» не хватает очков: %2.", _label, _pay select 1]] };
        SX_fireNext set [_k, time + (SX_fire_cfg get "gap")];
        ["FIRE", format ["%1: %2 по %3 от «%4», %5", name _pl, _label, mapGridPosition _pos, _fromName, _pay select 1]] call SX_fnc_log;
        if (_kind == "cas") exitWith {
            [_pos, _from, _pay select 2, _pl] spawn SX_fnc_fireCas;
            ["ok", format ["Заявка принята: самолёт заходит на квадрат %1, %2. Укройтесь.", mapGridPosition _pos, _pay select 1]]
        };
        [_pos, _kind, _from, _pl] spawn SX_fnc_fireBarrage;
        ["ok", format ["Заявка принята: %1 (%2) по квадрату %3, подлёт около %4 с, %5.", _label, _fromName, mapGridPosition _pos, round (((_from distance2D _pos) / 300) max 8 min 45), _pay select 1]]
    };

    // с клиента: [игрок, вид, [x,y], способ]
    SX_fnc_fireRequest = {
        params [["_pl", objNull, [objNull]], ["_kind", "", [""]], ["_at", [], [[]]], ["_how", "own", [""]]];
        if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _r = [_pl, _kind, _at, _how] call SX_fnc_fireServe;
        [(_r select 0) == "ok", "Штаб: " + (_r select 1)] remoteExec ["NF_fnc_shopReply", _pl];
    };
};

// ================= клиент: строки меню =================
if (hasInterface) then {
    SX_menuRows pushBack {
        private _own = (missionNamespace getVariable ["SX_payMode", "own"]) == "own";
        SX_fireOrder apply {
            (SX_fireKinds get _x) params ["_label", "_pool", "_pc", "_oc", "_range"];
            [format ["Огневая поддержка: %1 — %2", _label, if (_own) then { format ["%1 личн.", _oc] } else { format ["%1 «%2»", _pc, _pool call NF_fnc_menuName] }],
                "sx_fire", _x,
                format ["Нажмите «Выполнить» и щёлкните по карте — точка удара. Заявка уходит в штаб тем же путём, что и текстовая.<br/><br/>Цена: %1 личных очков или %2 из пула «%3».%4<br/>Нужна связь со штабом. Свои у точки удара — отказ.",
                    _oc, _pc, _pool call NF_fnc_menuName,
                    if (_range > 0) then { format ["<br/>Дальность: до %1 км от базы, развёрнутой КШМ или лагеря.", round (_range / 1000)] } else { "" }]]
        }
    };
    SX_menuDo set ["sx_fire", {
        params ["_kind", "_data", "_pick"];
        ["sx_firePt", _data] call _pick;
    }];
    SX_menuPickDo set ["sx_firePt", {
        params ["_kind", "_data", "_pos"];
        [player, _data, _pos, missionNamespace getVariable ["SX_payMode", "own"]] remoteExecCall ["SX_fnc_fireRequest", 2];
        systemChat format ["Заявка на огонь (%1) отправлена в штаб: квадрат %2.", (SX_fireKinds get _data) select 0, mapGridPosition _pos];
    }];
};
