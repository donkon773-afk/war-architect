/*
    Creates the full squad on the server, then joins the player's group, which
    may be local to a client. On a partial spawn, removes the staged units.
*/
params ["_player", "_classes", "_count", ["_buyer", ""], ["_exact", false]];
if (_classes isEqualTo []) exitWith {false};
private _target = group _player;
private _staging = createGroup [side _target, true];
if (isNull _staging) exitWith { false };
private _units = [];
private _pos = getPosATL _player;
for "_i" from 1 to _count do {
    private _class = if (_exact) then {_classes select ((_i - 1) mod count _classes)} else {selectRandom _classes};
    private _unit = _staging createUnit [_class, _pos, [], 8, "FORM"];
    if (!isNull _unit) then {
        _unit setSkill A38_SKILL;
        if (_buyer != "") then { _unit setVariable ["A38_buyer", _buyer, true]; };
        private _cfg = configFile >> "CfgVehicles" >> _class;
        if (getNumber (_cfg >> "attendant") == 1) then {_unit setVariable ["A38_sofRole","Медик",true];};
        if (getNumber (_cfg >> "engineer") == 1) then {_unit setVariable ["A38_sofRole","Сапёр",true];};
        _units pushBack _unit;
    };
};
if (count _units != _count || {!alive _player} || {group _player != _target}) exitWith {
    { deleteVehicle _x; } forEach _units;
    deleteGroup _staging;
    false
};
_units joinSilent _target;
true
