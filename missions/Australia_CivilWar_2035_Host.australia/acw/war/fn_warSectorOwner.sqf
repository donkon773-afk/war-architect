params ["_sector","_owner",["_reason","Бой за населённый пункт"]];
if(!isServer || {_sector get "owner"==_owner})exitWith{false};
private _old=_sector get "owner";
_sector set["owner",_owner];_sector set["capture",0];_sector set["contested",false];
_sector set["stock",floor((_sector get "stock")*0.35)];_sector set["lastChange",time];
_sector set["nativeDirty",true];
ACW_war set["nextExposure",0];
private _color=if(_owner==0)then{"ColorWEST"}else{"ColorEAST"};
(_sector get "marker")setMarkerColor _color;((_sector get "marker")+"_icon")setMarkerColor _color;
[_old,-1.2,-60]call ACW_fnc_warChange;[_owner,0.3,40]call ACW_fnc_warChange;
// Respawn positions follow territorial ownership, like service and fast travel.
{
 private _nearest=[_x get "pos"]call ACW_fnc_warNearest;
 if(_nearest get "id"==_sector get "id")then{
  private _respawn=_x getOrDefault["respawn",[]];if(count _respawn>0)then{_respawn call BIS_fnc_removeRespawnPosition;};
  _x set["respawn",if(_owner==0 && {alive(_x get "object")})then{[SIDE_FRIENDLY,_x get "pos",_x get "title"]call BIS_fnc_addRespawnPosition}else{[]}];
 };
}forEach((ACW_war get "bases")+(ACW_war get "camps"));
[format["%1: %2 контролируют %3.",_reason,if(_owner==0)then{"союзники"}else{"противники"},_sector get "title"],true]call ACW_fnc_warLog;
true
