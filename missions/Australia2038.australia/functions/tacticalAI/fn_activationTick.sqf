/*
    A38_fnc_activationTick — converts virtual formations near players into engine units and back.

    Activation radius depends on the formation type (A38_PROFILE). A physical formation
    returns to the virtual layer only when every player is 400 m beyond its radius,
    after its losses have been written back.
*/
#include "..\..\a38_macros.hpp"

private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _candidates = [];
private _started = diag_tickTime;
{
    private _f = _x;
    if (_f select F_ALIVE) then {
        private _type = _f select F_TYPE;
        private _radius = switch (true) do {
            case (_type == "AIR"): { A38_PROFILE select 4 };
            case (_type in ["INF", "GAR"]): { A38_PROFILE select 2 };
            default { A38_PROFILE select 3 };
        };
        if (_f select F_PHYS) then {
            [_forEachIndex] call A38_fnc_physSync;
            // Do not virtualise an ongoing fight or a curator's manually directed group.
            private _record = A38_PHYS findIf {(_x select PH_FID) == (_f select F_ID)};
            private _pinned = _record >= 0 && {((A38_PHYS select _record) select PH_GROUPS) findIf {
                (_x getVariable ["A38_zeusUntil", 0]) > time
            } >= 0};
            if ((_f select F_ALIVE) && {!_pinned} && {A38_NOW - (_f select F_CONTACT) > 60
                || {(_players findIf {(_x distance2D (_f select F_POS)) < _radius + 1600}) < 0}}
                && {(_players findIf { (_x distance2D (_f select F_POS)) < _radius + 600 }) < 0}) then {
                [_forEachIndex] call A38_fnc_physDespawn;
            };
        } else {
            if ((_players findIf { (_x distance2D (_f select F_POS)) < _radius }) >= 0 && {count A38_PHYS < (A38_PROFILE select 0)}) then {
                private _distance = 1e10;
                {_distance = _distance min (_x distance2D (_f select F_POS));} forEach _players;
                _candidates pushBack [_distance, _forEachIndex];
            };
        };
    };
} forEach A38_FORMATIONS;

// Spread expensive creation across ticks. Keep existing NPC counts and activation radii.
_candidates sort true;
private _created = 0;
{
    if (count A38_PHYS >= (A38_PROFILE select 0) || {_created >= 2}
        || {_created > 0 && {diag_tickTime - _started > 0.04}}) exitWith {};
    [_x select 1] call A38_fnc_physSpawn;
    _created = _created + 1;
} forEach _candidates;

if (isMultiplayer) then {
    private _groups = [];
    { _groups append (_x select PH_GROUPS); } forEach A38_PHYS;
    [_groups] call A38_fnc_physHandoff;
};
