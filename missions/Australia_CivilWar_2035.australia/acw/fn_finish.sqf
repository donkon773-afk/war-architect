/* Complete/cancel exactly once. Cleanup only operation-owned entities, never player assets. */
params [["_success",false],["_reason",""]];
if (!isServer) exitWith {false};
private _active = missionNamespace getVariable ["ACW_active",createHashMap];
if (count _active == 0) exitWith {false};
// Clear synchronously before rewards or cleanup: repeated ticks/actions cannot pay twice.
ACW_active = createHashMap;
private _id = _active get "id";
private _reward = _active getOrDefault ["reward",0];
if (_success) then {
 [GROUP_PLAYERS,_reward,false,player] call DCW_fnc_updateScore;
 missionNamespace setVariable ["ACW_intel",(missionNamespace getVariable ["ACW_intel",0])+1,true];
};
[_active getOrDefault ["task",_id],if (_success) then {"SUCCEEDED"} else {"FAILED"},true] call BIS_fnc_taskSetState;
deleteMarker (_active getOrDefault ["marker",_id]);
for "_i" from 0 to 2 do {deleteMarker format ["%1_mine_%2",_id,_i]};
private _objects = +(_active getOrDefault ["objects",[]]);
private _units = +(_active getOrDefault ["units",[]]);
private _groups = +(_active getOrDefault ["groups",[]]);
// A delivered supply truck becomes a player asset after success.
if (_success && {(_active get "kind") == "delivery"}) then {
 {if (alive _x) then {_x setVariable ["ACW_contractId",""];_x setVariable ["DCW_disable_cache",true];};} forEach (_active getOrDefault ["targets",[]]);
};
[_id,_objects,_units,_groups] spawn {
 params ["_id","_objects","_units","_groups"];
 sleep 5;
 {
  if (!isNull _x && {!isPlayer _x} && {(_x getVariable ["ACW_contractId",""]) == _id}) then {deleteVehicle _x;};
 } forEach _units;
 {
  if (!isNull _x && {(_x getVariable ["ACW_contractId",""]) == _id}) then {
   // Never delete a vehicle while a player or non-operation AI occupies it.
   if ({isPlayer _x || {alive _x && {(_x getVariable ["ACW_contractId",""]) != _id}}} count crew _x == 0) then {deleteVehicle _x;} else {
    [_x,_id] spawn {params ["_asset","_id"];waitUntil {sleep 3;isNull _asset || {{isPlayer _x || {alive _x && {(_x getVariable ["ACW_contractId",""]) != _id}}} count crew _asset == 0}};if (!isNull _asset && {(_asset getVariable ["ACW_contractId",""]) == _id}) then {deleteVehicle _asset;};};
   };
  };
 } forEach _objects;
 {if (!isNull _x && {count units _x == 0}) then {deleteGroup _x;};} forEach _groups;
};
hint format ["%1
%2
%3",_active get "title",_reason,if (_success) then {format ["Получено %1 очков и 1 пакет разведданных.",_reward]} else {"Награда не начислена. Доступно новое задание."}];
diag_log format ["[ACW] Contract finished: %1 success=%2 reason=%3",_id,_success,_reason];
true
