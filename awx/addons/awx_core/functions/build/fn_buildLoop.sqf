/*
    AWX_fnc_buildLoop  (server, scheduled; from AWX_fnc_buildInit)
    Every 10 s:
    - structures whose key object is no longer alive are removed (fallback for MPKilled);
    - construction sites older than Build.siteTimeout (default 1800 s, A3U: 1200 s) are
      removed with a full refund;
    - expired or used-up drop points are deleted.
    Every 20 s, observation posts with a living observer report the hostile units they can
    see within Build.observeRadius: datalink (side reportRemoteTarget, 60 s), reveal to
    local groups of the side within 2.5 km and map markers for the side's players
    (AWX_fnc_buildSpotted). Every 300 s the structures are saved (AWX_fnc_buildSave).
*/
if (!isServer) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _tick = 0;
while { isNil "AWX_ended" } do {
    sleep 10;
    _tick = _tick + 1;

    private _timeout = [["Build", "siteTimeout"], 1800] call AWX_fnc_cfg;
    private _gone = AWX_buildSites select { (_x select 4) == "done" && {!alive (_x select 5)} };
    { [_x select 0, "destroyed"] call AWX_fnc_buildRemove } forEach _gone;
    private _stale = AWX_buildSites select { (_x select 4) == "site" && {serverTime - (_x select 10) > _timeout} };
    { [_x select 0, "expired"] call AWX_fnc_buildRemove } forEach _stale;

    private _before = count AWX_buildDrops;
    { deleteMarker (_x select 4) } forEach (AWX_buildDrops select { (_x select 2) <= serverTime || {(_x select 3) <= 0} });
    AWX_buildDrops = AWX_buildDrops select { (_x select 2) > serverTime && {(_x select 3) > 0} };
    if (count AWX_buildDrops != _before || {_tick mod 6 == 0}) then {
        { [_x] call AWX_fnc_dropMarker } forEach AWX_buildDrops;
        publicVariable "AWX_buildDrops";
    };

    if (_tick mod 2 == 0) then {
        private _radius = [["Build", "observeRadius"], 1000] call AWX_fnc_cfg;
        private _spotted = [];
        {
            if ((_x select 1) == "observation" && {(_x select 4) == "done"}) then {
                private _watchers = [];
                { _watchers append ((units _x) select { alive _x && {lifeState _x != "INCAPACITATED"} }) } forEach (_x select 7);
                if (_watchers isNotEqualTo []) then {
                    private _eye = _watchers select 0;
                    private _seen = ((_x select 2) nearEntities [["CAManBase", "LandVehicle", "Air", "Ship"], _radius]) select {
                        alive _x && {private _s = side group _x; _s != civilian && {_s != sideUnknown} && {(_side getFriend _s) < 0.6}}
                    };
                    if (count _seen > 40) then { _seen resize 40 };
                    {
                        if (([_eye, "VIEW"] checkVisibility [eyePos _eye, aimPos _x]) > 0.2) then { _spotted pushBackUnique _x };
                    } forEach _seen;
                };
            };
        } forEach AWX_buildSites;
        {
            private _target = _x;
            _side reportRemoteTarget [_target, 60];
            { if (local _x && {side _x == _side} && {!isNull leader _x} && {((leader _x) distance2D _target) < 2500}) then { _x reveal [_target, 2] } } forEach allGroups;
        } forEach _spotted;
        if (_spotted isNotEqualTo [] || {!isNil "AWX_buildSpottedShown"}) then {
            if (_spotted isEqualTo []) then { AWX_buildSpottedShown = nil } else { AWX_buildSpottedShown = true };
            [_spotted apply { [getPosATL _x, getText (configOf _x >> "displayName")] }] remoteExecCall ["AWX_fnc_buildSpotted", _side];
        };
    };

    if (_tick mod 30 == 0) then { ["save"] call AWX_fnc_buildSave };
};
