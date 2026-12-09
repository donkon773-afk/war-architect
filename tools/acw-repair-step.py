from pathlib import Path
r=Path('missions/Australia_CivilWar_2035_Host.australia')
p=r/'acw/fn_uiAction.sqf';s=p.read_text('utf-8');s=s.replace('case "GROUND":{true};','case "GROUND":{true};case "NIGHT":{sunOrMoon<0.2};');s=s.replace('case "GROUND":{"Наземная операция. Подходит любой транспорт."};','case "GROUND":{"Наземная операция. Подходит любой транспорт."};case "NIGHT":{"Только ночью. Проникните в населённый пункт и завершите условия до рассвета."};');p.write_text(s,'utf-8')
p=r/'acw/persistence/fn_hostLoad.sqf';s=p.read_text('utf-8').replace('"marker_base"setMarkerPos START_POSITION;', 'if(!isNull(missionNamespace getVariable["ACW_arsenalCrate",objNull]))then{ACW_arsenalCrate setPosATL(START_POSITION getPos[8,90]);};\n "marker_base"setMarkerPos START_POSITION;');p.write_text(s,'utf-8')
for p in (r/'DCW/functions/Spawn').glob('*.sqf'):
 s=p.read_text('utf-8-sig');t=s.replace('_connectedRoad = _roadConnectedTo select 0;','_connectedRoad = _roadConnectedTo param [0,_road];')
 if t!=s:p.write_text(t,'utf-8')
p=r/'acw/war/fn_warBattle.sqf';s=p.read_text('utf-8').replace('count allUnits>=90','count allUnits>=70');s=s.replace('{private _wp=[_x,1];_wp setWaypointType "GUARD";}forEach(_cover select 1);','''private _lead=(_formation select 0)param[0,objNull];
  {private _g=_x;_g setVariable["ACW_escort",_lead];private _wp=[_g,1];_wp setWaypointType "MOVE";}forEach(_cover select 1);''');p.write_text(s,'utf-8')
p=r/'acw/war/fn_airNetwork.sqf';s=p.read_text('utf-8');s+='''
// Ground escorts keep a standoff behind their formation; no extra infinite scripts.
{private _lead=_x getVariable["ACW_escort",objNull];
 if(!isNull _lead && {alive _lead} && {local _x} && {time>(_x getVariable["ACW_escortUpdate",0])})then{
  _x setVariable["ACW_escortUpdate",time+20];
  private _pos=_lead getPos[220,getDir _lead+180];
  if(leader _x distance2D _pos>120)then{[_x,1]setWaypointPosition[_pos,40];_x setCurrentWaypoint[_x,1];};
 };
}forEach allGroups;
''';p.write_text(s,'utf-8')
