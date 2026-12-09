/*
    Read live CfgVehicles for a bounded list of proposed fixed-wing classes.
    Server-local only; no spawning, loadout assumptions or mission mutation.
    Returns [success, reason, rows]. A row describes config evidence only;
    maxSpeed is a config value, not a measured flight speed or dispatch permit.
*/
if (!isServer || {clientOwner != 2}) exitWith {[false, "SERVER_LOCAL_ONLY", []]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};
if !(_this isEqualType [] && {count _this == 1} && {(_this#0) isEqualType []}) exitWith {[false, "INVALID_INPUT", []]};
private _classes = _this#0;
if (count _classes > 32) exitWith {[false, "TOO_MANY_CLASSES", []]};
if ((_classes findIf {!(_x isEqualType "") || {_x isEqualTo ""} || {count _x > 128}}) >= 0) exitWith {[false, "INVALID_CLASS", []]};
private _cfg = configFile >> "CfgVehicles";
private _rows = [];
{
    private _class = _x;
    private _entry = _cfg >> _class;
    private _exists = isClass _entry;
    private _isPlane = _exists && {_class isKindOf ["Plane", _cfg]};
    private _speed = if (_exists) then {getNumber (_entry >> "maxSpeed")} else {0};
    private _scope = if (_exists) then {getNumber (_entry >> "scope")} else {0};
    _rows pushBack createHashMapFromArray [
        ["class", _class], ["exists", _exists], ["fixedWing", _isPlane],
        ["scope", _scope], ["configMaxSpeedKmh", _speed],
        ["flightVerified", false], ["loadoutVerified", false], ["dispatchAuthorized", false]
    ];
} forEach _classes;
[true, "CONFIG_OBSERVATION_ONLY", _rows]
