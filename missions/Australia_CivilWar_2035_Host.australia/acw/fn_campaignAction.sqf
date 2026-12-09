params ["_object","_key"];
if (_key!="RESTORE" || {!isServer} || {isNil "ACW_war"}) exitWith {};
private _count=0;
{
 if (!(_x get "done")) then {
  private _objects=_x get "objects";
  if ((_objects findIf {isNull _x})>=0 || {count _objects==0}) then {
   [_objects+(_x getOrDefault["guards",[]]),_x get "groups"] call ACW_fnc_warCleanup;
   _x set["spawned",false];_x set["objects",[]];_x set["groups",[]];_x set["guards",[]];_x set["guardsCreated",false];_x set["nextSpawn",0];
   if (player distance2D (_x get "pos")<14000 || {_x getOrDefault["pinned",false]}) then {[_x]call ACW_fnc_warTargetSpawn;_count=_count+1;};
  };
 };
} forEach(ACW_war get "targets");
hint format["Восстановлено удалённых целей поблизости: %1. Дальние появятся при приближении; уничтоженные цели не возвращаются.",_count];
