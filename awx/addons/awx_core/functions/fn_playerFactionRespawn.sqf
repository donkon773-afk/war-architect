/*
    AWX_fnc_playerFactionRespawn  (client, scheduled)
    Respawn of a player-as-faction unit; called from the A3A_fnc_onPlayerRespawn
    override instead of A3U's non-rebel branch (which strips the unit with
    A3A_fnc_dress, fn_onPlayerRespawn.sqf:248-253).

    Derived in part from Antistasi Ultimate v12.0.3 core\functions\proxy\fn_onPlayerRespawn.sqf
    (spawner handling and the fatigue / stamina / sway tail)
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Arguments: 0: <OBJECT> new unit, 1: <OBJECT> old unit
*/
params ["_newUnit", "_oldUnit"];

_oldUnit setVariable ["spawner", nil, true];
_newUnit setVariable ["spawner", true, true];

// Respawn at the forward base chosen with its "Возрождаться на этой ПБ" action (AWX_fnc_buildObjActions)
// while it stands, otherwise at the faction base (the mission respawn marker is also placed there by AWX_fnc_prelude)
private _fob = [];
if (!isNil "AWX_respawnSite") then {
    private _i = (missionNamespace getVariable ["AWX_buildPublic", []]) findIf { (_x select 0) isEqualTo AWX_respawnSite && {(_x select 1) == "fob"} && {(_x select 4) == "done"} && {alive (_x select 5)} };
    if (_i >= 0) then { _fob = (AWX_buildPublic select _i) select 2 } else { AWX_respawnSite = nil };
};
private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
if (_fob isNotEqualTo [] || {_base != "" && {_base in allMapMarkers}}) then {
    private _pos = [getMarkerPos _base, _fob] select (_fob isNotEqualTo []);
    private _safe = _pos findEmptyPosition [3, 80, typeOf _newUnit];
    if (_safe isEqualTo []) then { _safe = _pos };
    _newUnit setPosATL [_safe select 0, _safe select 1, 0];
};

if !([_newUnit] call AWX_fnc_playerFactionLoadout) then {
    _newUnit setUnitLoadout (getUnitLoadout _oldUnit);
};
_newUnit setCaptive false;

if (fatigueEnabled isEqualTo false) then {
	_newUnit enableFatigue false;
};

if (staminaEnabled isEqualTo false) then {
	_newUnit enableStamina false;
};

private _newWeaponSway = swayEnabled / 100;
_newUnit setCustomAimCoef _newWeaponSway;

["Antistasi Architect", "Вы возрождены на базе своей стороны."] call A3A_fnc_customHint;
