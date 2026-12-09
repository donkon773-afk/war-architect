/* BlackFox bridge runtime 4: bounded state export, fast order execution, radio link.
   Loaded on every machine; server-only parts are guarded. */

// Radio menu tree. Item kinds: "say" = spoken to the HQ dispatcher (a model decides and may act),
// "squad" = order to the player's own AI executed at once, "map" = fire support picked on the map, "text" = free text.
BF_radioTree=[
 ["Свой текст штабу…",[["","text",""]]],
 ["Доклады и обстановка",[
  ["Доклад обстановки","say","Штаб, прошу доклад обстановки в моём районе."],
  ["Контакт, веду бой","say","Штаб, контакт с противником, веду бой. Что по противнику рядом?"],
  ["Угроза с воздуха / ПВО","say","Штаб, что по авиации и ПВО противника в моём районе?"],
  ["Противник отходит","say","Штаб, противник отходит с позиций, прошу указаний."],
  ["Несу потери","say","Штаб, несу потери, обстановка тяжёлая. Что можете дать?"],
  ["Задача выполнена","say","Штаб, задача выполнена, жду указаний."],
  ["Куда двигаться дальше","say","Штаб, прошу указать приоритетную цель и направление."]
 ]],
 ["Огневая поддержка",[
  ["Миномёты по тем, кого вижу","say","Штаб, миномётный огонь по противнику, которого я наблюдаю."],
  ["Артиллерия по тем, кого вижу","say","Штаб, артиллерийский налёт по противнику, которого я наблюдаю."],
  ["Авиаудар по тем, кого вижу","say","Штаб, авиаудар по противнику, которого я наблюдаю."],
  ["Миномёты — цель по карте","map","mortar"],
  ["Артиллерия — цель по карте","map","artillery"],
  ["РСЗО — цель по карте","map","mlrs"],
  ["Бомбы — цель по карте","map","bombs"],
  ["Ракеты с воздуха — цель по карте","map","rockets"],
  ["Что сейчас доступно","say","Штаб, какая огневая поддержка сейчас доступна и сколько ресурса?"]
 ]],
 ["Приказы отделению",[
  ["За мной","squad","follow"],
  ["Занять оборону здесь","squad","hold"],
  ["Огонь по готовности","squad","fire"],
  ["Не стрелять","squad","holdfire"],
  ["Атаковать ближайшего противника","squad","attack"],
  ["Залечь","squad","prone"],
  ["Встать / свободно","squad","auto"],
  ["В машину","squad","getin"],
  ["Из машины","squad","getout"]
 ]],
 ["Союзные отряды",[
  ["Мой ближайший отряд — ко мне","own","MOVE"],
  ["Мой ближайший отряд — за мной","own","FOLLOW"],
  ["Мой ближайший отряд — держать позицию","own","HOLD"],
  ["Все мои отряды — ко мне","ownall","MOVE"],
  ["Все мои отряды — за мной","ownall","FOLLOW"],
  ["Все мои отряды — на базу","ownall","RETURN"],
  ["Ближайшему отряду — ко мне","say","Штаб, направьте ближайший союзный отряд на мою позицию."],
  ["Ближайшему отряду — атаковать, кого вижу","say","Штаб, пусть ближайший союзный отряд атакует противника, которого я наблюдаю."],
  ["Ближайшему отряду — держать позицию","say","Штаб, пусть ближайший союзный отряд закрепится и держит позицию."]
 ]],
 ["Снабжение и помощь",[
  ["Нужны подкрепления","say","Штаб, нужны подкрепления на мою позицию."],
  ["Раненые, нужен медик","say","Штаб, есть раненые, нужна эвакуация или медик."],
  ["Кончаются боеприпасы","say","Штаб, заканчиваются боеприпасы, нужно снабжение."],
  ["Нужна техника","say","Штаб, нужна техника для отделения."]
 ]]
];
// Old name kept for tools that count the quick phrases.
BF_radioPresets=[];{{if((_x select 1)=="say")then{BF_radioPresets pushBack[_x select 0,_x select 2];};}forEach(_x select 1);}forEach BF_radioTree;

BF_fnc_radioShow={
 params["_text",["_kind","hq"]];
 if(!hasInterface || {!(_text isEqualType "")} || {_text==""})exitWith{};
 if(_kind=="hq")then{
  BF_radioPending=-1;
  [playerSide,"HQ"]sideChat _text;
  ["Штаб",_text]spawn BIS_fnc_showSubtitle;
 }else{
  systemChat("[Радиоперехват] "+_text);
 };
};

// Client: local echo, then hand the line to the server queue.
BF_fnc_radioTransmit={
 params["_unit","_text"];
 if(!(_text isEqualType "") || {_text==""})exitWith{};
 if(time<(missionNamespace getVariable["BF_radioNext",0]))exitWith{systemChat "Рация: канал занят, повторите через пару секунд."};
 BF_radioNext=time+3;
 _unit sideChat _text;
 // No reply within 40 s means the hub or its models are not reachable: say so instead of silence.
 BF_radioPending=time;
 []spawn{
  private _sent=BF_radioPending;
  sleep 40;
  if((missionNamespace getVariable["BF_radioPending",-1])isEqualTo _sent)then{
   BF_radioPending=-1;
   systemChat "Рация: штаб не ответил. Проверьте, что хаб BlackFox запущен и модели доступны.";
  };
 };
 if(isServer)then{[_unit,_text]call BF_fnc_radioIn}else{[_unit,_text]remoteExecCall["BF_fnc_radioIn",2]};
};

BF_fnc_radioSend={
 params["_index"];
 private _row=BF_radioPresets param[_index,[]];
 if(count _row==2)then{[player,_row select 1]call BF_fnc_radioTransmit;};
};

// Free text to the HQ: a one-line box over the game view. Enter sends, Esc cancels.
BF_fnc_radioText={
 if(!hasInterface || {!alive player})exitWith{};
 disableSerialization;
 private _d=(findDisplay 46)createDisplay "RscDisplayEmpty";
 if(isNull _d)exitWith{systemChat "Рация: не удалось открыть поле ввода. Напишите в чат сообщение, начав его с точки."};
 private _x=safeZoneX+safeZoneW*0.25;private _y=safeZoneY+safeZoneH*0.70;private _w=safeZoneW*0.5;
 private _bg=_d ctrlCreate["RscText",-1];_bg ctrlSetPosition[_x,_y,_w,safeZoneH*0.09];_bg ctrlSetBackgroundColor[0,0,0,0.75];_bg ctrlCommit 0;
 private _t=_d ctrlCreate["RscText",-1];_t ctrlSetPosition[_x,_y,_w,safeZoneH*0.035];_t ctrlSetText "Рация — штабу своими словами.  Enter — отправить, Esc — отмена";_t ctrlCommit 0;
 private _e=_d ctrlCreate["RscEdit",9911];_e ctrlSetPosition[_x+safeZoneW*0.005,_y+safeZoneH*0.04,_w-safeZoneW*0.01,safeZoneH*0.04];_e ctrlCommit 0;
 ctrlSetFocus _e;
 _d displayAddEventHandler["KeyDown",{
  params["_d","_key"];
  if(_key in[28,156])then{
   private _text=ctrlText(_d displayCtrl 9911);
   _d closeDisplay 1;
   if(count _text>1)then{[player,_text]call BF_fnc_radioTransmit;};
   true
  }else{false};
 }];
};

// Orders to the AI of the caller's own squad. Runs where the squad is local (the leader's machine).
BF_fnc_squadOrder={
 params["_unit","_order",["_pos",[]]];
 if(isNull _unit || {!alive _unit})exitWith{false};
 private _ai=(units group _unit)select{alive _x && {!isPlayer _x}};
 private _say={if(_unit isEqualTo player)then{systemChat("Рация, отделению: "+_this);};};
 if(count _ai==0)exitWith{"в отделении нет подчинённых бойцов"call _say;false};
 if(leader group _unit!=_unit)exitWith{"вы не командир отделения"call _say;false};
 private _g=group _unit;private _ok=true;
 switch _order do{
  case "follow":{
   _g setCombatMode "YELLOW";_g setSpeedMode "NORMAL";if(behaviour _unit=="COMBAT")then{_g setBehaviour "AWARE";};
   {_x setUnitPos "AUTO";_x forceSpeed -1;_x enableAI "PATH";_x enableAI "MOVE";_x doWatch objNull;}forEach _ai;
   if(vehicle _unit==_unit)then{_ai orderGetIn false;};
   _ai doFollow _unit;"за мной: огонь по готовности, положение свободное"call _say;
  };
  case "hold":{{doStop _x;_x setUnitPos "MIDDLE";}forEach _ai;"занять оборону"call _say;};
  case "move":{if(count _pos>=2)then{_ai doMove[_pos select 0,_pos select 1,0];"выдвинуться на указанную точку"call _say;}else{_ok=false;};};
  case "fire":{_g setCombatMode "YELLOW";{_x enableAI "TARGET";_x enableAI "AUTOTARGET";}forEach _ai;"огонь по готовности"call _say;};
  case "holdfire":{_g setCombatMode "GREEN";"не стрелять без приказа"call _say;};
  case "attack":{
   private _enemy=_unit findNearestEnemy _unit;
   if(isNull _enemy)then{"противник не обнаружен"call _say;_ok=false;}else{
    _g setCombatMode "RED";{_x doTarget _enemy;_x doFire _enemy;}forEach _ai;"атаковать ближайшего противника"call _say;
    // Free fire is for this fight only: left on, the soldiers keep leaving formation to chase targets.
    [_g]spawn{params["_g"];sleep 90;if(!isNull _g && {combatMode _g=="RED"})then{_g setCombatMode "YELLOW";};};
   };
  };
  case "prone":{{_x setUnitPos "DOWN";}forEach _ai;"залечь"call _say;};
  case "crouch":{{_x setUnitPos "MIDDLE";}forEach _ai;"пригнуться"call _say;};
  case "stand";case "auto":{_g setCombatMode "YELLOW";{_x setUnitPos "AUTO";_x forceSpeed -1;}forEach _ai;"свободное положение"call _say;};
  case "getin":{
   private _veh=vehicle _unit;
   if(_veh isEqualTo _unit)then{
    private _near=(_unit nearEntities[["LandVehicle","Air","Ship"],60])select{alive _x && {canMove _x} && {(_x emptyPositions "cargo")+(_x emptyPositions "gunner")+(_x emptyPositions "driver")>0}};
    _veh=_near param[0,objNull];
   };
   if(isNull _veh)then{"рядом нет свободной техники"call _say;_ok=false;}else{
    {_x assignAsCargo _veh;}forEach _ai;_ai orderGetIn true;"в машину"call _say;
   };
  };
  case "getout":{{unassignVehicle _x;doGetOut _x;}forEach _ai;_ai orderGetIn false;"из машины"call _say;};
  default{_ok=false;};
 };
 _ok
};

// Host: an order to the squads bought at the field HQ, through the mission's own order function.
// It does not go through the hub, so it works with the hub off and is never dropped silently.
BF_fnc_ownOrder={
 params["_scope","_action"];
 if(isNil "ACW_fnc_order")exitWith{systemChat "Рация: купленными отрядами командует хозяин сервера.";};
 private _mine=(missionNamespace getVariable["ACW_groups",[]])select{!isNull _x && {({alive _x}count units _x)>0}};
 if(count _mine==0)exitWith{systemChat "Рация: купленных отрядов нет. Отряд покупается в полевом штабе (Ctrl+F2).";};
 if(_scope=="own")then{
  private _best=_mine select 0;
  {if((leader _x)distance2D player<(leader _best)distance2D player)then{_best=_x;};}forEach _mine;
  _mine=[_best];
 };
 private _to=getPosATL player;
 {[_x,_action,_to]call ACW_fnc_order;}forEach _mine;
};

BF_fnc_radioPick={
 params["_cat","_item"];
 private _row=((BF_radioTree select _cat)select 1)param[_item,[]];
 if(count _row!=3)exitWith{};
 _row params["_title","_kind","_data"];
 switch _kind do{
  case "say":{[player,_data]call BF_fnc_radioTransmit;};
  case "text":{[]spawn BF_fnc_radioText;};
  case "squad":{[player,_data,getPosATL player]call BF_fnc_squadOrder;};
  case "own";case "ownall":{[_kind,_data]call BF_fnc_ownOrder;};
  case "map":{
   if(isServer && {!isNil "ACW_fnc_supportRequest"})then{[_data]spawn ACW_fnc_supportRequest;}
   else{systemChat "Рация: цель по карте назначает командир на хосте. Запросите поддержку голосом или текстом.";};
  };
 };
};

// Native numbered menus: one key opens, one digit picks a section, one digit sends. Works on foot and in vehicles.
BF_fnc_radioOpen={
 if(!hasInterface || {!alive player})exitWith{};
 BF_radioMenu=[["Рация — штаб",true]];
 {
  private _cat=_forEachIndex;_x params["_title","_items"];
  if(count _items==1)then{
   BF_radioMenu pushBack[_title,[_cat+2],"",-5,[["expression",format["[%1,0]call BF_fnc_radioPick",_cat]]],"1","1"];
  }else{
   private _sub=[[_title,true]];
   {_sub pushBack[_x select 0,[_forEachIndex+2],"",-5,[["expression",format["[%1,%2]call BF_fnc_radioPick",_cat,_forEachIndex]]],"1","1"];}forEach _items;
   missionNamespace setVariable[format["BF_radioMenu_%1",_cat],_sub];
   BF_radioMenu pushBack[_title,[_cat+2],format["#USER:BF_radioMenu_%1",_cat],-5,[],"1","1"];
  };
 }forEach BF_radioTree;
 showCommandingMenu "#USER:BF_radioMenu";
};

// Server: bounded queue that the next state frame carries to the hub.
BF_fnc_radioIn={
 params["_unit","_text"];
 if(!isServer || {isNull _unit} || {!(_text isEqualType "")})exitWith{};
 BF_radioSerial=(missionNamespace getVariable["BF_radioSerial",0])+1;
 private _sitrep="";
 if(!isNil "ACW_war")then{
  private _near=[];
  {_near pushBack[_unit distance2D(_x get "pos"),_x];}forEach(ACW_war get "sectors");
  _near sort true;
  if(count _near>0)then{
   private _s=(_near select 0)select 1;
   _sitrep=format["ближайший район: %1 (%2, %3 м)%4",_s get "title",["наш","противника"]select((_s get "owner")min 1),round((_near select 0)select 0),if(_s getOrDefault["contested",false])then{", идёт бой"}else{""}];
  };
 };
 if(!isNil "ACW_war")then{
  private _wait=round((ACW_war getOrDefault["supportUntil",0])-time);
  _sitrep=_sitrep+format["; ресурс штаба: %1; огневая поддержка: %2",round((ACW_war get "hq")select 0),if(_wait>0)then{format["перезарядка %1 с",_wait]}else{"готова"}];
 };
 // What the caller can see: name and position, nearest first, so the dispatcher can aim support at it.
 private _seen=[];
 {
  private _t=vehicle _x;
  if(alive _t && {(_seen findIf{(_x select 3)isEqualTo _t})<0})then{
   _seen pushBack[_unit distance2D _t,getText(configOf _t>>"displayName"),(getPosATL _t)apply{round _x},_t];
  };
 }forEach(_unit targets[true,2500]);
 _seen sort true;
 private _known=(_seen select[0,8])apply{[_x select 1,(_x select 2)select 0,(_x select 2)select 1]};
 if(isNil "BF_radioUnits")then{BF_radioUnits=createHashMap;};
 BF_radioUnits set[str BF_radioSerial,_unit];
 if(count BF_radioUnits>24)then{BF_radioUnits deleteAt((keys BF_radioUnits)select 0);};
 private _squad=[{alive _x && {!isPlayer _x}}count units group _unit,leader group _unit==_unit];
 private _row=[BF_radioSerial,_text select[0,300],(getPosATL _unit)apply{round _x},mapGridPosition _unit,typeOf vehicle _unit,_sitrep,_known,round time,round getDir _unit,_squad];
 if(isNil "BF_radio")then{BF_radio=[];};
 BF_radio pushBack _row;
 if(count BF_radio>6)then{BF_radio deleteAt 0;};
};

// Server: an action the HQ dispatcher decided on after a radio call. Everything goes through the mission's own rules.
BF_fnc_radioAction={
 params["_unit","_do","_kind","_pos"];
 if(!isServer || {isNull _unit} || {!alive _unit})exitWith{false};
 switch _do do{
  case "support":{
   // The mission's support desk belongs to the host commander; it checks cost, cooldown, range and friendly troops near the target.
   if(isNil "ACW_fnc_supportRequest" || {!hasInterface} || {!(_unit isEqualTo player)})exitWith{false};
   if((ACW_supportTypes findIf{(_x select 0)==_kind})<0)exitWith{false};
   [_kind,[_pos select 0,_pos select 1,0]]spawn ACW_fnc_supportRequest;
   true
  };
  case "squad":{[_unit,_kind,_pos]remoteExecCall["BF_fnc_squadOrder",_unit];true};
  case "ally":{
   private _side=side group _unit;
   private _owned=(missionNamespace getVariable["ACW_groups",[]])select{!isNull _x && {local _x} && {alive leader _x}};
   private _pick={
    params["_list","_max"];private _b=grpNull;private _bd=_max;
    {private _d=(leader _x)distance2D _unit;if(_d<_bd && {time>(_x getVariable["BF_leaseUntil",0])})then{_bd=_d;_b=_x;};}forEach _list;
    [_b,_bd]
   };
   // The commander's own squads first, at any practical range; then free allied infantry nearby.
   ([_owned,6000]call _pick)params["_best","_bestD"];
   if(isNull _best)then{
    private _free=allGroups select{side _x==_side && {local _x} && {_x!=group _unit} && {alive leader _x} && {vehicle leader _x==leader _x} && {(units _x findIf{isPlayer _x})<0} && {isNull(_x getVariable["ACW_escort",objNull])} && {(units _x findIf{_x getVariable["ACW_defence",false] || {(_x getVariable["ACW_contractId",""])!=""}})<0}};
    ([_free,2500]call _pick)params["_b2","_d2"];_best=_b2;_bestD=_d2;
   };
   if(isNull _best)exitWith{["Штаб: свободных союзных отрядов рядом нет, приказ не передан.","hq"]remoteExecCall["BF_fnc_radioShow",_unit];false};
   private _to=[_pos select 0,_pos select 1,0];
   if(_best in _owned && {_kind!="attack"} && {!isNil "ACW_fnc_order"})then{
    [_best,if(_kind=="hold")then{"HOLD"}else{"MOVE"},_to]call ACW_fnc_order;
   }else{
    _best setVariable["ACW_orderToken",(_best getVariable["ACW_orderToken",0])+1];
    while{count waypoints _best>0}do{deleteWaypoint((waypoints _best)select 0);};
    // doFollow, not doStop: a stopped leader ignores every later waypoint.
    {_x enableAI "PATH";_x enableAI "MOVE";_x forceSpeed -1;_x doFollow leader _best;}forEach units _best;
    switch _kind do{
     case "hold":{private _w=_best addWaypoint[getPosATL leader _best,0];_w setWaypointType "MOVE";_w setWaypointCompletionRadius 30;_best setCurrentWaypoint _w;};
     case "attack":{private _w=_best addWaypoint[_to,30];_w setWaypointType "SAD";_best setCurrentWaypoint _w;_best setCombatMode "RED";_best setBehaviourStrong "COMBAT";_best setSpeedMode "FULL";};
     default{private _w=_best addWaypoint[_to,20];_w setWaypointType "MOVE";_w setWaypointCompletionRadius 50;_best setCurrentWaypoint _w;if(behaviour leader _best in["SAFE","CARELESS"])then{_best setBehaviourStrong "AWARE";};_best setSpeedMode "FULL";};
    };
    if(_best in _owned)then{_best setVariable["ACW_order",if(_kind=="attack")then{"ATTACK"}else{"HC"},true];};
   };
   _best setVariable["BF_leaseUntil",time+20];
   [format["Штаб: %1 приказ принял (%2), %3 м от вас.",groupId _best,switch _kind do{case "hold":{"держать позицию"};case "attack":{"атаковать"};default{"выдвинуться"}},round _bestD],"hq"]remoteExecCall["BF_fnc_radioShow",_unit];
   diag_log format["[BF] radio ally order=%1 group=%2 owned=%3 distance=%4",_kind,_best,_best in _owned,round _bestD];
   true
  };
  default{false};
 }
};

BF_fnc_state={
 private _players=allPlayers select{alive _x};
 private _candidates=[];
 {
  private _g=_x;
  if(side _g==SIDE_ENEMY && {local _g} && {alive leader _g} && {(units _g findIf{isPlayer _x})<0})then{
   private _leader=leader _g;private _d=1e9;
   {_d=_d min(_leader distance2D _x);}forEach _players;
   _candidates pushBack[_d,_g];
  };
 }forEach allGroups;
 // Only the groups nearest to players are worth a model's attention (and a host frame).
 _candidates sort true;
 if(count _candidates>48)then{_candidates resize 48;};
 private _rows=[];BF_groups=createHashMap;
 {
  private _g=_x select 1;
  private _id=_g getVariable["BF_id",""];
  if(_id=="")then{BF_serial=BF_serial+1;_id=format["G_%1",BF_serial];_g setVariable["BF_id",_id];};
  BF_groups set[_id,_g];
  _rows pushBack[_id,(getPosATL leader _g)apply{round _x},behaviour leader _g,combatMode _g,{alive _x}count units _g,typeOf vehicle leader _g];
 }forEach _candidates;
 // Contacts: what each group leader's own target list holds (O(groups), no unit x group matrix).
 BF_stateCount=(missionNamespace getVariable["BF_stateCount",0])+1;
 if(BF_stateCount mod 2==1 || {isNil "BF_contactRows"})then{
  BF_targets=createHashMap;BF_contactRows=[];
  {
   private _g=_x select 1;
   {
    private _t=vehicle _x;
    if(alive _t && {count BF_contactRows<30})then{
     private _id="T_"+((netId _t splitString ":")joinString "_");
     if(isNil{BF_targets get _id})then{BF_targets set[_id,_t];BF_contactRows pushBack[_id,(getPosATL _t)apply{round _x},typeOf _t];};
    };
   }forEach((leader _g)targets[true,2500]);
  }forEach _candidates;
 };
 private _events=[];
 if(!isNil "ACW_war")then{_events=[ACW_war get "strength",ACW_war get "control"];};
 private _state=[2,BF_session,worldName,round time,str SIDE_ENEMY,_rows,BF_contactRows,_events,BF_acks,missionNamespace getVariable["BF_radio",[]],worldSize];
 BF_transportStatus="BFBridge"callExtension("state|"+BF_channel+"|"+str _state);
};

BF_fnc_command={
 params["_command"];
 if(!(_command isEqualType []) || {count _command!=4})exitWith{false};
 _command params["_id","_action","_groupId","_arg"];
 if(_action=="message")exitWith{
  if(!(_arg isEqualType ""))exitWith{false};
  private _kind=if(_groupId=="hq")then{"hq"}else{"enemy"};
  if(hasInterface)then{[_arg select[0,400],_kind]call BF_fnc_radioShow;};
  if(isMultiplayer && {count allPlayers>1})then{[_arg select[0,400],_kind]remoteExecCall["BF_fnc_radioShow",-2];};
  true
 };
 if(_action=="radio")exitWith{
  if(!(_arg isEqualType []) || {count _arg!=4} || {!((_arg select 0)isEqualType "")} || {!((_arg select 1)isEqualType "")} || {!((_arg select 2)isEqualType 0)} || {!((_arg select 3)isEqualType 0)})exitWith{false};
  private _unit=(missionNamespace getVariable["BF_radioUnits",createHashMap])getOrDefault[_groupId,objNull];
  [_unit,_arg select 0,_arg select 1,[_arg select 2,_arg select 3]]call BF_fnc_radioAction
 };
 private _g=BF_groups getOrDefault[_groupId,grpNull];
 if(isNull _g || {!local _g} || {side _g!=SIDE_ENEMY} || {(units _g findIf{isPlayer _x})>=0})exitWith{false};
 // A short order lease keeps a group from being re-tasked every tick.
 if(time<(_g getVariable["BF_leaseUntil",0]))exitWith{false};
 private _ok=false;
 private _clear={while{count waypoints _g>0}do{deleteWaypoint((waypoints _g)select 0);};};
 switch _action do{
  case "move";case "waypoint";case "patrol":{
   if(_arg isEqualType [] && {count _arg==3} && {(_arg findIf{!(_x isEqualType 0) || {!finite _x}})<0} && {_arg select 0>=0} && {_arg select 1>=0} && {_arg select 0<=worldSize} && {_arg select 1<=worldSize})then{
    {_x enableAI "PATH";_x enableAI "MOVE";}forEach units _g;
    if(_action!="waypoint")then{call _clear;};
    private _w=_g addWaypoint[_arg,0];_w setWaypointType(if(_action=="patrol")then{"SAD"}else{"MOVE"});_w setWaypointCompletionRadius 70;_g setCurrentWaypoint _w;
    // React now, not after the current idle animation or SAFE stroll finishes.
    if(behaviour leader _g in["SAFE","CARELESS"])then{_g setBehaviourStrong "AWARE";};
    _g setSpeedMode "NORMAL";
    if(_action!="waypoint")then{(units _g)doFollow(leader _g);(leader _g)doMove _arg;};
    _ok=true;
   };
  };
  case "hold":{call _clear;{doStop _x;}forEach units _g;_ok=true;};
  case "stance":{if(_arg in["up","middle","down","auto"])then{{_x setUnitPos toUpper _arg;}forEach units _g;_ok=true;};};
  case "formation":{if(_arg in["column","line","wedge","echleft","echright","vee","diamond","file"])then{_g setFormation(switch _arg do{case "echleft":{"ECH LEFT"};case "echright":{"ECH RIGHT"};default{toUpper _arg}});_ok=true;};};
  case "attack":{
   private _target=BF_targets getOrDefault[_arg,objNull];
   if(!isNull _target && {alive _target})then{
    call _clear;
    private _w=_g addWaypoint[getPosATL _target,30];_w setWaypointType "SAD";_g setCurrentWaypoint _w;
    _g setCombatMode "RED";_g setBehaviourStrong "COMBAT";_g setSpeedMode "FULL";
    _g reveal[_target,2.5];{_x doTarget _target;}forEach units _g;
    _ok=true;
   };
  };
 };
 if(_ok)then{_g setVariable["BF_leaseUntil",time+8];};
 _ok
};
