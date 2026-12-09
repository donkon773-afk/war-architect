from pathlib import Path
r=Path('missions/Australia_CivilWar_2035_Host.australia/acw')
p=r/'fn_hostSaveMenu.sqf';s=p.read_text('utf-8');s=s.replace('_status="<t color=\'#E6AB77\'>"+_error+"</t>";','_status=_status+"<br/><t color=\'#E6AB77\'>"+_error+"</t>";');s=s.replace('private _error=','''if(_exists)then{
 private _snapshot=profileNamespace getVariable[ACW_persistenceKey,[]];
 if(count _snapshot==17)then{
  private _factions=_snapshot select 14;
  private _labels=[];
  {private _encoded=(_factions select _x)select 1;private _parsed=parseSimpleArray("["+_encoded+"]");if(count _parsed==1)then{_labels pushBack getText(configFile>>"CfgFactionClasses">>(_parsed select 0)>>"displayName");};}forEach[3,4];
  _status=_status+format["<br/>Фракции сохранения: %1 → %2",_labels param[0,""],_labels param[1,""]];
 };
};
private _error=''');s=s.replace('Нужен тот же профиль Arma.','Нужен тот же профиль Arma. При старте можно выбрать любую фракцию: загрузка восстановит фракции и стороны сохранения.');p.write_text(s,'utf-8')
p=r/'war/fn_warAirTick.sqf';s=p.read_text('utf-8');mark='ACW_war set["airFlights",_flights];';i=s.rfind(mark);s=s[:i]+'''// A modest extra CAS chance, still inside the shared aircraft budget.
if(_count+3<=(ACW_warConfig get "aircraftLimit") && {random 1<0.45})then{
 private _origin=_pos getPos[6500,80];_origin set[2,900];
 private _cas=[1,[1,"cas"]call ACW_fnc_warAssetClass,_origin,_pos,0]call ACW_fnc_warSpawn;
 private _plane=(_cas select 0)param[0,objNull];
 if(!isNull _plane)then{
  _plane setVariable["ACW_cas",true];
  _flights pushBack(createHashMapFromArray[["objects",_cas select 0],["groups",_cas select 1],["until",time+540],["operation",false]]);
 };
};
'''+s[i:];p.write_text(s,'utf-8')
p=r/'war/fn_airNetwork.sqf';s=p.read_text('utf-8');s+='''
// CAS uses the native weapon AI with its loaded cannon, bombs and guided missiles.
{if(_x getVariable["ACW_cas",false] && {{isPlayer _x}count crew _x==0})then{
 private _v=_x;private _side=side group driver _v;
 private _ground=(getSensorTargets _v)select{private _t=_x select 0;alive _t && {_t isKindOf "LandVehicle"} && {(_side getFriend(side group effectiveCommander _t))<0.6}};
 if(count _ground>0)then{private _t=(_ground select 0)select 0;driver _v reveal[_t,4];driver _v doTarget _t;driver _v doFire _t;};
};}forEach _platforms;
''';p.write_text(s,'utf-8')
