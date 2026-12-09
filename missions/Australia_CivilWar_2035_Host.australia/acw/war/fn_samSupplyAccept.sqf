params["_template"];
if(count ACW_active>0)exitWith{false};
if(count(missionNamespace getVariable["ACW_samConvoy",createHashMap])==0)then{[]call ACW_fnc_samSupplyStart;};
private _c=missionNamespace getVariable["ACW_samConvoy",createHashMap];
if(count _c==0)exitWith{hint "Сейчас нет союзного ЗРК с запросом боекомплекта или доступного снабжения. Штаб предложит задачу при появлении потребности.";false};
_template params["_templateId","_title","_kind","_reward","_briefing"];
private _truck=_c get "truck";if(!alive _truck || {!alive(_c get "target")})exitWith{false};
_c set["accepted",true];_c set["declined",false];_c set["mode",if(_kind=="sam_delivery")then{"delivery"}else{"escort"}];
_c set["driven",0];_c set["participation",0];
_c set["taskAtBattery",false];
if(_kind=="sam_delivery")then{
 private _driver=driver _truck;
 if(!isNull _driver && {!isPlayer _driver})then{moveOut _driver;_driver disableAI "PATH";};
 (group(_c get "driver"))setCurrentWaypoint[(group(_c get "driver")),0];
};
private _id=_c get "id";
ACW_active=createHashMapFromArray[["id",_id],["task",_id],["marker",_id],["kind",_kind],["title",_title],["reward",_reward],["pos",_c get "pos"],["targets",[_truck]],["objects",[]],["units",[]],["groups",[]],["progress",0]];
createMarker[_id,getPosATL _truck];_id setMarkerType "b_motor_inf";_id setMarkerColor "ColorWEST";_id setMarkerText _title;
private _destination=_id+"_destination";
createMarker[_destination,getPosATL(_c get "target")];_destination setMarkerType "mil_end";_destination setMarkerColor "ColorWEST";_destination setMarkerText "Разгрузка: боекомплект ЗРК";
[GROUP_PLAYERS,_id,[_briefing+format["<br/><br/>Батарея-получатель отмечена на карте: %1. Координаты %2. Остановите грузовик в пределах 180 м от ЗРК для 15-секундной разгрузки.",getText(configOf(_c get "target")>>"displayName"),mapGridPosition(_c get "target")],_title,""],_truck,"ASSIGNED",2,true,"truck"]call BIS_fnc_taskCreate;
true
