disableSerialization;
params ["_action"];
private _d=uiNamespace getVariable ["ACW_display",displayNull];
if(isNull _d)exitWith{};
if(_d getVariable["ACW_refreshing",false])exitWith{
 // A scheduled refresh can overlap the last key-up or a filter selection. Keep
 // the latest control values instead of dropping that user's input.
 if(_action=="filter" && {!(_d getVariable["ACW_filterPending",false])})then{
  _d setVariable["ACW_filterPending",true];
  [_d]spawn{
   disableSerialization;params["_display"];
   waitUntil{uiSleep 0.05;isNull _display || {!(_display getVariable["ACW_refreshing",false])}};
   if(!isNull _display)then{_display setVariable["ACW_filterPending",false];["filter"]call ACW_fnc_uiAction;};
  };
 };
};
private _list=_d displayCtrl 8810;
private _selected=lbCurSel _list;
private _index=if(_selected<0)then{-1}else{parseNumber(_list lbData _selected)};
private _tab=missionNamespace getVariable ["ACW_tab","campaign"];
private _detail=_d displayCtrl 8811;
if(_action in["pagePrev","pageNext"])exitWith{
 private _pages=_d getVariable["ACW_shopPages",1];
 ACW_shopPage=((ACW_shopPage+(if(_action=="pageNext")then{1}else{-1}))max 0)min(_pages-1);
 []call ACW_fnc_refreshUI;
};
if(_action=="filter")exitWith{
 private _category=_d displayCtrl 8812;
 private _faction=_d displayCtrl 8814;
 ACW_shopCategory=_category lbText(lbCurSel _category);
 ACW_shopFaction=_faction lbData(lbCurSel _faction);
 ACW_shopSearch=ctrlText(_d displayCtrl 8813);
 ACW_shopPage=0;
 []call ACW_fnc_refreshUI;
};
if(_action=="select")exitWith{
 private _text="";
 private _enabled=false;
 switch _tab do {
  case "shop":{if(_index>=0 && {_index<count ACW_catalog})then{
   private _r=ACW_catalog select _index;_enabled=ACW_ready && {!(missionNamespace getVariable["ACW_catalogLoading",true])} && {alive player} && {DCW_SCORE>=(_r select 4)} && {player distance2D ACW_basePos<=350};
   _text=format["<t size='1.18' color='#55D9BE'>%1</t><br/>%2 · <t color='#F4D38B'>%3 очков</t><br/><br/>%4<br/><br/>%5",_r select 2,_r select 1,_r select 4,switch(_r select 5)do{case "unit":{"Боец присоединится к вашему отряду. Управление — стандартные приказы Arma."};case "group":{"Самостоятельный отряд вашей фракции. Приказы — вкладка ОТРЯДЫ или Ctrl+Space."};default{if((_r select 1)=="Беспилотники")then{"Беспилотник с виртуальным экипажем и терминалом управления."}else{if((_r select 3)isKindOf "Ship")then{"Выдаётся в свободной акватории, место отмечается на карте."}else{"Без экипажа. Самолёты — ВПП Перта; остальные машины — у штаба. Место отмечается на карте."}}}},if(player distance2D ACW_basePos>350)then{"<t color='#E6AB77'>Нужно находиться у штаба (350 м).</t>"}else{if(DCW_SCORE<(_r select 4))then{"<t color='#E6AB77'>Недостаточно очков.</t>"}else{"Доступно к выдаче."}}];
   _text=_text+format["<br/>Фракция: %1<br/>Класс: %2",_r param[7,""],_r select 3];
  }else{_text="Ничего не найдено. Измените поиск или выберите «Все типы» / «Все фракции». Каталог строится из модов, подключённых при запуске Arma.";};};
  case "ops":{if(_index>=0 && {_index<count ACW_contracts})then{
   private _r=ACW_contracts select _index;private _role=_r select 5;
   private _v=vehicle player;
   private _can=switch _role do{case "GROUND":{true};case "NIGHT":{sunOrMoon<0.2};case "FOOT":{_v==player};case "VEHICLE":{_v isKindOf "LandVehicle" && {driver _v==player}};case "AIR":{_v isKindOf "Air" && {driver _v==player || {_v isKindOf "Helicopter" && {gunner _v==player}}}};case "FIXED":{_v isKindOf "Plane" && {driver _v==player}};default{_v isKindOf "Helicopter" && {driver _v==player}}};
   private _ropts=createHashMapFromArray(_r param[6,[]]);
   if(_ropts getOrDefault["night",false] && {sunOrMoon>=0.2})then{_can=false;};
   _enabled=ACW_ready && {count ACW_active==0} && {_can};
   private _bomberClass=if((_r select 2)in["tu22","tu95"])then{[1,_r select 2]call ACW_fnc_warAssetClass}else{"-"};
   if(_bomberClass=="")then{_enabled=false;};
   _text=format["<t size='1.22' color='#55D9BE'>%1</t><br/><br/>%2<br/><br/>Награда: %3 очков и 1 пакет разведданных.<br/><br/>%4<br/><br/>%5",_r select 1,_r select 4,_r select 3,switch _role do{case "GROUND":{"Наземная операция. Подходит любой транспорт."};case "NIGHT":{"Только ночью. Проникните в населённый пункт и завершите условия до рассвета."};case "FOOT":{"Начинается пешком: выйдите из техники перед запуском."};case "VEHICLE":{"Начинается за рулём наземной машины."};case "AIR":{"Займите кресло пилота боевого самолёта или вертолёта."};case "FIXED":{"Займите кресло пилота самолёта."};default{format["Займите кресло пилота транспортного вертолёта. Нужно пассажирских мест: %1.",_ropts getOrDefault["payload",2]]}},if(count ACW_active>0)then{"<t color='#F4D38B'>Сейчас: "+(ACW_active get "title")+". Завершите или отмените текущую операцию.</t>"}else{"Разведданные раскрывают командиров, связанных с основной кампанией."}];
   if("timeLimit" in _ropts)then{_text=_text+format["<br/><br/><t color='#F4D38B'>Лимит времени: %1 мин.</t>",round((_ropts get "timeLimit")/60)];};
   if(_ropts getOrDefault["stealth",false])then{_text=_text+"<br/><t color='#F4D38B'>Скрытность: при обнаружении награда уменьшается вдвое.</t>";};
   if(_ropts getOrDefault["night",false])then{_text=_text+"<br/><t color='#F4D38B'>Доступно только ночью.</t>";};
   if(_bomberClass=="")then{_text=_text+"<br/><br/><t color='#E6AB77'>Нужный самолёт не найден в загруженных модах. Подключите Pook Soviet Air Force Pack либо другой мод с этой моделью.</t>";}else{if(_bomberClass!="-")then{_text=_text+format["<br/><br/>Бомбардировщик: %1 (%2)",getText(configFile>>"CfgVehicles">>_bomberClass>>"displayName"),_bomberClass];};};
  };(_d displayCtrl 8821)ctrlEnable(count ACW_active>0);};
  case "groups":{if(_index>=0 && {_index<count ACW_groups})then{
   private _g=ACW_groups select _index;_enabled=true;
   _text=format["<t size='1.25' color='#55D9BE'>%1</t><br/><br/>Живых бойцов: %2<br/>Приказ: %3<br/>Дистанция: %4 м<br/><br/>ПРИКАЗ НА КАРТЕ: щёлкните по точке назначения. Esc отменяет выбор.<br/><br/>ЗА МНОЙ / СТОП: следование за игроком, повторное нажатие останавливает отряд.<br/><br/>ВЕРНУТЬ НА БАЗУ: приказ двигаться к штабу Перта.<br/><br/>Через Ctrl+Space доступны штатные приказы командования Arma.",groupId _g,{alive _x}count units _g,_g getVariable["ACW_order","HOLD"],round(player distance2D leader _g)];
  }else{_text="<t size='1.25' color='#55D9BE'>Подчинённые отряды</t><br/><br/>Купите отдельную группу во вкладке СНАБЖЕНИЕ. Бойцы, нанятые в личный отряд, управляются обычными клавишами Arma.";};};
  case "campaign":{private _rows=missionNamespace getVariable["ACW_campaignRows",[]];if(_index>=0 && {_index<count _rows})then{
   private _r=_rows select _index;_enabled=(_r select 3)!="LOCKED" && {count(_r select 2)>=2};
   _text=format["<t size='1.25' color='#55D9BE'>%1</t><br/><br/>%2<br/><br/>%3<br/><br/>Разведданные: %4. Получайте их за операции и обыск командиров.",_r select 0,_r select 1,switch(_r select 3)do{case "LOCKED":{"<t color='#E6AB77'>Пока недоступно: выполните указанные условия.</t>"};case "SUCCEEDED":{"<t color='#55D9BE'>Выполнено.</t>"};default{"<t color='#F4D38B'>Доступно к выполнению.</t>"}},ACW_intel];
  }else{_text="<t size='1.2' color='#55D9BE'>Подготовка кампании</t><br/><br/>Создаются задачи для выбранных фракций. Вкладки штаба уже доступны; задачи появятся автоматически после подготовки.";};};
  case "base":{if(_index>=0 && {_index<count ACW_baseServices})then{private _r=ACW_baseServices select _index;_enabled=true;_text=format["<t size='1.22' color='#55D9BE'>%1</t><br/><br/>%2",_r select 1,_r select 2];};};
 };
 if(_tab!="ops")then{(_d displayCtrl 8821)ctrlEnable true;};
 (_d displayCtrl 8820)ctrlEnable _enabled;
 _detail ctrlSetStructuredText parseText _text;
};
switch _tab do {
 case "shop": {
  if(_action=="primary" && {_index>=0})then{[player,_index]call ACW_fnc_buy;};
  if(_action=="secondary")then{["ARSENAL"]call ACW_fnc_baseServices;};
  if(_action=="third")then{closeDialog 0;[]spawn ACW_fnc_baseService;};
 };
 case "ops": {
  if(_action=="primary" && {_index>=0})then{[player,_index]call ACW_fnc_accept;[]call ACW_fnc_refreshUI;};
  if(_action=="secondary" && {count ACW_active>0})then{[false,"Операция отменена игроком"]call ACW_fnc_finish;[]call ACW_fnc_refreshUI;};
  if(_action=="third")then{["SUPPORT"]call ACW_fnc_baseServices;};
 };
 case "groups": {
  if(_index<0 || {_index>=count ACW_groups})exitWith{};
  private _g=ACW_groups select _index;
  private _order=switch _action do{case "primary":{"MOVE"};case "secondary":{if((_g getVariable["ACW_order",""])=="FOLLOW")then{"HOLD"}else{"FOLLOW"}};default{"RETURN"}};
  [_g,_order]call ACW_fnc_order;
 };
 case "campaign":{
  if(_action=="primary")then{private _rows=missionNamespace getVariable["ACW_campaignRows",[]];if(_index<0 || {_index>=count _rows})exitWith{};private _r=_rows select _index;if((_r select 3)=="LOCKED")exitWith{};closeDialog 0;openMap true;mapAnimAdd[0.4,0.1,_r select 2];mapAnimCommit;};
  if(_action=="secondary")then{closeDialog 0;[]spawn{uiSleep 0.05;[]call ACW_fnc_hostSaveMenu;};};
  if(_action=="third")then{closeDialog 0;[]spawn ACW_fnc_zeusOpen;};
 };
 case "base":{
  if(_action=="primary" && {_index>=0} && {_index<count ACW_baseServices})then{[(ACW_baseServices select _index)select 0]call ACW_fnc_baseServices;};
  if(_action=="secondary")then{closeDialog 0;[]spawn{uiSleep 0.05;[]call ACW_fnc_hostSaveMenu;};};
  if(_action=="third")then{closeDialog 0;[]spawn ACW_fnc_zeusOpen;};
 };
};
