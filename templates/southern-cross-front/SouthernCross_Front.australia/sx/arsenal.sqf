// «Южный крест» · слой SX — ящик-арсенал у базы игроков и у развёрнутых КШМ (таблица слияния, строка 22).
// Решение владельца: арсенал ПОЛНЫЙ — всё снаряжение всех загруженных модов, без ограничения по фракции.
// Грузится на КАЖДОЙ машине. Ящики ставит и убирает сервер.
//
// Почему AmmoboxInit зовётся только на сервере: функция BIS сама кладёт в ящик весь виртуальный груз (глобально), заносит
// ящик в bis_fnc_arsenal_boxes и рассылает всем машинам постоянный (JIP) вызов AmmoboxLocal, который вешает действие
// «Арсенал». Повторный вызов на каждом клиенте ничего не добавил бы (у AmmoboxLocal есть защита от повтора), только лишний трафик.
// Проверено по исходнику A3\functions_f_bootcamp\Inventory\fn_arsenal.sqf (режимы AmmoboxInit / AmmoboxServer / AmmoboxLocal).
//
// Публичные данные: SX_arsenalBoxes — живые ящики-арсеналы (sx\loadout.sqf проверяет «боец у ящика»).
// Параметр лобби SX_arsenal = 0 — ящиков нет.

if (isNil "SX_ars_cfg") then {
    SX_ars_cfg = createHashMapFromArray [
        ["hq",       true],     // ставить ящик и у развёрнутой КШМ
        ["hqDist",   7],        // м: от КШМ (за кормой)
        ["baseDist", 25],       // м: от места появления группы игроков
        ["step",     20],       // с: проверка ящиков (уничтожен, КШМ свернули)
        // класс ящика по стороне игроков: номер стороны BIS 0 восток, 1 запад, 2 независимые
        ["classes",  [["O_supplyCrate_F", "Box_East_Ammo_F"], ["B_supplyCrate_F", "Box_NATO_Ammo_F"], ["I_supplyCrate_F", "Box_IND_Ammo_F"]]]
    ];
};
if (isNil "SX_arsenalBoxes") then { SX_arsenalBoxes = [] };

SX_fnc_arsOn = { (["SX_arsenal", 1] call SX_fnc_param) > 0 };

if (isServer) then {
    if (isNil "SX_arsHq") then { SX_arsHq = createHashMap };     // netId КШМ → ящик
    if (isNil "SX_arsBase") then { SX_arsBase = objNull };

    // [позиция, подпись] → ящик-арсенал (objNull — не вышло)
    SX_fnc_arsMake = {
        params ["_pos", "_tag"];
        private _sid = [SX_sideW] call BIS_fnc_sideID;
        private _list = (SX_ars_cfg get "classes") param [(_sid max 0) min 2, ["B_supplyCrate_F"]];
        private _cls = "";
        { if (_cls == "" && {isClass (configFile >> "CfgVehicles" >> _x)}) then { _cls = _x } } forEach (_list + ["B_supplyCrate_F"]);
        if (_cls == "") exitWith { objNull };
        private _p = [_pos, 30, 3, 0.35] call SX_fnc_landPos;
        if (_p isEqualTo []) then { _p = _pos };
        private _e = _p findEmptyPosition [0, 25, _cls];
        if (_e isNotEqualTo []) then { _p = _e };
        private _box = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "NONE"];
        if (isNull _box) exitWith { objNull };
        clearWeaponCargoGlobal _box;
        clearMagazineCargoGlobal _box;
        clearItemCargoGlobal _box;
        clearBackpackCargoGlobal _box;
        _box allowDamage false;
        _box setVariable ["SX_keep", true, true];          // уборка (sx\cleanup.sqf) не трогает
        _box setVariable ["SX_arsenal", _tag, true];
        // ящик не таскают и не грузят в машины (переменные ACE; без ACE ни на что не влияют)
        _box setVariable ["ace_dragging_canDrag", false, true];
        _box setVariable ["ace_dragging_canCarry", false, true];
        _box setVariable ["ace_cargo_canLoad", false, true];
        // полный арсенал: всё снаряжение всех модов; действие «Арсенал» BIS раздаст всем клиентам и JIP сама
        ["AmmoboxInit", [_box, true]] call BIS_fnc_arsenal;
        ["ARSENAL", format ["ящик-арсенал %1 (%2) поставлен: %3", _tag, _cls, [_box] call SX_fnc_placeText]] call SX_fnc_log;
        _box
    };

    // убрать ящик-арсенал
    SX_fnc_arsDrop = {
        params ["_box"];
        if (isNull _box) exitWith {};
        ["AmmoboxExit", [_box]] call BIS_fnc_arsenal;
        deleteVehicle _box;
    };

    // где появляется группа игроков (там и ставим ящик базы)
    SX_fnc_arsBasePos = {
        private _p = NF_mcfg getOrDefault ["playerStart", []];
        if !(_p isEqualType [] && {count _p >= 2}) then { _p = "WEST" call SX_fnc_basePos };
        [_p select 0, _p select 1, 0]
    };

    SX_fnc_arsPublish = {
        private _l = [SX_arsBase] + (values SX_arsHq);
        _l = _l select { !isNull _x && {alive _x} };
        if (_l isNotEqualTo SX_arsenalBoxes) then {
            SX_arsenalBoxes = _l;
            publicVariable "SX_arsenalBoxes";
        };
    };

    // один проход: ящик базы на месте, ящики у развёрнутых КШМ поставлены, у свёрнутых — убраны
    SX_fnc_arsTick = {
        if (isNull SX_arsBase || {!alive SX_arsBase}) then {
            if (!isNull SX_arsBase) then { [SX_arsBase] call SX_fnc_arsDrop };
            private _c = call SX_fnc_arsBasePos;
            SX_arsBase = [_c getPos [SX_ars_cfg get "baseDist", random 360], "база"] call SX_fnc_arsMake;
            if (!isNull SX_arsBase) then {
                if !("sx_arsenal_base" in allMapMarkers) then {
                    createMarker ["sx_arsenal_base", getPosATL SX_arsBase];
                    "sx_arsenal_base" setMarkerType "mil_box";
                    "sx_arsenal_base" setMarkerColor "ColorYellow";
                    "sx_arsenal_base" setMarkerText "Арсенал";
                } else {
                    "sx_arsenal_base" setMarkerPos getPosATL SX_arsBase;
                };
            };
        };
        if (SX_ars_cfg get "hq") then {
            private _hqs = (missionNamespace getVariable ["NF_hqs", []]) select { !isNull _x && {_x call NF_fnc_hqDeployed} };
            private _want = _hqs apply { netId _x };
            // свёрнутые и потерянные КШМ
            {
                if !(_x in _want) then { [_y] call SX_fnc_arsDrop; SX_arsHq deleteAt _x };
            } forEach (+SX_arsHq);
            // новые развёрнутые КШМ
            {
                private _k = netId _x;
                private _b = SX_arsHq getOrDefault [_k, objNull];
                if (isNull _b || {!alive _b}) then {
                    if (!isNull _b) then { [_b] call SX_fnc_arsDrop };
                    private _p = _x getPos [SX_ars_cfg get "hqDist", (getDir _x) + 180];
                    SX_arsHq set [_k, [_p, format ["КШМ %1", [_x] call SX_fnc_placeText]] call SX_fnc_arsMake];
                };
            } forEach _hqs;
        };
        call SX_fnc_arsPublish;
    };

    if (isNil "SX_arsLoop") then {
        SX_arsLoop = [] spawn {
            waitUntil { sleep 1; time > 5 };
            if !(call SX_fnc_arsOn) exitWith { ["ARSENAL", "ящики-арсеналы выключены параметром SX_arsenal"] call SX_fnc_log };
            while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
                call SX_fnc_arsTick;
                sleep (SX_ars_cfg get "step");
            };
        };
    };
};
