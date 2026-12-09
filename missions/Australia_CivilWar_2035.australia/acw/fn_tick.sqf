/* Called on the scenario server every two seconds. All mission objects stay live in air operations. */
if (!isServer) exitWith {};
private _active = missionNamespace getVariable ["ACW_active",createHashMap];
if (count _active == 0) exitWith {};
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
 case "airlift": {
  if (count _payload != 2 || {(_payload findIf {isNull _x || {!alive _x}}) >= 0}) then {_failure = "Один из людей погиб. Требуется спасти обоих.";} else {
   private _boarded = _active getOrDefault ["boarded",[]];
   private _airArrived = _active getOrDefault ["airArrived",[]];
   private _destination = if (_kind == "airlift") then {_pos} else {ACW_basePos};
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
   _progress = {_x getVariable ["ACW_released",false] && {vehicle _x == _x} && {_x distance2D _destination < 65} && {_kind == "rescue" || {(_x getVariable ["ACW_payloadIndex",-1]) in _boarded && {(_x getVariable ["ACW_payloadIndex",-1]) in _airArrived}}}} count _payload;
   _success = _progress == 2 && {player distance2D _destination < 150};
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
   private _hostiles = allUnits select {alive _x && {side group _x == east} && {!captive _x} && {_x distance2D _pos < 100}};
   if (alive player && {player distance2D _pos < 80} && {count _hostiles == 0}) then {_progress = _progress + _delta;};
   _success = _progress >= 180;
  };
 };
 case "destroy";
 case "destroyArmor";
 case "sead";
 case "intercept": {
  _progress = {!alive _x} count _targets;
  _success = count _targets > 0 && {_progress == count _targets};
 };
};
_active set ["progress",_progress];
if (_failure != "") exitWith {[false,_failure] call ACW_fnc_finish;};
if (_success) then {[true,"Условия задания выполнены."] call ACW_fnc_finish;};
