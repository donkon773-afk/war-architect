/* Server-local inventory of the radar observer's currently tracked physical
   A3U radar/SAM objects at a location. This is an incomplete observation, not
   proof that an absent asset is destroyed, or that detection/engagement works.
   Input [marker, side]. Returns [ok, reason, rows]. No mission state is changed. */
if (!isServer || {clientOwner != 2}) exitWith {[false, "SERVER_LOCAL_ONLY", []]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_INPUT", []]};
params ["_marker", "_side"];
if !(_marker isEqualType "" && {_marker != ""} && {count _marker <= 128}) exitWith {[false, "INVALID_MARKER", []]};
if !(_side isEqualType sideUnknown && {_side in [west, east, resistance]}) exitWith {[false, "INVALID_SIDE", []]};
private _locations = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLocations", createHashMap];
private _records = missionNamespace getVariable ["WA_A3UE_Air_RadarPairRecords", createHashMap];
if !(_locations isEqualType createHashMap && {_records isEqualType createHashMap} && {count _records <= 256}) exitWith {[false, "OBSERVER_STATE_INVALID", []]};
if !(_marker in _locations) exitWith {[false, "LOCATION_NOT_ACTIVE", []]};
private _rows = [];
private _now = diag_tickTime;
private _invalid = false;
{
    private _id = _x;
    private _row = _y;
    if !(_id isEqualType "" && {_row isEqualType createHashMap}) exitWith {_invalid = true};
    if ((_row getOrDefault ["marker", ""]) isEqualTo _marker && {(_row getOrDefault ["side", sideUnknown]) isEqualTo _side}) then {
        private _obj = _row getOrDefault ["object", objNull];
        private _role = _row getOrDefault ["role", ""];
        private _expires = _row getOrDefault ["expiresAtTick", -1];
        if (_obj isEqualType objNull && {!isNull _obj} && {alive _obj} && {local _obj} && {owner _obj == 2} && {netId _obj isEqualTo _id} && {_role in ["RADAR", "SAM"]} && {_expires isEqualType 0} && {finite _expires} && {_expires >= _now} && {(_obj getVariable ["A3A_samMarker", ""]) isEqualTo _marker} && {(_obj getVariable ["ownerSide", sideUnknown]) isEqualTo _side}) then {
            _rows pushBack createHashMapFromArray [["netId", _id], ["class", typeOf _obj], ["role", _role], ["damage", damage _obj], ["canFire", canFire _obj], ["crewAlive", {alive _x} count (crew _obj)]];
        };
    };
} forEach _records;
if (_invalid) exitWith {[false, "OBSERVER_RECORD_INVALID", []]};
[true, "INCOMPLETE_OBSERVATION", _rows]
