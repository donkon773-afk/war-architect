/* Called on the scenario server every two seconds. All mission objects stay live in air operations. */
if (!isServer) exitWith {};
private _active = missionNamespace getVariable ["ACW_active",createHashMap];
if (count _active == 0) exitWith {};
if(_active getOrDefault["nightOnly",false] && {sunOrMoon>=0.2})exitWith{[false,"Рассвело: время ночной операции истекло."]call ACW_fnc_finish;};
if (time > (_active getOrDefault ["deadline",1e12])) exitWith {[false,"Время операции истекло."] call ACW_fnc_finish;};
private _opts = _active getOrDefault ["opts",createHashMap];
// Stealth operations stay playable after detection, at half the reward.
if (_opts getOrDefault ["stealth",false] && {!(_active getOrDefault ["detected",false])} && {((_active getOrDefault ["units",[]]) findIf {alive _x && {side group _x == SIDE_ENEMY} && {_x knowsAbout player > 2.5}}) >= 0}) then {
 _active set ["detected",true];_active set ["reward",round ((_active get "reward")*0.5)];
 hint "Вас обнаружили. Операцию можно продолжить, но награда уменьшена вдвое.";
};
if ([_active] call ACW_fnc_warOperationTick) exitWith {};
private _kind = _active get "kind";
private _targets = _active getOrDefault ["targets",[]];
private _payload = _active getOrDefault ["payload",[]];
private _pos = _active get "pos";
private _now = time;
private _delta = ((_now - (_active getOrDefault ["lastTick",_now])) max 0) min 5;
_active set ["lastTick",_now];
private _success = false;
private _failure = "";
private _progress = _active getOrDefault ["progress",0];
switch _kind do {
 case "delivery": {
  private _v = _targets param [0,objNull];
  if (isNull _v || {!alive _v}) then {_failure = "Грузовик уничтожен.";} else {
   if (driver _v == player) then {_active set ["deliveryDriven",true];};
   _success = (_active getOrDefault ["deliveryDriven",false]) && {_v distance2D ACW_basePos < 100} && {abs speed _v < 5} && {player distance _v < 30};
   _progress = if (_success) then {1} else {0};
  };
 };
 case "rescue";
 case "csar";
 case "escort";
 case "airlift": {
  private _need = _active getOrDefault ["targetProgress",2];
  if (count _payload != _need || {(_payload findIf {isNull _x || {!alive _x}}) >= 0}) then {_failure = "Один из людей погиб. Требовалось сохранить всех.";} else {
   private _boarded = _active getOrDefault ["boarded",[]];
   private _airArrived = _active getOrDefault ["airArrived",[]];
   private _destination = if (_kind in ["airlift","escort"]) then {_pos} else {ACW_basePos};
   {
    private _v = vehicle _x;
    if (_v isKindOf "Helicopter" && {driver _v == player} && {_x getVariable ["ACW_released",false]}) then {
     private _payloadIndex = _x getVariable ["ACW_payloadIndex",-1];
     _boarded pushBackUnique _payloadIndex;
     if (_v distance2D _destination < 150 && {(getPosATL _v select 2) < 30}) then {_airArrived pushBackUnique _payloadIndex;};
    };
   } forEach _payload;
   _active set ["boarded",_boarded];
   _active set ["airArrived",_airArrived];
   _progress = {_x getVariable ["ACW_released",false] && {vehicle _x == _x} && {_x distance2D _destination < 65} && {_kind in ["rescue","escort"] || {(_x getVariable ["ACW_payloadIndex",-1]) in _boarded && {(_x getVariable ["ACW_payloadIndex",-1]) in _airArrived}}}} count _payload;
   _success = _progress == _need && {player distance2D _destination < 150};
  };
 };
 case "eod": {
  private _disarmed = _active getOrDefault ["disarmed",[]];
  {if (!(_forEachIndex in _disarmed) && {isNull _x || {!mineActive _x}}) exitWith {_failure = "СВУ взорвалось или было уничтожено. Требуется безопасное обезвреживание действием.";};} forEach _targets;
  _progress = count _disarmed;_success = _progress == 3 && {_failure == ""};
 };
 case "recon": {
  private _terminal = _targets param [0,objNull];
  if (isNull _terminal || {!alive _terminal}) then {_failure = "Терминал уничтожен до получения данных.";} else {
   _success = _active getOrDefault ["reconDone",false];_progress = if (_success) then {1} else {0};
  };
 };
 case "defend": {
  private _relay = _targets param [0,objNull];
  if (isNull _relay || {!alive _relay}) then {_failure = "Ретранслятор уничтожен.";} else {
   private _hostiles = allUnits select {alive _x && {side group _x == SIDE_ENEMY} && {!captive _x} && {_x distance2D _pos < 100}};
   if (alive player && {player distance2D _pos < 80} && {count _hostiles == 0}) then {_progress = _progress + _delta;};
   _success = _progress >= (_active getOrDefault ["targetProgress",180]);
  };
 };
 case "relief": {
  if (({alive _x} count _payload) == 0) then {_failure = "Союзное отделение погибло.";} else {
   // attackers that are dead or driven off no longer threaten the squad
   _progress = {!alive _x || {_x distance2D _pos > 900}} count _targets;
   _success = _progress >= (((count _targets) - 1) max 1);
   // the relieved squad stays in the world as ordinary allied infantry
   if (_success) then {{_x setVariable ["ACW_contractId",""];} forEach _payload;};
  };
 };
 case "observe": {
  private _subject = _targets param [0,objNull];
  if (isNull _subject || {!alive _subject}) then {_failure = "Цель наблюдения уничтожена. Требовалось только наблюдать.";} else {
   private _range = player distance2D _subject;
   private _seen = ((_active getOrDefault ["units",[]]) findIf {alive _x && {_x knowsAbout player > 2.5}}) >= 0;
   if (alive player && {vehicle player == player} && {_range > 200} && {_range < 900} && {!_seen} && {!terrainIntersectASL [eyePos player,(getPosASL _subject) vectorAdd [0,0,2]]}) then {_progress = _progress + _delta;};
   _success = _progress >= (_active getOrDefault ["targetProgress",120]);
  };
 };
 case "strike";
 case "destroy";
 case "destroyArmor";
 case "sead";
 case "intercept": {
  _progress = {!alive _x || {_x isKindOf "LandVehicle" && {!canMove _x} && {(crew _x findIf {alive _x}) < 0}}} count _targets;
  _success = count _targets > 0 && {_progress == count _targets};
  private _escape = _opts getOrDefault ["escapePos",[]];
  if (!_success && {count _escape >= 2} && {(_targets findIf {alive _x && {_x distance2D _escape < 200}}) >= 0}) then {_failure = "Колонна дошла до пункта назначения.";};
 };
};
_active set ["progress",_progress];
if (_failure != "") exitWith {[false,_failure] call ACW_fnc_finish;};
if (_success) then {[true,"Условия задания выполнены."] call ACW_fnc_finish;};
