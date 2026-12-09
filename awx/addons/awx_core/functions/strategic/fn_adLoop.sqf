/*
    AWX_fnc_adLoop  (server and headless clients, scheduled; from AWX_fnc_stratInit)
    Neural air defence for Occupant and Invader assets (Strategic.<Side>.airDefense = 1).
    Port of tools/campaign-assets/fn_campaignAirDefense.sqf (+ fn_campaignSensors.sqf),
    adapted to A3U: the assets are whatever A3U spawns (vehicleRadar/vehicleSam pairs of
    fn_createAIMilbase.sqf:33-90 and fn_createAIAirplane.sqf, vehiclesAA, staticAA), not
    derived NeroAD_V_* classes; each machine controls only its local vehicles.

    Every 0.5 s:
    1. Radars (local): emit unless silenced by an anti-radiation threat, take the air
       tracks their own active radar holds (hostile by AWX_fnc_adIFF, inside the radar
       range, terrain line of sight) and publish a frame
       AWX_adFrame = [serverTime, side, range, tracks] (global, at most every 2 s or on change);
       tracks are shared with the side's data link (reportRemoteTarget/confirmSensorTarget).
    2. Launchers (local, AI-crewed): candidates are
       - air targets the launcher sees itself within min(visualRange, weapon range), 4 km by default;
       - tracks of own-side radars within radarLink whose frame is fresh (AWX_fnc_adGate):
         these are authorized up to the real missile range (AWX_fnc_adClass).
       Strategic missiles (AWX_cruise radar proxies) have priority, then the nearest target.
       The crew is turned on the target (reveal 4, doTarget, doWatch); SAMs fire through
       AWX_fnc_adEngage at once, guns get doFire inside their range.
    The Fired handler (AWX_fnc_adFired) enforces the envelope for native AI fire as well.
    3. Native A3U cruise missiles (CRUISEMISSILE support, fn_SUP_cruiseMissileRoutine.sqf:9)
       get a radar proxy when Strategic.interceptNative = 1, so they can be shot down.
*/
if (!isNil "AWX_adLoopRunning") exitWith {};
private _sides = [Occupants, Invaders] select { [_x, "airDefense"] call AWX_fnc_stratEnabled };
if (_sides isEqualTo []) exitWith {};
AWX_adLoopRunning = true;
if (isNil "AWX_adMissiles") then { AWX_adMissiles = [] };
private _settings = createHashMap;     // str side -> [visualRange, radarLink, radarRange cap, missile range cap]
{
    _settings set [str _x, [
        ([_x, "visualRange", 4000] call AWX_fnc_stratCfg) max 500,
        ([_x, "radarLink", 3000] call AWX_fnc_stratCfg) max 100,
        ([_x, "radarRange", 16000] call AWX_fnc_stratCfg) max 1000,
        ([_x, "missileRangeCap", 0] call AWX_fnc_stratCfg) max 0
    ]];
} forEach _sides;
private _interceptNative = ([["Strategic", "interceptNative"], 1] call AWX_fnc_cfg) == 1;
["adLoop: started on %1 for %2, settings %3", ["headless client", "server"] select isServer, _sides, _settings] call AWX_fnc_log;

private _all = [];
private _scanAt = -10;
while { isNil "AWX_ended" } do {
    if (time - _scanAt >= 2) then {
        _scanAt = time;
        _all = vehicles select {
            alive _x && {!(_x isKindOf "Air")} && {!(_x isKindOf "CAManBase")} && {(side group effectiveCommander _x) in _sides} && {(([_x] call AWX_fnc_adClass) select 0) != ""}
        };
        { [_x] call AWX_fnc_adInitVehicle } forEach (_all select { !(_x getVariable ["AWX_adInit", false]) });
        if (_interceptNative) then {
            {
                _x setVariable ["AWX_nativeHooked", true];
                _x addEventHandler ["Fired", {
                    params ["_launcher", "", "", "", "_ammo", "", "_p"];
                    if (isNull _p || {!local _p} || {getText (configFile >> "CfgAmmo" >> _ammo >> "simulation") != "shotMissile"}) exitWith {};
                    [_p, _launcher, side group effectiveCommander _launcher, false] spawn AWX_fnc_cruiseTrack;
                }];
            } forEach (vehicles select { typeOf _x == "B_Ship_MRLS_01_F" && {!(_x getVariable ["AWX_nativeHooked", false])} && {isNil {_x getVariable "AWX_stratKind"}} });
        };
    };
    private _now = serverTime;

    // 1. radars
    {
        private _v = _x;
        private _info = [_v] call AWX_fnc_adClass;
        if ((_info select 0) == "RADAR" && {local _v} && {alive _v}) then {
            private _side = side group effectiveCommander _v;
            (_settings getOrDefault [str _side, [4000, 3000, 16000, 0]]) params ["_visual", "_link", "_radarCap", "_missileCap"];
            private _range = (_info select 1) min _radarCap;
            private _controlled = ((crew _v) findIf { isPlayer _x }) >= 0;
            _v setVehicleReportRemoteTargets true;
            if (!_controlled) then { _v setVehicleRadar ([2, 1] select (time >= (_v getVariable ["AWX_radarSilentUntil", 0]))) };
            private _tracks = [];
            if (isVehicleRadarOn _v) then {
                private _eye = (getPosASL _v) vectorAdd [0, 0, 3];
                {
                    _x params ["_t", "_kind", "_relation", "_sources"];
                    if (_kind == "air" && {"activeradar" in _sources} && {_relation != "friendly"} && {alive _t} && {(_v distance _t) <= _range} && {[_side, _t] call AWX_fnc_adIFF} && {!(terrainIntersectASL [_eye, getPosASL _t])}) then { _tracks pushBack _t };
                } forEach getSensorTargets _v;
            };
            private _last = _v getVariable ["AWX_adFrame", [-100, sideUnknown, 0, []]];
            if ((_last select 3) isNotEqualTo _tracks || {(_last select 1) != _side} || {_now - (_last select 0) >= 2}) then {
                _v setVariable ["AWX_adFrame", [_now, _side, _range, _tracks], true];
            };
            { _side reportRemoteTarget [_x, 10]; _x confirmSensorTarget [_side, true] } forEach _tracks;
            if (_tracks isNotEqualTo [] && {!_controlled}) then { { if (local _x) then { _x reveal [_tracks select 0, 4]; _x doWatch (_tracks select 0) } } forEach crew _v };
        };
    } forEach _all;
    private _radars = _all select { alive _x && {(([_x] call AWX_fnc_adClass) select 0) == "RADAR"} && {_now - ((_x getVariable ["AWX_adFrame", [-100]]) select 0) <= 4} };

    // 2. launchers
    {
        private _v = _x;
        private _info = [_v] call AWX_fnc_adClass;
        _info params ["_cat", "", "_mRange", "_gRange"];
        if (_cat in ["SAM", "AAA"] && {local _v} && {alive _v} && {canFire _v}) then {
            private _side = side group effectiveCommander _v;
            (_settings getOrDefault [str _side, [4000, 3000, 16000, 0]]) params ["_visual", "_link", "_radarCap", "_missileCap"];
            private _isMissile = _cat == "SAM" && {_mRange > 0};
            private _weaponRange = if (_isMissile) then { if (_missileCap > 0) then { _mRange min _missileCap } else { _mRange } } else { _gRange };
            _v setVariable ["AWX_adSide", _side];
            _v setVariable ["AWX_adVisualRange", _visual min _weaponRange];
            _v setVariable ["AWX_adAhead", _info select 4];
            private _controlled = ((crew _v) findIf { isPlayer _x }) >= 0 || {unitIsUAV _v && {!isAutonomous _v}};
            private _eye = (getPosASL _v) vectorAdd [0, 0, 2.5];
            private _candidates = [];       // [distance, target, radar, radar-supported]
            {
                if (alive _x && {!(_x isKindOf "ParachuteBase")} && {!isTouchingGround _x} && {[_side, _x] call AWX_fnc_adIFF} && {([_v, "VIEW", _x] checkVisibility [_eye, getPosASL _x]) > 0.2}) then {
                    _candidates pushBack [_v distance _x, _x, objNull, false];
                };
            } forEach (_v nearEntities [["Air"], _visual min _weaponRange]);
            private _authorized = [];
            {
                private _radar = _x;
                (_radar getVariable ["AWX_adFrame", [-100, sideUnknown, 0, []]]) params ["_at", "_rSide", "_rRange", "_tracks"];
                private _rDist = _v distance _radar;
                {
                    private _t = _x;
                    if (alive _t) then {
                        private _gate = [_visual, _weaponRange, _v distance _t, false, true, _rSide == _side, _now - _at, _rDist, _link, _rRange, _radar distance _t, true] call AWX_fnc_adGate;
                        if ((_gate select 0) && {_gate select 1}) then {
                            _authorized pushBack [_t, _radar, _at];
                            _candidates pushBack [_v distance _t, _t, _radar, true];
                        };
                    };
                } forEach _tracks;
            } forEach (_radars select { (_v distance _x) <= _link });
            // Unknown IFF is not permission to fire on an allied vehicle
            _candidates = _candidates select { [_side, _x select 1] call AWX_fnc_adIFF };
            _v setVariable ["AWX_adAuthorized", _authorized];

            private _old = _v getVariable ["AWX_adTarget", objNull];
            private _chosen = [];
            if (_candidates isNotEqualTo []) then {
                private _rank = [];
                { _rank pushBack [(_x select 0) - (if ((_x select 1) getVariable ["AWX_cruise", false]) then { 100000 } else { 0 }), _forEachIndex] } forEach _candidates;
                _rank sort true;
                _chosen = _candidates select ((_rank select 0) select 1);
                private _same = _candidates findIf { (_x select 1) == _old };
                if (_same >= 0 && {!((_chosen select 1) getVariable ["AWX_cruise", false])}) then { _chosen = _candidates select _same };
                private _supported = _candidates findIf { (_x select 1) == (_chosen select 1) && {_x select 3} };
                if (_supported >= 0) then { _chosen = _candidates select _supported };
            };
            _v setVariable ["AWX_adRadarSupported", _chosen isNotEqualTo [] && {_chosen select 3}];

            if (!_controlled) then {
                if (_chosen isNotEqualTo []) then {
                    _chosen params ["_range", "_target", "_radar", "_external"];
                    _v setVariable ["AWX_adTarget", _target];
                    if (_target != _old || {time - (_v getVariable ["AWX_adAimAt2", -10]) > 2}) then {
                        _v setVariable ["AWX_adAimAt2", time];
                        { if (alive _x && {local _x}) then { _x reveal [_target, 4]; _x doTarget _target; _x doWatch _target } } forEach crew _v;
                    };
                    private _limit = if (_external) then { _weaponRange } else { _visual min _weaponRange };
                    if (_range <= _limit) then {
                        if (_isMissile) then { [_v, _target, _limit, _external] call AWX_fnc_adEngage };
                        if (_gRange > 0 && {_range <= _gRange} && {time - (_v getVariable ["AWX_adGunAt", -10]) >= 1}) then {
                            _v setVariable ["AWX_adGunAt", time];
                            { if (alive _x && {local _x}) then { _x doFire _target } } forEach crew _v;
                        };
                    };
                } else {
                    if (!isNull _old) then {
                        _v setVariable ["AWX_adTarget", objNull];
                        { if (local _x) then { _x doWatch objNull } } forEach crew _v;
                    };
                };
            };
        };
    } forEach _all;
    sleep 0.5;
};
AWX_adLoopRunning = nil;
