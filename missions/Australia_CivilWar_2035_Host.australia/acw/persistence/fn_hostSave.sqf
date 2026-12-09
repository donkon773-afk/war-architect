/* [false] spawn ACW_fnc_hostSave. Explicit Save also opts into 300-second autosave. */
params [["_automatic",false,[true]]];
if (!isServer || {!hasInterface} || {!isMultiplayer} || {!(missionNamespace getVariable ["ACW_ready",false])} || {missionNamespace getVariable ["ACW_persistenceBusy",false]}) exitWith {false};
if (!alive player || {lifeState player=="INCAPACITATED"}) exitWith {if (!_automatic) then {hint "Сохранение доступно живому игроку в сознании.";};false};
if (((ACW_war get "bases") findIf {_x get "busy"})>=0) exitWith {if (!_automatic) then {hint "Завершите обслуживание техники перед сохранением.";};false};
ACW_persistenceBusy=true;ACW_persistenceBusySince=diag_tickTime;ACW_persistenceLastError="";
if (!isNull findDisplay 8890) then {[] call ACW_fnc_hostSaveMenu;};
private _success=false;
try {
 [] call ACW_fnc_campaignTick;
 private _objects=[player];private _groups=[group player];
 {if (!isNull _x) then {_groups pushBackUnique _x;};} forEach (missionNamespace getVariable ["ACW_groups",[]]);
 {_objects pushBackUnique _x;} forEach ((missionNamespace getVariable ["ACW_assets",[]])+(ACW_war getOrDefault["friendlyDefence",[]]));
 {_objects pushBackUnique _x;} forEach (missionNamespace getVariable ["ACW_persistenceTouched",[]]);
 {_objects pushBackUnique _x;} forEach (missionNamespace getVariable ["CAMP_OBJS",[]]);
 {if (!isNil {_x getVariable "DCW_price"} || {!isNil {_x getVariable "ACW_contractId"} && {(_x getVariable "ACW_contractId")==""}}) then {_objects pushBackUnique _x;};} forEach allMissionObjects "All";
 // Include complete groups and occupied vehicles, including Zeus vehicle crews.
 for "_pass" from 0 to 1 do {
  {
   private _object=_x;
   if (!isNull _object) then {
    if (_object isKindOf "CAManBase") then {_groups pushBackUnique group _object;};
    if (vehicle _object!=_object) then {_objects pushBackUnique vehicle _object;};
    {if (_object getVariable ["ACW_persistZeus",false]) then {_x setVariable ["ACW_persistZeus",true];};_objects pushBackUnique _x;_groups pushBackUnique group _x;} forEach crew _object;
   };
  } forEach +_objects;
  {{_objects pushBackUnique _x;} forEach units _x;} forEach _groups;
 };
 private _mainObjects=ACW_mainNodes apply {_x select 2};_mainObjects append (ACW_targets apply {_x select 2});_mainObjects pushBack ACW_supplyTruck;_mainObjects append (((ACW_war get "bases")+(ACW_war get "camps"))apply{_x get "object"});
 _objects=_objects select {!isNull _x && {!(_x isKindOf "Logic")} && {!(_x in _mainObjects)} && {(_x getVariable ["ACW_contractId",""])==""}};
 if (count _objects>1000) then {throw "Больше 1000 сохраняемых объектов. Удалите ненужные объекты Zeus перед сохранением.";};
 private _records=[];
 {
  private _object=_x;private _kind="ASSET";
  if (_object getVariable ["ACW_persistZeus",false]) then {_kind="ZEUS";};
  if (!isNil {_object getVariable "DCW_price"}) then {_kind="BUILT";};
  if (_object in (missionNamespace getVariable ["CAMP_OBJS",[]])) then {_kind="CAMP";};
  if (_object==player) then {_kind="PLAYER";};
  private _seat=[];
  if (_object isKindOf "CAManBase" && {vehicle _object!=_object}) then {
   private _crew=(fullCrew [vehicle _object,"",false]) select {(_x select 0)==_object};
   if (count _crew>0) then {private _c=_crew select 0;_seat=[_objects find vehicle _object,toLower(_c select 1),_c select 2,_c select 3];};
  };
  _records pushBack [_forEachIndex,_kind,if (_object isKindOf "CAManBase") then {_groups find group _object} else {-1},[_object] call ACW_fnc_persistCaptureEntity,_seat];
 } forEach _objects;
 private _groupRows=[];
 {
  _groupRows pushBack [_forEachIndex,[west,east,independent,civilian] find side _x,_x in ACW_groups,groupId _x,formation _x,currentWaypoint _x,
   [combatMode _x,behaviour leader _x,speedMode _x,_x getVariable ["ACW_order","HC"]],
   (waypoints _x) apply {[waypointPosition _x,waypointType _x,waypointCompletionRadius _x,waypointSpeed _x,waypointBehaviour _x,waypointCombatMode _x]}];
 } forEach _groups;
 private _zones=(missionNamespace getVariable ["MARKERS",[]]) apply {[_x select 0,_x select 1,_x select 3,+(_x select 6),_x select 8,_x select 12,_x select 13,_x select 17]};
 private _targetRows=ACW_targets apply {[_x select 0,_x select 3,(_x select 2) getVariable ["ACW_searched",false],[_x select 2] call ACW_fnc_persistCaptureEntity]};
 private _nodeRows=ACW_mainNodes apply {[_x select 0,_x select 3,[_x select 2] call ACW_fnc_persistCaptureEntity,+(_x select 4)]};
 private _factions=["SIDE_FRIENDLY","SIDE_ENEMY","SIDE_CIV","FACTION_PLAYER","FACTION_ENEMY","FACTION_CIV","FACTION_FRIENDLY"] apply {[_x,str(missionNamespace getVariable [_x,""])]};
 private _snapshot=[2,worldName,missionName,str systemTime,[DCW_SCORE,ACW_intel,ACW_victory,ACW_serial,missionNamespace getVariable ["ACW_groupSerial",0],missionNamespace getVariable ["ACW_legacyRewarded",false]],
  _targetRows,_nodeRows,_records,_groupRows,_objects find player,[ACW_supplyTruck] call ACW_fnc_persistCaptureEntity,_zones,
  +(missionNamespace getVariable ["CAMP_RESPAWN_POSITION",[]]),[date,overcast,rain,[fog,wind]],_factions,
  [missionNamespace getVariable ["REMAINING_RESPAWN",-1],missionNamespace getVariable ["NUMBER_RESPAWN",-1],+START_POSITION],[]call ACW_fnc_warCapture];
 private _check=[_snapshot] call ACW_fnc_persistValidate;
 if !(_check select 0) then {throw (_check select 1);};
 // The previous complete snapshot remains available as a rollback backup.
 private _previous=profileNamespace getVariable [ACW_persistenceKey,[]];
 if (count _previous>0) then {profileNamespace setVariable [ACW_persistenceKey+"_BACKUP",_previous];};
 profileNamespace setVariable [ACW_persistenceKey,_snapshot];saveProfileNamespace;
 ACW_saveInfo=[true,_snapshot select 3,DCW_SCORE,{_x get "done"} count (ACW_war get "targets"),ACW_victory,_factions,+START_POSITION];
 ACW_persistenceSaveEpoch=ACW_persistenceSaveEpoch+1;ACW_persistenceAutosave=true;ACW_loadAvailable=false;_success=true;
 diag_log format ["[ACW][PERSIST] SAVED epoch=%1 objects=%2 groups=%3",ACW_persistenceSaveEpoch,count _records,count _groupRows];
 if (!_automatic) then {hint "Кампания «Превосходство» сохранена. Автосохранение включено (5 минут). После перезапуска загрузите её в штабе до покупок и операций. Фронт, уничтоженные цели, базы и их запасы сохранены. Незавершённое разовое задание и рейс снабжения при загрузке отменятся без награды.";};
} catch {ACW_persistenceLastError=_exception;diag_log format ["[ACW][PERSIST] SAVE_FAILED %1",_exception];if (!_automatic) then {hint _exception;};};
ACW_persistenceBusy=false;
if (!isNull findDisplay 8890) then {[] call ACW_fnc_hostSaveMenu;};
if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
_success
