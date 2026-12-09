params ["_ending"];
if (!isServer || {LF_ended}) exitWith {};
LF_ended = true; LF_stage = 6;
publicVariable "LF_stage";
LF_result = [_ending,time,LF_loaded,{alive _x} count LF_wounded,alive LF_sergeant]; publicVariable "LF_result";
diag_log format ["[LF RESULT] %1",LF_result];
[_ending] spawn {
 params ["_ending"];
 if (_ending isEqualTo "LF_Failure") then {["failure"] call LF_fnc_radio;} else {
  ["depart"] call LF_fnc_radio;
  if (_ending isEqualTo "LF_Success") then {["goodbye"] call LF_fnc_radio;} else {["partial"] call LF_fnc_radio;};
 };
 sleep 20;
 [_ending] remoteExec ["LF_fnc_finishClient",0];
 if (isDedicated) then {sleep 5; endMission _ending;};
};
