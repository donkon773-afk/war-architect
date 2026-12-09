/* Isolated ACW_QA hosted profile only. The parent suite selects EAST/OPF_F,
   INDEPENDENT/IND_F and CIV_F through the native startup controls first.
   No setup variables, balances or production completion flags are forged here.
   A real squad purchase remains an owned asset; the rescue fixture is cancelled normally. */
ACW_hostFactionsQADone = false;
ACW_hostFactionsQAResults = [];
private _assert = {
 params ["_label","_ok",["_detail",""]];
 private _name = "HOST_FACTIONS_" + toUpper _label;
 ACW_hostFactionsQAResults pushBack [_name,_ok,_detail];
 diag_log format ["[ACW][QA] %1 %2 %3",["FAIL","PASS"] select _ok,_name,_detail];
};
private _finish = {
 ACW_hostFactionsQADone = true;
 diag_log format ["[ACW][QA] HOST_FACTIONS_DONE checks=%1 failed=%2",count ACW_hostFactionsQAResults,{!(_x select 1)} count ACW_hostFactionsQAResults];
};
private _safe = profileName == "ACW_QA" && {isMultiplayer} && {isServer} && {hasInterface} && {!isDedicated};
["ISOLATED_HOST",_safe,[profileName,isMultiplayer,isServer,hasInterface]] call _assert;
if (!_safe) exitWith {call _finish;};
private _deadline = diag_tickTime + 120;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_ready",false]}};
private _ready = missionNamespace getVariable ["ACW_ready",false];
["READY",_ready] call _assert;
if (!_ready || {isNull player}) exitWith {call _finish;};
private _selected = SIDE_FRIENDLY == east && {SIDE_ENEMY == resistance} && {FACTION_PLAYER == "OPF_F"} && {FACTION_ENEMY == "IND_F"} && {FACTION_CIV == "CIV_F"};
["SELECTION",_selected,[SIDE_FRIENDLY,SIDE_ENEMY,FACTION_PLAYER,FACTION_FRIENDLY,FACTION_ENEMY,FACTION_CIV]] call _assert;
if (!_selected) exitWith {call _finish;};
private _classFaction = {params ["_class"];getText (configFile >> "CfgVehicles" >> _class >> "faction")};
private _poolValid = {
 params ["_pool"];
 _pool isEqualType [] && {count _pool > 0} && {(_pool findIf {!(_x isEqualType "") || {!isClass (configFile >> "CfgVehicles" >> _x)}}) < 0}
};
private _poolFaction = {
 params ["_pool","_expected"];
 count _pool > 0 && {(_pool findIf {([_x] call _classFaction) != _expected}) < 0}
};
["PLAYER_SIDE",side group player == east && {leader group player == player} && {GROUP_PLAYERS == group player},[side group player,leader group player]] call _assert;
["LOBBY_AI_SIDE",count units group player == 12 && {({side group _x == east} count units group player) == 12},count units group player] call _assert;
["SIDE_RELATIONS",east getFriend resistance < 0.6 && {resistance getFriend east < 0.6} && {east getFriend civilian >= 0.6} && {civilian getFriend east >= 0.6}] call _assert;
{
 private _pool = missionNamespace getVariable [_x,[]];
 ["POOL_" + _x,[_pool] call _poolValid,count _pool] call _assert;
} forEach ["FRIENDLY_LIST_UNITS","ALLIED_LIST_UNITS","ALLIED_LIST_CARS","CIV_LIST_UNITS","CIV_LIST_CARS","CIV_LIST_AIRCRAFTS","ENEMY_LIST_UNITS","ENEMY_LIST_CARS","ENEMY_CHOPPERS","ENEMY_LIST_TANKS","ENEMY_SNIPER_UNITS","ENEMY_CONVOY_TRUCK_CLASS"];
["CIVILIAN_POOLS",[CIV_LIST_UNITS,FACTION_CIV] call _poolFaction && {[CIV_LIST_CARS,FACTION_CIV] call _poolFaction}] call _assert;
["INFANTRY_POOLS",[ACW_friendlyInfantry,FACTION_PLAYER] call _poolFaction && {[ACW_enemyInfantry,FACTION_ENEMY] call _poolFaction}] call _assert;
["ROLE_CLASSES",([ACW_truckClass] call _classFaction) == FACTION_PLAYER && {([ACW_friendlyMedic] call _classFaction) == FACTION_PLAYER} && {([ACW_friendlyPilot] call _classFaction) == FACTION_PLAYER} && {([ACW_officerClass] call _classFaction) == FACTION_ENEMY} && {([ACW_enemyPlane] call _classFaction) == FACTION_ENEMY} && {([ACW_civilianClass] call _classFaction) == FACTION_CIV},[ACW_truckClass,ACW_friendlyMedic,ACW_friendlyPilot,ACW_officerClass,ACW_enemyPlane,ACW_civilianClass]] call _assert;
private _enemyGroups = +ACW_officerGroups;
_enemyGroups append ACW_blockadeGroups;
_enemyGroups pushBack ACW_powerDefense;
["CAMPAIGN_ENEMY_SIDE",count _enemyGroups == 6 && {(_enemyGroups findIf {isNull _x || {side _x != resistance} || {count units _x == 0}}) < 0},_enemyGroups apply {[side _x,count units _x]}] call _assert;
private _enemyUnits = [];
{_enemyUnits append units _x;} forEach _enemyGroups;
["CAMPAIGN_ENEMY_FACTION",count _enemyUnits > 0 && {(_enemyUnits findIf {([typeOf _x] call _classFaction) != FACTION_ENEMY}) < 0},_enemyUnits apply {typeOf _x}] call _assert;
["CAMPAIGN_AA_CREW",count ACW_AABatteries > 0 && {(ACW_AABatteries findIf {count crew _x == 0 || {({side group _x == resistance} count crew _x) != count crew _x}}) < 0},ACW_AABatteries apply {[typeOf _x,crew _x apply {side group _x}]}] call _assert;
// Exercise the real recruitment transaction with its normal score, range and HC checks.
private _oldPosition = getPosATL player;
private _oldDirection = getDir player;
private _oldDamageAllowed = isDamageAllowed player;
private _oldCaptive = captive player;
player allowDamage false;
player setCaptive true;
if (vehicle player != player) then {moveOut player;};
player setPosATL ACW_basePos;
uiSleep 1;
private _index = ACW_catalog findIf {(_x select 0) == "team_rifle"};
private _beforeGroups = +ACW_groups;
private _beforeMoney = DCW_SCORE;
private _cost = if (_index >= 0) then {(ACW_catalog select _index) select 4} else {-1};
private _bought = [player,_index] call ACW_fnc_buy;
private _created = ACW_groups select {!(_x in _beforeGroups)};
private _group = if (count _created == 1) then {_created select 0} else {grpNull};
["BUY_GROUP",_bought && {count _created == 1},[_bought,count _created,_beforeMoney,DCW_SCORE]] call _assert;
["BUY_DEBIT",_bought && {DCW_SCORE == _beforeMoney - _cost},[_beforeMoney,_cost,DCW_SCORE]] call _assert;
["BUY_SIDE",!isNull _group && {side _group == east} && {count units _group == 6},[side _group,count units _group]] call _assert;
["BUY_FACTION",!isNull _group && {count units _group == 6} && {((units _group) findIf {([typeOf _x] call _classFaction) != FACTION_PLAYER}) < 0},(units _group) apply {typeOf _x}] call _assert;
["BUY_OWNERSHIP",!isNull _group && {_group getVariable ["ACW_owned",false]} && {_group getVariable ["ACW_commander",objNull] == player} && {_group in hcAllGroups player} && {((units _group) findIf {!(_x in ACW_assets) || {!(_x getVariable ["ACW_owned",false])}}) < 0}] call _assert;
// The production rescue generator must create civilian payload and INDEP guards.
private _idle = count ACW_active == 0;
["CONTRACT_IDLE",_idle] call _assert;
private _accepted = false;
if (_idle) then {_accepted = [player,ACW_contracts findIf {(_x select 0) == "rescue"}] call ACW_fnc_accept;};
["RESCUE_ACCEPT",_accepted] call _assert;
if (_accepted) then {
 private _active = ACW_active;
 private _payload = +(_active getOrDefault ["payload",[]]);
 private _guards = (_active getOrDefault ["units",[]]) select {!(_x in _payload)};
 ["RESCUE_CIVILIAN_SIDE",count _payload == 2 && {({_x != objNull && {alive _x} && {side group _x == civilian}} count _payload) == 2},_payload apply {[typeOf _x,alive _x,side group _x]}] call _assert;
 ["RESCUE_CIVILIAN_FACTION",count _payload == 2 && {(_payload findIf {([typeOf _x] call _classFaction) != FACTION_CIV}) < 0}] call _assert;
 ["RESCUE_GUARDS",count _guards > 0 && {(_guards findIf {side group _x != resistance || {([typeOf _x] call _classFaction) != FACTION_ENEMY}}) < 0},_guards apply {[typeOf _x,side group _x]}] call _assert;
 private _score = DCW_SCORE;
 [false,"Завершена изолированная проверка выбранных фракций."] call ACW_fnc_finish;
 ["RESCUE_CANCEL",count ACW_active == 0 && {DCW_SCORE == _score}] call _assert;
};
player setPosATL _oldPosition;
player setDir _oldDirection;
player allowDamage _oldDamageAllowed;
player setCaptive _oldCaptive;
call _finish;
