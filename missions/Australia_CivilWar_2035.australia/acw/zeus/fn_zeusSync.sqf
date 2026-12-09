/* Optional immediate call after purchase/spawn. Periodic server service also synchronises. */
if (!isServer) exitWith {false};
private _curator = missionNamespace getVariable ["ACW_curator", objNull];
if (isNull _curator) exitWith {false};
// Include wrecks, ammunition, dropped weapons, props, buildings and logic modules.
private _objects = (allUnits + vehicles + allDead + allMissionObjects "Thing" + allMissionObjects "Building" + allMissionObjects "Static" + allMissionObjects "Logic");
_objects = (_objects arrayIntersect _objects) - [_curator];
private _new = _objects - curatorEditableObjects _curator;
if !(_new isEqualTo []) then {_curator addCuratorEditableObjects [_new, true];};
// Never enumerate Australia's entire terrain. Only expose nearby map props while Zeus is open.
if (hasInterface && {!isNull curatorCamera}) then {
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
