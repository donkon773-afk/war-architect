/* Purchase the exact server-allowlisted vehicle, infantry class or declared squad. */
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_item", "", [""]]];
if (!isServer || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west}) exitWith {};
if (isMultiplayer && {remoteExecutedOwner != owner _unit}) exitWith {};

private _reply = { params ["_text"]; [_text] remoteExecCall ["A38_fnc_playerMessage", _unit]; };
private _uid = getPlayerUID _unit;
if (isMultiplayer && {_uid == ""}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _catalog = missionNamespace getVariable ["A38_SHOP_CATALOG", []];
private _index = _catalog findIf { (_x select 0) == _item };
if (_index < 0) exitWith { ["Образец не входит в каталог штаба."] call _reply; };
(_catalog select _index) params ["_id", "_name", "_price", "_kind", "_men", "", "_class", ["_shopOrigin", ""], ["_classes", []]];

// A request and its debit run together, even if the caller used scheduled remoteExec.
isNil {
    private _funds = [_uid] call A38_fnc_walletGet;
    if (_funds < _price) exitWith {
        [format ["«%1» стоит %2 ОС. У вас %3 ОС.", _name, _price, round _funds]] call _reply;
    };

    private _result = "";
    if (_kind == "INF") then {
        private _origin = if (_shopOrigin == "") then {_unit getVariable ["A38_sofOrigin", A38_ORIGIN]} else {_shopOrigin};
        private _inf = +_classes;
        private _exact = true;
        if (_class != "") then {_inf = [_class];};
        if (_inf isEqualTo [] && {_shopOrigin == ""}) then {
            // Compatibility with the old INF4/INF8 radio requests only.
            private _pool = A38_POOLS findIf { (_x select 0) == _origin && {(_x select 1) == SIDE_W} };
            if (_pool >= 0) then {_inf = (A38_POOLS select _pool) select 3;};
            _exact = false;
        };
        if (_inf isEqualTo []) exitWith { ["Для выбранной фракции нет доступных пехотных образцов."] call _reply; };
        private _maxMen = missionNamespace getVariable ["A38_BUY_MAX_MEN", 16];
        private _menNow = { alive _x && {(_x getVariable ["A38_buyer", ""]) == _uid} } count allUnits;
        if (_menNow + _men > _maxMen) exitWith { [format ["Лимит купленных бойцов: %1 из %2.", _menNow, _maxMen]] call _reply; };
        if !([_unit, _inf, _men, _uid, _exact] call A38_fnc_spawnPlayerSquad) exitWith {
            ["Не удалось собрать отделение. Очки снабжения сохранены."] call _reply;
        };
        _result = format ["«%1» поступило под ваше командование.", _name];
    } else {
        private _maxVeh = missionNamespace getVariable ["A38_BUY_MAX_VEH", 4];
        private _vehNow = { alive _x && {(_x getVariable ["A38_buyer", ""]) == _uid} } count A38_PURCHASED;
        _vehNow = _vehNow + ({(_x select 5) == _uid} count A38_PURCHASES_PENDING);
        if (_vehNow >= _maxVeh || {({alive _x} count A38_PURCHASED) + count A38_PURCHASES_PENDING >= 48}) exitWith {
            [format ["Лимит техники: ваш или общий для НАТО. Ваши машины: %1 из %2.", _vehNow, _maxVeh]] call _reply;
        };
        private _cfg = configFile >> "CfgVehicles" >> _class;
        private _uav = getNumber (_cfg >> "isUav") == 1;
        private _airfield = _class isKindOf "Air" && {!(_uav && {_class isKindOf "Helicopter"})};
        private _base = getMarkerPos "A38_base";
        private _friendly = (A38_SECTORS findIf { (_x select S_OWNER) == SIDE_W && {_unit distance2D (_x select S_POS) < (_x select S_RADIUS)} }) >= 0;
        private _built = (missionNamespace getVariable ["A38_BUILDINGS", []]) findIf {
            (_x select 1) == "BASE" && {alive (_x select 2)} && {_unit distance2D (_x select 2) < 140}
        };
        private _deliverHere = _friendly || {_built >= 0} || {_unit distance2D _base < 500};
        private _spot = [_base, getPosATL _unit] select _deliverHere;
        private _where = ["в штаб в Перте", "к вашему местоположению"] select _deliverHere;
        private _direction = getDir _unit;
        private _pos = [];
        if (_airfield) then {
            private _airfields = [];
            {
                if ((_x select S_OWNER) == SIDE_W) then {
                    private _sector = _x select S_NAME;
                    {
                        if ((_x select 0) == "airport") then {
                            private _pos = _x select 2;
                            _airfields pushBack [_unit distance2D _pos, _pos, _sector];
                        };
                    } forEach (_x select S_OBJECTS);
                };
            } forEach A38_SECTORS;
            _airfields sort true;
            private _fixedWing = _class isKindOf "Plane";
            private _runways = [];
            if (_fixedWing) then {
                private _world = configFile >> "CfgWorlds" >> worldName;
                _runways = ([_world] + ("true" configClasses (_world >> "SecondaryAirports"))) apply {
                    [getArray (_x >> "ilsPosition"), getArray (_x >> "ilsDirection")]
                };
                _runways = _runways select { count (_x select 0) == 2 && {count (_x select 1) == 3} };
            };
            {
                _x params ["", "_airPos", "_sector"];
                private _landing = [];
                if (_fixedWing) then {
                    private _near = _runways apply { [(_x select 0) distance2D _airPos, _x] };
                    _near sort true;
                    if (count _near > 0 && {((_near select 0) select 0) < 1800}) then {
                        ((_near select 0) select 1) params ["_ils", "_axis"];
                        // ilsDirection stores [x,z,y] and points opposite to the takeoff heading.
                        private _heading = (((_axis select 0) atan2 (_axis select 2)) + 180) mod 360;
                        private _runwayStart = _ils getPos [55, _heading];
                        _landing = _runwayStart findEmptyPosition [0, 18, _class];
                        if !(_landing isEqualTo []) then { _direction = _heading; };
                    };
                } else {
                    _landing = _airPos findEmptyPosition [10, 230, _class];
                };
                if !(_landing isEqualTo [] || {surfaceIsWater _landing}) exitWith {
                    _pos = _landing;
                    _where = format ["на аэродром в районе «%1»", _sector];
                };
            } forEach _airfields;
        } else {
            _pos = _spot findEmptyPosition [6, 110, _class];
        };
        if (_pos isEqualTo [] || {surfaceIsWater _pos}) exitWith {
            [["На площадке нет свободного места.", "Нет свободной площадки на действующих аэродромах НАТО."] select _airfield] call _reply;
        };
        private _veh = createVehicle [_class, _pos, [], 0, "NONE"];
        if (isNull _veh) exitWith { ["Доставка сорвалась. Очки снабжения сохранены."] call _reply; };
        _veh setVariable ["BIS_enableRandomization", false];
        _veh setDir _direction;
        if (_uav) then { createVehicleCrew _veh; };
        if (_uav && {(crew _veh findIf { alive _x }) < 0}) exitWith {
            deleteVehicle _veh;
            ["Не удалось активировать расчёт БПЛА. Очки снабжения сохранены."] call _reply;
        };
        _veh setVariable ["A38_buyer", _uid, true];
        _veh setVariable ["A38_assetPark", [getPosATL _veh, getDir _veh]];
        A38_PURCHASED pushBack _veh;
        if (_uav) then { ["UAV_TERMINAL", _unit] remoteExecCall ["A38_fnc_sofLogisticsEffect", _unit]; };
        _result = format ["«%1» доставлен %2. %3", _name, _where, ["Техника без экипажа.", "Выдан терминал БПЛА."] select _uav];
    };

    if (_result != "") then {
        private _left = [_uid, -_price] call A38_fnc_walletAdd;
        [format ["%1 Списано %2 ОС. Остаток: %3 ОС.", _result, _price, round _left]] call _reply;
        ["PLAYER", ["%1 bought %2 for %3, balance %4", _uid, _id, _price, round _left]] call A38_fnc_log;
    };
};
