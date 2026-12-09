/* Save live sites and purchased vehicles as arrays, with no object handles. */
if (!isServer || {isRemoteExecuted} || {isNil "A38_BUILDINGS"}) exitWith {};

private _sites = [];
{
    _x params ["_id", "_kind", "_object", "_uid"];
    if (alive _object && {damage _object < 1}) then {
        _sites pushBack [_id, _kind, getPosATL _object, getDir _object, _uid, damage _object];
    };
} forEach A38_BUILDINGS;
private _assets = +A38_PURCHASES_PENDING;
{
    if (alive _x) then {
        private _pos = getPosATL _x;
        private _dir = getDir _x;
        if ((_pos select 2) >= 3 || {surfaceIsWater _pos}) then {
            private _park = _x getVariable ["A38_assetPark", [[], 0]];
            _pos = _park select 0;
            _dir = _park select 1;
        };
        if (count _pos == 3) then {
            _assets pushBack [typeOf _x, [_pos select 0, _pos select 1, 0], _dir, fuel _x, damage _x, _x getVariable ["A38_buyer", ""]];
        };
    };
} forEach A38_PURCHASED;
A38_EXT set ["BASES", _sites];
A38_EXT set ["PURCHASES", _assets];
