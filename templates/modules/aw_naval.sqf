// War Architect · классы кораблей без жёстких списков. Обобщение «Фронта» (sx\naval.sqf) и «Южного креста»
// (acw\war\fn_navalInit.sqf). Порядок: проверенный в игре список миссии (AW_cfg "shipClasses"/"boatClasses",
// HashMap сторона → классы) — только загруженные классы; если ни одного нет — вооружённые корабли этой стороны из конфига.
//   [west, "ship"] call AW_fnc_navalClasses → ["CUP_B_Frigate_ANZAC", ...]
// "ship" — mapSize >= 40, "boat" — меньше. Из конфига берутся до трёх разных корпусов, лучшие по вооружению
// (ПВО > ПКР > пушки), не меньше двух стволов/пусковых. Кэш на всю миссию.

AW_fnc_navalScan = {
    if (!isNil "AW_navalRows") exitWith { AW_navalRows };
    private _weaponsOf = {
        params ["_c"];
        private _w = getArray (_c >> "weapons");
        { _w append ([_x] call _weaponsOf) } forEach ("true" configClasses (_c >> "Turrets"));
        _w
    };
    private _rows = [];
    {
        private _c = _x;
        private _ws = [_c] call _weaponsOf;
        _ws = _ws arrayIntersect _ws;
        private _aa = 0; private _ssm = 0; private _guns = 0;
        {
            private _mags = getArray (configFile >> "CfgWeapons" >> _x >> "magazines");
            if (_mags isNotEqualTo []) then {
                private _ammo = configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> (_mags select 0) >> "ammo");
                if (getText (_ammo >> "simulation") == "shotMissile") then {
                    if (getNumber (_ammo >> "airLock") > 0) then { _aa = _aa + 1 } else { _ssm = _ssm + 1 };
                } else { _guns = _guns + 1 };
            };
        } forEach _ws;
        if (_aa + _ssm + _guns >= 2) then {
            private _size = getNumber (_c >> "mapSize");
            _rows pushBack [_aa * 100 + _ssm * 40 + _guns * 5 + (_size min 150), configName _c, getNumber (_c >> "side"),
                getText (_c >> "model"), ["boat", "ship"] select (_size >= 40)];
        };
    } forEach ("getNumber (_x >> 'scope') == 2 && {getNumber (_x >> 'isUav') == 0} && {getNumber (_x >> 'side') in [0, 1, 2]} && {(configName _x) isKindOf 'Ship'}" configClasses (configFile >> "CfgVehicles"));
    _rows sort false;
    AW_navalRows = _rows;
    _rows
};

AW_fnc_navalClasses = {
    params [["_side", west, [west]], ["_kind", "ship", [""]]];
    private _key = format ["%1|%2", _side, _kind];
    if (isNil "AW_navalCache") then { AW_navalCache = createHashMap };
    if (_key in AW_navalCache) exitWith { AW_navalCache get _key };
    private _list = ((AW_cfg get ([ "boatClasses", "shipClasses"] select (_kind == "ship"))) getOrDefault [str _side, []])
        select { _x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} };
    if (_list isEqualTo []) then {
        private _num = switch (_side) do { case east: { 0 }; case west: { 1 }; case resistance: { 2 }; default { -1 } };
        private _models = [];
        {
            _x params ["", "_cls", "_s", "_model", "_k"];
            if (_s == _num && {_k == _kind} && {count _list < 3} && {!(_model in _models)}) then { _list pushBack _cls; _models pushBack _model };
        } forEach (call AW_fnc_navalScan);
        ["NAVAL", format ["%1/%2: список миссии пуст в загруженных модах, из конфига: %3", _side, _kind, _list]] call AW_fnc_log;
    };
    AW_navalCache set [_key, _list];
    _list
};
