/* Server. Attach the saved living role slots to this human's group without replenishing casualties. */
params ["_unit", "_uid"];
if (!isServer || {isRemoteExecuted} || {isNull _unit} || {!alive _unit} || {!isPlayer _unit}) exitWith { false };
if !(_unit getVariable ["A38_sofReady", false]) exitWith { false };
if (_unit getVariable ["A38_sofTeamAttached", false]) exitWith { true };
private _profiles = A38_EXT getOrDefault ["SOF", []];
private _i = _profiles findIf { (_x select 0) == _uid };
if (_i < 0) exitWith { false };
private _row = _profiles select _i;
private _roster = _row select 3;
private _target = group _unit;
if (isNull _target || {side _target != west}) exitWith { false };
private _mixed = (units _target findIf {
    _x != _unit && {isPlayer _x || {(_x getVariable ["A38_fid", ""]) != ""}}
}) >= 0;
if (_mixed) then {
    private _own = createGroup [west, true];
    if (!isNull _own) then {
        [_unit] joinSilent _own;
        _target = group _unit;
        _mixed = _target != _own;
    };
};
if (_mixed) exitWith { false };
private _existing = allUnits select { alive _x && {(_x getVariable ["A38_sofUid", ""]) == _uid} };
private _retained = [];
private _new = [];
private _staging = grpNull;
private _failed = false;
{
    _x params ["_role", "_class", "_alive"];
    if (_alive && {!_failed}) then {
        private _slot = _forEachIndex;
        private _j = _existing findIf { (_x getVariable ["A38_sofSlot", -1]) == _slot };
        if (_j >= 0) then {
            _retained pushBack (_existing select _j);
        } else {
            if (isNull _staging) then { _staging = createGroup [west, true]; };
            private _usable = if (isClass (configFile >> "CfgVehicles" >> _class) && {_class isKindOf "CAManBase"}) then { _class } else { "B_recon_F" };
            private _member = if (isNull _staging) then { objNull } else { _staging createUnit [_usable, getPosATL _unit, [], 12, "FORM"] };
            if (isNull _member) then { _failed = true; } else {
                _member setSkill (A38_SKILL max 0.65);
                _member setVariable ["A38_sofUid", _uid, true];
                _member setVariable ["A38_sofSlot", _slot, true];
                _member setVariable ["A38_sofRole", _role, true];
                // The deputy of the GUR group is a character of the story. setName is local: the player's
                // machine takes the name from A38_sofName (A38_fnc_sofActClient), MACS reads it here.
                if ((_row select 1) == "UA" && {_role == "Заместитель командира"}) then {
                    _member setName ["Андрей Кравец", "Андрей", "Кравец"];
                    _member setVariable ["A38_sofName", "Андрей Кравец", true];
                };
                _member addMPEventHandler ["MPKilled", {
                    if (isServer) then { [_this select 0] call A38_SOF_RECORD_LOSS; };
                }];
                _new pushBack _member;
            };
        };
    };
} forEach _roster;
if (_failed || {!alive _unit} || {group _unit != _target}) exitWith {
    { deleteVehicle _x; } forEach _new;
    if (!isNull _staging) then { deleteGroup _staging; };
    false
};
private _team = _retained + _new;
{ if (group _x != _target) then { [_x] joinSilent _target; }; } forEach _team;
if (local _target) then {
    _target selectLeader _unit;
} else {
    [_unit, _row select 1, _row select 2, false, true] remoteExec ["A38_fnc_sofApply", _unit];
};
_unit setVariable ["A38_sofTeamAttached", true];
[format [["Группа ССО под вашим командованием. В строю %1 из 9.", "Группа «Оберег» под вашим командованием. В строю %1 из 9."] select ((_row select 1) == "UA"), count _team]] remoteExecCall ["A38_fnc_playerMessage", _unit];
["SOF", ["Sergeant group attached: %1 living role slots", count _team]] call A38_fnc_log;
true
