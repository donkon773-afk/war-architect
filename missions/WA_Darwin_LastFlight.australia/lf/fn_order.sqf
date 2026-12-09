params ["_id","_type","_target",["_source","SCRIPT"]];
if (!isServer || {!(_type in ["DEFEND","MOVE","ASSAULT","RETREAT"])}) exitWith {false};
private _group = LF_enemyGroups getOrDefault [_id,grpNull];
if (isNull _group || {!local _group} || {({alive _x} count units _group) isEqualTo 0}) exitWith {false};
if (_source isEqualTo "LLM" && {_group getVariable ["LF_locked",false]}) exitWith {false};
if (!(_target in keys LF_points)) exitWith {false};
if (_id isEqualTo "mortar" && {_type != "DEFEND"}) exitWith {false};
while {count waypoints _group > 0} do {deleteWaypoint ((waypoints _group) # 0);};
{_x enableAI "PATH"; _x doFollow leader _group;} forEach units _group;
_group setCombatMode "RED";
_group setBehaviourStrong (if (_type isEqualTo "RETREAT") then {"AWARE"} else {"COMBAT"});
_group setSpeedMode (if (_type isEqualTo "DEFEND") then {"LIMITED"} else {"FULL"});
private _p = LF_points get _target;
private _wp = _group addWaypoint [_p,if (_type isEqualTo "DEFEND") then {30} else {15}];
_wp setWaypointType (if (_type isEqualTo "ASSAULT") then {"SAD"} else {if (_type isEqualTo "DEFEND") then {"HOLD"} else {"MOVE"}});
_wp setWaypointCompletionRadius 30;
_group setVariable ["LF_lastOrder",[_type,_target,time,_source]];
diag_log format ["[LF ORDER] source=%1 group=%2 action=%3 target=%4",_source,_id,_type,_target];
true
