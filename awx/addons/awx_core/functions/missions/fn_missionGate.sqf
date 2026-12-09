/*
    AWX_fnc_missionGate  (pure; executed by SQF-VM in tests/awx-missions-logic.sqf)
    Decides whether an offer may be accepted. Order: offer still exists, missions on, kind on,
    free slot, target not taken by an active mission.

    Arguments: 0 <BOOL> offer exists, 1 <BOOL> Missions.enabled, 2 <BOOL> kind enabled,
               3 <NUMBER> active missions, 4 <NUMBER> Missions.maxActive, 5 <BOOL> same target already taken
    Return: [<BOOL> allowed, <STRING> reason code ("" when allowed), see AWX_fnc_buildReason]
*/
params ["_known", "_enabled", "_typeEnabled", "_active", "_maxActive", "_taken"];
if (!_known) exitWith { [false, "expired"] };
if (!_enabled) exitWith { [false, "disabled"] };
if (!_typeEnabled) exitWith { [false, "typeOff"] };
if (_active >= _maxActive) exitWith { [false, "maxActive"] };
if (_taken) exitWith { [false, "taken"] };
[true, ""]
