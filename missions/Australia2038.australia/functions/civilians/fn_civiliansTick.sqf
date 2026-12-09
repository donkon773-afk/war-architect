/*
    A38_fnc_civiliansTick — civilian population around players (server).

    Sectors within 1 km of a player get civilians in proportion to their value and
    infrastructure; far fewer while fighting goes on there. During fighting civilians
    run. A civilian killed by a side costs that side legitimacy (A38_fnc_politicsStep).
    Civilians are unarmed and never join the war.
*/
#include "..\..\a38_macros.hpp"

if (isNil "A38_CIVS") then {
    A38_CIVS = [];
    A38_CIV_CLASSES = ("getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') == 'CIV_F'} && {configName _x isKindOf 'CAManBase'}" configClasses (configFile >> "CfgVehicles")) apply { configName _x };
    A38_CIV_CLASSES = A38_CIV_CLASSES select { (toLower _x find "vr") < 0 && {(toLower _x find "driver") < 0} };
};
if (count A38_CIV_CLASSES == 0) exitWith {};

private _profile = (["A38_Profile", 1] call BIS_fnc_getParamValue) min 2;
private _cap = [8, 14, 20] select _profile;
private _attempts = [3, 5, 7] select _profile;
private _new = [2, 3, 4] select _profile;
private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };

A38_CIVS = A38_CIVS select {
    private _u = _x;
    private _keep = alive _u && {(_players findIf { (_x distance2D _u) < 1300 }) >= 0};
    if (!_keep && {alive _u}) then { deleteVehicle _u; };
    _keep
};

private _nearby = A38_SECTORS select {
    private _centre = _x select S_POS;
    (_players findIf { _x distance2D _centre < 1000 }) >= 0
};
if (count _nearby == 0) exitWith {};
private _townCap = (ceil (_cap / count _nearby)) max 2;
if (isNil "A38_CIV_CURSOR") then { A38_CIV_CURSOR = 0; };
A38_CIV_CURSOR = (A38_CIV_CURSOR + 1) mod count _nearby;
for "_i" from 0 to (count _nearby - 1) do {
    if (_attempts <= 0 || {_new <= 0} || {count A38_CIVS >= _cap}) exitWith {};
    private _x = _nearby select ((A38_CIV_CURSOR + _i) mod count _nearby);
    private _sec = _x;
    private _pos = _sec select S_POS;
    private _fight = (_sec select S_STATE) in ["FIGHTING", "CONTESTED", "SKIRMISH"];
    private _want = (round ((_sec select S_VALUE) * 1.45 * ((_sec select S_INFRA) / 100) * ([1, 0.3] select _fight))) min _townCap;
    private _have = { (_x getVariable ["A38_civSector", ""]) == (_sec select S_ID) } count A38_CIVS;
    while {_have < _want && {count A38_CIVS < _cap} && {_attempts > 0} && {_new > 0}} do {
        _attempts = _attempts - 1;
        private _p = [_pos, 20, (_sec select S_RADIUS) min 400, 1, 0, 0.5, 0, [], [_pos, _pos]] call BIS_fnc_findSafePos;
        private _away = (_players findIf { (_x distance2D _p) < 150 }) < 0;
        if (_away && {count _p >= 2} && {!surfaceIsWater _p}) then {
            private _grp = createGroup [civilian, true];
            if (!isNull _grp) then {
                private _u = _grp createUnit [selectRandom A38_CIV_CLASSES, [_p select 0, _p select 1, 0], [], 5, "NONE"];
                if (!isNull _u) then {
                _u setVariable ["A38_civSector", _sec select S_ID];
                _u addEventHandler ["Killed", {
                    params ["_unit", "_killer", "_instigator"];
                    private _who = if (isNull _instigator) then { _killer } else { _instigator };
                    if !(_who isKindOf "CAManBase") then { _who = effectiveCommander _who; };
                    private _side = [west, east, independent] find (side group _who);
                    if (_side >= 0) then {
                        if (isNil "A38_PENDING_EVENTS") then { A38_PENDING_EVENTS = []; };
                        A38_PENDING_EVENTS pushBack [A38_NOW, "CIVKILL", _unit getVariable ["A38_civSector", ""], _side, -1];
                    };
                    if (_side == SIDE_W && {!isNil "A38_WORLD_TOWNS"}) then {
                        private _responsible = if (isPlayer _who) then { _who } else { leader group _who };
                        private _uid = _who getVariable ["A38_buyer", ""];
                        if (_uid == "" && {isPlayer _responsible}) then {
                            _uid = getPlayerUID _responsible;
                            if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
                        };
                        [_unit getVariable ["A38_civSector", ""], _uid, -12, -18] call A38_fnc_sofWorldTrust;
                    };
                }];
                [_grp, _pos, (_sec select S_RADIUS) min 300] call BIS_fnc_taskPatrol;
                _grp setBehaviour (["SAFE", "CARELESS"] select _fight);
                _grp setSpeedMode (["LIMITED", "FULL"] select _fight);
                A38_CIVS pushBack _u;
                _have = _have + 1;
                _new = _new - 1;
                } else {
                    deleteGroup _grp;
                };
            };
        };
    };
};
