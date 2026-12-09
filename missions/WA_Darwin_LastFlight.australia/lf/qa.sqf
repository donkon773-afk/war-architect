// Executed only by the separately packaged QA candidate, never by the released mission.
if (!isServer || {getMissionConfigValue ["LF_QAMode",0] != 1}) exitWith {};
LF_qaPass = 0; LF_qaFail = 0;
LF_qaAssert = {
 params ["_ok","_label"];
 if (_ok) then {LF_qaPass = LF_qaPass+1;} else {LF_qaFail = LF_qaFail+1;};
 diag_log format ["[LF QA] %1 %2",if (_ok) then {"PASS"} else {"FAIL"},_label];
};
private _wait = {
 params ["_condition","_seconds"];
 private _end = time+_seconds;
 waitUntil {sleep 1; (call _condition) || {time>_end}};
 call _condition
};
private _stop = {diag_log format ["[LF QA COMPLETE] pass=%1 fail=%2",LF_qaPass,LF_qaFail]; endMission "END1";};
private _ready = [{missionNamespace getVariable ["LF_ready",false]},120] call _wait;
[_ready,"mission runtime ready"] call LF_qaAssert;
if (!_ready) exitWith {call _stop;};
{_x allowDamage false; _x disableAI "TARGET"; _x disableAI "AUTOTARGET";} forEach (units LF_team+LF_wounded+[LF_medDriver]);
{
 private _g = LF_enemyGroups get _x;
 {_x disableAI "TARGET"; _x disableAI "AUTOTARGET";} forEach units _g;
} forEach keys LF_enemyGroups;
[count keys LF_enemyGroups isEqualTo 8,"eight bounded enemy groups"] call LF_qaAssert;
[typeOf LF_plane isEqualTo "USAF_C17" && {alive driver LF_plane},"real C17 and pilot exist"] call LF_qaAssert;
[LF_medical emptyPositions "cargo" >= 5,"medical vehicle has sufficient actual passenger seats"] call LF_qaAssert;
[!surfaceIsWater getPosATL LF_medical && {!surfaceIsWater getPosATL LF_plane},"medical and C17 ground positions are land"] call LF_qaAssert;
[count LF_dialogues isEqualTo 27,"27 scripted radio conversations available"] call LF_qaAssert;
[isClass (missionConfigFile >> "CfgSounds" >> "LF_pla1"),"Chinese voice configured"] call LF_qaAssert;
private _actor = LF_player1;
LF_QAActor = _actor;
_actor disableAI "PATH";
unassignVehicle _actor; moveOut _actor;
{_x setDamage 1;} forEach units (LF_enemyGroups get "ambush");
{
 _actor setPosATL (_x modelToWorld [1,0,0]);
 ["RESCUE",_x,_actor] call LF_fnc_action;
} forEach (LF_wounded select [0,4]);
[{LF_stage isEqualTo 2},25] call _wait;
[LF_stage isEqualTo 2 && {LF_sergeantRescued},"rescue and ambush completion advance to port"] call LF_qaAssert;
[{vehicle LF_sergeant isEqualTo LF_medical},10] call _wait;
[vehicle LF_sergeant isEqualTo LF_medical,"rescued sergeant physically occupies medical cargo seat"] call LF_qaAssert;
// Preserve one live orderable group outside the port so the live LLM round trip can retask it.
{_x setDamage 1;} forEach units (LF_enemyGroups get "port2");
{_x setPosATL (LF_points get "RALLY"); _x disableAI "PATH";} forEach units (LF_enemyGroups get "port1");
_actor setPosATL (LF_intel modelToWorld [1,0,0]);
["INTEL",LF_intel,_actor] call LF_fnc_action;
[{LF_stage isEqualTo 3},25] call _wait;
[LF_stage isEqualTo 3,"intel and control advance to escort"] call LF_qaAssert;
{_x setDamage 1;} forEach units (LF_enemyGroups get "road");
_actor setPosATL (LF_medical modelToWorld [2,0,0]);
["ROUTE_SHORT",LF_medical,_actor] call LF_fnc_action;
[count waypoints LF_medGroup >= 2 && {LF_route isEqualTo "ROUTE_SHORT"},"short escort route creates native driver waypoints"] call LF_qaAssert;
private _medStart = getPosATL LF_medical;
private _arrived = false;
if (getMissionConfigValue ["LF_QAFlightOnly",0] isEqualTo 1) then {
 diag_log "[LF QA FOCUS] Flight-only regression: medical route bypassed in test setup; not a normal mission transition";
 LF_medical setPosATL LF_loadingPos;
 _arrived = [{LF_stage>=4},15] call _wait;
} else {
 private _moved = [{LF_medical distance2D _medStart > 50},80] call _wait;
 [_moved,"medical vehicle physically drives over 50 metres"] call LF_qaAssert;
 _arrived = [{LF_stage>=4},360] call _wait;
 [_arrived,"native medical route reaches airfield without teleport"] call LF_qaAssert;
};
if (!_arrived) exitWith {
 diag_log format ["[LF QA MEDICAL FAILURE] pos=%1 dest=%2 speed=%3 driver=%4 canMove=%5",getPosATL LF_medical,LF_loadingPos,speed LF_medical,alive driver LF_medical,canMove LF_medical];
 call _stop;
};
{private _g = LF_enemyGroups get _x; {_x setDamage 1;} forEach units _g;} forEach ["observer","mortar","reserve1","reserve2","port1"];
LF_mortar setDamage 1;
_actor setPosATL (LF_loadingPos getPos [20,200]);
diag_log format ["[LF QA ACTOR] actor=%1 pos=%2 vehicle=%3 distPlane=%4",_actor,getPosATL _actor,typeOf vehicle _actor,_actor distance2D LF_plane];
[{LF_stage isEqualTo 5},25] call _wait;
[LF_stage isEqualTo 5,"neutralized fire support and player arrival start final"] call LF_qaAssert;
LF_departureAt = time+12; publicVariable "LF_departureAt";
private _boarded = [{LF_loaded isEqualTo 4},100] call _wait;
[_boarded,"four rescued NPCs occupy real C17 cargo seats; optional survivor does not block"] call LF_qaAssert;
private _flying = [{(getPosATL LF_plane # 2)>20 && {speed LF_plane>130} && {LF_plane distance2D LF_runwayStart>300}},220] call _wait;
[_flying,"C17 actual airborne height speed and displacement"] call LF_qaAssert;
diag_log format ["[LF QA FLIGHT] pos=%1 speed=%2 damage=%3 pilot=%4 loaded=%5",getPosATL LF_plane,speed LF_plane,damage LF_plane,alive driver LF_plane,LF_loaded];
diag_log format ["[LF QA COMPLETE] pass=%1 fail=%2",LF_qaPass,LF_qaFail];
sleep 3;
endMission "END1";
