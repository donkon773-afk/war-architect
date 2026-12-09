/*
    AWX_fnc_stratTu95  (server)
    Strategic aviation strike: a Tu-95MS launches Kh-55SM / Kh-555 (RHS rhs_mag_kh55sm /
    rhs_mag_kh55sh on turret [4], as in the campaign and tools/becti-assets/ai-attack.sqf:109-112)
    from stand-off distance. Order of the campaign's shop/specials (fn_campaignSpecialLoop.sqf):
    one bomber per strike, physical missiles, interceptable.

    Flow: the bomber spawns 15 km behind the launch line on the bearing from the side's
    nearest own airport (or its carrier marker), at 3000 m, crewed by the side
    (A3A_fnc_createVehicleCrew, A3A_fnc_AIVEHinit, careless/hold fire), flies at the
    target; inside Strategic.<Side>.tu95LaunchDistance (and within 30 deg of the target)
    it fires tu95Salvo missiles with forceWeaponFire. A bomber without a matching
    weapon releases the first loaded class of tu95Ammo[] under the airframe instead.
    Each projectile goes to AWX_fnc_stratMissile ("cruise" profile). The bomber then
    turns back and is removed by A3A_fnc_vehDespawner / A3A_fnc_groupDespawner.
    The launch distance is shortened when the missile's timeToLive would not cover it.

    Arguments: 0 <SIDE>, 1 <ARRAY> target pos, 2 <STRING> label
    Return: <STRING> "" when dispatched, otherwise the reason (Russian)
*/
params ["_side", "_pos", ["_label", ""]];
private _class = [[_side, "tu95Classes", []] call AWX_fnc_stratCfg] call AWX_fnc_stratClass;
if (_class == "") exitWith { "в загруженных модах нет ни одного класса из списка Ту-95 (tu95Classes)" };
private _ammoList = ([_side, "tu95Ammo", ["rhs_ammo_kh55sh", "rhs_ammo_kh55sm", "ammo_Missile_Cruise_01"]] call AWX_fnc_stratCfg) select { isClass (configFile >> "CfgAmmo" >> _x) };
private _tokens = ([_side, "tu95Weapons", ["kh55", "kh555", "kh101"]] call AWX_fnc_stratCfg) apply { toLowerANSI _x };
private _launchDist = ([_side, "tu95LaunchDistance", 25000] call AWX_fnc_stratCfg) max 3000;
private _salvo = (round ([_side, "tu95Salvo", 2] call AWX_fnc_stratCfg)) max 1;
private _speed = 230;
if (_ammoList isNotEqualTo []) then {
    private _a = configFile >> "CfgAmmo" >> (_ammoList select 0);
    private _s = getNumber (_a >> "maxSpeed");
    if (_s > 50) then { _speed = (_s min 280) max 180 };
    private _ttl = getNumber (_a >> "timeToLive");
    if (_ttl > 0) then { _launchDist = _launchDist min ((_ttl * _speed * 0.85) max 3000) };
};

private _home = call {
    private _bases = airportsX select { sidesX getVariable [_x, sideUnknown] == _side };
    if (_bases isEqualTo []) exitWith { markerPos (["NATO_carrier", "CSAT_carrier"] select (_side == Invaders)) };
    private _best = _bases select 0;
    { if ((markerPos _x distance2D _pos) < (markerPos _best distance2D _pos)) then { _best = _x } } forEach _bases;
    markerPos _best
};
if (_home isEqualTo [0, 0, 0]) then { _home = [0, 0, 0] getPos [worldSize, _pos getDir [worldSize / 2, worldSize / 2]] };
private _bearing = _pos getDir _home;
private _start = _pos getPos [_launchDist + 15000, _bearing];
_start set [2, 3000];
private _veh = createVehicle [_class, _start, [], 0, "FLY"];
if (isNull _veh) exitWith { format ["не удалось создать %1", _class] };
_veh setDir (_start getDir _pos);
_veh setPosATL _start;
_veh setVelocityModelSpace [0, 160, 0];
private _group = [_side, _veh] call A3A_fnc_createVehicleCrew;
[_veh, _side] call A3A_fnc_AIVEHinit;
_group setBehaviourStrong "CARELESS";
_group setCombatMode "BLUE";
_group deleteGroupWhenEmpty true;
_veh flyInHeight 3000;
private _wp = _group addWaypoint [_pos, 0];
_wp setWaypointType "MOVE";
_wp setWaypointSpeed "FULL";
_veh setVariable ["AWX_side", _side, true];
_veh setVariable ["AWX_stratKind", "tu95", true];
_veh setVariable ["AWX_stratOrder", [_side, _pos, "cruise", _speed, _label]];
_veh addEventHandler ["Fired", { _this call AWX_fnc_stratFired }];
["strategic: Tu-95 %1 for %2 from %3, launch at %4 m, salvo %5", _class, _label, _start, round _launchDist, _salvo] call AWX_fnc_log;

[_veh, _group, _side, _pos, _label, _start, _launchDist, _salvo, _tokens, _ammoList, _speed] spawn {
    params ["_veh", "_group", "_side", "_pos", "_label", "_start", "_launchDist", "_salvo", "_tokens", "_ammoList", "_speed"];
    private _deadline = time + 1500;
    private _fired = 0;
    private _launcher = [];         // [weapon, turret path]
    {
        private _path = _x;
        {
            private _w = toLowerANSI _x;
            if ((_tokens findIf { (_w find _x) >= 0 }) >= 0) exitWith { _launcher = [_x, _path] };
        } forEach (_veh weaponsTurret _path);
        if (_launcher isNotEqualTo []) exitWith {};
    } forEach ([[-1]] + allTurrets _veh);
    while { alive _veh && {canMove _veh} && {time < _deadline} && {_fired < _salvo} && {isNil "AWX_ended"} } do {
        sleep 2;
        private _d = _veh distance2D _pos;
        private _offAxis = abs ((((getDir _veh) - (_veh getDir _pos)) + 540) mod 360 - 180);
        if (_d <= _launchDist && {_offAxis < 30}) then {
            private _shotsBefore = _veh getVariable ["AWX_stratShots", 0];
            if (_launcher isNotEqualTo []) then {
                _launcher params ["_weapon", "_path"];
                private _op = if (_path isEqualTo [-1]) then { driver _veh } else { _veh turretUnit _path };
                _veh selectWeaponTurret [_weapon, _path];
                private _state = weaponState [_veh, _path];
                if (alive _op && {count _state >= 3} && {(_state select 0) == _weapon}) then { _op forceWeaponFire [_state select 1, _state select 2] };
                sleep 1;
            };
            if ((_veh getVariable ["AWX_stratShots", 0]) == _shotsBefore) then {
                // no carrier weapon (or it did not fire): release the missile body under the airframe
                if (_ammoList isEqualTo []) exitWith { _fired = _salvo; ["strategic: Tu-95 %1 has no Kh-55 weapon and no tu95Ammo class is loaded", typeOf _veh] call AWX_fnc_log };
                private _drop = (getPosASL _veh) vectorAdd [0, 0, -8];
                private _p = createVehicle [_ammoList select 0, ASLToATL _drop, [], 0, "CAN_COLLIDE"];
                _p setPosASL _drop;
                _p setShotParents [_veh, driver _veh];
                _p setVectorDir (vectorDir _veh);
                _p setVelocity (velocity _veh);
                [_p, _veh, _side, _pos, "cruise", _speed, _label] call AWX_fnc_stratMissile;
            };
            _fired = _fired + 1;
            sleep 3;
        };
    };
    _veh setVariable ["AWX_stratOrder", []];
    for "_i" from count waypoints _group - 1 to 0 step -1 do { deleteWaypoint [_group, _i] };
    private _back = _group addWaypoint [_start, 0];
    _back setWaypointType "MOVE";
    ["strategic: Tu-95 %1 fired %2/%3, returning", typeOf _veh, _fired, _salvo] call AWX_fnc_log;
    sleep 120;
    [_veh] spawn A3A_fnc_vehDespawner;
    [_group] spawn A3A_fnc_groupDespawner;
};
""
