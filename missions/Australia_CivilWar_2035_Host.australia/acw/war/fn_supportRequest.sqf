ACW_loadAvailable=false;
params ["_kind",["_position",[]]];
if(!isServer || {!hasInterface} || {isNil "ACW_war"} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{false};
private _found=ACW_supportTypes select{_x select 0==_kind};
if(count _found!=1)exitWith{false};
if(count _position<2)exitWith{
 closeDialog 0;
 if(!isNil "ACW_supportMapEH")then{removeMissionEventHandler["MapSingleClick",ACW_supportMapEH];};
 if(!isNil "ACW_mapOrderEH")then{removeMissionEventHandler["MapSingleClick",ACW_mapOrderEH];ACW_mapOrderEH=nil;};
 ACW_supportMapKind=_kind;
 ACW_supportMapEH=addMissionEventHandler["MapSingleClick",{
  params["_units","_pos"];private _kind=ACW_supportMapKind;
  removeMissionEventHandler["MapSingleClick",ACW_supportMapEH];ACW_supportMapEH=nil;openMap false;
  [_kind,_pos]spawn ACW_fnc_supportRequest;
 }];
 openMap true;hint "Выберите цель поддержки на карте. Esc отменяет запрос без расхода ресурсов.";
 []spawn{waitUntil{uiSleep 0.2;!visibleMap};if(!isNil "ACW_supportMapEH")then{removeMissionEventHandler["MapSingleClick",ACW_supportMapEH];ACW_supportMapEH=nil;};};
 true
};
(_found select 0)params["_id","_title","_cost","_range","_rounds","_role","_air"];
if(!alive player || {time<(ACW_war get "supportUntil")})exitWith{hint "Поддержка сейчас недоступна: запрос уже выполняется или идёт перезарядка.";false};
private _sectors=ACW_war get "sectors";
private _target=[_position]call ACW_fnc_warNearest;
private _friendly=[_position,0]call ACW_fnc_warNearest;
if(count _friendly==0)exitWith{hint "Не осталось контролируемых союзных позиций.";false};
private _origin=+(_friendly get "pos");
{if(alive(_x get "object") && {([_x get "pos"]call ACW_fnc_warNearest)get "owner"==0} && {(_x get "pos")distance2D _position<_origin distance2D _position})then{_origin=+(_x get "pos");};}forEach(ACW_war get "bases");
private _neighbors=_sectors select{(_x get "id")in(_target get "neighbors") && {_x get "owner"==0}};
private _front=_target get "owner"==0 || {count _neighbors>0} || {_position distance2D _origin<3500};
private _keys=(ACW_war get "targets")select{!(_x get "done")};
private _sam=(_keys findIf{_x get "kind"=="sam" && {(_x get "pos")distance2D _position<6500}})>=0;
private _radar=(_keys findIf{_x get "kind"=="radar" && {(_x get "pos")distance2D _position<12000}})>=0;
private _danger=if(_kind=="mlrs")then{400}else{160};
private _friendlyClose=(allUnits findIf{alive _x && {side group _x in[SIDE_FRIENDLY,civilian]} && {_x distance2D _position<_danger}})>=0;
private _gate=["support",[_cost,(ACW_war get "hq")select 0,_origin distance2D _position,_range,_front,_air,_radar,_sam,_friendlyClose,time<(ACW_war get "supportUntil")]]call ACW_fnc_warRules;
if(!(_gate select 0))exitWith{hint(_gate select 1);false};
if(_air)then{
 private _airfields=_sectors select{_x get "owner"==0 && {_x get "type"in["airport","airstrip"]} && {!(_x get "contested")}};
 private _radars=vehicles select{alive _x && {damage _x<0.8} && {isVehicleRadarOn _x} && {(crew _x findIf{alive _x && {side group _x==SIDE_FRIENDLY}})>=0} && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="radar"}};
 if(count _airfields==0 || {count _radars==0})then{_gate=[false,"Для авиационной поддержки нужны контролируемый аэродром и действующая союзная РЛС. Восстановите прикрытие через каталог техники."];};
};
if(!(_gate select 0))exitWith{hint(_gate select 1);false};
// Reserve synchronously. Concurrent menu clicks cannot spend the same HQ resources twice.
private _cooldown=150-0.75*(ACW_war getOrDefault["reputation",0]);
ACW_war set["supportUntil",time+_cooldown];[0,0,-_cost]call ACW_fnc_warChange;
private _request=createHashMapFromArray[["kind",_kind],["status","QUEUED"],["fired",0],["started",time]];
ACW_war set["lastSupport",_request];
 [_origin,if(_air)then{18}else{12},"Вызов огневой поддержки"]call ACW_fnc_warActivity;
[_kind,_position,_origin,_cost,_rounds,_request]spawn ACW_fnc_supportExecute;
[format["Принят запрос: %1. Зарезервировано %2 ресурса штаба.",_title,_cost],true]call ACW_fnc_warLog;
true
