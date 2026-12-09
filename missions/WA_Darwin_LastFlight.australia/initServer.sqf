[] spawn {
 waitUntil {sleep 0.1; !isNil "LF_points"};
 [] call LF_fnc_setup;
 [] spawn LF_fnc_server;
 [] spawn LF_fnc_director;
 if (getMissionConfigValue ["LF_QAMode",0] isEqualTo 1) then {[] execVM "lf\qa.sqf";};
};
