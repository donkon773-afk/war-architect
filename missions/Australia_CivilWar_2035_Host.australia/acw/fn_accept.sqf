/* Southern Cross contract creation. Local hosted singleplayer, one operation at a time. */
params ["_player","_index"];
if (!isServer || {isNull _player} || {!alive _player}) exitWith {false};
if(!(missionNamespace getVariable["ACW_ready",false]))exitWith{hint "Кампания ещё формируется из выбранных фракций. Вкладки штаба уже доступны.";false};
if (count (missionNamespace getVariable ["ACW_active",createHashMap]) > 0) exitWith {hint "Сначала завершите или отмените текущее задание.";false};
if !(_index isEqualType 0) exitWith {false};
if (_index < 0 || {_index >= count ACW_contracts} || {_index != floor _index}) exitWith {false};
private _template = ACW_contracts select _index;
_template params ["_templateId","_title","_kind","_reward","_briefing","_required"];
private _opts = createHashMapFromArray (_template param [6,[]]);
private _vehicle = vehicle _player;
private _nightOnly = _required=="NIGHT" || {_opts getOrDefault ["night",false]};
if(_nightOnly && {sunOrMoon>=0.2})exitWith{hint "Эта операция доступна только ночью. Дождитесь темноты.";false};
private _pilot = _vehicle != _player && {driver _vehicle == _player};
private _inAir = _vehicle isKindOf "Air";
private _rotary = _vehicle isKindOf "Helicopter";
private _airRole = _pilot || {_rotary && {gunner _vehicle == _player}};
private _allowed = switch _required do {
 case "AIR": {_inAir && _airRole};
 case "FIXED": {_vehicle isKindOf "Plane" && _pilot};
 case "ROTARY": {_rotary && _pilot};
 case "FOOT": {_vehicle == _player};
 case "VEHICLE": {_vehicle isKindOf "LandVehicle" && _pilot};
 default {true};
};
if (!_allowed) exitWith {hint (switch _required do {case "FOOT": {"Эта операция начинается пешком: выйдите из техники."};case "VEHICLE": {"Для этой операции сядьте за руль наземной машины."};default {"Для этого задания займитесь пилотированием подходящего самолёта или вертолёта. Для ударных вылетов подходит также место стрелка вертолёта."}});false};
if(_kind in["sam_delivery","sam_escort"])exitWith{[_template]call ACW_fnc_samSupplyAccept};
if (_kind in ["superiority","tu22","tu95","warHvt","warSam","warRadar","warMlrs"]) exitWith {[_player,_template] call ACW_fnc_warAccept};
private _maxRange = if (_required in ["GROUND","NIGHT","FOOT","VEHICLE"]) then {8000} else {12000};
private _near = ACW_worldLocations select {private _d = _player distance2D (_x select 2); _d >= 1200 && {_d <= _maxRange} && {(_x select 2) distance2D ACW_basePos > 1000}};
private _pos = [];
for "_attempt" from 1 to 12 do {
 private _anchor = if (count _near > 0) then {+(selectRandom _near select 2)} else {_player getPos [1400 + random (_maxRange-1800),random 360]};
 private _candidate = [_anchor,50,450,10] call ACW_fnc_safePos;
 if (count _candidate == 3 && {_candidate distance2D _player >= 1000} && {_candidate distance2D _player <= _maxRange + 500} && {_candidate distance2D ACW_basePos > 900}) exitWith {_pos = _candidate};
};
if (count _pos != 3) exitWith {hint "Не удалось найти безопасную зону для задания. Переместитесь и повторите попытку.";false};
private _urbanPositions=[];
if(_required=="NIGHT")then{
 private _anchors=ACW_worldLocations select{private _d=_player distance2D(_x select 2);_d>1200 && {_d<20000}};
 _anchors=_anchors apply{[_player distance2D(_x select 2),_x select 2]};_anchors sort true;
 {if(count _urbanPositions==0)then{
  private _houses=(nearestObjects[_x select 1,["House"],1200])select{count(_x buildingPos -1)>=2};
  if(count _houses>0)then{_urbanPositions=(selectRandom _houses)buildingPos -1;_pos=+(_urbanPositions select 0);};
 };}forEach(_anchors select[0,(count _anchors)min 15]);
};
if(_required=="NIGHT" && {count _urbanPositions<2})exitWith{hint "В этом районе нет подходящего здания. Выберите операцию повторно.";false};
ACW_loadAvailable=false;ACW_serial = (missionNamespace getVariable ["ACW_serial",0])+1;
private _id = format ["ACW_contract_%1",ACW_serial];
private _objects = [];
private _units = [];
private _groups = [];
private _targets = [];
private _payload = [];
private _targetProgress = 1;
private _spawnObject = {
 params ["_class","_at",["_clear",4],["_radius",30]];
 if (!isClass(configFile >> "CfgVehicles" >> _class)) exitWith {objNull};
 private _p = [_at,0,_radius,_clear] call ACW_fnc_safePos;
 if (count _p != 3) exitWith {objNull};
 private _o = createVehicle [_class,_p,[],0,"NONE"];
 _o setDir random 360; _o setVectorUp surfaceNormal _p;
 _o setVariable ["DCW_disable_cache",true]; _o setVariable ["ACW_contractId",_id];
 _objects pushBack _o;
 _o
};
private _guard = {
 params ["_at",["_number",5],["_attack",false]];
 private _g = [_at,_number,false] call ACW_fnc_spawnEnemy;
 _groups pushBack _g; {_units pushBack _x;_x setVariable ["ACW_contractId",_id];} forEach units _g;
 if (_attack) then {while {count waypoints _g > 0} do {deleteWaypoint ((waypoints _g) select 0)}; private _w = _g addWaypoint [_pos,0];_w setWaypointType "SAD";_w setWaypointCompletionRadius 50;_g setBehaviour "AWARE";_g setCombatMode "RED";};
};
private _addInteraction = {
 params ["_object","_label","_key",["_range",3]];
 _object addAction [_label,{params ["_target","_caller","_actionId","_key"];[_target,_caller,_key] spawn ACW_fnc_interact;},_key,5,true,true,"","alive _this && vehicle _this == _this",_range];
};
private _guards = {params ["_default"];_opts getOrDefault ["guards",_default]};
private _payloadCount = _opts getOrDefault ["payload",2];
private _crew = {
 params ["_v"];
 if (isNull _v) exitWith {};
 private _g = [_v] call ACW_fnc_enemyCrew;
 _groups pushBackUnique _g;
 {_units pushBack _x;_x setSkill 0.45;_x setVariable ["DCW_disable_cache",true];_x setVariable ["ACW_contractId",_id];} forEach crew _v;
 _g setBehaviour "AWARE";_g setCombatMode "RED";
};
switch _kind do {
 case "delivery": {
  private _v = [if ("class" in _opts) then {[_opts get "class"] call ACW_fnc_opClass} else {ACW_truckClass},_pos,8,60] call _spawnObject;
  _targets pushBack _v; [_pos,[6] call _guards] call _guard;
 };
 case "rescue";
 case "csar";
 case "escort";
 case "airlift": {
  private _fromBase = _kind in ["airlift","escort"];
  private _side = if (_kind == "rescue") then {civilian} else {SIDE_FRIENDLY};
  // Keep this temporary group alive across scheduled safe-position searches and both creations.
  // AIRLIFT joins the player's group only after all payload units exist; joining the first
  // unit earlier could auto-delete an empty group before the second createUnit.
  private _g = createGroup [_side,false];_groups pushBack _g;
  private _at = if (_fromBase) then {ACW_basePos} else {_pos};
  private _class = switch _kind do {case "csar": {ACW_friendlyPilot};case "airlift": {ACW_friendlyMedic};default {ACW_civilianClass};};
  for "_i" from 0 to (_payloadCount-1) do {
   if ("unit" in _opts) then {_class = [_opts get "unit"] call ACW_fnc_opClass;};
   private _p = [_at,10+(_i*4),40,1] call ACW_fnc_safePos;
   if (count _p == 3) then {
    private _u = _g createUnit [_class,_p,[],0,"NONE"];
    _u setVariable ["DCW_disable_cache",true];_u setVariable ["ACW_contractId",_id];
    _u setVariable ["ACW_payloadIndex",_i];_u setCaptive true;_u allowFleeing 0;
    _units pushBack _u;_payload pushBack _u;
    if (!_fromBase) then {
     _u disableAI "PATH";_u setUnitPos "DOWN";
     [_u,"Освободить и присоединить к отряду","rescue",4] call _addInteraction;
    };
   };
  };
  if (_fromBase) then {
   (_payload select {!isNull _x}) joinSilent group _player;
   {_x setVariable ["ACW_released",true];doStop _x;} forEach (_payload select {!isNull _x});
  };
  _targetProgress = _payloadCount;
  if (!_fromBase) then {[_pos,[6] call _guards] call _guard;};
 };
 case "eod": {
  private _road = [_pos,500] call BIS_fnc_nearestRoad;
  if (!isNull _road) then {_pos = getPosATL _road;};
  for "_i" from 0 to 2 do {
   private _p = _pos getPos [12 + (_i*18),35];
   private _mine = createMine ["IEDLandSmall_F",_p,[],0];
   _mine setVariable ["DCW_disable_cache",true];_mine setVariable ["ACW_contractId",_id];_mine setVariable ["ACW_mineIndex",_i];
   _objects pushBack _mine;_targets pushBack _mine;
   [_mine,format ["Обезвредить СВУ %1 (8 секунд)",_i+1],"eod",3] call _addInteraction;
   private _mk = createMarker [format ["%1_mine_%2",_id,_i],_p];_mk setMarkerType "mil_warning";_mk setMarkerColor "ColorOrange";_mk setMarkerText format ["СВУ %1",_i+1];
  };
  _targetProgress = 3;
 };
 case "recon": {
  private _o = ["Land_Laptop_unfolded_F",_pos,1,15] call _spawnObject;
  _targets pushBack _o;
  [_o,"Скопировать разведданные (20 секунд)","recon",3] call _addInteraction;
  [_pos getPos [110,150],4] call _guard;
 };
 case "defend": {
  private _o = [_opts getOrDefault ["object","Land_TTowerSmall_1_F"],_pos,8,35] call _spawnObject;_targets pushBack _o;
  if ((_opts getOrDefault ["garrison",0]) > 0) then {[_pos,_opts get "garrison"] call _guard;};
  {_x params ["_direction","_count"];private _p = [_pos getPos [550,_direction],0,150,2] call ACW_fnc_safePos;if (count _p == 3) then {[_p,_count,true] call _guard;};} forEach (_opts getOrDefault ["waves",[[40,7],[220,7]]]);
  _targetProgress = _opts getOrDefault ["duration",180];
 };
 case "destroy": {
  for "_i" from 0 to 2 do {private _o = ["Box_East_AmmoVeh_F",_pos getPos [18*_i,90],2,8] call _spawnObject;_targets pushBack _o;};
  _targetProgress = 3;[_pos,[6] call _guards] call _guard;
 };
 case "strike": {
  // Generic raid: any mix of vehicles or objects, optionally crewed, optionally a convoy that drives away.
  private _roles = _opts getOrDefault ["classes",["armor","armor","car"]];
  private _crewed = _opts getOrDefault ["crewed",true];
  private _spacing = _opts getOrDefault ["spacing",60];
  private _moving = "moveTo" in _opts;
  if (_moving) then {private _road = [_pos,600] call BIS_fnc_nearestRoad;if (!isNull _road) then {_pos = getPosATL _road;};};
  {
   private _o = [[_x] call ACW_fnc_opClass,_pos getPos [_forEachIndex*_spacing,80],8,(_spacing*0.4) max 8] call _spawnObject;
   _targets pushBack _o;
   if (_crewed && {!isNull _o}) then {[_o] call _crew;};
  } forEach _roles;
  _targetProgress = count _roles;
  private _guardCount = [4] call _guards;
  if (_guardCount > 0) then {[_pos,_guardCount] call _guard;};
  if (_moving) then {
   private _far = _pos getPos [_opts get "moveTo",random 360];
   private _destRoad = [_far,800] call BIS_fnc_nearestRoad;
   private _dest = if (isNull _destRoad) then {_far} else {getPosATL _destRoad};
   {
    if (!isNull _x && {!isNull driver _x}) then {
     private _g = group driver _x;_g setBehaviour "SAFE";_g setSpeedMode "LIMITED";_x limitSpeed 35;
     private _w = _g addWaypoint [_dest,0];_w setWaypointType "MOVE";_w setWaypointCompletionRadius 80;
    };
   } forEach _targets;
   _opts set ["escapePos",_dest];
   private _mk = createMarker [_id+"_destination",_dest];_mk setMarkerType "mil_end";_mk setMarkerColor "ColorRed";_mk setMarkerText "Пункт назначения колонны";
  };
 };
 case "relief": {
  // A real allied squad under attack; the tick reads the squad from "payload" and the attackers from "targets".
  private _fg = createGroup [SIDE_FRIENDLY,false];_groups pushBack _fg;
  for "_i" from 1 to (_opts getOrDefault ["friends",5]) do {
   private _p = [_pos,2,30,1] call ACW_fnc_safePos;
   if (count _p == 3) then {
    private _u = _fg createUnit [selectRandom ACW_friendlyInfantry,_p,[],0,"NONE"];
    _u setVariable ["DCW_disable_cache",true];_u setVariable ["ACW_contractId",_id];_u setUnitPos "MIDDLE";
    _units pushBack _u;_payload pushBack _u;
   };
  };
  _fg setBehaviour "COMBAT";_fg setCombatMode "RED";
  private _before = count _units;
  {_x params ["_direction","_count"];private _p = [_pos getPos [450,_direction],0,150,2] call ACW_fnc_safePos;if (count _p == 3) then {[_p,_count,true] call _guard;};} forEach (_opts getOrDefault ["waves",[[30,7],[150,7],[270,6]]]);
  _targets = _units select [_before];
  _targetProgress = count _targets;
 };
 case "observe": {
  private _o = [[_opts getOrDefault ["class","armor"]] call ACW_fnc_opClass,_pos,8,25] call _spawnObject;_targets pushBack _o;
  if (!isNull _o) then {[_o] call _crew;doStop driver _o;};
  [_pos,[8] call _guards] call _guard;
  _targetProgress = _opts getOrDefault ["duration",120];
 };
 case "destroyArmor": {
  {private _o = [_x,_pos getPos [_forEachIndex*75,80],8,20] call _spawnObject;_targets pushBack _o;[_o] call _crew;} forEach [ACW_enemyArmor,ACW_enemyArmor,[FACTION_ENEMY,"car","O_MRAP_02_hmg_F"] call ACW_fnc_factionClass];
  _targetProgress = 3;[_pos,4] call _guard;
 };
 case "sead": {
  {private _o = [ACW_enemyAA,_pos getPos [180,_x],8,25] call _spawnObject;_targets pushBack _o;[_o] call _crew;} forEach [45,225];
  _targetProgress = 2;[_pos,4] call _guard;
 };
 case "intercept": {
  private _roles = _opts getOrDefault ["classes",["plane"]];
  private _alt = _opts getOrDefault ["alt",900];
  {
   private _class = [_x] call ACW_fnc_opClass;
   private _airPos = _pos getPos [_forEachIndex*300,270];_airPos set [2,_alt];
   private _v = createVehicle [_class,_airPos,[],0,"FLY"];
   _targets pushBack _v;
   if (!isNull _v) then {
    _v setVariable ["DCW_disable_cache",true];_v setVariable ["ACW_contractId",_id];_v setDir 90;
    _v setVelocity [if (_v isKindOf "Helicopter") then {45} else {180},0,0];_v flyInHeight _alt;
    _objects pushBack _v;[_v] call _crew;
    private _g = group driver _v;_g enableAttack true;
    {private _p = _pos getPos [2200,_x];_p set [2,_alt];private _w = _g addWaypoint [_p,0];_w setWaypointType "MOVE";_w setWaypointSpeed "FULL";_w setWaypointCompletionRadius 500;} forEach [0,120,240];
    private _cycle = _g addWaypoint [_pos,0];_cycle setWaypointType "CYCLE";
   };
  } forEach _roles;
  _targetProgress = count _roles;
 };
};
if(_required=="NIGHT")then{
 {if(!isNull _x)then{_x setPosATL(_urbanPositions select(_forEachIndex mod count _urbanPositions));};}forEach(_payload+_targets);
};
// A late patrol or ambush that walks onto the objective.
if ((_opts getOrDefault ["extraGuards",0]) > 0) then {
 private _p = [_pos getPos [500,random 360],0,150,2] call ACW_fnc_safePos;
 if (count _p == 3) then {[_p,_opts get "extraGuards",true] call _guard;};
};
private _spawnFailed = (_targets findIf {isNull _x}) >= 0 || {_kind in ["rescue","csar","airlift","escort"] && {count _payload != _payloadCount || {(_payload findIf {isNull _x || {!alive _x}}) >= 0}}} || {_kind == "relief" && {count _targets == 0 || {count _payload == 0}}};
private _marker = createMarker [_id,_pos];_marker setMarkerType "mil_objective";_marker setMarkerColor "ColorOrange";_marker setMarkerText _title;
ACW_active = createHashMapFromArray [["id",_id],["task",_id],["marker",_marker],["title",_title],["kind",_kind],["reward",_reward],["pos",_pos],["objects",_objects],["units",_units],["groups",_groups],["targets",_targets],["payload",_payload],["progress",0],["targetProgress",_targetProgress],["started",time],["lastTick",time],["required",_required],["boarded",[]],["disarmed",[]],["reconDone",false],["deliveryDriven",false]];
if (_spawnFailed) exitWith {[false,"Не удалось разместить все цели. Выберите задание повторно.",false] call ACW_fnc_finish;false};
ACW_active set["nightOnly",_nightOnly];
ACW_active set["opts",_opts];
if ("timeLimit" in _opts) then {ACW_active set ["deadline",time+(_opts get "timeLimit")];};
[_player,_id,[_briefing,_title,_title],_pos,"ASSIGNED",1,true] call BIS_fnc_taskCreate;
hint format ["%1
%2
Награда: %3 очков и 1 пакет разведданных.%4",_title,_briefing,_reward,if ("timeLimit" in _opts) then {format ["
Лимит времени: %1 мин.",round((_opts get "timeLimit")/60)]} else {""}];
diag_log format ["[ACW] Contract accepted: %1 kind=%2 targets=%3 payload=%4",_id,_kind,count _targets,count _payload];
true
