/* Server/SP: call every two seconds. No sleeps or unbounded mission spawning. */
if (!isServer || {!(missionNamespace getVariable ["ACW_campaignInitialized",false])} || {missionNamespace getVariable ["ACW_victory",false]}) exitWith {};
private _elapsed = ((time - (missionNamespace getVariable ["ACW_lastCampaignTick",time])) max 0) min 3;
ACW_lastCampaignTick = time;
// Keep objectives attached to their physical objects after Zeus movement.
{
 _x params ["_key","_title","_object","_done","_pos"];
 if (!isNull _object) then {
  private _actual = getPosATL _object;
  if (_actual distance2D _pos > 1) then {
   _x set [4,_actual];
   ("ACW_node_"+_key) setMarkerPos _actual;
   ["ACW_node_"+_key,_actual] call BIS_fnc_taskSetDestination;
  };
 };
} forEach ACW_mainNodes;
{
 _x params ["_id","_title","_officer","_dead","_required"];
 // Preserve searchable bodies despite the inherited DCW corpseLimit=25.
 if (!isNull _officer && {!alive _officer} && {!(_officer getVariable ["ACW_searched",false])}) then {removeFromRemainsCollector [_officer];};
 // A deliberate Zeus deletion counts as eliminating this objective.
 if (!_dead && {isNull _officer || {!alive _officer}}) then {
  _x set [3,true];
  ["ACW_target_"+_id,"SUCCEEDED",true] call BIS_fnc_taskSetState;
  deleteMarker ("ACW_hvt_"+_id);
  DCW_SCORE = (missionNamespace getVariable ["DCW_SCORE",0]) + 250;
  switch (_id) do {
   case "BLOCKADE": {
    ACW_blockadeActive = false;
    {
     while {count waypoints _x > 0} do {deleteWaypoint ((waypoints _x) select 0);};
     _x setCombatMode "BLUE";_x setBehaviourStrong "CARELESS";_x setSpeedMode "FULL";
     private _wp = _x addWaypoint [(getPosATL leader _x) getPos [1800,90],0];_wp setWaypointType "MOVE";
    } forEach ACW_blockadeGroups;
    hint "Командир блокады устранён. Блокадные патрули отходят; доставка груза стала безопаснее.";
   };
   case "AIRDEF": {
    ACW_airDefenseActive = false;
    { { _x setDamage 1; } forEach crew _x;_x setDamage 1; } forEach ACW_AABatteries;
    hint "Командир ПВО устранён. Его батареи выведены из строя; открыт заход к узлу связи.";
   };
   case "COUNTER": {
    ACW_counterattacksActive = false;
    {
     while {count waypoints _x > 0} do {deleteWaypoint ((waypoints _x) select 0);};
     _x setCombatMode "BLUE";_x setBehaviourStrong "CARELESS";_x setSpeedMode "FULL";
     private _wp = _x addWaypoint [(getPosATL leader _x) getPos [1800,270],0];_wp setWaypointType "MOVE";
    } forEach ACW_counterattackGroups;
    hint "Командир контратак устранён. Набеги на энергоснабжение прекращены; финальный штурм ослаблен.";
   };
  };
  diag_log format ["[ACW][CAMPAIGN] TARGET_ELIMINATED %1",_id];
 };
 if (!(_x select 3) && {ACW_intel >= _required} && {!isNull _officer}) then {
  private _marker = "ACW_hvt_"+_id;
  if (markerType _marker == "") then {
   createMarker [_marker,getPosATL _officer];_marker setMarkerType "mil_unknown";_marker setMarkerColor "ColorOPFOR";_marker setMarkerText _title;
   ["ACW_target_"+_id,"ASSIGNED",true] call BIS_fnc_taskSetState;
  };
  _marker setMarkerPos getPosATL _officer;
  ["ACW_target_"+_id,getPosATL _officer] call BIS_fnc_taskSetDestination;
 };
} forEach ACW_targets;
ACW_campaignStage = { _x select 3 } count ACW_mainNodes;
private _supplyDone = (ACW_mainNodes select 1) select 3;
if (!_supplyDone) then {
 if (!isNull ACW_supplyTruck && {alive ACW_supplyTruck}) then {"ACW_mainCargo" setMarkerPos getPosATL ACW_supplyTruck;} else {
  // Destruction costs 250 points, but the main mission stays recoverable.
  if (isNil "ACW_truckLostAt") then {ACW_truckLostAt = time;deleteMarker "ACW_mainCargo";hint "Грузовик уничтожен. Через 60 секунд штаб подготовит замену за 250 очков (баланс не уйдёт в минус).";};
  if (time - ACW_truckLostAt >= 60) then {
   private _p = ACW_basePos findEmptyPosition [25,140,"B_Truck_01_box_F"];
   if (count _p > 0 && {!surfaceIsWater _p}) then {
    ACW_supplyTruck = createVehicle ["B_Truck_01_box_F",_p,[],0,"NONE"];
    ACW_supplyTruck setVariable ["DCW_disable_cache",true];ACW_supplyTruck setVariable ["ACW_campaignCargo",true,true];
    DCW_SCORE = ((missionNamespace getVariable ["DCW_SCORE",0]) - 250) max 0;
    createMarker ["ACW_mainCargo",_p];"ACW_mainCargo" setMarkerType "b_support";"ACW_mainCargo" setMarkerColor "ColorWEST";"ACW_mainCargo" setMarkerText "Груз для Налларбора";
    ACW_truckLostAt = nil;
   };
  };
 };
};
private _powerPos = (ACW_mainNodes select 2) select 4;
ACW_counterattackGroups = ACW_counterattackGroups select {!isNull _x && {{alive _x} count units _x > 0}};
if (ACW_counterattacksActive && {alive player} && {player distance2D _powerPos < 1500} && {time >= ACW_nextCounterattack} && {count ACW_counterattackGroups < 2}) then {
 private _spawn = [_powerPos,550,850,3] call ACW_fnc_safePos;
 if (count _spawn == 3) then {
  private _grp = [_spawn,5,true] call ACW_fnc_spawnEnemy;
  while {count waypoints _grp > 0} do {deleteWaypoint ((waypoints _grp) select 0);};
  private _wp = _grp addWaypoint [_powerPos,0];_wp setWaypointType "SAD";
  ACW_counterattackGroups pushBack _grp;
 };
 ACW_nextCounterattack = time + 180;
};
private _allTargets = (ACW_targets findIf {!(_x select 3)}) < 0;
if (ACW_campaignStage == 3 && {_allTargets}) then {
 if (ACW_finalStarted < 0 && {alive player} && {player distance2D ACW_corridorPos < 300}) then {
  ACW_finalStarted = time;
  ["ACW_corridor","ASSIGNED",true] call BIS_fnc_taskSetState;
  hint "Воздушный коридор: удерживайте аэродром Дарвина 180 секунд. Противник выдвигается!";
 };
 if (ACW_finalStarted >= 0) then {
  private _waves = if (ACW_counterattacksActive) then {3} else {2};
  if (ACW_finalWavesSpawned < _waves && {time - ACW_finalStarted >= ACW_finalWavesSpawned * 65}) then {
   private _p = [ACW_corridorPos,550,800,3] call ACW_fnc_safePos;
   if (count _p == 3) then {
    private _grp = [_p,if (ACW_counterattacksActive) then {10} else {6},true] call ACW_fnc_spawnEnemy;
    while {count waypoints _grp > 0} do {deleteWaypoint ((waypoints _grp) select 0);};
    private _wp = _grp addWaypoint [ACW_corridorPos,0];_wp setWaypointType "SAD";_grp setSpeedMode "FULL";
    ACW_finalWavesSpawned = ACW_finalWavesSpawned + 1;
   };
  };
  private _clear = (allUnits findIf {alive _x && {side group _x == east} && {_x distance2D ACW_corridorPos < 180}}) < 0;
  if (alive player && {player distance2D ACW_corridorPos < 300} && {_clear}) then {ACW_corridorHold = ACW_corridorHold + _elapsed;} else {ACW_corridorHold = 0;};
  if (ACW_corridorHold >= 180 && {ACW_finalWavesSpawned >= _waves}) then {
   // Commit rewards and the victory gate together before scheduled task/UI updates.
   // A save or another tick must never observe victory without its final payment.
   isNil {
    DCW_SCORE = (missionNamespace getVariable ["DCW_SCORE",0]) + 2000;
    ACW_campaignStage = 4;
    ACW_victory = true;
    false
   };
   ["ACW_corridor","SUCCEEDED",true] call BIS_fnc_taskSetState;
   ["ACW_campaign","SUCCEEDED",true] call BIS_fnc_taskSetState;
   hint "ОПЕРАЦИЯ ЗАВЕРШЕНА\nСвязь, снабжение и энергоснабжение восстановлены. Все три командира устранены. Воздушный коридор Дарвина открыт. +2000 очков. Свободная игра продолжается.";
   diag_log "[ACW][CAMPAIGN] VICTORY";
  };
 };
};
ACW_campaignRows = [];
{
 _x params ["_id","_title","_officer","_dead","_required"];
 ACW_campaignRows pushBack [_title,if (_dead) then {"Ликвидирован; документы можно забрать с тела."} else {format ["Для раскрытия позиции: %1 разведданных. Получено: %2.",_required,ACW_intel]},if (_dead || {ACW_intel < _required} || {isNull _officer}) then {[]} else {getPosATL _officer},if (_dead) then {"SUCCEEDED"} else {if (ACW_intel >= _required) then {"ASSIGNED"} else {"LOCKED"}}];
} forEach ACW_targets;
{
 _x params ["_key","_title","_object","_done","_pos"];
 private _desc = switch (_key) do {case "SUPPLY":{"Командир блокады → доставить штабной грузовик → разгрузка 20 сек."};case "COMMS":{"Командир ПВО → батареи отключены → ремонт связи 20 сек."};default {"Командир контратак → набеги прекращены → ремонт генератора 20 сек."}};
 if (!_done && {isNull _object}) then {_desc = "Объект удалён. Используйте действие игрока «Восстановить удалённые сюжетные объекты», чтобы вернуть его и продолжить задачу.";};
 ACW_campaignRows pushBack [_title,_desc,_pos,if (_done) then {"SUCCEEDED"} else {if (isNull _object) then {"LOCKED"} else {"ASSIGNED"}}];
} forEach ACW_mainNodes;
ACW_campaignRows pushBack ["Воздушный коридор Дарвина",format ["Узлы: %1/3. Удержание: %2/180 сек. Волны: %3.",({ _x select 3 } count ACW_mainNodes),floor ACW_corridorHold,ACW_finalWavesSpawned],ACW_corridorPos,if (ACW_victory) then {"SUCCEEDED"} else {if (ACW_campaignStage == 3 && {_allTargets}) then {"ASSIGNED"} else {"LOCKED"}}];
