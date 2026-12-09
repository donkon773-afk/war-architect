/*
    AWX_fnc_missionGenerate  (server)
    Builds the offers of the officer NPC: up to Missions.offers, one per enabled kind in turn,
    each with a different target taken at random from the 6 nearest candidates to the base.
    capture needs Build.enabled and Build.capture (the flag action), delivery needs an own zone
    1.5 km or more away (or a finished forward base). Targets already used by an active mission
    are skipped. Stores AWX_missionOffers / AWX_missionOffersAt.

    Return: <ARRAY> of [id, kind, marker, label, position, reward, need, distance]
*/
if (!isServer) exitWith { [] };
private _side = call AWX_fnc_playerSideValue;
([_side] call AWX_fnc_missionTargets) params ["_enemy", "_own"];
private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
private _basePos = if (_base != "" && {_base in allMapMarkers}) then { getMarkerPos _base } else { getMarkerPos "Synd_HQ" };
_enemy = [_enemy, [], { _x select 3 }, "ASCEND"] call BIS_fnc_sortBy;
_own = [_own, [], { _x select 3 }, "ASCEND"] call BIS_fnc_sortBy;
{
    _x params ["_id", "_type", "_pos", "", "_state", "_key"];
    if (_type == "fob" && {_state == "done"} && {alive _key}) then { _own pushBack ["", _pos, "ПБ", _basePos distance2D _pos] };
} forEach (missionNamespace getVariable ["AWX_buildPublic", []]);

private _tier = missionNamespace getVariable ["tierWar", 1];
private _mul = [["Missions", "rewardMul"], 1] call AWX_fnc_cfg;
private _want = round ([["Missions", "offers"], 4] call AWX_fnc_cfg);
private _captureOk = ([["Build", "enabled"], 0] call AWX_fnc_cfg) == 1 && {([["Build", "capture"], 1] call AWX_fnc_cfg) == 1};
private _taken = (missionNamespace getVariable ["AWX_missionList", []]) apply { [_x get "type", _x get "marker", _x get "pos"] call AWX_fnc_missionKey };
private _far = _own select { (_x select 3) >= 1500 };

private _types = (call AWX_fnc_missionTypes) select { ([_x select 0, "enabled"] call AWX_fnc_missionTypeCfg) == 1 };
_types = _types select {
    private _t = _x select 0;
    call {
        if (_t == "capture") exitWith { _captureOk && {_enemy isNotEqualTo []} };
        if (_t == "delivery") exitWith { _far isNotEqualTo [] };
        _enemy isNotEqualTo []
    }
};

private _offers = [];
private _used = [];
private _round = 0;
while { count _offers < _want && {_types isNotEqualTo []} && {_round < 4} } do {
    {
        if (count _offers >= _want) exitWith {};
        private _type = _x select 0;
        private _pool = if (_type == "delivery") then { _far } else { _enemy };
        _pool = _pool select {
            private _k = [_type, _x select 0, _x select 1] call AWX_fnc_missionKey;
            !(_k in _taken) && {!(_k in _used)}
        };
        if (_pool isNotEqualTo []) then {
            private _row = selectRandom (_pool select [0, 6]);
            _row params ["_marker", "_pos", "_kind", "_dist"];
            _used pushBack ([_type, _marker, _pos] call AWX_fnc_missionKey);
            private _label = if (_marker == "") then { format ["Передовая база (%1)", mapGridPosition _pos] } else { [_marker] call AWX_fnc_missionLabel };
            private _need = call {
                if (_type == "recon") exitWith { [["Missions", "reconSeconds"], 30] call AWX_fnc_cfg };
                if (_type == "hunt") exitWith { round (([["Missions", "huntKills"], 8] call AWX_fnc_cfg) + floor (_tier / 2)) };
                0
            };
            private _reward = [[_type, "reward"] call AWX_fnc_missionTypeCfg, _dist, _tier, _mul] call AWX_fnc_missionReward;
            AWX_missionOfferId = AWX_missionOfferId + 1;
            _offers pushBack [AWX_missionOfferId, _type, _marker, _label, _pos, _reward, _need, _dist];
        };
    } forEach _types;
    _round = _round + 1;
};
AWX_missionOffers = _offers;
AWX_missionOffersAt = serverTime;
["missions: %1 offers (%2 hostile, %3 own/far zones)", count _offers, count _enemy, count _far] call AWX_fnc_log;
_offers
