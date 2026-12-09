private _deadline=serverTime+300;
waitUntil {sleep 2;count (missionNamespace getVariable ["BIS_WL_allSectors",[]])>=3 || {serverTime>_deadline}};
sleep 30;
private _units=allUnits select {side group _x in [west,east] && {!isPlayer _x} && {vehicle _x==_x}};
private _positions=_units apply {getPosATL _x};
diag_log format ["[WA WARLORDS] INIT sectors=%1 units=%2 rules=%3 transportReady=%4",count (missionNamespace getVariable ["BIS_WL_allSectors",[]]),count _units,missionNamespace getVariable ["NeroAI_rulesMode",false],missionNamespace getVariable ["NeroAI_transportReady",false]];
sleep 120;
private _moved=0;private _maximum=0;{private _distance=_x distance2D (_positions#_forEachIndex);if (_distance>25) then {_moved=_moved+1;};_maximum=_maximum max _distance;} forEach _units;
diag_log format ["[WA WARLORDS] COMPLETE sampled=%1 moved=%2 maxDistance=%3 sectors=%4 groups=%5",count _units,_moved,_maximum,count (missionNamespace getVariable ["BIS_WL_allSectors",[]]),count allGroups];
