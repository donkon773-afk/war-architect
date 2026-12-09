/*
    A38_fnc_endCampaign — ends the scenario with the debriefing of the reached outcome (server).
    Available only after A38_fnc_outcomeCheck recorded an outcome; the campaign is saved first.
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};
private _outcome = (A38_STORY select ST_OUTCOME) select 0;
if (_outcome == "") exitWith {};
A38_SAVE_REQUEST = false;
[] call A38_fnc_save;
["END", ["campaign ended with %1", _outcome]] call A38_fnc_log;
[format ["A38_%1", _outcome], true] remoteExec ["BIS_fnc_endMission", 0];
