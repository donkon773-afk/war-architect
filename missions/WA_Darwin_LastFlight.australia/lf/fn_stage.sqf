params ["_stage"];
if (!isServer || {LF_ended}) exitWith {};
if (LF_stage > 0 && {LF_stage <= 5}) then {[(LF_tasks # (LF_stage-1)),"SUCCEEDED",true] call BIS_fnc_taskSetState;};
LF_stage = _stage; publicVariable "LF_stage";
private _titles = ["Спасти колонну","Захватить командный пункт в порту","Провести медицинскую колонну","Уничтожить наблюдателей и миномёт","Прикрыть последний вылет"];
private _descriptions = [
 "Подавите засаду у разбитой колонны. Подойдите к раненому сержанту и выберите помощь в меню действий. Остальные раненые — дополнительные спасённые жизни.",
 "Соединитесь с морпехами в Darwin Port. Вытесните противника из района и изучите документы на отмеченном ноутбуке. Машина противника может быть уничтожена — документы остаются доступными.",
 "Вернитесь к медицинской машине. В меню действий выберите короткий путь или обход. При потере машины выжившие раненые присоединятся к вашему отделению: доставьте их к метке C-17 любым транспортом.",
 "Подавите наблюдательный пост и уничтожьте либо выведите из строя миномёт. После этого вернитесь к C-17 для начала подготовки вылета.",
 "Удерживайте район C-17 до конца отсчёта. Погрузка спасённых раненых начинается автоматически при подходе к самолёту. Затем обеспечьте фактический взлёт. Не стойте перед самолётом."
];
private _dest = switch _stage do {case 1:{LF_points get "CONVOY"};case 2:{getPosATL LF_intel};case 3:{getPosATL LF_medical};case 4:{LF_points get "OBSERVER"};default {getPosATL LF_plane};};
[west,LF_tasks # (_stage-1),[_descriptions # (_stage-1),_titles # (_stage-1),""],_dest,"ASSIGNED",1,true,"default",true] call BIS_fnc_taskCreate;
"respawn_west" setMarkerPos (if (_stage < 3) then {LF_points get "START"} else {LF_points get "BASE"});
switch _stage do {
 case 1: {
  ["brief1"] call LF_fnc_radio; ["brief2"] call LF_fnc_radio; ["convoy1"] call LF_fnc_radio;
  [] spawn {sleep 35; if (LF_stage <= 2) then {["pla1"] call LF_fnc_radio;};};
 };
 case 2: {["radar"] call LF_fnc_radio; ["portorder"] call LF_fnc_radio; ["pla2"] call LF_fnc_radio;};
 case 3: {
  ["airfieldcall"] call LF_fnc_radio;
  if (alive LF_sergeant) then {["sergeantcall"] call LF_fnc_radio;};
  {if (alive _x && {_x getVariable ["LF_rescued",false]} && {!alive LF_medical}) then {[_x] joinSilent LF_team; _x enableAI "PATH"; _x setUnitPos "AUTO";};} forEach LF_wounded;
 };
 case 4: {
  "LF_OBSERVER" setMarkerAlpha 1; "LF_MORTAR" setMarkerAlpha 1;
  ["mortartask"] call LF_fnc_radio; ["pla3"] call LF_fnc_radio;
  LF_plane allowDamage true;
 };
 case 5: {
  LF_departureAt = time + (["LF_FinalMinutes",10] call BIS_fnc_getParamValue)*60;
  publicVariable "LF_departureAt";
  ["mortarclear"] call LF_fnc_radio; ["pilotready"] call LF_fnc_radio; ["loading"] call LF_fnc_radio;
  [] spawn {
   sleep 45; if (LF_ended) exitWith {};
   ["lastattack"] call LF_fnc_radio; ["pla4"] call LF_fnc_radio;
   sleep 75; if (LF_ended) exitWith {};
   {
    private _g = LF_enemyGroups get _x; _g setVariable ["LF_locked",false];
    [_x,"ASSAULT",if (_x isEqualTo "reserve1") then {"AIRFIELD_WEST"} else {"AIRFIELD_EAST"}] call LF_fnc_order;
   } forEach ["reserve1","reserve2"];
  };
 };
};
diag_log format ["[LF STAGE] %1 %2 at=%3",_stage,LF_stageNames # _stage,time];
if (!isMultiplayer && {hasInterface}) then {[] spawn {sleep 3; saveGame;};};
