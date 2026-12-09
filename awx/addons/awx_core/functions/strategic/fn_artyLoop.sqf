/*
    AWX_fnc_artyLoop  (server and headless clients, scheduled; Strategic.<Side>.artillery = 1)
    Physical artillery for Occupants/Invaders. Port of tools/campaign-assets/fn_campaignArtillery.sqf:
    real pieces fire real shells (doArtilleryFire) at REPORTED contacts only, never at
    hidden true positions.

    Pieces: every local, AI-crewed vehicle with artilleryScanner = 1 of an enabled side -
    the mortars/howitzers A3U places at zones (fn_createAIOutposts.sqf:95-102,
    fn_createAIMilbase.sqf:188, fn_createAIAirplane.sqf:186-192) and any other piece.
    Skipped: A3U support routines (they set "shellType", fn_SUP_artillery.sqf:46) and
    PATCOM batteries busy with a PATCOM fire mission (PATCOM_ArtilleryBusy,
    patcom fn_artilleryFireMission.sqf:39,68); while AWX fires, the battery is marked busy.

    Contacts, every Strategic.<Side>.artilleryTick s (default 20):
    - spotters: leaders of the side's groups, targetsQuery of each hostile side with
      accuracy >= 0.5 and age <= artilleryMaxAge (45 s) - exactly the campaign rule;
    - UAVs of the side: their ground sensor targets marked "enemy".
    AWX_fnc_artyGate: piece cooldown (artilleryCooldown, 120 s), rounds per hour of the side
    (artilleryRoundsPerHour), loaded ammunition, inRangeOfArtillery, no unit friendly to the
    side within 200 m of the impact. Rounds per mission: artilleryRounds (3).
    With artilleryReplaceSupport = 1 AWX_fnc_stratApply sets A3U's ARTILLERY, MORTAR and
    HOWITZER support weights of that side to 0, so these pieces replace the support.
*/
if (!isNil "AWX_artyLoopRunning") exitWith {};
private _sides = [Occupants, Invaders] select { [_x, "artillery"] call AWX_fnc_stratEnabled };
if (_sides isEqualTo []) exitWith {};
AWX_artyLoopRunning = true;
private _tick = (([_sides select 0, "artilleryTick", 20] call AWX_fnc_stratCfg)) max 5;
private _fired = createHashMap;            // str side -> [[time, rounds], ...]
["artyLoop: started on %1 for %2", ["headless client", "server"] select isServer, _sides] call AWX_fnc_log;
while { isNil "AWX_ended" } do {
    sleep _tick;
    {
        private _side = _x;
        private _cooldown = [_side, "artilleryCooldown", 120] call AWX_fnc_stratCfg;
        private _perHour = [_side, "artilleryRoundsPerHour", 60] call AWX_fnc_stratCfg;
        private _rounds = (round ([_side, "artilleryRounds", 3] call AWX_fnc_stratCfg)) max 1;
        private _maxAge = [_side, "artilleryMaxAge", 45] call AWX_fnc_stratCfg;
        private _hostile = [teamPlayer, Occupants, Invaders] select { _x != _side && {(_side getFriend _x) < 0.6} };
        private _pieces = vehicles select {
            alive _x && {local _x} && {getNumber (configOf _x >> "artilleryScanner") == 1} && {(side group effectiveCommander _x) == _side}
            && {!isNull gunner _x} && {alive gunner _x} && {((crew _x) findIf { isPlayer _x }) < 0} && {isNil { _x getVariable "shellType" }}
            && {!((group gunner _x) getVariable ["PATCOM_ArtilleryBusy", false])} && {(abs speed _x) < 3}
        };
        if (_pieces isNotEqualTo [] && {_hostile isNotEqualTo []}) then {
            // reported contacts: [pos, age]
            private _contacts = [];
            {
                private _leader = leader _x;
                if (alive _leader && {side _x == _side} && {(_pieces findIf { (_x distance2D _leader) < 30000 }) >= 0}) then {
                    {
                        private _enemy = _x;
                        { if ((_x select 0) >= 0.5 && {(_x select 5) <= _maxAge}) then { _contacts pushBack [_x select 4, _x select 5] } } forEach (_leader targetsQuery [objNull, _enemy, "", [], _maxAge]);
                    } forEach _hostile;
                };
            } forEach groups _side;
            {
                if (alive _x && {(side group driver _x) == _side}) then {
                    { if ((_x select 1) == "ground" && {(_x select 2) == "enemy"} && {alive (_x select 0)}) then { _contacts pushBack [getPosATL (_x select 0), 0] } } forEach getSensorTargets _x;
                };
            } forEach allUnitsUAV;
            private _log = (_fired getOrDefault [str _side, []]) select { time - (_x select 0) < 3600 };
            {
                private _veh = _x;
                private _ammo = getArtilleryAmmo [_veh];
                if (_ammo isNotEqualTo [] && {_contacts isNotEqualTo []}) then {
                    private _mag = _ammo select 0;
                    private _loaded = 0;
                    { if ((_x select 0) == _mag) then { _loaded = _loaded + (_x select 2) } } forEach magazinesAllTurrets _veh;
                    private _firedHour = 0;
                    { _firedHour = _firedHour + (_x select 1) } forEach _log;
                    private _chosen = [];
                    {
                        _x params ["_pos", "_age"];
                        private _friendly = ((_pos nearEntities [["CAManBase", "LandVehicle", "StaticWeapon"], 200]) findIf { alive _x && {private _s = side group effectiveCommander _x; _s == _side || {(_side getFriend _s) >= 0.6 && {_s != civilian}}} }) >= 0;
                        private _gate = [time, _veh getVariable ["AWX_artyAt", -1], _cooldown, _firedHour, _perHour, _rounds, _loaded, _friendly, _pos inRangeOfArtillery [[_veh], _mag], _age, _maxAge] call AWX_fnc_artyGate;
                        if (_gate select 0) exitWith { _chosen = _pos };
                    } forEach _contacts;
                    if (_chosen isNotEqualTo []) then {
                        private _n = _rounds min _loaded;
                        private _group = group gunner _veh;
                        _veh setVariable ["AWX_artyAt", time];
                        _group setVariable ["PATCOM_ArtilleryBusy", true, true];
                        _veh doArtilleryFire [_chosen, _mag, _n];
                        _log pushBack [time, _n];
                        ["arty: %1 (%2) fires %3 x %4 at reported contact %5", typeOf _veh, _side, _n, _mag, _chosen] call AWX_fnc_log;
                        [_group] spawn { params ["_group"]; sleep 60; if (!isNull _group) then { _group setVariable ["PATCOM_ArtilleryBusy", false, true] } };
                    };
                };
            } forEach _pieces;
            _fired set [str _side, _log];
        };
    } forEach _sides;
};
AWX_artyLoopRunning = nil;
