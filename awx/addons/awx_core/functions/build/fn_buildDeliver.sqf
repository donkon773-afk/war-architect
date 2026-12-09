/*
    AWX_fnc_buildDeliver  (server, scheduled; from AWX_fnc_buildProduce)
    Spawns an accepted order.
    vehicle: empty, next to the building (on the pad for helicopters, in front of the
             hangar for planes), A3A_fnc_AIVEHinit with the side and the "attack" pool.
    unit / squad: A3A_fnc_spawnGroup next to the barracks, A3A_fnc_NATOinit;
             "join" joins the player's group (at most 16 members, the rest defends),
             "defend" defends the building area, "drop" jumps over the drop point at
             Build.dropAltitude in parachutes and defends the landing zone.

    Arguments: kind, payload, unit types, mode, building, structure id, player, side, drop position
*/
params ["_kind", "_payload", "_units", "_mode", "_key", "_type", "_caller", "_side", "_dropPos"];

if (_kind == "vehicle") exitWith {
    private _spot = call {
        if (_type == "helipad") exitWith { getPosATL _key };
        if (_type == "hangar") exitWith { _key getRelPos [35, 0] };
        _key getRelPos [18, 180]
    };
    private _free = _spot findEmptyPosition [0, 60, _payload];
    if (_free isEqualTo []) then { _free = _spot };
    private _veh = createVehicle [_payload, _free, [], 0, "NONE"];
    _veh setDir getDir _key;
    [_veh, _side, "attack"] call A3A_fnc_AIVEHinit;
    AWX_buildProduced pushBack _veh;
    ["Заказ", format ["%1 ждёт у постройки (квадрат %2).", getText (configOf _veh >> "displayName"), mapGridPosition _veh]] remoteExecCall ["A3A_fnc_customHint", _caller];
};

private _spawnPos = (getPosATL _key) findEmptyPosition [6, 50, "CAManBase"];
if (_spawnPos isEqualTo []) then { _spawnPos = _key getRelPos [12, 180] };
if (_mode == "drop") then { _spawnPos = [(_dropPos select 0) + 200, (_dropPos select 1) + 200, 0] };
private _g = [_spawnPos, _side, _units] call A3A_fnc_spawnGroup;
{ [_x, "", false, "attack"] call A3A_fnc_NATOinit } forEach units _g;
AWX_buildProduced append units _g;

if (_mode == "join" && {alive _caller} && {(count units group _caller) + (count units _g) <= 16}) exitWith {
    (units _g) joinSilent (group _caller);
    deleteGroup _g;
};
if (_mode == "drop") exitWith {
    private _alt = [["Build", "dropAltitude"], 350] call AWX_fnc_cfg;
    {
        private _p = [(_dropPos select 0) + random 80 - 40, (_dropPos select 1) + random 80 - 40, _alt + _forEachIndex * 15];
        private _chute = createVehicle ["NonSteerable_Parachute_F", _p, [], 0, "FLY"];
        _chute setPosATL _p;
        _x moveInDriver _chute;
    } forEach units _g;
    sleep 45;
    [_g, _dropPos] call BIS_fnc_taskDefend;
    ["Заказ", format ["Десант высажен на точку сброса в квадрате %1.", mapGridPosition _dropPos]] remoteExecCall ["A3A_fnc_customHint", _caller];
};
[_g, getPosATL _key] call BIS_fnc_taskDefend;
