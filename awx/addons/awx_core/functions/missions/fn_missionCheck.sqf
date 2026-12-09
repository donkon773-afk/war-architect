/*
    AWX_fnc_missionCheck  (pure; executed by SQF-VM in tests/awx-missions-logic.sqf)
    Progress of one active mission. A kind-specific failure (the cargo truck is gone) comes first,
    then success, then the time limit, so a mission completed on the last tick still counts.

    Arguments:
    0 <STRING> kind                       1 <BOOL> the zone belongs to the player side (capture)
    2 <NUMBER> seconds present (recon)    3 <NUMBER> seconds required (recon)
    4 <NUMBER> kills (hunt)               5 <NUMBER> kills required (hunt)
    6 <BOOL> cargo truck alive (delivery) 7 <NUMBER> its distance to the target (m)
    8 <NUMBER> delivery radius (m)        9 <BOOL> time limit exceeded

    Return: <STRING> "wait" | "success" | "fail:cargo" | "fail:expired"
*/
params ["_type", "_owned", "_present", "_needTime", "_kills", "_needKills", "_cargoAlive", "_cargoDist", "_cargoRadius", "_expired"];
if (_type == "delivery" && {!_cargoAlive}) exitWith { "fail:cargo" };
private _done = call {
    if (_type == "capture") exitWith { _owned };
    if (_type == "recon") exitWith { _present >= _needTime };
    if (_type == "hunt") exitWith { _kills >= _needKills };
    if (_type == "delivery") exitWith { _cargoDist <= _cargoRadius };
    false
};
if (_done) exitWith { "success" };
if (_expired) exitWith { "fail:expired" };
"wait"
