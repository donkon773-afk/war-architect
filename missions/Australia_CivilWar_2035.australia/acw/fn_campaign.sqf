/* SP campaign. Nodes: [key,title,object,done,position].
   Targets: [id,title,officer,dead,intelRequired].
   UI rows: [title,description,positionOrEmpty,state]. Stage=count repaired nodes,
   3=Darwin corridor, 4=victory. Player may restore the three nodes in any order. */
if (!isServer || {missionNamespace getVariable ["ACW_campaignInitialized",false]}) exitWith {};
ACW_campaignInitialized = true;
ACW_intel = missionNamespace getVariable ["ACW_intel",0];
ACW_campaignStage = 0;
ACW_victory = false;
ACW_corridorHold = 0;
ACW_finalStarted = -1;
ACW_finalWavesSpawned = 0;
ACW_lastCampaignTick = time;
ACW_blockadeActive = true;
ACW_airDefenseActive = true;
ACW_counterattacksActive = true;
ACW_campaignRows = [];
private _find = {params ["_id"];private _matches = ACW_worldLocations select {(_x select 0) == _id};if (count _matches > 0) then {+((_matches select 0) select 2)} else {+ACW_basePos}};
private _comms = ["LEONORA"] call _find;
private _supply = ["NULLARBOR"] call _find;
private _power = ["PINE_GAP"] call _find;
ACW_corridorPos = ["DARWIN_AIR"] call _find;
ACW_mainNodes = [];
{
 _x params ["_key","_title","_class","_anchor"];
 private _pos = [_anchor,40,160,5] call ACW_fnc_safePos;
 if (count _pos != 3) then {_pos = +_anchor;};
 private _object = createVehicle [_class,_pos,[],0,"NONE"];
 _object setVariable ["DCW_disable_cache",true];
 _object setVariable ["ACW_nodeKey",_key,true];
 _object setDamage 0.35;
 _object allowDamage false;
 _object addAction [format ["Восстановить: %1 (20 секунд)",_title],{
  params ["_target","_caller","_actionId","_key"];
  [_target,_key] spawn ACW_fnc_campaignAction;
 },_key,2,true,true,"","alive _this && {vehicle _this == _this} && {_this distance2D _target < 5}",50];
 ACW_mainNodes pushBack [_key,_title,_object,false,_pos];
 private _marker = createMarker ["ACW_node_"+_key,_pos];
 _marker setMarkerType "mil_objective";_marker setMarkerColor "ColorYellow";_marker setMarkerText _title;
} forEach [
 ["COMMS","Связь: Леонора","Land_Communication_F",_comms],
 ["SUPPLY","Снабжение: Налларбор","Land_Cargo_HQ_V1_F",_supply],
 ["POWER","Энергоснабжение: Пайн-Гэп","Land_Portable_generator_F",_power]
];
private _truckPos = [ACW_basePos,25,110,7] call ACW_fnc_safePos;
if (count _truckPos != 3) then {_truckPos = ACW_basePos getPos [55,90];};
ACW_supplyTruck = createVehicle ["B_Truck_01_box_F",_truckPos,[],0,"NONE"];
ACW_supplyTruck setVariable ["DCW_disable_cache",true];
ACW_supplyTruck setVariable ["ACW_campaignCargo",true,true];
ACW_supplyTruck lock 0;
private _truckMarker = createMarker ["ACW_mainCargo",getPosATL ACW_supplyTruck];
_truckMarker setMarkerType "b_support";_truckMarker setMarkerColor "ColorWEST";_truckMarker setMarkerText "Груз для Налларбора";
ACW_targets = [];
ACW_officerGroups = [];
{
 _x params ["_id","_title","_anchor","_required"];
 private _pos = [_anchor,350,650,3] call ACW_fnc_safePos;
 if (count _pos != 3) then {_pos = +_anchor;};
 private _group = [_pos,4,false] call ACW_fnc_spawnEnemy;
 private _officer = _group createUnit ["O_officer_F",_pos,[],0,"NONE"];
 _officer setRank "COLONEL";
 _officer setSkill 0.65;
 _officer setVariable ["DCW_disable_cache",true];
 _officer setVariable ["ACW_officerId",_id,true];
 _officer setVariable ["ACW_searched",false,true];
 _group selectLeader _officer;
 _officer addAction ["Обыскать командира: разведданные",{
  params ["_target"];
  [_target,"SEARCH"] spawn ACW_fnc_campaignAction;
 },nil,3,true,true,"","!alive _target && {alive _this} && {_this distance _target < 3} && {!(_target getVariable ['ACW_searched',false])}",3];
 ACW_targets pushBack [_id,_title,_officer,false,_required];
 ACW_officerGroups pushBack _group;
} forEach [
 ["BLOCKADE","Полковник Харпер — блокада снабжения",_supply,1],
 ["AIRDEF","Полковник Вейл — сеть ПВО",_comms,2],
 ["COUNTER","Полковник Кросс — контратаки",_power,3]
];
ACW_blockadeGroups = [];
for "_i" from 0 to 1 do {
 private _anchor = _supply getPos [400,240+(_i*45)];
 private _patrol = [_anchor,5,false] call ACW_fnc_spawnEnemy;
 ACW_blockadeGroups pushBack _patrol;
};
ACW_AABatteries = [];
for "_i" from 0 to 1 do {
 private _p = [_comms getPos [280,40+(_i*100)],15,100,3] call ACW_fnc_safePos;
 if (count _p == 3) then {
  private _battery = createVehicle ["O_static_AA_F",_p,[],0,"NONE"];
  createVehicleCrew _battery;
  _battery setVariable ["DCW_disable_cache",true];
  { _x setVariable ["DCW_disable_cache",true]; } forEach crew _battery;
  ACW_AABatteries pushBack _battery;
 };
};
ACW_powerDefense = [_power,6,false] call ACW_fnc_spawnEnemy;
ACW_nextCounterattack = time + 180;
ACW_counterattackGroups = [];
// The player recovery action is maintained by ACW_fnc_loop across native revive/load.
[true,"ACW_campaign",["Восстановите связь в Леоноре, доставьте физический груз снабжения в Налларбор и запустите генератор Пайн-Гэп. Три вражеских командира управляют блокадой, ПВО и контратаками: разведданные раскрывают их позиции. Затем откройте и удержите воздушный коридор Дарвина.","Операция «Южный коридор»",""],objNull,"ASSIGNED",10,true,"meet"] call BIS_fnc_taskCreate;
{
 _x params ["_key","_title","_object","_done","_pos"];
 private _text = switch (_key) do {
  case "SUPPLY":{"Ликвидируйте командира блокады (1 разведданное). Доставьте штабной HEMTT с грузом к объекту Налларбора (до 65 м). После зачистки подойдите к объекту и завершите разгрузку за 20 секунд."};
  case "COMMS":{"Ликвидируйте командира ПВО (2 разведданных): его батареи будут выведены из строя. Зачистите район ретранслятора, подойдите к нему и восстановите связь за 20 секунд."};
  default {"Ликвидируйте командира контратак (3 разведданных), чтобы прекратить набеги. Зачистите Пайн-Гэп и восстановите полевой генератор действием за 20 секунд."};
 };
 [true,["ACW_node_"+_key,"ACW_campaign"],[_text,_title,""],_pos,"CREATED",5,true,"repair"] call BIS_fnc_taskCreate;
} forEach ACW_mainNodes;
{
 _x params ["_id","_title","_officer","_dead","_required"];
 [true,["ACW_target_"+_id,"ACW_campaign"],[format ["Позиция станет известна после получения %1 разведданных. Выполняйте задания разведки и обыскивайте тела командиров. Ликвидация изменит ситуацию на соответствующем участке.",_required],_title,""],objNull,"CREATED",4,true,"kill"] call BIS_fnc_taskCreate;
} forEach ACW_targets;
[true,["ACW_corridor","ACW_campaign"],["После восстановления трёх узлов и ликвидации командиров прибудьте к аэродрому Дарвина. Удерживайте район без противника 180 секунд. Противник атакует волнами; потеря позиции обнуляет отсчёт.","Финал: воздушный коридор Дарвина",""],ACW_corridorPos,"CREATED",6,true,"defend"] call BIS_fnc_taskCreate;
if (!isNil "ACW_fnc_zeusSync") then {[] call ACW_fnc_zeusSync;};
[] call ACW_fnc_campaignTick;
diag_log "[ACW][CAMPAIGN] INITIALIZED";
