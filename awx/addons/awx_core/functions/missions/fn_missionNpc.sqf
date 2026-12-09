/*
    AWX_fnc_missionNpc  (server, scheduled: A3A_fnc_spawnGroup sleeps)
    The officer NPC who hands out missions to the player side. Created on the faction's
    "unitOfficial" loadout (A3U template; class fallback B_officer_F / O_officer_F) 15-70 m from
    the base marker on level ground, invulnerable, frozen, captive (nobody shoots at him), with a
    map marker. The action "Получить задание…" is added on every client, JIP included, by
    AWX_fnc_missionNpcActions. Called again every 30 s by AWX_fnc_missionLoop: a missing or dead
    officer is replaced.

    Return: <OBJECT> the officer, objNull when the base marker is missing
*/
if (!isServer) exitWith { objNull };
private _npc = missionNamespace getVariable ["AWX_missionNpcObj", objNull];
if (!isNull _npc && {alive _npc}) exitWith { _npc };
if (!isNull _npc) then { deleteVehicle _npc };

private _side = call AWX_fnc_playerSideValue;
private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
if (_base == "" || {!(_base in allMapMarkers)}) exitWith { objNull };
private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
private _type = _faction getOrDefault ["unitOfficial", ""];
if !(_type isEqualType "" && {_type != ""}) then { _type = ["B_officer_F", "O_officer_F"] select (_side == east) };

private _center = getMarkerPos _base;
private _spot = [_center, 15, 70, 3, 0, 0.3, 0, [], [_center, _center]] call BIS_fnc_findSafePos;
private _pos = [_spot select 0, _spot select 1, 0];
private _group = [_pos, _side, [_type]] call A3A_fnc_spawnGroup;
if (isNull _group || {(units _group) isEqualTo []}) exitWith { ["missions: officer NPC could not be created (%1)", _type] call AWX_fnc_log; objNull };
_npc = (units _group) select 0;
_group setGroupIdGlobal ["Штаб"];
_npc allowDamage false;
_npc setCaptive true;
_npc setDir (_pos getDir _center);
{ _npc disableAI _x } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET", "FSM"];
_npc setUnitPos "UP";
_npc setVariable ["AWX_missionNpc", true, true];
[_npc, "STAND", "ASIS"] call BIS_fnc_ambientAnim;

private _m = "AWX_missionNpc_marker";
if (_m in allMapMarkers) then { deleteMarker _m };
createMarker [_m, getPosATL _npc];
_m setMarkerType (["o_hq", "b_hq"] select (_side == west));
_m setMarkerColor (["ColorEAST", "ColorWEST"] select (_side == west));
_m setMarkerText "Штаб: задания";

AWX_missionNpcObj = _npc;
publicVariable "AWX_missionNpcObj";
[_npc] remoteExec ["AWX_fnc_missionNpcActions", 0, _npc];
["missions: officer %1 (%2) at %3", name _npc, _type, mapGridPosition _npc] call AWX_fnc_log;
_npc
