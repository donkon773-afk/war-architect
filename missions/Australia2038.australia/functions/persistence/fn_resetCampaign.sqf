/*
    A38_fnc_resetCampaign — clears the active save so the next start creates a new campaign.
    The current save is kept under a separate backup key that A38_fnc_load never reads,
    and saving stops for the rest of this session.
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != 2} && {admin remoteExecutedOwner == 0}) exitWith {};

private _current = profileNamespace getVariable [A38_KEY, []];
if (count _current > 0) then { profileNamespace setVariable [A38_KEY + "_RESET_BACKUP", _current]; };
profileNamespace setVariable [A38_KEY + "_RESET_BACKUP_WALLET", profileNamespace getVariable [A38_KEY + "_WALLET", []]];
profileNamespace setVariable [A38_KEY + "_RESET_BACKUP_SOF", profileNamespace getVariable [A38_KEY + "_SOF", []]];
profileNamespace setVariable [A38_KEY, nil];
profileNamespace setVariable [A38_KEY_PREV, nil];
profileNamespace setVariable [A38_KEY + "_WALLET", nil];
profileNamespace setVariable [A38_KEY_PREV + "_WALLET", nil];
profileNamespace setVariable [A38_KEY + "_SOF", nil];
profileNamespace setVariable [A38_KEY_PREV + "_SOF", nil];
saveProfileNamespace;
A38_RESET = true;
["SAVE", "campaign reset requested; saving disabled until restart"] call A38_fnc_log;
