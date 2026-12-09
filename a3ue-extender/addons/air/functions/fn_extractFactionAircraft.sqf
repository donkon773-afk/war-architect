/* Pure bounded extractor for A3U AI faction template plane categories. */
params [["_faction", createHashMap, [createHashMap]]];
private _fields = ["vehiclesPlanesCAS", "vehiclesPlanesAA", "vehiclesPlanesLargeCAS", "vehiclesPlanesLargeAA", "vehiclesPlanesTransport", "vehiclesPlanesGunship"];
private _classes = [];
private _known = 0;
private _error = "";
{
    if !(isNil {_faction get _x}) then {
        _known = _known + 1;
        private _values = _faction get _x;
        if !(_values isEqualType [] && {count _values <= 128}) exitWith {_error = "FACTION_CATEGORY_INVALID"};
        if ((_values findIf {!(_x isEqualType "") || {_x isEqualTo ""} || {count _x > 128}}) >= 0) exitWith {_error = "FACTION_CLASS_INVALID"};
        {_classes pushBackUnique _x} forEach _values;
        if (count _classes > 32) exitWith {_error = "FACTION_CLASS_LIMIT_EXCEEDED"};
    };
} forEach _fields;
if (_error != "") exitWith {[false, _error, []]};
if (_known == 0) exitWith {[false, "FACTION_AIRCRAFT_CATEGORIES_UNAVAILABLE", []]};
[true, if (_known == count _fields) then {"FACTION_AIRCRAFT_CANDIDATES_COMPLETE"} else {"FACTION_AIRCRAFT_CANDIDATES_PARTIAL"}, _classes]
