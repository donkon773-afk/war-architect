/* Compact public map and saved site rows. Wrecks no longer provide services. */
if (!isServer || {isRemoteExecuted} || {isNil "A38_BUILDINGS"}) exitWith {};

private _public = [["HQ", "BASE", getMarkerPos "A38_base"]];
A38_BUILDINGS = A38_BUILDINGS select {
    _x params ["_id", "_kind", "_object", "_uid", "_crew"];
    private _live = alive _object && {damage _object < 1};
    if (_live) then {
        private _pos = getPosATL _object;
        _public pushBack [_id, _kind, _pos];
    } else {
        deleteMarker ("A38_field_" + _id);
        { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach _crew;
    };
    _live
};
if !(_public isEqualTo A38_BUILT_PUBLIC) then {
    A38_BUILT_PUBLIC = _public;
    publicVariable "A38_BUILT_PUBLIC";
};
A38_PURCHASED = A38_PURCHASED select { alive _x };
{
    private _pos = getPosATL _x;
    if ((_pos select 2) < 3 && {!surfaceIsWater _pos}) then {
        _x setVariable ["A38_assetPark", [[_pos select 0, _pos select 1, 0], getDir _x]];
    };
} forEach A38_PURCHASED;
