/*
    AWX_fnc_stratLaunch  (server)
    Ground-launched cruise or ballistic strike. Mirrors A3U's CRUISEMISSILE support
    (fn_SUP_cruiseMissile.sqf: a real launcher spawned at an own airport/military base
    with A3A_fnc_safeVehicleSpawn, crewed with A3A_fnc_createVehicleCrew, removed by the
    despawners afterwards), but with scenario launcher classes, range and salvo.

    Launchers (Strategic.<Side>.missileLaunchers[] / ballisticLaunchers[], first loaded):
    campaign FP-5 Flamingo (B_FP5_Launcher_F, NeroOP_FP5_Launcher_E from @NeroAI_Strategic),
    vanilla B_Ship_MRLS_01_F VLS (A3U's own cruise launcher), RHS/UFP 9K79 Tochka and
    Pook 9K720 Iskander for ballistic strikes.

    Fire: a launcher whose artillery computer reaches the target (inRangeOfArtillery) fires
    doArtilleryFire - native engine flight ("native"; FP-5 under @NeroAI_Strategic flies its
    own controller to the point). Otherwise, as in fn_SUP_cruiseMissileRoutine.sqf:79-87, a
    laser target is placed on the point and the weapon fires with fireAtTarget; the
    projectile is then flown by AWX_fnc_stratGuide ("cruise" or "ballistic").

    Arguments: 0 <SIDE>, 1 <STRING> "cruise" | "ballistic", 2 <ARRAY> target pos, 3 <STRING> label
    Return: <STRING> "" when dispatched, otherwise the reason (Russian)
*/
params ["_side", "_kind", "_pos", ["_label", ""]];
private _ballistic = _kind == "ballistic";
private _class = [[_side, ["missileLaunchers", "ballisticLaunchers"] select _ballistic, []] call AWX_fnc_stratCfg] call AWX_fnc_stratClass;
if (_class == "") exitWith { format ["в загруженных модах нет пусковой из списка %1", ["missileLaunchers", "ballisticLaunchers"] select _ballistic] };
private _maxRange = ([_side, ["missileRange", "ballisticRange"] select _ballistic, [60000, 120000] select _ballistic] call AWX_fnc_stratCfg) max 3000;
private _salvo = (round ([_side, ["missileSalvo", "ballisticSalvo"] select _ballistic, 1] call AWX_fnc_stratCfg)) max 1;
private _sites = (airportsX + milbases) select {
    sidesX getVariable [_x, sideUnknown] == _side && {(markerPos _x distance2D _pos) <= _maxRange} && {(markerPos _x distance2D _pos) >= 2500}
};
if (_sites isEqualTo []) exitWith { format ["нет своего аэродрома или военной базы на расстоянии 2,5–%1 км от цели", round (_maxRange / 1000)] };
_sites = _sites apply { [markerPos _x distance2D _pos, _x] };
_sites sort false;                       // farthest site inside the range: stand-off launch
private _site = (_sites select 0) select 1;
private _veh = [_class, markerPos _site, 200, 10, true] call A3A_fnc_safeVehicleSpawn;
if (isNil "_veh" || {isNull _veh}) exitWith { format ["не удалось разместить %1 на %2", _class, _site] };
private _group = [_side, _veh] call A3A_fnc_createVehicleCrew;
[_veh, _side] call A3A_fnc_AIVEHinit;
{ [_x, nil, false] call A3A_fnc_NATOinit } forEach units _group;
_group deleteGroupWhenEmpty true;
_veh setVariable ["AWX_side", _side, true];
_veh setVariable ["AWX_stratKind", _kind, true];
_veh addEventHandler ["Fired", { _this call AWX_fnc_stratFired }];
["strategic: %1 launcher %2 at %3 for %4 (%5 m), salvo %6", _kind, _class, _site, _label, round (markerPos _site distance2D _pos), _salvo] call AWX_fnc_log;

[_veh, _group, _side, _kind, _pos, _label, _salvo] spawn {
    params ["_veh", "_group", "_side", "_kind", "_pos", "_label", "_salvo"];
    private _ballistic = _kind == "ballistic";
    sleep 20;                                       // set-up time
    if (!alive _veh || {!canFire _veh}) exitWith { ["strategic: %1 launcher lost before firing", _kind] call AWX_fnc_log };
    private _aim = [_pos select 0, _pos select 1, 0];
    private _mags = getArtilleryAmmo [_veh];
    private _arty = _mags findIf { _aim inRangeOfArtillery [[_veh], _x] };
    if (_arty >= 0) then {
        _veh setVariable ["AWX_stratOrder", [_side, _pos, "native", 0, _label]];
        _veh doArtilleryFire [_aim, _mags select _arty, _salvo];
        ["strategic: %1 %2 fires %3 x %4 by artillery computer", _kind, typeOf _veh, _salvo, _mags select _arty] call AWX_fnc_log;
        sleep (30 + 10 * _salvo);
    } else {
        _veh setVariable ["AWX_stratOrder", [_side, _pos, ["cruise", "ballistic"] select _ballistic, 250, _label]];
        private _weapon = "";
        private _path = [0];
        {
            private _turret = _x;
            {
                private _w = _x;
                private _mags2 = (_veh magazinesTurret _turret) select { _x in getArray (configFile >> "CfgWeapons" >> _w >> "magazines") };
                if ((_mags2 findIf { getText (configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> _x >> "ammo") >> "simulation") in ["shotMissile", "shotRocket"] }) >= 0) exitWith { _weapon = _w; _path = _turret };
            } forEach (_veh weaponsTurret _turret);
            if (_weapon != "") exitWith {};
        } forEach ([[-1]] + allTurrets _veh);
        if (_weapon == "") exitWith { ["strategic: %1 has no missile weapon", typeOf _veh] call AWX_fnc_log };
        private _attach = createVehicle ["Land_Battery_F", _aim, [], 0, "CAN_COLLIDE"];
        private _laser = createVehicle [["LaserTargetE", "LaserTargetW"] select (_side == west), _aim, [], 0, "CAN_COLLIDE"];
        _laser attachTo [_attach, [0, 0, 1]];
        for "_i" from 1 to _salvo do {
            if (!alive _veh || {!canFire _veh}) exitWith {};
            _side reportRemoteTarget [_laser, 300];
            _laser confirmSensorTarget [_side, true];
            private _op = if (_path isEqualTo [-1]) then { driver _veh } else { _veh turretUnit _path };
            if (!isNull _op) then { _op reveal [_laser, 4]; _op doWatch _laser };
            _veh selectWeaponTurret [_weapon, _path];
            _veh fireAtTarget [_laser, _weapon];
            if (!isNull _op) then { _veh setWeaponReloadingTime [_op, currentMuzzle _op, 0.001] };
            sleep 10;
        };
        sleep 20;
        deleteVehicle _laser;
        deleteVehicle _attach;
    };
    _veh setVariable ["AWX_stratOrder", []];
    ["strategic: %1 launcher %2 done, shots %3", _kind, typeOf _veh, _veh getVariable ["AWX_stratShots", 0]] call AWX_fnc_log;
    sleep 120;
    [_veh] spawn A3A_fnc_vehDespawner;
    [_group] spawn A3A_fnc_groupDespawner;
};
""
