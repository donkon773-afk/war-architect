private _type=getText(missionConfigFile >> "CfgNeroOperation" >> "type");
private _key=switch (_type) do {case "airBattle":{"NeroOP_ready"};case "assaultDefense":{"NeroOP_groundReady"};default {"NeroOP_campReady"};};
private _until=serverTime+180;
waitUntil {sleep 1;missionNamespace getVariable [_key,false] || {serverTime>_until}};
diag_log format ["[WA SCENARIO] INIT type=%1 ready=%2 time=%3",_type,missionNamespace getVariable [_key,false],time];
sleep 12;
private _actors=switch (_type) do {case "airBattle":{+(missionNamespace getVariable ["NeroOP_planes",[]])};case "assaultDefense":{(missionNamespace getVariable ["NeroOP_groundGroups",[]]) apply {leader _x}};default {(missionNamespace getVariable ["NeroOP_campGroups",[]]) apply {leader _x}};};
private _positions=_actors apply {getPosATL _x};
sleep 120;
private _movement=[];{_movement pushBack [typeOf _x,alive _x,_x distance2D (_positions#_forEachIndex),(getPosATL _x)#2];} forEach _actors;
diag_log format ["[WA SCENARIO] RESULT type=%1 actors=%2 movement=%3 fps=%4",_type,count _actors,_movement,diag_fps];
diag_log format ["[WA SCENARIO] COMPLETE type=%1",_type];
sleep 3;
"EveryoneWon" call BIS_fnc_endMissionServer;

