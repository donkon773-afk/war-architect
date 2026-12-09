/*
    AWX_fnc_rebelAILoop  (server, scheduled; RebelAI.enabled = 1)
    The rebels' commander when humans play another side (doc section 7).

    Every RebelAI.tick seconds (default 120):
    1. cleanup: dead squads are deleted; attack squads whose target was taken are re-tasked
    2. recruit: while fewer than RebelAI.maxSquads (default 6) squads exist and rebel HR /
       money allow, one squad of RebelAI.squadSize (default 8) is spawned at a rebel zone
       (AWX_fnc_rebelAISpawnSquad); round(maxSquads x RebelAI.attackShare) of them attack,
       the rest defend
    3. attack squads get a SAD waypoint on AWX_fnc_rebelAITarget, spawning at the rebel zone
       nearest to that target; defenders patrol a rebel zone (SAD, then CYCLE)
    4. capture: when an attack squad is inside its target zone, A3A_fnc_zoneCheck is
       queued for the defender side; the zoneCheck override lets AWX rebel AI capture
       (AWX_fnc_rebelAICanCapture), which runs A3A_fnc_markerChange for teamPlayer

    Three-tier command (ThreeTier.enabled and Jev-Luna loaded, AWX_cmdActive): the squads are
    recruited the same way, but handed to Jev-Luna (AWX_fnc_cmdRegister, role "cmd") that gives
    their orders: steps 1 (re-tasking) and 3 (waypoints) are skipped, and step 4 checks the
    nearest hostile zone around every squad.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_rebelAIRunning") exitWith {};
AWX_rebelAIRunning = true;

private _tick = ([["RebelAI", "tick"], 120] call AWX_fnc_cfg) max 15;
private _maxSquads = (round ([["RebelAI", "maxSquads"], 6] call AWX_fnc_cfg)) max 0;
private _attackShare = (([["RebelAI", "attackShare"], 0.6] call AWX_fnc_cfg) max 0) min 1;
private _maxAttackers = round (_maxSquads * _attackShare);
AWX_rebelAIGroups = [];          // [group, role "attack"|"defend"|"cmd", marker]

["rebelAI: started, tick %1 s, max %2 squads (%3 attack), three-tier command %4", _tick, _maxSquads, _maxAttackers, missionNamespace getVariable ["AWX_cmdActive", false]] call AWX_fnc_log;

private _fnc_setOrder = {
    params ["_group", "_marker", "_attack"];
    for "_i" from count waypoints _group - 1 to 0 step -1 do { deleteWaypoint [_group, _i] };
    private _pos = getMarkerPos _marker;
    private _wp = _group addWaypoint [_pos, 50];
    _wp setWaypointType "SAD";
    _wp setWaypointBehaviour "AWARE";
    _wp setWaypointCombatMode "RED";
    _wp setWaypointSpeed (["NORMAL", "FULL"] select _attack);
    if (!_attack) then {
        private _wp2 = _group addWaypoint [_pos, (([_marker] call A3A_fnc_sizeMarker) max 50)];
        _wp2 setWaypointType "MOVE";
        private _wp3 = _group addWaypoint [_pos, 30];
        _wp3 setWaypointType "CYCLE";
    };
    _group setCurrentWaypoint [_group, 0];
};

private _fnc_nearestRebelZone = {
    params ["_pos"];
    private _zones = markersX select { sidesX getVariable [_x, sideUnknown] == teamPlayer };
    if (_zones isEqualTo []) exitWith { "Synd_HQ" };
    private _best = _zones select 0;
    { if (getMarkerPos _x distance2D _pos < getMarkerPos _best distance2D _pos) then { _best = _x } } forEach _zones;
    _best
};

// the hostile zone a squad stands in, "" when none
private _fnc_zoneUnder = {
    params ["_group"];
    private _lead = leader _group;
    private _found = "";
    {
        private _list = missionNamespace getVariable [_x, []];
        {
            if (_found == "" && {sidesX getVariable [_x, sideUnknown] != teamPlayer} && {sidesX getVariable [_x, sideUnknown] != sideUnknown}
                && {_lead distance2D getMarkerPos _x <= ((([_x] call A3A_fnc_sizeMarker) * 1.2) max 100)}) then { _found = _x };
        } forEach _list;
    } forEach ["airportsX", "resourcesX", "factories", "outposts", "seaports", "milbases"];
    _found
};

while { isNil "AWX_ended" } do {
    sleep _tick;
    if (!isNil "AWX_ended") exitWith {};
    private _cmd = missionNamespace getVariable ["AWX_cmdActive", false];

    // 1. cleanup and re-tasking
    {
        _x params ["_group", "_role", "_marker"];
        if (isNull _group || {(units _group) findIf { alive _x } == -1}) then {
            if (!isNull _group) then { deleteGroup _group };
            AWX_rebelAIGroups set [_forEachIndex, []];
            continue;
        };
        if (_role == "attack" && {sidesX getVariable [_marker, sideUnknown] == teamPlayer}) then {
            ["rebelAI: %1 took %2", groupId _group, _marker] call AWX_fnc_log;
            private _targets = AWX_rebelAIGroups select { count _x == 3 && {(_x select 1) == "attack"} } apply { _x select 2 };
            private _next = [_targets] call AWX_fnc_rebelAITarget;
            if (_next == "") then {
                _x set [1, "defend"];
                [_group, _marker, false] call _fnc_setOrder;
            } else {
                _x set [2, _next];
                [_group, _next, true] call _fnc_setOrder;
            };
        };
    } forEach AWX_rebelAIGroups;
    AWX_rebelAIGroups = AWX_rebelAIGroups select { _x isNotEqualTo [] };

    // 2. + 3. recruit and order
    private _rebelZones = markersX select { sidesX getVariable [_x, sideUnknown] == teamPlayer };
    private _stop = false;
    while { !_stop && {count AWX_rebelAIGroups < _maxSquads} } do {
        if (_cmd) then {
            // three-tier command: spawn at a rebel zone, Jev-Luna gives the orders
            private _spawnAt = selectRandom (_rebelZones + ["Synd_HQ"]);
            private _group = [_spawnAt] call AWX_fnc_rebelAISpawnSquad;
            if (isNull _group) then {
                _stop = true;                  // not affordable this tick
            } else {
                [_group] call AWX_fnc_cmdRegister;
                AWX_rebelAIGroups pushBack [_group, "cmd", ""];
                ["rebelAI: %1 -> Jev-Luna (spawned at %2)", groupId _group, _spawnAt] call AWX_fnc_log;
                sleep 2;
            };
        } else {
            private _attackers = { (_x select 1) == "attack" } count AWX_rebelAIGroups;
            private _attack = _attackers < _maxAttackers;
            private _target = "";
            private _spawnAt = "Synd_HQ";
            if (_attack) then {
                _target = [AWX_rebelAIGroups apply { _x select 2 }] call AWX_fnc_rebelAITarget;
                if (_target == "") then { _attack = false } else { _spawnAt = [getMarkerPos _target] call _fnc_nearestRebelZone };
            };
            if (!_attack) then {
                private _defended = AWX_rebelAIGroups select { (_x select 1) == "defend" } apply { _x select 2 };
                private _free = (_rebelZones - _defended) - ["Synd_HQ"];
                _target = if (_free isNotEqualTo []) then { selectRandom _free } else { if (_rebelZones isNotEqualTo []) then { selectRandom _rebelZones } else { "Synd_HQ" } };
                _spawnAt = _target;
            };
            private _group = [_spawnAt] call AWX_fnc_rebelAISpawnSquad;
            if (isNull _group) then {
                _stop = true;                  // not affordable this tick
            } else {
                [_group, _target, _attack] call _fnc_setOrder;
                AWX_rebelAIGroups pushBack [_group, ["defend", "attack"] select _attack, _target];
                ["rebelAI: %1 -> %2 %3", groupId _group, ["defend", "attack"] select _attack, _target] call AWX_fnc_log;
                sleep 2;
            };
        };
    };

    // 4. capture checks
    {
        _x params ["_group", "_role", "_marker"];
        if (_role == "cmd") then {
            private _zone = [_group] call _fnc_zoneUnder;
            if (_zone != "" && {[_zone] call AWX_fnc_rebelAICanCapture}) then { [_zone, sidesX getVariable [_zone, sideUnknown]] spawn A3A_fnc_zoneCheck };
            continue;
        };
        if (_role != "attack") then { continue };
        private _side = sidesX getVariable [_marker, sideUnknown];
        if (_side == teamPlayer || {_side == sideUnknown}) then { continue };
        if ([_marker] call AWX_fnc_rebelAICanCapture) then {
            [_marker, _side] spawn A3A_fnc_zoneCheck;
        };
    } forEach AWX_rebelAIGroups;
};
AWX_rebelAIRunning = nil;
