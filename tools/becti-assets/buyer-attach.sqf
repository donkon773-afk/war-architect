params ["_buyer", "_group"];
if (!isServer || {isNull _buyer} || {!isPlayer _buyer} || {!alive _buyer} || {isNull _group}) exitWith {false};
private _uid = getPlayerUID _buyer;
if (_uid == "" || {side group _buyer != side _group} || {_group getVariable ["WA_BECTI_ownerUID", ""] != _uid}) exitWith {false};
if (_group getVariable ["WA_BECTI_hcCommander", objNull] isEqualTo _buyer && {groupOwner _group == owner _buyer}) exitWith {true};

private _logic = _buyer getVariable ["WA_BECTI_hcLogic", objNull];
if (isNull _logic) then {
    private _logics = createGroup [sideLogic, true];
    _logic = _logics createUnit ["HighCommand", [0, 0, 0], [], 0, "NONE"];
    if (!isNull _logic) then {
        _logic setVariable ["addAllGroups", false, true];
        _logic setVariable ["chainofcommand", false, true];
        _logic synchronizeObjectsAdd [_buyer];
        _buyer setVariable ["WA_BECTI_hcLogic", _logic, true];
    };
};
if (isNull _logic) exitWith {false};

private _ownershipTransferred = groupOwner _group == owner _buyer;
if (!_ownershipTransferred) then {
    _ownershipTransferred = _group setGroupOwner (owner _buyer);
};
if (!_ownershipTransferred) exitWith {
    diag_log format ["[WarArchitect BECTI CREW] High Command locality transfer failed group=%1", groupId _group];
    false
};

_group setVariable ["WA_BECTI_hcCommander", _buyer, true];
[_buyer, _group, _logic] remoteExec ["NeroOP_fnc_bectiBuyerHC", owner _buyer];
diag_log format ["[WarArchitect BECTI CREW] buyer control assigned group=%1", groupId _group];
true
