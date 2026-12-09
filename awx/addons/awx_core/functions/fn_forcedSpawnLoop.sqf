/*
    AWX_fnc_forcedSpawnLoop  (server, scheduled; player-as-faction only)
    A3U spawns occupant/invader zones only when rebel or other-enemy "spawner" units
    are near (fn_distance.sqf:49-51), so a player fighting FOR that side would walk
    into empty bases. Every 10 s the zones of the player side within
    PlayerFaction.forcedSpawnRange (optional, default 1500 m) of an alive player-side
    player are added to forcedSpawn.

    Only entries added here are tracked (AWX_forcedSpawnOwn) and only those are removed
    again, one copy each, so A3U's own forcedSpawn entries (attacks, artillery,
    punishments) are never touched.
*/
if (!isServer) exitWith {};
private _sideValue = call AWX_fnc_playerSideValue;
if (_sideValue == teamPlayer) exitWith {};
private _range = [["PlayerFaction", "forcedSpawnRange"], 1500] call AWX_fnc_cfg;
AWX_forcedSpawnOwn = [];

while { isNil "AWX_ended" } do {
    sleep 10;
    private _players = (allPlayers - entities "HeadlessClient_F") select { alive _x && {side group _x == _sideValue} };
    private _wanted = [];
    if (_players isNotEqualTo []) then {
        {
            private _pos = getMarkerPos _x;
            if (_players findIf { _x distance2D _pos < _range } != -1) then { _wanted pushBack _x };
        } forEach ((markersX - ["Synd_HQ"]) select { sidesX getVariable [_x, sideUnknown] == _sideValue });
    };

    private _changed = false;
    {
        if !(_x in forcedSpawn) then {
            forcedSpawn pushBack _x;
            AWX_forcedSpawnOwn pushBack _x;
            _changed = true;
        };
    } forEach _wanted;

    {
        if !(_x in _wanted) then {
            private _index = forcedSpawn find _x;
            if (_index != -1) then { forcedSpawn deleteAt _index; _changed = true };
            AWX_forcedSpawnOwn set [_forEachIndex, ""];
        };
    } forEach AWX_forcedSpawnOwn;
    AWX_forcedSpawnOwn = AWX_forcedSpawnOwn - [""];

    if (_changed) then { publicVariable "forcedSpawn" };
};
