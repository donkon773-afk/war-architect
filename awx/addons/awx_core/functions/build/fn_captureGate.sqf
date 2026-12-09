/*
    AWX_fnc_captureGate  (pure; executed by SQF-VM in tests/awx-build-logic.sqf)
    Flag capture of a zone by the player side, same rules as A3U fn_mrkWIN.sqf:
    the flag is not already owned, it is not locked by another capture, airports and
    military bases need tierWar >= 3 and the hostile presence in the extended capture
    area must not exceed twice the friendly presence.

    Arguments:
    0 <BOOL> zone already owned by the side   1 <BOOL> flag locked (capture in progress)
    2 <BOOL> airport or military base          3 <NUMBER> tierWar
    4 <NUMBER> friendly value                  5 <NUMBER> hostile value (A3A_fnc_zoneCountUnits)

    Return: [<BOOL> allowed, <STRING> reason code ("" when allowed)]
*/
params ["_owned", "_locked", "_bigZone", "_tier", "_friendly", "_enemy"];
if (_owned) exitWith { [false, "owned"] };
if (_locked) exitWith { [false, "locked"] };
if (_bigZone && {_tier < 3}) exitWith { [false, "tier3"] };
if (_enemy > 2 * _friendly) exitWith { [false, "enemyCapture"] };
[true, ""]
