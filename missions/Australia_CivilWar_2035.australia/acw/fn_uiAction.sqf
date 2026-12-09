disableSerialization;
params ["_action"];
private _d=uiNamespace getVariable ["ACW_display",displayNull];
if(isNull _d || {_d getVariable ["ACW_refreshing",false]})exitWith{};
private _list=_d displayCtrl 8810;
private _selected=lbCurSel _list;
private _index=if(_selected<0)then{-1}else{parseNumber(_list lbData _selected)};
private _tab=missionNamespace getVariable ["ACW_tab","campaign"];
private _detail=_d displayCtrl 8811;
if(_action=="select")exitWith{
 private _text="";
 private _enabled=false;
 switch _tab do {
  case "shop":{if(_index>=0 && {_index<count ACW_catalog})then{
   private _r=ACW_catalog select _index;_enabled=alive player && {DCW_SCORE>=(_r select 4)} && {player distance2D ACW_basePos<=350};
   _text=format["<t size='1.25' color='#55D9BE'>%1</t><br/><br/>%2<br/>Стоимость: <t color='#F4D38B'>%3 очков</t><br/><br/>%4<br/><br/>%5",_r select 2,_r select 1,_r select 4,switch(_r select 5)do{case "unit":{"Боец присоединится к вашему отряду. Выбирайте его обычными клавишами F1–F12."};case "group":{"Отдельный отряд под вашим командованием. Управляйте через вкладку ОТРЯДЫ или Ctrl+Space."};default{"Техника выдаётся без экипажа. Посадите купленных бойцов обычными приказами. Самолёт появится на ВПП, остальные машины — рядом со штабом. Место выдачи будет отмечено на карте."}},if(player distance2D ACW_basePos>350)then{"<t color='#E6AB77'>Для покупки вернитесь к штабу Перта (350 м).</t>"}else{if(DCW_SCORE<(_r select 4))then{"<t color='#E6AB77'>Недостаточно очков.</t>"}else{"Доступно к выдаче."}}];
  };};
  case "ops":{if(_index>=0 && {_index<count ACW_contracts})then{
   private _r=ACW_contracts select _index;private _role=_r select 5;
   private _v=vehicle player;
   private _can=switch _role do{case "GROUND":{true};case "AIR":{_v isKindOf "Air" && {driver _v==player || {_v isKindOf "Helicopter" && {gunner _v==player}}}};case "FIXED":{_v isKindOf "Plane" && {driver _v==player}};default{_v isKindOf "Helicopter" && {driver _v==player}}};
   _enabled=count ACW_active==0 && {_can};
   _text=format["<t size='1.22' color='#55D9BE'>%1</t><br/><br/>%2<br/><br/>Награда: %3 очков и 1 пакет разведданных.<br/><br/>%4<br/><br/>%5",_r select 1,_r select 4,_r select 3,switch _role do{case "GROUND":{"Наземная операция. Подходит любой транспорт."};case "AIR":{"Займите кресло пилота боевого самолёта или вертолёта."};case "FIXED":{"Займите кресло пилота самолёта."};default{"Займите кресло пилота транспортного вертолёта с местами для двух пассажиров."}},if(count ACW_active>0)then{"<t color='#F4D38B'>Сейчас: "+(ACW_active get "title")+". Завершите или отмените текущую операцию.</t>"}else{"Разведданные раскрывают командиров, связанных с основной кампанией."}];
  };(_d displayCtrl 8821)ctrlEnable(count ACW_active>0);};
  case "groups":{if(_index>=0 && {_index<count ACW_groups})then{
   private _g=ACW_groups select _index;_enabled=true;
   _text=format["<t size='1.25' color='#55D9BE'>%1</t><br/><br/>Живых бойцов: %2<br/>Приказ: %3<br/>Дистанция: %4 м<br/><br/>ПРИКАЗ НА КАРТЕ: щёлкните по точке назначения. Esc отменяет выбор.<br/><br/>ЗА МНОЙ / СТОП: следование за игроком, повторное нажатие останавливает отряд.<br/><br/>ВЕРНУТЬ НА БАЗУ: приказ двигаться к штабу Перта.<br/><br/>Через Ctrl+Space доступны штатные приказы командования Arma.",groupId _g,{alive _x}count units _g,_g getVariable["ACW_order","HOLD"],round(player distance2D leader _g)];
  }else{_text="<t size='1.25' color='#55D9BE'>Подчинённые отряды</t><br/><br/>Купите отдельную группу во вкладке СНАБЖЕНИЕ. Бойцы, нанятые в личный отряд, управляются обычными клавишами Arma.";};};
  case "campaign":{private _rows=missionNamespace getVariable["ACW_campaignRows",[]];if(_index>=0 && {_index<count _rows})then{
   private _r=_rows select _index;_enabled=(_r select 3)!="LOCKED" && {count(_r select 2)>=2};
   _text=format["<t size='1.25' color='#55D9BE'>%1</t><br/><br/>%2<br/><br/>%3<br/><br/>Разведданные: %4. Получайте их за операции и обыск командиров.",_r select 0,_r select 1,switch(_r select 3)do{case "LOCKED":{"<t color='#E6AB77'>Пока недоступно: выполните указанные условия.</t>"};case "SUCCEEDED":{"<t color='#55D9BE'>Выполнено.</t>"};default{"<t color='#F4D38B'>Доступно к выполнению.</t>"}},ACW_intel];
  };};
 };
 if(_tab!="ops")then{(_d displayCtrl 8821)ctrlEnable true;};
 (_d displayCtrl 8820)ctrlEnable _enabled;
 _detail ctrlSetStructuredText parseText _text;
};
switch _tab do {
 case "shop": {
  if(_action=="primary" && {_index>=0})then{[player,_index]call ACW_fnc_buy;};
  if(_action=="secondary")then{if(player distance2D ACW_basePos>350)exitWith{hint "Арсенал доступен у штаба Перта.";};closeDialog 0;["Open",true]spawn BIS_fnc_arsenal;};
  if(_action=="third")then{
   private _v=vehicle player;
   if(_v==player || {player distance2D ACW_basePos>500} || {speed _v>2} || {DCW_SCORE<80})exitWith{hint "Обслуживание: сядьте в неподвижную технику у базы, нужно 80 очков.";};
   DCW_SCORE=DCW_SCORE-80;_v setDamage 0;_v setFuel 1;_v setVehicleAmmo 1;hint "Техника отремонтирована, заправлена и перевооружена.";[]call ACW_fnc_refreshUI;
  };
 };
 case "ops": {
  if(_action=="primary" && {_index>=0})then{[player,_index]call ACW_fnc_accept;[]call ACW_fnc_refreshUI;};
  if(_action=="secondary" && {count ACW_active>0})then{[false,"Операция отменена игроком"]call ACW_fnc_finish;[]call ACW_fnc_refreshUI;};
  if(_action=="third")then{if(isNil "SUPPORT_REQUESTER")exitWith{hint "Поддержка DCW ещё разворачивается. Дождитесь завершения подготовки поселений.";};closeDialog 0;[]call DCW_fnc_displaySupportUiDialog;};
 };
 case "groups": {
  if(_index<0 || {_index>=count ACW_groups})exitWith{};
  private _g=ACW_groups select _index;
  private _order=switch _action do{case "primary":{"MOVE"};case "secondary":{if((_g getVariable["ACW_order",""])=="FOLLOW")then{"HOLD"}else{"FOLLOW"}};default{"RETURN"}};
  [_g,_order]call ACW_fnc_order;
 };
 case "campaign":{
  if(_action=="primary")then{private _rows=missionNamespace getVariable["ACW_campaignRows",[]];if(_index<0 || {_index>=count _rows})exitWith{};private _r=_rows select _index;if((_r select 3)=="LOCKED")exitWith{};closeDialog 0;openMap true;mapAnimAdd[0.4,0.1,_r select 2];mapAnimCommit;};
  if(_action=="secondary")then{closeDialog 0;saveGame;hint "Создано штатное сохранение Arma. Продолжение — через меню сценария.";};
  if(_action=="third")then{closeDialog 0;[]spawn ACW_fnc_zeusOpen;};
 };
};
