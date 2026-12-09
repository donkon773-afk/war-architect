/*
    AWX_fnc_playerFactionInit  (client, spawned by AWX_fnc_postInit)
    Player-as-faction variant (playerSide occupants | invaders). After the A3U client
    init has finished (initClientDone, fn_initClient.sqf:655), a player whose group is
    on the player side is moved to PlayerFaction.baseMarker, gets a faction loadout,
    becomes a "spawner" (A3U fn_distance.sqf spawns zones only around spawner units)
    and sees the scenario goals.
*/
if (!hasInterface) exitWith {};
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) exitWith {};

waitUntil { sleep 0.5; !isNull player && {!isNil "initClientDone"} };
if !([player] call AWX_fnc_isPlayerFactionUnit) exitWith {
    ["playerFactionInit: %1 is on %2, not on the player side %3", name player, side group player, _name] call AWX_fnc_log;
};

private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
if (_base != "" && {_base in allMapMarkers}) then {
    private _pos = getMarkerPos _base;
    private _safe = _pos findEmptyPosition [3, 80, typeOf player];
    if (_safe isEqualTo []) then { _safe = _pos };
    player setPosATL [_safe select 0, _safe select 1, 0];
} else {
    ["playerFactionInit: base marker '%1' not found", _base] call AWX_fnc_log;
};

[player] call AWX_fnc_playerFactionLoadout;
player setVariable ["spawner", true, true];
player setCaptive false;

private _sideName = ["Оккупанты", "Захватчики"] select (_name == "invaders");
private _factionName = (missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_name == "invaders"), createHashMap]) getOrDefault ["name", _sideName];
private _baseName = markerText ("Dum" + _base);
if (_baseName == "") then { _baseName = _base };
private _text = format ["Вы воюете за сторону «%1» (%2).<br/>База: %3.<br/>Повстанцами командует ИИ сценария.<br/><br/>%4",
    _sideName, _factionName, _baseName, call AWX_fnc_objectiveText];
if (([["Missions", "enabled"], 0] call AWX_fnc_cfg) == 1) then {
    _text = _text + "<br/><br/>На базе стоит офицер по заданиям (метка «Штаб: задания»): подойдите и выберите «Получить задание…».";
};
["Antistasi Architect", _text] call A3A_fnc_customHint;
["playerFactionInit: %1 ready at %2", name player, _base] call AWX_fnc_log;
