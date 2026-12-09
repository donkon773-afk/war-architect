disableSerialization;
if(!hasInterface || {!isServer})exitWith{};
if(isNull findDisplay 8890)exitWith{createDialog "ACW_HostSave";};
private _d=findDisplay 8890;
private _info=missionNamespace getVariable["ACW_saveInfo",[false,"",0,0,false]];
private _busy=missionNamespace getVariable["ACW_persistenceBusy",false];
private _ready=missionNamespace getVariable["ACW_persistenceReady",false];
private _exists=_info param[0,false];
private _status=if(_exists)then{
 format["<t color='#55D9BE'>Сохранение: %1</t><br/>Ресурсы: %2 · Уничтожено ключевых целей: %3/14%4",_info param[1,""],_info param[2,0],_info param[3,0],if(_info param[4,false])then{" · Кампания завершена"}else{""}]
}else{"Сохранённой кампании в этом профиле пока нет."};
if(_exists)then{
 private _snapshot=profileNamespace getVariable[ACW_persistenceKey,[]];
 if(count _snapshot==17)then{
  private _factions=_snapshot select 14;
  private _labels=[];
  {private _encoded=(_factions select _x)select 1;private _parsed=parseSimpleArray("["+_encoded+"]");if(count _parsed==1)then{_labels pushBack getText(configFile>>"CfgFactionClasses">>(_parsed select 0)>>"displayName");};}forEach[3,4];
  _status=_status+format["<br/>Фракции сохранения: %1 → %2",_labels param[0,""],_labels param[1,""]];
 };
};
private _error=missionNamespace getVariable["ACW_persistenceLastError",""];
if(_error!="")then{_status=_status+"<br/><t color='#E6AB77'>"+_error+"</t>";};
(_d displayCtrl 8893)ctrlSetStructuredText parseText (_status+"<br/><br/>Сохраняются прогресс, ресурсы, бойцы, техника и постройки. После ручного сохранения или загрузки включается автосохранение каждые 5 минут.<br/><br/>Продолжение: заново создайте сервер с этим сценарием и загрузите прогресс у штаба, до покупок и заданий. Нужен тот же профиль Arma. При старте можно выбрать любую фракцию: загрузка восстановит фракции и стороны сохранения.<br/><br/><t color='#F4D38B'>Незавершённые случайные задания отменяются без награды. Рейс снабжения отменяется без награды. Фронт, базы и уничтоженные цели сохраняются.</t>");
(_d displayCtrl 8891)ctrlEnable(_ready && {!_busy} && {alive player});
(_d displayCtrl 8892)ctrlEnable(_ready && {!_busy} && {_exists} && {missionNamespace getVariable["ACW_loadAvailable",false]});
(_d displayCtrl 8892)ctrlSetTooltip(if(_error!="")then{_error}else{"Загрузка доступна у штаба в свежем запуске, до покупок и заданий."});
