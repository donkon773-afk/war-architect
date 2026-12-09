/*
    AWX_fnc_missionKilled  (server; handler of the EntityKilled mission event)
    Counts a kill for every active "hunt" mission: the victim is a soldier hostile to the
    player side, the killer (or instigator) fights for the side, and the victim died within
    the mission radius of its target.

    Arguments: EntityKilled parameters (unit, killer, instigator)
*/
params ["_unit", "_killer", "_instigator"];
if (!isServer || {isNil "AWX_missionList"} || {AWX_missionList isEqualTo []}) exitWith {};
if !(_unit isKindOf "CAManBase") exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _who = if (isNull _instigator) then { _killer } else { _instigator };
if (isNull _who) exitWith {};
private _killerSide = side group (effectiveCommander _who);
private _victimSide = side group _unit;
if (_killerSide != _side || {_victimSide == _side} || {_victimSide == civilian} || {(_side getFriend _victimSide) >= 0.6}) exitWith {};
{
    if ((_x get "type") == "hunt" && {(_unit distance2D (_x get "pos")) <= (_x get "radius")}) then {
        _x set ["kills", (_x get "kills") + 1];
    };
} forEach AWX_missionList;
