/* [] spawn ACW_fnc_hostLoad. Only a fresh host session may restore a snapshot. */
if (!isServer || {!hasInterface} || {!isMultiplayer} || {!(missionNamespace getVariable ["ACW_persistenceReady",false])} || {missionNamespace getVariable ["ACW_persistenceBusy",false]}) exitWith {false};
// Only what the PLAYER creates. The old fingerprint also held ACW_serial, asset count, squad size and surviving targets,
// which the scenario changes by itself (automatic SAM supply run at 360 s, AI losses): loading locked itself at once.
private _fingerprint=[count ACW_groups,count (missionNamespace getVariable ["CAMP_OBJS",[]])];
if (!(missionNamespace getVariable ["ACW_loadAvailable",false]) || {!(_fingerprint isEqualTo ACW_persistenceInitial)} || {count ACW_active>0}) exitWith {ACW_persistenceLastError="Загрузка доступна только в новом запуске до покупок и операций. Перезапустите сценарий и загрузите кампанию в штабе.";diag_log format ["[ACW][PERSIST] LOAD_REFUSED gate available=%1 fingerprint=%2 initial=%3 active=%4",missionNamespace getVariable ["ACW_loadAvailable",false],_fingerprint,ACW_persistenceInitial,count ACW_active];hint ACW_persistenceLastError;false};
if (!alive player || {vehicle player!=player} || {player distance2D ACW_basePos>350}) exitWith {ACW_persistenceLastError="Для загрузки подойдите к штабу пешком (ближе 350 м).";diag_log format ["[ACW][PERSIST] LOAD_REFUSED place alive=%1 onFoot=%2 distance=%3",alive player,vehicle player==player,round(player distance2D ACW_basePos)];hint ACW_persistenceLastError;false};
private _snapshot=profileNamespace getVariable [ACW_persistenceKey,[]];
private _check=[_snapshot] call ACW_fnc_persistValidate;
if !(_check select 0) exitWith {ACW_persistenceLastError=_check select 1;diag_log format ["[ACW][PERSIST] LOAD_REFUSED invalid snapshot: %1",_check select 1];hint ACW_persistenceLastError;false};
ACW_persistenceBusy=true;ACW_persistenceBusySince=diag_tickTime;ACW_persistenceLastError="";
diag_log format ["[ACW][PERSIST] LOAD_BEGIN stamp=%1 objects=%2",_snapshot select 3,count (_snapshot select 7)];
private _created=[];private _newGroups=[];private _committed=false;private _success=false;
try {
 _snapshot params ["_version","_world","_mission","_stamp","_economy","_targets","_nodes","_entities","_groups","_playerId","_truck","_zones","_camp","_environment","_factions","_native","_frontline"];
 private _playerRow=(_entities select {(_x select 0)==_playerId}) select 0;
 private _personalId=_playerRow select 2;
 private _groupMap=createHashMap;
 {
  _x params ["_id","_sideIndex"];
  private _group=if (_id==_personalId) then {group player} else {createGroup [[west,east,independent,civilian] select _sideIndex,false]};
  if (isNull _group) then {throw "Не удалось подготовить группы. Мир и сохранение не изменены.";};
  _groupMap set [_id,_group];if (_id!=_personalId) then {_newGroups pushBack _group;};
 } forEach _groups;
 private _objectMap=createHashMap;
 {
  _x params ["_id","_kind","_groupId","_capture"];
  private _class=_capture select 0;
  private _object=player;
  if (_id!=_playerId) then {
   private _stage=[50+(_forEachIndex mod 20)*10,50+floor(_forEachIndex/20)*10,1500];
   _object=if (_class isKindOf "CAManBase") then {(_groupMap get _groupId) createUnit [_class,_stage,[],0,"NONE"]} else {createVehicle [_class,_stage,[],0,"CAN_COLLIDE"]};
   if (isNull _object) then {throw format ["Не удалось создать %1. Загрузка отменена до замены имущества.",_class];};
   _created pushBack _object;
   _object hideObjectGlobal true;_object allowDamage false;_object enableSimulationGlobal false;_object setVariable ["DCW_disable_cache",true];
   if (_object isKindOf "CAManBase" && {side group _object==side group player} && {!isNil "DCW_fnc_resetStateAI"}) then {_object call DCW_fnc_resetStateAI;};
  };
  _objectMap set [_id,_object];
 } forEach _entities;
 // Preparation succeeded. This operation is only allowed before the player starts a new run.
 private _old=(+ACW_assets)+(units group player)+(missionNamespace getVariable ["CAMP_OBJS",[]])+(ACW_war getOrDefault["friendlyDefence",[]]);
 { _old append crew _x; }forEach +_old;
 _old=_old arrayIntersect _old;
 _old=(_old select{_x isKindOf "CAManBase"})+(_old select{!(_x isKindOf "CAManBase")});
 {if (!isNull _x && {_x!=player} && {!(_x in _created)}) then {
  if(_x isKindOf "CAManBase" && {vehicle _x!=_x})then{(vehicle _x)deleteVehicleCrew _x;}else{deleteVehicle _x;};
 };} forEach _old;
 ACW_assets=[];ACW_groups=[];ACW_persistenceTouched=[];CAMP_OBJS=[];ACW_war set["friendlyDefence",[]];
 _committed=true;
 // Restore the saved setup through the original faction pool builder. Never
 // evaluate serialized code: side names are whitelisted and strings are parsed as data.
 {
  _x params["_key","_encoded"];
  private _value=if(_forEachIndex<3)then{[west,east,independent,civilian]select(["WEST","EAST","GUER","CIV"]find toUpper _encoded)}else{(parseSimpleArray("["+_encoded+"]"))select 0};
  missionNamespace setVariable[_key,_value];publicVariable _key;
 }forEach _factions;
 START_POSITION=+(_native select 2);ACW_basePos=+START_POSITION;
 if(!isNull(missionNamespace getVariable["ACW_arsenalCrate",objNull]))then{ACW_arsenalCrate setPosATL(START_POSITION getPos[8,90]);};
 "marker_base"setMarkerPos START_POSITION;"ACW_HQ"setMarkerPos START_POSITION;
 CONFIG_VEHICLES="getNumber(_x >> 'scope')==2"configClasses(configFile>>"CfgVehicles");
 GROUP_PLAYERS=group player;
 []call DCW_fnc_missionSetup;
 _groupMap set[_personalId,group player];
 ACW_warClassCache=createHashMap;
 []call ACW_fnc_factionSetup;
 {
  _x params ["_id","_kind","_groupId","_capture"];
  private _object=_objectMap get _id;
  [_object,_capture,false] call ACW_fnc_persistApplyEntity;
  switch (_kind) do {
   case "ZEUS":{ACW_persistenceTouched pushBack _object;_object setVariable ["ACW_persistZeus",true];};
   case "BUILT":{
    [_object] call DCW_fnc_addActionObject;
    private _item=(missionNamespace getVariable ["BUILD_ITEMS",[]]) select {(_x select 1)==typeOf _object};
    if (count _item>0 && {count (_item select 0)>4}) then {
     private _init=(_item select 0) select 4;
     if (!isNil "_init" && {_init isEqualType {}}) then {_object setVariable ["DCW_initField",_init];_object spawn _init;};
    };
   };
   case "CAMP":{CAMP_OBJS pushBack _object;};
   case "ASSET":{ACW_assets pushBack _object;};
  };
  if (_object getVariable ["ACW_defence",false]) then {(ACW_war get "friendlyDefence")pushBack _object;[_object,0,if(_object isKindOf "CAManBase")then{0.06}else{0.7}]call ACW_fnc_warTrack;};
  if (_object getVariable ["ACW_owned",false]) then {_object setVariable ["ACW_owner",player,true];};
 } forEach _entities;
 // Restore native HC groups and their actual waypoint queue, not only an order label.
 {
  _x params ["_id","_sideIndex","_hc","_name","_formation","_current","_modes","_waypoints"];
  private _g=_groupMap get _id;
  _g setGroupIdGlobal [_name];_g setFormation _formation;
  _g setCombatMode (_modes select 0);_g setBehaviourStrong (_modes select 1);_g setSpeedMode (_modes select 2);
  while {count waypoints _g>0} do {deleteWaypoint ((waypoints _g) select 0);};
  {
   private _wp=_g addWaypoint [_x select 0,0];_wp setWaypointType (_x select 1);_wp setWaypointCompletionRadius (_x select 2);
   _wp setWaypointSpeed (_x select 3);_wp setWaypointBehaviour (_x select 4);_wp setWaypointCombatMode (_x select 5);
  } forEach _waypoints;
  if (count waypoints _g>0) then {_g setCurrentWaypoint [_g,(_current max 0) min ((count waypoints _g)-1)];};
  _g setVariable ["ACW_order",_modes select 3];
  if (_hc) then {ACW_groups pushBack _g;_g setVariable ["ACW_owned",true];_g setVariable ["ACW_commander",player];player hcSetGroup [_g];};
 } forEach _groups;
 (group player) selectLeader player;GROUP_PLAYERS=group player;
 [_frontline]call ACW_fnc_warRestore;
 // Match stable towns by marker id, with position fallback if cluster naming differs.
 waitUntil {sleep 0.05;!(missionNamespace getVariable ["IN_MARKERS_LOOP",false])};
 {
  _x params ["_id","_pos","_secured","_population","_points","_state","_support","_intel"];
  private _at=MARKERS findIf {(_x select 0)==_id};
  if (_at<0) then {_at=MARKERS findIf {(_x select 1) distance2D _pos<5};};
  if (_at>=0) then {
   private _m=MARKERS select _at;_m set [3,_secured];_m set [6,+_population];_m set [8,_points];_m set [12,_state];_m set [13,_support];_m set [17,_intel];
   private _color=switch (_state) do {case "secured":{"ColorGreen"};case "bastion":{"ColorRed"};case "resistance":{"ColorGreen"};case "massacred":{"ColorBlack"};case "humanitary":{"ColorBlue"};default {"ColorWhite"}};
   (_m select 0) setMarkerColor _color;((_m select 0)+"-icon") setMarkerColor _color;
   if (_state=="secured") then {
    _m set [15,[SIDE_FRIENDLY,_m select 1,_m select 14] call BIS_fnc_addRespawnPosition];
    private _white=createMarker [format["ACW_restored_%1",_at],_m select 1];_white setMarkerShape "ELLIPSE";_white setMarkerSize [150 max ((_m select 4)*1.3),150 max ((_m select 4)*1.3)];_white setMarkerAlpha 0;MARKER_WHITE_LIST pushBack _white;
   };
  };
 } forEach _zones;
 CAMP_RESPAWN_POSITION=+_camp;
 if (count _camp==3 && {count CAMP_OBJS>0}) then {
  CAMP_MARKER setMarkerPos _camp;CAMP_MARKER setMarkerSize [70,70];CAMP_MARKER setMarkerShape "ELLIPSE";CAMP_MARKER setMarkerAlpha 0.2;
  CAMP_RESPAWN_POSITION_ID=[SIDE_FRIENDLY,_camp,"Лагерь"] call BIS_fnc_addRespawnPosition;
  (CAMP_OBJS select 0) addAction ["Свернуть лагерь",{
   {deleteVehicle _x;} forEach CAMP_OBJS;CAMP_OBJS=[];CAMP_RESPAWN_POSITION=[];CAMP_MARKER setMarkerAlpha 0;
   if (count CAMP_RESPAWN_POSITION_ID>0) then {CAMP_RESPAWN_POSITION_ID call BIS_fnc_removeRespawnPosition;};CAMP_RESPAWN_POSITION_ID=[];
  }];
 };
 _environment params ["_date","_overcast","_rain","_weather"];
 setDate _date;0 setOvercast _overcast;0 setRain _rain;0 setFog (_weather select 0);private _wind=_weather select 1;setWind [_wind select 0,_wind select 1,true];forceWeatherChange;
 // Seat units only after every vehicle exists; then enable physics and recover airborne velocity.
 {
  _x params ["_id","_kind","_groupId","_capture","_seat"];
  private _object=_objectMap get _id;
  if (count _seat==4) then {
   private _v=_objectMap getOrDefault [_seat select 0,objNull];
   if (!isNull _v) then {
    switch (_seat select 1) do {case "driver":{_object moveInDriver _v;};case "cargo":{_object moveInCargo [_v,_seat select 2];};default {_object moveInTurret [_v,_seat select 3];};};
   };
  };
 } forEach _entities;
 {
  private _object=_objectMap get (_x select 0);private _c=_x select 3;
  _object allowDamage (_c select 6);_object enableSimulationGlobal (_c select 5);_object engineOn (_c select 18);_object setVelocity (_c select 17);
 } forEach _entities;
 _economy params ["_score","_intel","_victory","_serial","_groupSerial","_legacy"];
 DCW_SCORE=_score;ACW_intel=_intel;ACW_serial=_serial;ACW_groupSerial=_groupSerial;ACW_legacyRewarded=_legacy;
 REMAINING_RESPAWN=_native select 0;NUMBER_RESPAWN=_native select 1;
 if (NUMBER_RESPAWN>=0) then {private _tickets=[player,0,false] call BIS_fnc_respawnTickets;[player,REMAINING_RESPAWN-(_tickets max 0),false] call BIS_fnc_respawnTickets;} else {player setVariable ["BIS_fnc_respawnTickets_value",nil,true];};
 ACW_active=createHashMap;ACW_victory=_victory;[]call ACW_fnc_warRefresh;
 {private _order=_x getVariable ["ACW_order",""];if (_order in ["FOLLOW","HOLD"]) then {[_x,_order] call ACW_fnc_order;};} forEach ACW_groups;
 {private _object=_objectMap get (_x select 0);if (_object isKindOf "CAManBase" && {alive _object} && {_object getVariable ["DCW_unit_injured",false]}) then {[_object] spawn DCW_fnc_injured;};} forEach _entities;
 [true]call ACW_fnc_zeusSync;publicVariable "DCW_SCORE";
 ACW_loadAvailable=false;ACW_persistenceAutosave=true;ACW_persistenceLoadEpoch=ACW_persistenceLoadEpoch+1;_success=true;
 diag_log format ["[ACW][PERSIST] LOADED epoch=%1 objects=%2 groups=%3",ACW_persistenceLoadEpoch,count _entities,count _groups];
 hint "Кампания «Превосходство» восстановлена. Имущество, отряды, прогресс и изменения объектов Zeus загружены. Владение точками, истощение, ключевые цели и запас баз восстановлены. Разовые задания и снабжение отменены без награды.";
} catch {
 ACW_persistenceLastError=_exception;ACW_persistenceAutosave=false;
 if (!_committed) then {{deleteVehicle _x;} forEach _created;{deleteGroup _x;} forEach _newGroups;} else {ACW_loadAvailable=false;};
 diag_log format ["[ACW][PERSIST] LOAD_FAILED committed=%1 reason=%2",_committed,_exception];hint _exception;
};
ACW_persistenceBusy=false;
if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
_success
