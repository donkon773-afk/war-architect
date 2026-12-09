/* One bounded strike sortie against a frozen report, never a continuously tracked player. */
#include "..\..\a38_macros.hpp"
params ["_kind", "_report", "_confidence", "_age", "_recipients"];
if (!isServer || {isRemoteExecuted} || {count _report < 2} || {!canSuspend}) exitWith {};
private _cruise = _kind == "CRUISE";
private _class = if (_cruise) then {
    if (count A38_WORLD_BOMBERS > 0 && {!isNil "rhs_fnc_tu95_AI_launch"}) then { selectRandom A38_WORLD_BOMBERS } else { "" }
} else {
    private _list = A38_WORLD_STRIKERS select SIDE_E;
    if (count _list > 0) then { selectRandom _list } else { "" }
};
if (_class == "") exitWith {};

private _radius = ["ERROR_RADIUS", _confidence, _age] call A38_fnc_sofWorldRules;
private _distance = _radius * (0.24 + 0.76 * sqrt (random 1));
private _direction = random 360;
private _target = [];
for "_attempt" from 0 to 7 do {
    private _p = _report getPos [_distance, (_direction + _attempt * 45) mod 360];
    if ((_p select 0) > 100 && {(_p select 1) > 100}
        && {(_p select 0) < worldSize - 100} && {(_p select 1) < worldSize - 100} && {!surfaceIsWater _p}) exitWith {
        _target = [_p select 0, _p select 1, 0];
    };
};
if (count _target != 3) exitWith {};
private _flight = [_kind, 1, _target, random 360, _class] call A38_fnc_sofWorldSpawn;
_flight params ["_jet", "_group"];
if (isNull _jet || {isNull _group}) exitWith {};
private _depart = {
    private _dir = _target getDir _jet;
    private _egress = _target getPos [8500, (_dir + 90) mod 360];
    { deleteWaypoint _x; } forEachReversed waypoints _group;
    (_group addWaypoint [_egress, 0]) setWaypointType "MOVE";
};

private _mag = ["PylonMissile_1Rnd_Bomb_03_F", "rhs_mag_kh55sh"] select _cruise;
private _cfg = configFile >> "CfgMagazines" >> _mag;
private _ammo = getText (_cfg >> "ammo");
private _highExplosive = toUpper (getText (configFile >> "CfgAmmo" >> _ammo >> "RHS_WarheadType")) == "EXPLOSIVE";
private _pylons = getAllPylonsInfo _jet;
private _pylonIndex = _pylons findIf {
    (toLower _mag) in ((_jet getCompatiblePylonMagazines (_x select 0)) apply { toLower _x })
};
if (!isClass _cfg || {_pylonIndex < 0} || {_cruise && {!_highExplosive}}) exitWith {
    ["WORLD", ["strike unavailable: %1 cannot load %2", _class, _mag]] call A38_fnc_log;
    call _depart;
};
private _pylon = _pylons select _pylonIndex;
private _number = _pylon select 0;
_jet setPylonLoadOut [_number, _mag, false, _pylon select 2];
{ _jet setAmmoOnPylon [_x select 0, [0, 1] select ((_x select 0) == _number)]; } forEach _pylons;
if ((_jet ammoOnPylon _number) <= 0) exitWith { call _depart; };
private _weapon = getText (_cfg >> "pylonWeapon");
_jet setVariable ["A38_worldStrikeAmmo", _ammo];
_jet setVariable ["A38_worldStrikeCruise", _cruise];
private _fired = _jet addEventHandler ["Fired", {
    params ["_jet", "", "", "", "_ammo", "", "_projectile"];
    if (_ammo != (_jet getVariable ["A38_worldStrikeAmmo", ""])) exitWith {};
    _jet setVariable ["A38_worldStrikeFired", true];
    ["WORLD", ["strike released aircraft=%1 ammo=%2 projectile=%3", typeOf _jet, _ammo, !isNull _projectile]] call A38_fnc_log;
    if (!isNull _projectile && {_jet getVariable ["A38_worldStrikeCruise", false]}) then {
        [_projectile] spawn {
            params ["_munition"];
            sleep 145;
            if (!isNull _munition && {local _munition}) then { deleteVehicle _munition; };
        };
    };
}];
private _warning = if (_cruise) then {
    "Пеленг подтверждён. Ту‑95МС вышел на рубеж пуска. Смените позицию и найдите укрытие."
} else {
    "Замечен вражеский штурмовик. Он заходит на последнюю засечённую точку. Рассредоточьтесь."
};
["INTEL", "Предупреждение ПВО", _warning, _recipients] call A38_fnc_radioSay;
["WORLD", ["%1 committed confidence=%2 reportAge=%3 radius=%4 offset=%5",
    _kind, round _confidence, round _age, round _radius, round (_target distance2D _report)
]] call A38_fnc_log;
sleep ([9, 12] select _cruise);

private _laser = objNull;
if (alive _jet && {local _jet} && {!isNull driver _jet}) then {
    if (_cruise) then {
        private _launch = [_jet, ATLToASL _target] spawn rhs_fnc_tu95_AI_launch;
        private _until = diag_tickTime + 30;
        waitUntil {
            sleep 0.4;
            scriptDone _launch || {!alive _jet} || {diag_tickTime > _until}
        };
        if !(scriptDone _launch) then { terminate _launch; };
    } else {
        if (_weapon != "" && {isClass (configFile >> "CfgVehicles" >> "LaserTargetE")}) then {
            _laser = createVehicle ["LaserTargetE", _target, [], 0, "CAN_COLLIDE"];
            if (!isNull _laser) then {
                _laser setPosATL [_target select 0, _target select 1, 1];
                private _pilot = driver _jet;
                _pilot reveal [_laser, 4];
                _pilot doTarget _laser;
                _jet selectWeaponTurret [_weapon, _pylon select 2];
                private _until = diag_tickTime + 32;
                waitUntil {
                    sleep 1;
                    if (alive _jet && {alive _pilot} && {_jet distance2D _target < 3000}
                        && {_jet distance2D _target > 480} && {!(_jet getVariable ["A38_worldStrikeFired", false])}) then {
                        _jet fireAtTarget [_laser, _weapon];
                    };
                    (_jet getVariable ["A38_worldStrikeFired", false]) || {!alive _jet} || {diag_tickTime > _until}
                };
            };
        };
    };
};
if !(_jet getVariable ["A38_worldStrikeFired", false]) then {
    ["WORLD", ["%1 aborted or no native release confirmed", _kind]] call A38_fnc_log;
};
if (!isNull _jet) then { _jet removeEventHandler ["Fired", _fired]; };
if (alive _jet) then { call _depart; };
if (!isNull _laser) then {
    sleep 35;
    deleteVehicle _laser;
};
