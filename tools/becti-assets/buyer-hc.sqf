params ["_unit", "_group", "_logic"];
if (!hasInterface || {!isRemoteExecuted} || {remoteExecutedOwner != 2} || {_unit != player} || {isNull _group} || {side _group != side group player} || {_group getVariable ["WA_BECTI_ownerUID", ""] != getPlayerUID player} || {isNull _logic}) exitWith {};
[_unit, _group, _logic] spawn {
    params ["_unit", "_group", "_logic"];
    private _deadline = diag_tickTime + 15;
    waitUntil {sleep 0.1; local _group || {diag_tickTime > _deadline}};
    if (!local _group || {_unit != player}) exitWith {};
    player setVariable ["BIS_HC_scope", _logic, true];
    player hcSetGroup [_group, "Экипаж " + groupId _group, "teamgreen"];
    systemChat "Купленный экипаж назначен вам. Ctrl+Пробел — High Command; приказы задаются на карте.";
};
