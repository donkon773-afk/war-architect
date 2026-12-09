private _oldConvoy=ACW_war getOrDefault["convoyEvent",createHashMap];
if(count _oldConvoy>0)then{[_oldConvoy get "objects",_oldConvoy get "groups"]call ACW_fnc_warCleanup;deleteMarker "ACW_convoyEvent";};
ACW_war set["convoyEvent",createHashMap];ACW_war set["nextConvoy",time+240];
/* Called only after full validation, with persistenceBusy preventing loss callbacks. */
params["_data"];
_data params["_strength","_hq","_suppressed","_ops","_serial","_sectors","_targets","_bases","_events","_support"];
private _convoy=missionNamespace getVariable["ACW_samConvoy",createHashMap];if(count _convoy>0)then{[_convoy get "objects",_convoy get "groups"]call ACW_fnc_warCleanup;};
ACW_samConvoy=createHashMap;ACW_war set["reputation",_data param[12,0]];ACW_war set["nextSamSupply",time+360];
{[(_x get "attack")+(_x get "defence"),_x get "groups"]call ACW_fnc_warCleanup;}forEach(ACW_war get "battles");
{[_x get "objects",_x get "groups"]call ACW_fnc_warCleanup;}forEach(ACW_war get "airFlights");
{[_x get "units",_x get "groups"]call ACW_fnc_warCleanup;_x set["units",[]];_x set["groups",[]];_x set["garrisonReady",false];_x set["nextGarrison",time+10];}forEach(ACW_war get "sectors");
{[(_x get "objects")+(_x getOrDefault["guards",[]]),_x get "groups"]call ACW_fnc_warCleanup;_x set["objects",[]];_x set["guards",[]];_x set["guardsCreated",false];_x set["groups",[]];_x set["spawned",false];_x set["pinned",false];_x set["nextSpawn",0];}forEach(ACW_war get "targets");
{deleteVehicle(_x get "object");(_x get "respawn")call BIS_fnc_removeRespawnPosition;deleteMarker(_x get "id");}forEach((ACW_war get "bases")+(ACW_war get "camps"));
ACW_war set["bases",[]];ACW_war set["camps",[]];ACW_war set["battles",[]];ACW_war set["airFlights",[]];
ACW_war set["strength",+_strength];ACW_war set["hq",+_hq];ACW_war set["suppressedUntil",time+_suppressed];ACW_war set["completedOps",_ops];
ACW_war set["events",+_events];ACW_war set["supportUntil",time+_support];
{
 _x params["_id","_owner","_stock","_capture"];
 private _s=((ACW_war get "sectors")select{_x get "id"==_id})select 0;
 _s set["nativeDirty",true];_s set["owner",_owner];_s set["stock",_stock];_s set["capture",_capture];_s set["contested",false];
 private _color=if(_owner==0)then{"ColorWEST"}else{"ColorEAST"};(_s get "marker")setMarkerColor _color;((_s get "marker")+"_icon")setMarkerColor _color;
}forEach _sectors;
{
 _x params["_id","_done","_killed","_revealed","_pos"];
 private _t=((ACW_war get "targets")select{_x get "id"==_id})select 0;
 _t set["done",_done];_t set["killed",+_killed];_t set["revealed",_revealed];_t set["pos",+_pos];
 if([_t get "task"]call BIS_fnc_taskExists)then{[_t get "task",if(_done)then{"SUCCEEDED"}else{"CREATED"},false]call BIS_fnc_taskSetState;};
}forEach _targets;
{
 _x params["_id","_kind","_title","_pos","_stock","_damage"];
 private _b=[_kind,_pos,_title,_stock,_id]call ACW_fnc_baseCreate;
 if(count _b==0)then{throw format["Не удалось восстановить базу %1.",_title];};
 (_b get "object")setPosATL _pos;(_b get "object")setDamage _damage;_b set["pos",+_pos];_id setMarkerPos _pos;
 (_b get "respawn")call BIS_fnc_removeRespawnPosition;
 _b set["respawn",if(([_pos]call ACW_fnc_warNearest)get "owner"==0)then{[SIDE_FRIENDLY,_pos,_title]call BIS_fnc_addRespawnPosition}else{[]}];
}forEach _bases;
ACW_war set["baseSerial",_serial];ACW_war set["nativeDirty",true];ACW_war set["nextTick",time+5];
ACW_war set["nextStrategic",time+120];ACW_war set["nextAir",time+180];ACW_war set["nextIncome",time+60];
ACW_war set["airNextSortie",[time+300,time+420]];
ACW_logistics=createHashMap;
ACW_war set["exposure",[]];ACW_war set["cruiseBusy",false];ACW_war set["cruiseUntil",time+(_data param[11,600])];
ACW_war set["nextExposure",0];ACW_war set["lastExposure",time];[]call ACW_fnc_cruiseTick;
{_x params["_id","_risk","_detected",["_intel",0]];private _found=(ACW_war get "exposure")select{_x get "id"==_id};if(count _found>0)then{(_found select 0)set["risk",_risk];(_found select 0)set["detected",_detected];(_found select 0)set["intel",_intel];};}forEach(_data param[10,[]]);
[]call ACW_fnc_warRefresh;
// sector ownership may differ from a fresh start: plan the fleets again
[]spawn ACW_fnc_navalInit;
