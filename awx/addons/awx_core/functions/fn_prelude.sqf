/*
    AWX_fnc_prelude
    Called by the generated initServer.sqf BEFORE A3A_fnc_initServer:
        if (!isNil "AWX_fnc_prelude") then { call AWX_fnc_prelude; };
        call A3A_fnc_initServer;

    A3U builds its zone arrays from allMapMarkers in fn_prepareMarkerArrays /
    fn_initZones (called from A3A_fnc_initServer), so markers have to be final here.
    All marker commands are the global variants (JIP-safe).

    1. deletes removedMarkers[]
    2. for every Zones class: moves/resizes/rotates the existing marker, or creates
       it when created = 1 and it does not exist (RECTANGLE, like the A3U template zones)
    3. moves Synd_HQ to Start.hq when given
    4. player-as-faction: places respawn_west / respawn_east on PlayerFaction.baseMarker
    5. spawns AWX_fnc_autoStart when autoStart = 1
*/
if (!isServer) exitWith {};
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};
if (!isNil "AWX_preludeDone") exitWith {};

private _cfg = missionConfigFile >> "CfgWarArchitectAWX";
["prelude: scenario %1 rev %2 on %3", ["scenarioId", ""] call AWX_fnc_cfg, ["revision", 0] call AWX_fnc_cfg, worldName] call AWX_fnc_log;

// 1. Removed zones
private _removed = 0;
{
    if (_x isEqualType "" && {_x in allMapMarkers}) then {
        deleteMarker _x;
        _removed = _removed + 1;
    };
} forEach (["removedMarkers", []] call AWX_fnc_cfg);

// 2. Zones
private _validPrefixes = ["airport", "milbase", "outpost", "seaport", "resource", "factory", "control"];
private _moved = 0;
private _created = 0;
{
    private _zone = _x;
    private _marker = ["marker", "", _zone] call AWX_fnc_cfg;
    if (_marker == "") then { ["zone class %1 has no marker, skipped", configName _zone] call AWX_fnc_log; continue };

    private _pos = ["position", [], _zone] call AWX_fnc_cfg;
    private _size = ["size", [], _zone] call AWX_fnc_cfg;
    private _angle = ["angle", -1e9, _zone] call AWX_fnc_cfg;
    private _exists = _marker in allMapMarkers;

    if (!_exists) then {
        if ((["created", 0, _zone] call AWX_fnc_cfg) != 1) exitWith {
            ["zone %1 missing from the template and created = 0, skipped", _marker] call AWX_fnc_log;
        };
        if (count _pos < 2) exitWith { ["zone %1 created = 1 without position, skipped", _marker] call AWX_fnc_log };
        private _prefix = toLowerANSI ((_marker splitString "_") param [0, ""]);
        if !(_prefix in _validPrefixes) then {
            ["zone %1: name prefix '%2' is not an A3U zone type, A3U will ignore it", _marker, _prefix] call AWX_fnc_log;
        };
        private _mrk = createMarker [_marker, [_pos select 0, _pos select 1, 0]];
        if (_mrk == "") exitWith { ["createMarker failed for %1", _marker] call AWX_fnc_log };
        _mrk setMarkerShape "RECTANGLE";
        _mrk setMarkerColor "ColorGreen";
        _mrk setMarkerSize [50, 50];
        _created = _created + 1;
        _exists = true;
    } else {
        _moved = _moved + 1;
    };
    if (!_exists) then { continue };

    if (count _pos >= 2) then { _marker setMarkerPos [_pos select 0, _pos select 1, 0] };
    if (count _size >= 2) then { _marker setMarkerSize [_size select 0, _size select 1] };
    if (_angle > -1e8) then { _marker setMarkerDir _angle };
} forEach ("true" configClasses (_cfg >> "Zones"));

// 3. Rebel HQ start position
private _hq = [["Start", "hq"], []] call AWX_fnc_cfg;
if (count _hq >= 2 && {"Synd_HQ" in allMapMarkers}) then {
    "Synd_HQ" setMarkerPos [_hq select 0, _hq select 1, 0];
    ["Synd_HQ moved to %1", _hq] call AWX_fnc_log;
};

// 4. Player-as-faction respawn point
private _playerSide = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if (_playerSide in ["occupants", "invaders"]) then {
    private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
    private _respawn = ["respawn_west", "respawn_east"] select (_playerSide == "invaders");
    if (_base != "" && {_base in allMapMarkers}) then {
        if !(_respawn in allMapMarkers) then {
            createMarker [_respawn, getMarkerPos _base];
            _respawn setMarkerShape "ICON";
            _respawn setMarkerType "Empty";
        };
        _respawn setMarkerPos getMarkerPos _base;
        ["%1 placed on base %2", _respawn, _base] call AWX_fnc_log;
    } else {
        ["PlayerFaction.baseMarker '%1' not found; player respawn uses mission default", _base] call AWX_fnc_log;
    };
};

["prelude: %1 removed, %2 updated, %3 created", _removed, _moved, _created] call AWX_fnc_log;
AWX_preludeDone = true;

// 5. Automatic start
if ((["autoStart", 0] call AWX_fnc_cfg) == 1) then {
    [] spawn AWX_fnc_autoStart;
};
