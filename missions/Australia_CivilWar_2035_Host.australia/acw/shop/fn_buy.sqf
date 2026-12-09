/* SP purchase transaction. Creation succeeds before money changes. */
params [["_buyer",objNull,[objNull]],["_index",-1,[0]]];
if (!isServer || {isNull _buyer} || {!local _buyer} || {!alive _buyer}) exitWith {false};
if(!(missionNamespace getVariable["ACW_ready",false]) || {missionNamespace getVariable["ACW_catalogLoading",false]})exitWith{hint "Каталог модов ещё готовится. Прогресс показан во вкладке «Снабжение».";false};
if (missionNamespace getVariable ["ACW_buyLock",false]) exitWith {false};
private _buyElapsed = diag_tickTime - (missionNamespace getVariable ["ACW_lastBuyTick",-10]);
if (_buyElapsed >= 0 && {_buyElapsed < 0.75}) exitWith {false};
ACW_lastBuyTick = diag_tickTime;
ACW_buyLock = true;
private _success = false;
private _message = call {
 if (isNil "ACW_catalog") then {[] call ACW_fnc_catalog;};
 if (_index < 0 || {_index != floor _index} || {_index >= count ACW_catalog}) exitWith {"Сначала выберите покупку."};
 (ACW_catalog select _index) params ["_id","_category","_label","_class","_cost","_mode"];
 if (_buyer distance2D ACW_basePos > 350) exitWith {"Покупка доступна у штаба в Перте (до 350 м)."};
 private _balance = missionNamespace getVariable ["DCW_SCORE",0];
 if (!(_balance isEqualType 0) || {_balance < _cost}) exitWith {format ["Недостаточно очков. Нужно: %1.",_cost]};
 if (_cost <= 0 || {!isClass (configFile >> "CfgVehicles" >> _class)}) exitWith {"Этот объект недоступен в загруженных модах."};
 if (_mode == "unit" && {{alive _x} count units group _buyer >= 24}) exitWith {"Лимит вашего отряда: 24 живых бойца."};
 ACW_groups = (missionNamespace getVariable ["ACW_groups",[]]) select {!isNull _x && {{alive _x} count units _x > 0}};
 if (_mode == "group" && {count ACW_groups >= 8}) exitWith {"Лимит управления: 8 отдельных отрядов."};
 private _created = [];
 private _newGroup = grpNull;
 private _failure = "";
 private _droneCrew=[];private _droneGroup=grpNull;
 private _previousTerminal="";private _previousUAV=objNull;private _newTerminal="";
 private _undoDrone={
  if(_newTerminal!="")then{
   _buyer connectTerminalToUAV objNull;
   _buyer unlinkItem _newTerminal;
   if(_previousTerminal!="")then{_buyer linkItem _previousTerminal;};
   if(!isNull _previousUAV)then{_buyer connectTerminalToUAV _previousUAV;};
  };
  {deleteVehicle _x;}forEach _droneCrew;
  if(!isNull _droneGroup)then{deleteGroup _droneGroup;};
 };
 if (_mode == "vehicle") then {
  private _plane = _class isKindOf "Plane";
  private _heli = _class isKindOf "Helicopter";
  private _boat = _class isKindOf "Ship";
  private _origin = if (_plane) then {+ACW_airPos} else {+ACW_basePos};
  private _spawn = [];
  if (_boat) then {
   private _water=[_origin,30,15000,15,2,0,0,[],[[],[]]]call BIS_fnc_findSafePos;
   if(count _water>=2 && {surfaceIsWater _water})then{_spawn=[_water select 0,_water select 1,0];}else{_failure="Рядом со штабом не найдено свободной акватории. Очки сохранены.";};
  }else{if (_plane) then {
   if (count (nearestObjects [_origin,["LandVehicle","Air","Ship"],40]) == 0) then {_spawn = _origin findEmptyPosition [0,12,_class];};
   if (count _spawn == 0) then {_failure = "ВПП занята. Уберите технику с точки выдачи самолётов.";};
  } else {
   _spawn = _origin findEmptyPosition [if (_heli) then {45} else {15},if (_heli) then {220} else {140},_class];
   if (count _spawn == 0) then {_failure = "На базе нет свободного места для этой техники.";};
  };};
  if (count _spawn > 0) then {
   if (!_boat && {surfaceIsWater _spawn}) then {_failure = "Площадка оказалась в воде. Покупка отменена.";} else {
    private _vehicle = createVehicle [_class,_spawn,[],0,"CAN_COLLIDE"];
    if (isNull _vehicle) then {_failure = "Не удалось создать технику. Очки сохранены.";} else {
     _vehicle setDir (if (_plane) then {ACW_airDir} else {0});
     _vehicle setPosATL [_spawn select 0,_spawn select 1,0.1];
     _vehicle lock 0;
     _vehicle setVariable ["ACW_purchased",true,true];
     _vehicle setVariable ["ACW_owned",true,true];
     _vehicle setVariable ["DCW_disable_cache",true];
     _vehicle setVariable ["ACW_owner",_buyer,true];
     if(getNumber(configFile>>"CfgVehicles">>_class>>"isUav")==1)then{
      createVehicleCrew _vehicle;
      _droneCrew=crew _vehicle;
      _droneGroup=createGroup[side group _buyer,true];
      _droneCrew joinSilent _droneGroup;
      {_x setVariable["DCW_disable_cache",true];_x setVariable["ACW_owned",true,true];}forEach _droneCrew;
      _previousTerminal=_buyer getSlotItemName 612;_previousUAV=getConnectedUAV _buyer;
      _newTerminal=(switch(side group _buyer)do{case west:{"B"};case east:{"O"};default{"I"}})+"_UavTerminal";
      _buyer linkItem _newTerminal;
      if(count _droneCrew==0 || {!(_buyer connectTerminalToUAV _vehicle)})then{_failure="Не удалось подключить управление беспилотником. Покупка отменена, очки сохранены.";};
     };
     _created pushBack _vehicle;
    };
   };
  };
 } else {
  private _classes = [_class];
  private _targetGroup = group _buyer;
  if (_mode == "group") then {
   private _recipe = ACW_groupRecipes select {(_x select 0) == _id};
   if (count _recipe != 1) then {_failure = "Состав отряда не найден.";} else {_classes = +((_recipe select 0) select 1);};
   if (_failure == "") then {_newGroup = createGroup [side group _buyer,true];_targetGroup = _newGroup;};
  };
  if (isNull _targetGroup) then {_failure = "Не удалось создать группу.";};
  if (_failure == "") then {
   {
    private _spawn = ACW_basePos findEmptyPosition [6,90,_x];
    if (count _spawn == 0 || {surfaceIsWater _spawn}) exitWith {_failure = "Нет безопасного места для бойцов.";};
    private _unit = _targetGroup createUnit [_x,_spawn,[],0,"NONE"];
    if (isNull _unit) exitWith {_failure = "Не удалось создать всех бойцов. Очки сохранены.";};
    // Match native recruitment: install DCW injury/revive handlers on purchased AI.
    if (!isNil "DCW_fnc_resetStateAI") then {_unit call DCW_fnc_resetStateAI;};
    _unit setSkill 0.65;
    // Quick to take and pass on orders, and no running away from the commander's task.
    _unit setSkill ["commanding",1];_unit setSkill ["general",0.9];_unit setSkill ["courage",1];_unit setSkill ["spotTime",0.8];_unit allowFleeing 0;
    _unit setVariable ["ACW_purchased",true,true];
    _unit setVariable ["ACW_owned",true,true];
    _unit setVariable ["DCW_disable_cache",true];
    _created pushBack _unit;
   } forEach _classes;
  };
 };
 if (_failure != "" || {count _created == 0}) exitWith {
  call _undoDrone;
  {deleteVehicle _x;} forEach _created;
  if (!isNull _newGroup) then {deleteGroup _newGroup;};
  if (_failure == "") then {"Покупка не завершена. Очки сохранены."} else {_failure}
 };
 // Native DCW rewards/support may change the shared balance during a scheduled call.
 private _commitBalance = missionNamespace getVariable ["DCW_SCORE",0];
 if (_commitBalance < _cost) exitWith {
  call _undoDrone;
  {deleteVehicle _x;} forEach _created;
  if (!isNull _newGroup) then {deleteGroup _newGroup;};
  "Баланс изменился во время покупки. Покупка отменена, очки не списаны."
 };
 DCW_SCORE = _commitBalance - _cost;
 publicVariable "DCW_SCORE";
 ACW_assets append _created;
 ACW_assets append _droneCrew;
 if(_newTerminal!="" && {_previousTerminal!=""} && {_previousTerminal!=_newTerminal})then{
  if(_buyer canAdd _previousTerminal)then{_buyer addItem _previousTerminal;}else{(_created select 0)addItemCargoGlobal[_previousTerminal,1];};
 };
 if (_mode == "vehicle") then {
  private _asset = _created select 0;
  private _marker = createMarker [format ["ACW_purchase_%1",count ACW_assets],getPosATL _asset];
  _marker setMarkerType "mil_dot";
  _marker setMarkerColor "ColorWEST";
  _marker setMarkerText _label;
  [_asset,_marker] spawn {
   params ["_asset","_marker"];
   while {!isNull _asset && {alive _asset}} do {_marker setMarkerPos getPosATL _asset;sleep 5;};
   deleteMarker _marker;
  };
 };
 if (_mode == "group") then {
  ACW_groupSerial = (missionNamespace getVariable ["ACW_groupSerial",0]) + 1;
  _newGroup setGroupIdGlobal [format ["Поддержка %1",ACW_groupSerial]];
  _newGroup setVariable ["ACW_owned",true,true];
  _newGroup setVariable ["ACW_commander",_buyer,true];
  _newGroup setVariable ["ACW_order","HOLD",true];
  ACW_groups pushBack _newGroup;
  _buyer hcSetGroup [_newGroup];
  _newGroup setCombatMode "YELLOW";
  _newGroup setBehaviourStrong "AWARE";
  _newGroup setSpeedMode "NORMAL";
  // The squad waits in formation and stays free to take a High Command waypoint (see fn_order, HOLD).
  {_x doFollow leader _newGroup;} forEach units _newGroup;
 };
 if (_mode == "unit") then {
  (group _buyer) selectLeader _buyer;
  {_x doFollow _buyer;} forEach _created;
 };
 _success = true;ACW_loadAvailable=false;
 format ["Куплено: %1\nСтоимость: %2\nОсталось: %3\n%4",_label,_cost,DCW_SCORE,if (_mode == "vehicle") then {"Техника без экипажа. Самолёты — на ВПП; остальная техника — у штаба."} else {if (_mode == "group") then {"Отдельный отряд доступен в управлении отрядами и High Command."} else {"Боец присоединился к вашему отряду."}}]
};
ACW_buyLock = false;
hint _message;
if (_success && {!isNil "ACW_fnc_zeusSync"}) then {[] call ACW_fnc_zeusSync;};
if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
_success
