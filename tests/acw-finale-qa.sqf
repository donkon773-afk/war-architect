/* Final victory after the real save/load suite; runs only in the isolated QA profile. */
if (!hasInterface || {!isServer} || {profileName != "ACW_QA"}) exitWith {};
private _assert = {
 params ["_name","_ok",["_detail",""]];
 diag_log format ["[ACW][QA] %1 %2 %3",["FAIL","PASS"] select _ok,_name,_detail];
};
private _ready = ACW_campaignStage == 3 && {!ACW_victory} && {(ACW_mainNodes findIf {!(_x select 3)}) < 0} && {(ACW_targets findIf {!(_x select 3)}) < 0};
["FINAL_READY_AFTER_LOAD",_ready] call _assert;
if (_ready) then {
 player allowDamage false;
 player enableSimulation false;
 player setPosATL ACW_corridorPos;
 private _score = DCW_SCORE;
 private _started = time;
 private _deadline = diag_tickTime + 240;
 // Kill only the isolated test enemies in the objective area. Production timers,
 // waves, rewards and victory flags are never assigned by this test.
 waitUntil {
  uiSleep 0.5;
  {if (alive _x && {side group _x == east} && {_x distance2D ACW_corridorPos < 1500}) then {_x setDamage 1;};} forEach allUnits;
  ACW_victory || {diag_tickTime > _deadline}
 };
 ["FINAL_180_SECONDS",ACW_victory && {time-_started >= 175},[time-_started,ACW_corridorHold]] call _assert;
 // Native task notifications can yield after the atomic state/payment commit.
 private _taskDeadline = diag_tickTime + 5;
 waitUntil {uiSleep 0.1;diag_tickTime > _taskDeadline || {(["ACW_campaign"] call BIS_fnc_taskState) == "SUCCEEDED" && {(["ACW_corridor"] call BIS_fnc_taskState) == "SUCCEEDED"}}};
 ["FINAL_WAVES",ACW_finalWavesSpawned >= 2,ACW_finalWavesSpawned] call _assert;
 ["FINAL_VICTORY",ACW_victory && {ACW_campaignStage == 4}] call _assert;
 ["FINAL_TASKS",(["ACW_corridor"] call BIS_fnc_taskState) == "SUCCEEDED" && {(["ACW_campaign"] call BIS_fnc_taskState) == "SUCCEEDED"}] call _assert;
 ["FINAL_REWARD",DCW_SCORE == _score+2000,[DCW_SCORE,_score]] call _assert;
 private _once = DCW_SCORE;
 [] call ACW_fnc_campaignTick;
 uiSleep 2.5;
 ["FINAL_REWARD_ONCE",DCW_SCORE == _once && {ACW_campaignStage == 4}] call _assert;
 ["FINAL_FREEPLAY",!isGamePaused && {!scriptDone ACW_loopHandle} && {alive player}] call _assert;
 player enableSimulation true;
};
diag_log "[ACW][QA] DONE core, campaign, Zeus, save and finale suites finished";
