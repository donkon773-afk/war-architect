/* Pure preflight. Returns [valid,reason]. No world mutation on malformed/missing-mod data. */
params ["_snapshot"];
if !(_snapshot isEqualType []) exitWith {[false,"Неверный формат сохранения."]};
if (count _snapshot != 17) exitWith {[false,"Неизвестная структура сохранения."]};
_snapshot params ["_version","_world","_mission","_stamp","_economy","_targets","_nodes","_entities","_groups","_playerId","_truck","_zones","_camp","_environment","_factions","_native","_frontline"];
if (_version != 2 || {_world != worldName} || {_mission != missionName}) exitWith {[false,"Сохранение относится к другой версии, карте или сценарию."]};
if !(_economy isEqualType [] && {count _economy==6} && {_targets isEqualType []} && {count _targets==0} && {_nodes isEqualType []} && {count _nodes==0} && {_entities isEqualType []} && {count _entities>0} && {count _entities<=2000} && {_groups isEqualType []} && {_zones isEqualType []} && {_camp isEqualType []} && {_environment isEqualType []} && {count _environment==4}) exitWith {[false,"Повреждены разделы сохранения."]};
private _reason="";
private _primitive={params ["_value",["_depth",0]];if (_depth>30) exitWith {false};if (_value isEqualType []) exitWith {(_value findIf {!([_x,_depth+1] call _primitive)})<0};(_value isEqualType "") || {_value isEqualType true} || {_value isEqualType 0 && {finite _value}}};
if !([_snapshot] call _primitive) exitWith {[false,"Сохранение содержит недопустимые ссылки или числа."]};
private _keys=["SIDE_FRIENDLY","SIDE_ENEMY","SIDE_CIV","FACTION_PLAYER","FACTION_ENEMY","FACTION_CIV","FACTION_FRIENDLY"];
if !(_factions isEqualType [] && {count _factions==7})exitWith{[false,"Повреждены фракции сохранения."]};
private _factionError=false;
{
 if !(_x isEqualType [] && {count _x==2} && {_x select 0==_keys select _forEachIndex} && {(_x select 1)isEqualType ""})exitWith{_factionError=true;};
 if(_forEachIndex<3)then{
  if !(toUpper(_x select 1)in["WEST","EAST","GUER","CIV"])then{_factionError=true;};
 }else{
  private _value=parseSimpleArray("["+(_x select 1)+"]");
  if(count _value!=1 || {!((_value select 0)isEqualType "")} || {!isClass(configFile>>"CfgFactionClasses">>(_value select 0))})then{_factionError=true;};
 };
}forEach _factions;
if(_factionError || {(_factions select 0 select 1)==(_factions select 1 select 1)})exitWith{[false,"Не загружены фракции сохранения или повреждены стороны."]};
if !(_native isEqualType [] && {count _native==3} && {(_native select 0) isEqualType 0} && {(_native select 1) isEqualType 0} && {(_native select 2) isEqualType []} && {count (_native select 2)==3}) exitWith {[false,"Повреждены данные базы или возрождений."]};
if(((_native select 2)findIf{!(_x isEqualType 0) || {!finite _x}})>=0)exitWith{[false,"Повреждены координаты штаба."]};
if(((_native select 2)select 0)<0 || {((_native select 2)select 1)<0} || {((_native select 2)select 0)>worldSize} || {((_native select 2)select 1)>worldSize})exitWith{[false,"Штаб в сохранении расположен вне карты."]};
if !((_economy select 0) isEqualType 0 && {(_economy select 1) isEqualType 0} && {(_economy select 2) isEqualType true} && {(_economy select 3) isEqualType 0} && {(_economy select 4) isEqualType 0} && {(_economy select 5) isEqualType true}) exitWith {[false,"Повреждён прогресс кампании."]};
private _classExists={params ["_name"];_name=="" || {isClass(configFile >> "CfgWeapons" >> _name)} || {isClass(configFile >> "CfgMagazines" >> _name)} || {isClass(configFile >> "CfgVehicles" >> _name)} || {isClass(configFile >> "CfgGlasses" >> _name)}};
private _inventoryExists={params ["_value"];if (_value isEqualType "") exitWith {[_value] call _classExists};if (_value isEqualType []) exitWith {(_value findIf {!([_x] call _inventoryExists)})<0};true};
private _captures=[];
{if !(_x isEqualType [] && {count _x==5}) exitWith {_reason="Повреждён объект имущества.";};_captures pushBack (_x select 3);} forEach _entities;
{if !(_x isEqualType [] && {count _x==4}) exitWith {_reason="Повреждён узел кампании.";};if (count (_x select 2)>0) then {_captures pushBack (_x select 2);};} forEach _nodes;
{if !(_x isEqualType [] && {count _x==4}) exitWith {_reason="Повреждён командир кампании.";};if (count (_x select 3)>0) then {_captures pushBack (_x select 3);};} forEach _targets;
if (count _truck>0) then {_captures pushBack _truck;};
if (_reason!="") exitWith {[false,_reason]};
{
 if !(_x isEqualType [] && {count _x==20}) exitWith {_reason="Повреждён снимок техники или бойца.";};
 if !((_x select 0) isEqualType "" && {isClass(configFile >> "CfgVehicles" >> (_x select 0))}) exitWith {_reason=format["Не загружен класс %1. Включите моды исходного сохранения.",_x select 0];};
 private _p=_x select 1;
 if !(_p isEqualType [] && {count _p==3} && {(_p findIf {!(_x isEqualType 0)})<0} && {abs(_p select 0)<=worldSize+1000} && {abs(_p select 1)<=worldSize+1000} && {abs(_p select 2)<=25000}) exitWith {_reason="Недопустимая позиция объекта.";};
 if !((_x select 2) isEqualType [] && {count (_x select 2)==2} && {(_x select 3) isEqualType 0} && {(_x select 5) isEqualType true} && {(_x select 6) isEqualType true} && {(_x select 7) isEqualType true}) exitWith {_reason="Недопустимые атрибуты объекта.";};
 private _row=_x;
 if (([9,10,11,12,13,14,15,16,17,19] findIf {!((_row select _x) isEqualType [])})>=0 || {!((_row select 4) isEqualType 0)} || {!((_row select 8) isEqualType 0)} || {!((_row select 18) isEqualType true)}) exitWith {_reason="Неверные типы полей объекта.";};
 if ((_row select 3)<0 || {(_row select 3)>1} || {(_row select 4)<0} || {(_row select 4)>1} || {count (_row select 17)!=3}) exitWith {_reason="Неверный урон, топливо или скорость объекта.";};
 if (((_row select 0) isKindOf "CAManBase") && {count (_row select 16)!=6 || {count (_row select 9)!=10}}) exitWith {_reason="Повреждено снаряжение бойца.";};
 if (!((_row select 0) isKindOf "CAManBase") && {count (_row select 10)!=5}) exitWith {_reason="Поврежден грузовой отсек.";};
 if (((_x select 2) findIf {!(_x isEqualType []) || {count _x!=3} || {(_x findIf {!(_x isEqualType 0)})>=0}})>=0) exitWith {_reason="Недопустимые векторы объекта.";};
 if !([_x select 9] call _inventoryExists && {[_x select 10] call _inventoryExists}) exitWith {_reason="В снаряжении или грузовом отсеке отсутствуют классы. Включите моды сохранения.";};
 if (((_x select 11) findIf {count _x<3 || {!([_x select 0] call _classExists)}})>=0 || {((_x select 12) findIf {count _x<5 || {!([_x select 3] call _classExists)}})>=0}) exitWith {_reason="Не загружены боеприпасы сохранённой техники.";};
} forEach _captures;
if (_reason!="") exitWith {[false,_reason]};
private _ids=_entities apply {_x select 0};
if (count (_ids arrayIntersect _ids)!=count _ids || {!(_playerId in _ids)}) exitWith {[false,"Повреждены идентификаторы имущества." ]};
if ((_groups findIf {!(_x isEqualType []) || {count _x!=8}})>=0) exitWith {[false,"Повреждены группы." ]};
private _gids=_groups apply {_x select 0};
if (count (_gids arrayIntersect _gids)!=count _gids) exitWith {[false,"Повторяющиеся группы в сохранении."]};
if ((_groups findIf {!((_x select 1) in [0,1,2,3]) || {!((_x select 2) isEqualType true)} || {count (_x select 6)!=4} || {((_x select 7) findIf {count _x!=6})>=0}})>=0) exitWith {[false,"Недопустимые стороны или приказы групп."]};
if ((_entities findIf {!((_x select 1) in ["PLAYER","ASSET","ZEUS","BUILT","CAMP"]) || {((_x select 3 select 0) isKindOf "CAManBase") && {!((_x select 2) in _gids)}} || {!(count (_x select 4) in [0,4])} || {count (_x select 4)==4 && {!((_x select 4 select 0) in _ids)}}})>=0) exitWith {[false,"Недопустимые привязки бойцов и техники."]};
[_frontline]call ACW_fnc_warValidate
