/*
    AWX_fnc_autoStart  (server, scheduled; spawned by AWX_fnc_prelude when autoStart = 1)
    Replaces the A3U setup screen: builds the same hashmap that the setup GUI sends
    (gui\functions\SetupGUI\fn_setupLoadgameTab.sqf, case "startGame") and calls
    A3A_fnc_startGame on the server.

    startMode = "continue": looks for a save of this world that is not ended and whose
    name equals saveName (A3A_fnc_collectSaveData, as fn_setupMonitor.sqf does) and loads
    it. Otherwise a new game named saveName is started.

    Hashmap keys: startType, name, startPos, useNewNamespace, factions [Occ,Inv,Reb,Civ,Riv],
    addonVics, DLC, params [[name,value],...]; for "load" also gameID, serverID.
*/
if (!isServer) exitWith {};
waitUntil { sleep 0.5; !isNil "initZonesDone" };
if (!isNil "A3A_saveData") exitWith { ["autoStart: game already selected, nothing to do"] call AWX_fnc_log };

private _saveName = ["saveName", ""] call AWX_fnc_cfg;
if (_saveName == "") then { _saveName = format ["AWX %1", ["scenarioId", "scenario"] call AWX_fnc_cfg] };
private _startMode = toLowerANSI (["startMode", "new"] call AWX_fnc_cfg);

private _factions = [["Start", "factions"], []] call AWX_fnc_cfg;
private _params = ([["Start", "params"], []] call AWX_fnc_cfg) select { _x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""} };
private _addonVics = [["Start", "addonVics"], []] call AWX_fnc_cfg;       // optional, not in contract v1
private _dlc = [["Start", "DLC"], []] call AWX_fnc_cfg;                    // optional, not in contract v1
private _useNewNamespace = [["Start", "useNewNamespace"], true] call AWX_fnc_cfg;   // optional

private _saveData = createHashMap;
private _loaded = false;

if (_startMode == "continue") then {
    private _saves = call A3A_fnc_collectSaveData;          // destroys A3A_saveTarget; fine before the game starts
    private _index = _saves findIf {
        (_x getOrDefault ["map", ""]) == worldName
        && {isNil {_x get "ended"}}
        && {(_x getOrDefault ["name", ""]) isEqualTo _saveName}
    };
    if (_index == -1) exitWith { ["autoStart: no unfinished save named '%1' on %2, starting new game", _saveName, worldName] call AWX_fnc_log };

    private _save = _saves select _index;
    _saveData set ["startType", "load"];
    _saveData set ["gameID", _save get "gameID"];
    _saveData set ["serverID", _save get "serverID"];
    _saveData set ["name", _save getOrDefault ["name", _saveName]];
    // A loaded campaign keeps its own factions/params when it stored them
    private _savedFactions = _save getOrDefault ["factions", []];
    if (isNil "_savedFactions" || {!(_savedFactions isEqualType [])} || {_savedFactions isEqualTo []}) then { _savedFactions = _factions };
    private _savedParams = _save getOrDefault ["params", []];
    if (isNil "_savedParams" || {!(_savedParams isEqualType [])} || {_savedParams isEqualTo []}) then { _savedParams = _params };
    private _savedVics = _save getOrDefault ["addonVics", []];
    if (isNil "_savedVics" || {!(_savedVics isEqualType [])}) then { _savedVics = _addonVics };
    private _savedDLC = _save getOrDefault ["DLC", []];
    if (isNil "_savedDLC" || {!(_savedDLC isEqualType [])}) then { _savedDLC = _dlc };
    _factions = _savedFactions;
    _params = _savedParams;
    _addonVics = _savedVics;
    _dlc = _savedDLC;
    _loaded = true;
    ["autoStart: continuing save %1 ('%2')", _save get "gameID", _saveName] call AWX_fnc_log;
};

if (!_loaded) then {
    _saveData set ["startType", "new"];
    _saveData set ["name", _saveName];
    _saveData set ["startPos", markerPos "Synd_HQ"];
};

if (count _factions != 5) then {
    ["autoStart: Start.factions must list 5 template classes [Occ,Inv,Reb,Civ,Riv], got %1", _factions] call AWX_fnc_log;
};
private _badFactions = _factions select { !(isClass (configFile >> "A3A" >> "Templates" >> _x)) };
if (_badFactions isNotEqualTo []) then {
    ["autoStart: faction templates not loaded: %1", _badFactions] call AWX_fnc_log;
};

_saveData set ["useNewNamespace", _useNewNamespace];
_saveData set ["factions", _factions];
_saveData set ["addonVics", _addonVics];
_saveData set ["DLC", _dlc];
_saveData set ["params", _params];

if (!isNil "A3A_saveData") exitWith { ["autoStart: game selected by the setup screen meanwhile, skipped"] call AWX_fnc_log };

["autoStart: startGame %1", _saveData] call AWX_fnc_log;
// Clients close an A3U setup dialog they get after this point (AWX_fnc_setupGuard)
AWX_autoStarted = true; publicVariable "AWX_autoStarted";
[_saveData] call A3A_fnc_startGame;

// fn_setupMonitor.sqf checks A3A_saveData only before its 1 s sleep, so in the same
// iteration it may still elect an admin and send "sendData" after startGame (seen in game:
// startGame at .219, "Player is now admin, sending them the save data" at .697). For 15 s,
// close the setup dialog of whoever the monitor picked.
[] spawn {
    private _until = time + 15;
    private _closed = [];
    while { time < _until } do {
        if (!isNil "A3A_setupPlayer" && {!isNull A3A_setupPlayer} && {!(A3A_setupPlayer in _closed)}) then {
            ["serverClose"] remoteExec ["A3A_fnc_setupDialog", A3A_setupPlayer];
            _closed pushBack A3A_setupPlayer;
            ["autoStart: closed the A3U setup dialog of %1", name A3A_setupPlayer] call AWX_fnc_log;
        };
        sleep 0.5;
    };
};
