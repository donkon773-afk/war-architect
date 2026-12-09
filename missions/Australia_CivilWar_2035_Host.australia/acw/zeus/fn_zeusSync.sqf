/* Keeps the curator's editable list current.
   Fast pass (every call): units and vehicles only, filtered by a per-object mark - linear and cheap.
   Full pass (props, buildings, logics, bodies): one scan of the mission objects, only while the Zeus
   interface is open and at most every 20 s, or when a caller asks for it with [true].
   The previous version ran four full object scans plus two array subtractions every 2 s for the whole
   session, which grew heavier as the battlefield filled up.                                            */
params [["_full",false]];
if (!isServer) exitWith {false};
private _curator = missionNamespace getVariable ["ACW_curator", objNull];
if (isNull _curator) exitWith {false};
private _add = {
    params ["_list"];
    private _new = _list select {!isNull _x && {_x != _curator} && {(_x getVariable ["ACW_zeusOf",objNull]) != _curator}};
    if (count _new > 0) then {
        _curator addCuratorEditableObjects [_new, true];
        {_x setVariable ["ACW_zeusOf",_curator];} forEach _new;
    };
};
[allUnits + vehicles] call _add;
private _open = hasInterface && {!isNull curatorCamera};
if (_full || {_open && {time > (missionNamespace getVariable ["ACW_zeusFullAt",-1e6]) + 20}}) then {
    missionNamespace setVariable ["ACW_zeusFullAt",time];
    // Wrecks, ammunition, dropped weapons, props, buildings and logic modules.
    [(allMissionObjects "All") + allDead] call _add;
};
// Never enumerate Australia's entire terrain. Only expose nearby map props while Zeus is open.
if (_open) then {
    private _position = getPosATL curatorCamera;
    private _last = missionNamespace getVariable ["ACW_zeusTerrainPosition", [-10000,-10000,0]];
    if (_position distance2D _last > 75) then {
        missionNamespace setVariable ["ACW_zeusTerrainPosition", _position];
        private _terrain = nearestTerrainObjects [_position, ["HOUSE", "BUILDING", "BUNKER", "FENCE", "WALL", "FUELSTATION", "TRANSMITTER", "WATERTOWER", "VIEW-TOWER", "RUIN"], 200, false, true];
        // Anonymous terrain models have no CfgVehicles attributes and cannot be native Zeus entities.
        _terrain = _terrain select {typeOf _x != ""};
        _terrain = _terrain - curatorEditableObjects _curator;
        if !(_terrain isEqualTo []) then {_curator addCuratorEditableObjects [_terrain, false];};
    };
};
true
