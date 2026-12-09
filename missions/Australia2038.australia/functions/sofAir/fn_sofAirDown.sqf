/*
    A38_fnc_sofAirDown — is a target of an air task out of the fight (server).

    "Not alive" alone is not enough: under a damage mod (ACE in the usual set of mods) a burnt radar or a tank with a
    dead crew stays alive to the engine, and the task of the pilot who hit it ran out on its timer.

    Params: 0 OBJECT vehicle
    Returns: BOOL
*/
params ["_veh"];
if (isNull _veh || {!alive _veh}) exitWith { true };
if ((damage _veh) >= 0.6) exitWith { true };
if (({ alive _x } count crew _veh) == 0) exitWith { true };
if (_veh isKindOf "Air") exitWith {
    !alive driver _veh || {!canMove _veh} || {isTouchingGround _veh && {speed _veh < 40}}
};
private _hits = (getAllHitPointsDamage _veh) param [2, []];
(_hits findIf { _x >= 0.95 }) >= 0
