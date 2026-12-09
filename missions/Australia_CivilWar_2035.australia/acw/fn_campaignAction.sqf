/* [objectiveObject,key] spawn ACW_fnc_campaignAction; local SP interaction. */
params [["_object",objNull,[objNull]],["_key","",[""]]];
if (!isServer || {isNull _object} || {isNull player} || {!alive player}) exitWith {};
private _actor = player;
if (_key == "RESTORE") exitWith {
 if (_object != _actor) exitWith {};
 private _restored = 0;
 {
  _x params ["_nodeKey","_title","_oldObject","_done","_pos"];
  if (!_done && {isNull _oldObject}) then {
   private _class = switch (_nodeKey) do {case "COMMS":{"Land_Communication_F"};case "SUPPLY":{"Land_Cargo_HQ_V1_F"};default {"Land_Portable_generator_F"}};
   private _newObject = createVehicle [_class,_pos,[],0,"NONE"];
   if (!isNull _newObject) then {
    _newObject setVariable ["DCW_disable_cache",true];
    _newObject setVariable ["ACW_nodeKey",_nodeKey,true];
    _newObject setDamage 0.35;
    _newObject allowDamage false;
    _newObject addAction [format ["Восстановить: %1 (20 секунд)",_title],{
     params ["_target","_caller","_actionId","_nodeKey"];
     [_target,_nodeKey] spawn ACW_fnc_campaignAction;
    },_nodeKey,2,true,true,"","alive _this && {vehicle _this == _this} && {_this distance2D _target < 5}",50];
    _x set [2,_newObject];
    _restored = _restored + 1;
   };
  };
 } forEach ACW_mainNodes;
 hint format ["Восстановлено удалённых объектов: %1. Условия задач и прогресс сохранены.",_restored];
 [] call ACW_fnc_campaignTick;
 if (!isNil "ACW_fnc_zeusSync") then {[] call ACW_fnc_zeusSync;};
};
if (_key == "SEARCH") exitWith {
 if (_actor distance _object > 3 || {alive _object} || {_object getVariable ["ACW_searched",false]}) exitWith {};
 if ((ACW_targets findIf {(_x select 2) isEqualTo _object}) < 0) exitWith {};
 _object setVariable ["ACW_searched",true,true];
 addToRemainsCollector [_object];
 ACW_intel = (missionNamespace getVariable ["ACW_intel",0]) + 1;
 hint format ["Получены документы командира. Разведданные: %1.",ACW_intel];
 [] call ACW_fnc_campaignTick;
 if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
};
private _index = ACW_mainNodes findIf {(_x select 0) == _key && {(_x select 2) isEqualTo _object}};
// Object-to-object distance uses model centres: a tall radio mast's centre is
// several metres above the engineer. Repairs are made on foot at its ground base.
if (_index < 0 || {vehicle _actor != _actor} || {_actor distance2D _object > 5}) exitWith {};
if ((ACW_mainNodes select _index) select 3) exitWith {hint "Этот узел уже восстановлен.";};
if (_object getVariable ["ACW_repairBusy",false]) exitWith {hint "Восстановление уже идёт.";};
private _targetId = switch (_key) do {case "SUPPLY":{"BLOCKADE"};case "COMMS":{"AIRDEF"};default {"COUNTER"}};
private _targetIndex = ACW_targets findIf {(_x select 0) == _targetId};
if (_targetIndex < 0 || {!((ACW_targets select _targetIndex) select 3)}) exitWith {hint "Сначала ликвидируйте командира, отвечающего за этот участок. Его задача указана в журнале.";};
if (_key == "SUPPLY" && {isNull ACW_supplyTruck || {!alive ACW_supplyTruck} || {ACW_supplyTruck distance2D _object > 65}}) exitWith {hint "Доставьте грузовой HEMTT со стартовой базы в пределах 65 м от пункта снабжения.";};
private _hostiles = {params ["_pos"];(allUnits findIf {alive _x && {side group _x == east} && {_x distance2D _pos < 150}}) >= 0};
if ([getPosATL _object] call _hostiles) exitWith {hint "Сначала очистите 150 м вокруг узла от противника.";};
_object setVariable ["ACW_repairBusy",true];
private _initialPos = getPosATL _actor;
private _initialDamage = damage _actor;
private _deadline = time + 20;
private _interrupted = false;
while {time < _deadline} do {
 if (!alive _actor || {isNull _object} || {vehicle _actor != _actor} || {_actor distance _initialPos > 2} || {_actor distance2D _object > 5} || {damage _actor > _initialDamage + 0.001} || {[getPosATL _object] call _hostiles}) exitWith {_interrupted = true;};
 if (_key == "SUPPLY" && {isNull ACW_supplyTruck || {!alive ACW_supplyTruck} || {ACW_supplyTruck distance2D _object > 65}}) exitWith {_interrupted = true;};
 hintSilent format ["Восстановление: %1 сек.\nНе двигайтесь и не вступайте в бой.",ceil (_deadline-time)];
 sleep 0.25;
};
_object setVariable ["ACW_repairBusy",false];
if (_interrupted) exitWith {hint "Восстановление прервано: движение, повреждение, противник или потеря груза. Повторите после устранения помех.";};
if ((ACW_mainNodes select _index) select 3) exitWith {};
(ACW_mainNodes select _index) set [3,true];
_object setDamage 0;
DCW_SCORE = (missionNamespace getVariable ["DCW_SCORE",0]) + 300;
ACW_intel = (missionNamespace getVariable ["ACW_intel",0]) + 1;
["ACW_node_"+_key,"SUCCEEDED",true] call BIS_fnc_taskSetState;
("ACW_node_"+_key) setMarkerColor "ColorWEST";
if (_key == "SUPPLY") then {ACW_supplyTruck setVariable ["ACW_cargoDelivered",true,true];deleteMarker "ACW_mainCargo";};
hint format ["%1 восстановлен. +300 очков, +1 разведданное.",(ACW_mainNodes select _index) select 1];
diag_log format ["[ACW][CAMPAIGN] NODE_COMPLETE %1",_key];
[] call ACW_fnc_campaignTick;
if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
