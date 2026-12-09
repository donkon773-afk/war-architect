/*
    Validate the compact INIDBI2 handoff envelope. No input string is compiled.
    Envelope: [schema, id, issuedUtc[6], expiresUtc[6], worldName,
      missionClass, displayName, factions[5], params[[key,value]], sha256]
*/
params [["_package", [], [[]]]];
private _reject = {params ["_reason"]; [false, _reason, []]};
if (count _package != 10) exitWith {["PACKAGE_FIELD_COUNT"] call _reject};
_package params ["_schema", "_packageId", "_issuedUtc", "_expiresUtc", "_world", "_mission", "_displayName", "_factions", "_params", "_packageHash"];
if !(_schema isEqualType "" && {_schema == "WA_A3UE_CAMPAIGN_SETUP_V1"}) exitWith {["PACKAGE_SCHEMA"] call _reject};

private _safeToken = {
    params ["_value", ["_minimum", 1, [0]], ["_maximum", 96, [0]]];
    if !(_value isEqualType "" && {count _value >= _minimum} && {count _value <= _maximum}) exitWith {false};
    private _allowedBytes = toArray "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-.:_";
    private _invalidByte = (toArray _value) findIf {!(_x in _allowedBytes)};
    _invalidByte == -1
};
if !([_packageId, 16, 64] call _safeToken) exitWith {["PACKAGE_ID"] call _reject};
if !([_world, 1, 64] call _safeToken) exitWith {["WORLD_NAME"] call _reject};
if !([_mission, 1, 96] call _safeToken) exitWith {["MISSION_CLASS"] call _reject};
if !(_displayName isEqualType "" && {count _displayName >= 1} && {count _displayName <= 80} && {_displayName find "|" < 0} && {(toArray _displayName) findIf {_x < 32 || {_x == 127}} < 0}) exitWith {["DISPLAY_NAME"] call _reject};
private _hexBytes = toArray "0123456789ABCDEFabcdef";
private _invalidHashByte = if (_packageHash isEqualType "") then {(toArray _packageHash) findIf {!(_x in _hexBytes)}} else {0};
if !(_packageHash isEqualType "" && {count _packageHash == 64} && {_invalidHashByte == -1}) exitWith {["PACKAGE_HASH"] call _reject};

private _utcSeconds = {
    params ["_utc"];
    if !(_utc isEqualType [] && {count _utc == 6} && {_utc findIf {!(_x isEqualType 0 && {finite _x} && {_x == floor _x})} < 0}) exitWith {-1};
    _utc params ["_year", "_month", "_day", "_hour", "_minute", "_second"];
    if (_year < 2020 || {_year > 2200} || {_month < 1} || {_month > 12} || {_hour < 0} || {_hour > 23} || {_minute < 0} || {_minute > 59} || {_second < 0} || {_second > 59}) exitWith {-1};
    private _leap = (_year mod 4 == 0) && {(_year mod 100 != 0) || {_year mod 400 == 0}};
    private _monthDays = [31, [28, 29] select _leap, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    private _maxDay = _monthDays select (_month - 1);
    if (_day < 1 || {_day > _maxDay}) exitWith {-1};
    private _priorYears = _year - 1;
    private _days = 365 * (_year - 1970)
        + (floor (_priorYears / 4) - floor (1969 / 4))
        - (floor (_priorYears / 100) - floor (1969 / 100))
        + (floor (_priorYears / 400) - floor (1969 / 400));
    for "_m" from 1 to (_month - 1) do {_days = _days + (_monthDays select (_m - 1))};
    _days = _days + _day - 1;
    _days * 86400 + _hour * 3600 + _minute * 60 + _second
};
private _issued = [_issuedUtc] call _utcSeconds;
private _expires = [_expiresUtc] call _utcSeconds;
private _now = [systemTimeUTC] call _utcSeconds;
if !(_issued >= 0 && {_expires > _issued} && {_now >= _issued} && {_now < _expires} && {_expires - _issued <= 600} && {_now - _issued <= 600}) exitWith {["PACKAGE_EXPIRED_OR_CLOCK_INVALID"] call _reject};

if !(_factions isEqualType [] && {count _factions == 5} && {_factions findIf {!([_x, 1, 96] call _safeToken)} < 0}) exitWith {["FACTION_SHAPE"] call _reject};
private _factionKeys = ["Occ", "Inv", "Reb", "Civ", "Riv"];
private _templatesRoot = configFile >> "A3A" >> "Templates";
private _loadedPatches = configFile >> "CfgPatches";
private _climate = missionNamespace getVariable ["A3A_climate", ""];
if !(_climate isEqualType "" && {_climate != ""}) exitWith {["A3U_CLIMATE_UNAVAILABLE"] call _reject};
for "_i" from 0 to 4 do {
    private _templateName = _factions#_i;
    private _template = _templatesRoot >> _templateName;
    if !(isClass _template) exitWith {_factionKeys = []};
    private _requirements = getArray (_template >> "requiredAddons");
    if (_requirements findIf {!isClass (_loadedPatches >> _x)} >= 0) exitWith {_factionKeys = []};
    private _climates = getArray (_template >> "climate");
    if (_climates isNotEqualTo [] && {!(_climate in _climates)}) exitWith {_factionKeys = []};
};
if (_factionKeys isEqualTo []) exitWith {["FACTION_NOT_AVAILABLE"] call _reject};

if !(_params isEqualType [] && {count _params > 0} && {count _params <= 160}) exitWith {["PARAMETER_SHAPE"] call _reject};
private _seenParams = [];
private _nativeParams = configFile >> "A3A" >> "Params";
private _normalizedParams = [];
private _paramError = "";
{
    if !(_x isEqualType [] && {count _x == 2}) exitWith {_paramError = "PARAMETER_ROW"};
    _x params ["_key", "_value"];
    if !([_key, 1, 96] call _safeToken && {_value isEqualType 0} && {finite _value}) exitWith {_paramError = "PARAMETER_VALUE_TYPE"};
    if (_key in _seenParams) exitWith {_paramError = "DUPLICATE_PARAMETER"};
    _seenParams pushBack _key;
    private _cfg = _nativeParams >> _key;
    if !(isClass _cfg) exitWith {_paramError = "UNKNOWN_PARAMETER"};
    private _allowed = getArray (_cfg >> "values");
    if (_allowed isEqualTo [] || {!(_value in _allowed)}) exitWith {_paramError = "PARAMETER_VALUE_NOT_ALLOWED"};
    _normalizedParams pushBack [_key, _value];
} forEach _params;
if (_paramError != "") exitWith {[_paramError] call _reject};

if (_world != worldName || {_mission != missionName}) exitWith {["TARGET_MISSION_MISMATCH"] call _reject};
[true, "OK", [_schema, _packageId, _issuedUtc, _expiresUtc, _world, _mission, _displayName, +_factions, _normalizedParams, _packageHash]]
