/* Isolated copied QA mission ONLY; execute after core/Zeus checks and before save QA.
   Uses production functions, physical deaths, real truck and full 20-second repairs.
   Does not change progression flags, end the mission or complete the final victory.
   Fixtures: invulnerable stationary player; remove EAST within 100 m of the tested
   node and displace EAST in the 100-180 m safety annulus beyond the repair gate. */
disableSerialization;
ACW_campaignQADone = false;
ACW_campaignQAResults = [];
private _assert = {
 params ["_label","_ok",["_details",""]];
 ACW_campaignQAResults pushBack [_label,_ok,_details];
 diag_log format ["[ACW][QA] %1 %2 %3",["FAIL","PASS"] select _ok,_label,_details];
};
private _finish = {
 ACW_campaignQADone = true;
 diag_log format ["[ACW][QA] MAIN_SUITE_END checks=%1 failed=%2",count ACW_campaignQAResults,{!(_x select 1)} count ACW_campaignQAResults];
};
private _ready = hasInterface && {isServer} && {!isNull player} && {missionNamespace getVariable ["ACW_ready",false]} && {count (missionNamespace getVariable ["ACW_targets",[]]) == 3} && {count (missionNamespace getVariable ["ACW_mainNodes",[]]) == 3};
["MAIN_QA_READY",_ready] call _assert;
if (!_ready) exitWith {call _finish;};
closeDialog 0;
if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
private _oldPos = getPosATL player;
private _oldDir = getDir player;
private _oldSimulation = simulationEnabled player;
private _oldDamageAllowed = isDamageAllowed player;
if (vehicle player != player) then {moveOut player;};
player allowDamage false;
player enableSimulation false;
private _clearFixture = {
 params ["_pos"];
 {
  if (alive _x && {side group _x == east}) then {
   private _distance = _x distance2D _pos;
   if (_distance < 100) then {deleteVehicle _x;} else {
    if (_distance < 180) then {_x setPosATL (_pos getPos [450,90]);};
   };
  };
 } forEach allUnits;
};
private _allInitiallyPending = (ACW_mainNodes findIf {_x select 3}) < 0;
["MAIN_NODES_START_PENDING",_allInitiallyPending] call _assert;
if (!_allInitiallyPending) exitWith {
 player enableSimulation _oldSimulation;player allowDamage _oldDamageAllowed;
 call _finish;
};

// The regular suite may already have killed AIRDEF. Never fake a target's dead flag.
private _newDeaths = 0;
private _killBalance = DCW_SCORE;
{
 _x params ["_id","_title","_officer","_dead","_intelRequired"];
 if (!_dead) then {_newDeaths = _newDeaths + 1;};
 if (!isNull _officer && {alive _officer}) then {_officer setDamage 1;};
 ["MAIN_HVT_PHYSICAL_"+_id,!isNull _officer && {!alive _officer}] call _assert;
} forEach ACW_targets;
[] call ACW_fnc_campaignTick;
["MAIN_HVT_ALL_RECORDED",(ACW_targets findIf {!(_x select 3)}) < 0] call _assert;
["MAIN_HVT_REWARD",DCW_SCORE == _killBalance + (_newDeaths*250),[DCW_SCORE,_killBalance,_newDeaths]] call _assert;
["MAIN_BLOCKADE_WITHDRAWAL",!ACW_blockadeActive && {(ACW_blockadeGroups findIf {
 private _group = _x;
 !isNull _group && {{alive _x} count units _group > 0} && {
  combatMode _group != "BLUE" || {((waypoints _group) findIf {waypointType _x == "MOVE"}) < 0}
 }
}) < 0}] call _assert;
["MAIN_AA_PHYSICALLY_DESTROYED",!ACW_airDefenseActive && {{alive _x} count ACW_AABatteries == 0}] call _assert;
["MAIN_COUNTERATTACKS_DISABLED",!ACW_counterattacksActive] call _assert;
private _postKillBalance = DCW_SCORE;
[] call ACW_fnc_campaignTick;
["MAIN_HVT_REWARD_ONCE",DCW_SCORE == _postKillBalance] call _assert;

// Even after all HVTs die, incomplete infrastructure must keep the finale locked.
player setPosATL ACW_corridorPos;
[] call ACW_fnc_campaignTick;
["MAIN_FINAL_REQUIRES_NODES",ACW_finalStarted < 0 && {ACW_finalWavesSpawned == 0} && {!ACW_victory}] call _assert;

// Start a real repair, move the player, and observe the production cancellation.
private _firstNode = (ACW_mainNodes select 0) select 2;
[getPosATL _firstNode] call _clearFixture;
private _groundRepairPos = _firstNode getPos [2,0];_groundRepairPos set [2,0];
player setPosATL _groundRepairPos;
["MAIN_COMMS_GROUND_DISTANCE",vehicle player == player && {player distance2D _firstNode < 5},[player distance _firstNode,player distance2D _firstNode,getPosATL player,getPosATL _firstNode]] call _assert;
private _interruptBalance = DCW_SCORE;
private _interruptIntel = ACW_intel;
private _interruptedHandle = [_firstNode,"COMMS"] spawn ACW_fnc_campaignAction;
private _deadline = diag_tickTime + 5;
waitUntil {sleep 0.1;diag_tickTime > _deadline || {_firstNode getVariable ["ACW_repairBusy",false]} || {scriptDone _interruptedHandle}};
private _enteredRepair = _firstNode getVariable ["ACW_repairBusy",false];
["MAIN_REPAIR_ENTERED",_enteredRepair] call _assert;
player setPosATL (_firstNode getPos [12,0]);
_deadline = diag_tickTime + 5;
waitUntil {sleep 0.1;diag_tickTime > _deadline || {scriptDone _interruptedHandle}};
private _interrupted = scriptDone _interruptedHandle && {!(_firstNode getVariable ["ACW_repairBusy",false])} && {!((ACW_mainNodes select 0) select 3)};
["MAIN_REPAIR_MOVEMENT_INTERRUPTS",_enteredRepair && {_interrupted}] call _assert;
["MAIN_INTERRUPTED_NO_REWARD",DCW_SCORE == _interruptBalance && {ACW_intel == _interruptIntel}] call _assert;
if (!scriptDone _interruptedHandle) then {terminate _interruptedHandle;};

// Each success must wait through the actual 20-second production interaction.
{
 private _nodeIndex = _forEachIndex;
 _x params ["_key","_title","_object","_wasDone","_pos"];
 private _nodePos = getPosATL _object;
 [_nodePos] call _clearFixture;
 private _groundPos = _object getPos [2,0];_groundPos set [2,0];
 player setPosATL _groundPos;
 ["MAIN_GROUND_RANGE_"+_key,vehicle player == player && {player distance2D _object < 5},[player distance _object,player distance2D _object]] call _assert;
 ["MAIN_CLEAR_REPAIR_ZONE_"+_key,(allUnits findIf {alive _x && {side group _x == east} && {_x distance2D _object < 150}}) < 0] call _assert;
 if (_key == "SUPPLY") then {
  private _missingTruckBalance = DCW_SCORE;
  ACW_supplyTruck setPosATL ACW_basePos;
  [_object,_key] call ACW_fnc_campaignAction;
  ["MAIN_SUPPLY_REJECTS_MISSING_TRUCK",!((ACW_mainNodes select _nodeIndex) select 3) && {!(_object getVariable ["ACW_repairBusy",false])} && {DCW_SCORE == _missingTruckBalance}] call _assert;
  private _truckSpot = _nodePos findEmptyPosition [20,45,typeOf ACW_supplyTruck];
  if (count _truckSpot == 0) then {_truckSpot = _nodePos getPos [30,180];};
  ACW_supplyTruck setPosATL _truckSpot;
  ACW_supplyTruck setVelocity [0,0,0];
  ["MAIN_SUPPLY_TRUCK_PHYSICAL",alive ACW_supplyTruck && {ACW_supplyTruck distance2D _object <= 65}] call _assert;
 };
 private _balance = DCW_SCORE;
 private _intel = ACW_intel;
 private _started = time;
 private _repair = [_object,_key] spawn ACW_fnc_campaignAction;
 _deadline = diag_tickTime + 45;
 waitUntil {
  sleep 0.2;
  [_nodePos] call _clearFixture;
  scriptDone _repair || {diag_tickTime > _deadline}
 };
 private _completed = scriptDone _repair && {(ACW_mainNodes select _nodeIndex) select 3};
 ["MAIN_REPAIR_COMPLETE_"+_key,_completed,[time-_started,_object getVariable ["ACW_repairBusy",false]]] call _assert;
 ["MAIN_REPAIR_DURATION_"+_key,_completed && {time-_started >= 19.5},time-_started] call _assert;
 ["MAIN_REPAIR_REWARD_"+_key,_completed && {DCW_SCORE == _balance+300} && {ACW_intel == _intel+1},[DCW_SCORE,_balance,ACW_intel,_intel]] call _assert;
 ["MAIN_TASK_SUCCEEDED_"+_key,(["ACW_node_"+_key] call BIS_fnc_taskState) == "SUCCEEDED"] call _assert;
 if (!scriptDone _repair) then {terminate _repair;};
 if (_completed) then {
  private _onceBalance = DCW_SCORE;
  private _onceIntel = ACW_intel;
  [_object,_key] call ACW_fnc_campaignAction;
  ["MAIN_REPAIR_REWARD_ONCE_"+_key,DCW_SCORE == _onceBalance && {ACW_intel == _onceIntel}] call _assert;
 };
} forEach ACW_mainNodes;
[] call ACW_fnc_campaignTick;
private _allNodesComplete = (ACW_mainNodes findIf {!(_x select 3)}) < 0;
["MAIN_ALL_INFRASTRUCTURE_COMPLETE",_allNodesComplete && {ACW_campaignStage == 3}] call _assert;
["MAIN_SUPPLY_CARGO_DELIVERED",ACW_supplyTruck getVariable ["ACW_cargoDelivered",false]] call _assert;
private _rowsComplete = count ACW_campaignRows == 7;
if (_rowsComplete) then {for "_i" from 3 to 5 do {if (((ACW_campaignRows select _i) select 3) != "SUCCEEDED") then {_rowsComplete = false;};};};
["MAIN_ROWS_PRESERVE_COMPLETION",_rowsComplete] call _assert;

// Visit the finale only briefly: exercise its real first wave, preserve pending
// victory so the subsequent save/reload suite can verify a running campaign loop.
private _beforeFinalUnits = +allUnits;
player setPosATL ACW_corridorPos;
[] call ACW_fnc_campaignTick;
sleep 0.25;
private _waveUnits = (allUnits - _beforeFinalUnits) select {alive _x && {side group _x == east} && {_x getVariable ["DCW_disable_cache",false]} && {_x distance2D ACW_corridorPos < 1200}};
private _aimedAtCorridor = _waveUnits findIf {
 private _g = group _x;
 (waypoints _g findIf {(waypointPosition _x) distance2D ACW_corridorPos < 30 && {waypointType _x == "SAD"}}) >= 0
};
["MAIN_FINAL_FIRST_WAVE_PHYSICAL",_allNodesComplete && {ACW_finalStarted >= 0} && {ACW_finalWavesSpawned >= 1} && {count _waveUnits >= 1} && {_aimedAtCorridor >= 0},[ACW_finalStarted,ACW_finalWavesSpawned,count _waveUnits]] call _assert;
["MAIN_FINAL_HOLD_PENDING",!ACW_victory && {ACW_corridorHold < 10},ACW_corridorHold] call _assert;
{_x setDamage 1;} forEach _waveUnits;
player setPosATL ACW_basePos;
[] call ACW_fnc_campaignTick;
["MAIN_FINAL_LEAVING_RESETS_HOLD",ACW_corridorHold == 0 && {!ACW_victory}] call _assert;
private _pendingRow = count ACW_campaignRows == 7 && {((ACW_campaignRows select 6) select 3) == "ASSIGNED"};
["MAIN_FINAL_STILL_PENDING_FOR_SAVE",_allNodesComplete && {_pendingRow} && {ACW_campaignStage == 3} && {!ACW_victory}] call _assert;
player setDir _oldDir;
player enableSimulation _oldSimulation;
player allowDamage _oldDamageAllowed;
call _finish;
