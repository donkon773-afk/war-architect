params ["_active"];
private _kind=_active get "kind";
if(_kind in["sam_delivery","sam_escort"])exitWith{true};
if(!(_kind in["superiority","tu22","tu95","warHvt","warSam","warRadar","warMlrs"]))exitWith{false};
private _id=_active getOrDefault["keyId",""];
if(_id!="")then{
 private _keys=(ACW_war get "targets")select{_x get "id"==_id};
 if(count _keys==1 && {(_keys select 0)get "done"})then{[true,"Ключевая цель уничтожена; результат учтён в кампании."]call ACW_fnc_finish;};
}else{
 private _targets=_active get "targets";
 _active set["progress",{!isNull _x && {!alive _x}}count _targets];
 if((_targets findIf{isNull _x})>=0)then{[false,"Цель удалена редактором или внешним модом: уничтожение не подтверждено."]call ACW_fnc_finish;}else{
  if(count _targets>0 && {{alive _x}count _targets==0})then{[true,"Воздушная группировка противника уничтожена совместно с союзниками."]call ACW_fnc_finish;}else{
   if(time>(_active get "expires"))then{[false,"Отведённое время перехвата истекло."]call ACW_fnc_finish;};
  };
 };
};
true
