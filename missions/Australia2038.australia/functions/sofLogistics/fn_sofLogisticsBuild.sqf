/* Server owns siting, costs, persistence and static-defence crews. */
params [["_unit", objNull, [objNull]], ["_kind", "", [""]], ["_saved", [], [[]]]];
if (!isServer || {isNil "A38_BUILDINGS"}) exitWith {};
private _restore = !(_saved isEqualTo []);
if (_restore && {isRemoteExecuted}) exitWith {};
if (!_restore && {!alive _unit || {!isPlayer _unit} || {side group _unit != west}
    || {isMultiplayer && {remoteExecutedOwner != owner _unit}}}) exitWith {};

private _reply = { params ["_text"]; if (!_restore) then { [_text] remoteExecCall ["A38_fnc_playerMessage", _unit]; }; };
private _uid = if (_restore) then { "" } else { getPlayerUID _unit };
if (!_restore && {isMultiplayer} && {_uid == ""}) exitWith {};
if (!_restore && {_uid == ""}) then { _uid = "_SP_PLAYER_"; };
private _id = "";
private _position = [];
private _direction = 0;
private _damage = 0;
if (_restore) then {
    _saved params [["_oldId", "", [""]], ["_oldKind", "", [""]], ["_oldPos", [], [[]]],
        ["_oldDir", 0, [0]], ["_oldUID", "", [""]], ["_oldDamage", 0, [0]]];
    _id = _oldId;
    _kind = _oldKind;
    _position = _oldPos;
    _direction = _oldDir;
    _uid = _oldUID;
    _damage = _oldDamage;
};
private _specs = call A38_fnc_sofBuildCatalog;
private _spec = _specs findIf { (_x select 0) == _kind };
if (_spec < 0) exitWith {};
(_specs select _spec) params ["", "_label", "_price", "_class", "", "_markerType", "_limit"];
if (!isClass (configFile >> "CfgVehicles" >> _class)) exitWith { ["Модель сооружения отсутствует в этом наборе модов."] call _reply; };

isNil {
    if (!_restore) then {
        if (vehicle _unit != _unit || {((getPosATL _unit) select 2) > 2} || {lifeState _unit == "INCAPACITATED"}) exitWith {
            ["Строить можно пешком на открытом грунте."] call _reply;
        };
        private _funds = [_uid] call A38_fnc_walletGet;
        if (_funds < _price) exitWith { [format ["%1 стоит %2 ОС. У вас %3 ОС.", _label, _price, round _funds]] call _reply; };
        private _owned = A38_BUILDINGS select { alive (_x select 2) && {(_x select 3) == _uid} };
        if (count A38_BUILDINGS >= 48 || {count _owned >= 14}
            || {{(_x select 1) == _kind} count _owned >= _limit}) exitWith {
            ["Достигнут лимит сооружений этого типа или всей сети."] call _reply;
        };
        _direction = getDir _unit;
        private _distance = [12, 20] select (_kind == "BASE");
        private _clearance = [5, 12] select (_kind == "BASE");
        private _anchor = _unit getPos [_distance, _direction];
        _position = _anchor findEmptyPosition [2, 20, _class];
        if (_position isEqualTo [] || {surfaceIsWater _position} || {(surfaceNormal _position select 2) < 0.94}
            || {_unit distance2D _position > 45} || {_unit distance2D _position < _clearance}) exitWith {
            _position = [];
            ["Ровной площадки впереди нет. Повернитесь к свободному участку."] call _reply;
        };
        if ((allUnits findIf {
            alive _x && {west getFriend (side group _x) < 0.6} && {_x distance2D _position < 180}
        }) >= 0) exitWith {
            _position = [];
            ["Строительство заблокировано из-за угрозы на площадке."] call _reply;
        };
        private _hq = getMarkerPos "A38_base";
        if (_kind in ["BASE", "CAMP"]) then {
            if (_position distance2D _hq < 220 || {(A38_BUILDINGS findIf {
                (_x select 1) in ["BASE", "CAMP"] && {alive (_x select 2)} && {(_x select 2) distance2D _position < 220}
            }) >= 0}) exitWith {
                _position = [];
                ["Новый пункт должен быть дальше 220 м от существующей базы или лагеря."] call _reply;
            };
        } else {
            if (_position distance2D _hq > 250 && {(A38_BUILDINGS findIf {
                (_x select 1) == "BASE" && {alive (_x select 2)} && {(_x select 2) distance2D _position <= 250}
            }) < 0}) exitWith {
                _position = [];
                ["Укрепления и центр связи строятся в пределах 250 м от действующего штаба."] call _reply;
            };
        };
        if (_position isEqualTo []) exitWith {};
        _id = format ["B%1", A38_BUILD_NEXT];
    };

    if (_id == "" || {count _id > 12} || {count _position != 3}
        || {_position findIf { !(_x isEqualType 0) } >= 0}
        || {(_position select 0) < 1} || {(_position select 1) < 1}
        || {(_position select 0) >= worldSize} || {(_position select 1) >= worldSize}
        || {surfaceIsWater _position} || {_damage < 0} || {_damage >= 1}
        || {A38_BUILDINGS findIf { (_x select 0) == _id } >= 0}) exitWith {};
    _position = [_position select 0, _position select 1, 0];
    private _object = createVehicle [_class, _position, [], 0, "CAN_COLLIDE"];
    if (isNull _object) exitWith { ["Не удалось построить. Очки снабжения сохранены."] call _reply; };
    _object setDir _direction;
    _object setPosATL _position;

    private _crew = [];
    if (_kind in ["AA", "RADAR"]) then {
        createVehicleCrew _object;
        _crew = crew _object;
        if !(_crew isEqualTo []) then {
            private _group = group (_crew select 0);
            _group setBehaviourStrong "COMBAT";
            _group setCombatMode "RED";
            _object setVehicleReportOwnPosition true;
            _object setVehicleReceiveRemoteTargets true;
            _object setVehicleReportRemoteTargets true;
            if (_kind == "RADAR") then { _object setVehicleRadar 1; };
        };
    };
    if (_kind in ["AA", "RADAR"] && {_crew isEqualTo []}) exitWith {
        deleteVehicle _object;
        ["Расчёт ПВО не создан. Очки снабжения сохранены."] call _reply;
    };
    if (_damage > 0) then { _object setDamage _damage; };
    A38_BUILDINGS pushBack [_id, _kind, _object, _uid, _crew];
    A38_BUILD_NEXT = A38_BUILD_NEXT max ((parseNumber (_id select [1])) + 1);

    private _marker = createMarker ["A38_field_" + _id, _position];
    _marker setMarkerType ([_markerType, "mil_dot"] select (!isClass (configFile >> "CfgMarkers" >> _markerType)));
    _marker setMarkerColor "ColorWEST";
    _marker setMarkerText format ["%1 %2", _label, _id];
    if (!_restore) then {
        private _state = A38_EXT getOrDefault ["BASES", []];
        _state pushBack [_id, _kind, _position, _direction, _uid, 0];
        A38_EXT set ["BASES", _state];
        A38_BUILT_PUBLIC pushBack [_id, _kind, _position];
        publicVariable "A38_BUILT_PUBLIC";
        private _left = [_uid, -_price] call A38_fnc_walletAdd;
        [format ["%1 построен. Остаток: %2 ОС.", _label, round _left]] call _reply;
    };
};
