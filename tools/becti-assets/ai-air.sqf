/* Role-specific tasks from shared perceived reports, with real fuel/ammunition. */
params ["_group","_town","_state","_reports","_groundReady","_base"];
_reports=_reports select {[_x] call NeroOP_fnc_bectiAIContactFresh};
_state params ["_ready","_role","_v"];
private _townPos=getPosATL _town;private _heading=_townPos getDir _base;
// Hold over the objective's approach side instead of orbiting 3.5 km back
// toward the base, where the aircraft could never see the town defenders.
private _standby=_townPos getPos [if (_role=="AirHeli") then {1100} else {800},_heading];
private _height=if (_role=="AirBomber") then {1900} else {if (_role=="AirHeli") then {120} else {900}};
if (serverTime<(_v getVariable ["WA_BECTI_climbUntil",0])) exitWith {
 private _point=_v getVariable ["WA_BECTI_climbPoint",(getPosATL _v) getPos [6000,getDir _v]];
 _v setVariable ["WA_BECTI_climbPoint",_point];["CLIMB",_point,"MOVE",objNull,1400]
};
if (!_ready) exitWith {
 private _landing=-1;private _airfield=+_base;
 if (_v isKindOf "Plane") then {
  private _world=configFile >> "CfgWorlds" >> worldName;
  private _airports=[[0,getArray(_world >> "ilsPosition")]];
  {_airports pushBack [_forEachIndex+1,getArray(_x >> "ilsPosition")];} forEach ("true" configClasses (_world >> "SecondaryAirports"));
  private _enemyBase=getArray(missionConfigFile >> "CfgNeroOperation" >> (if (side _group==west) then {"spawnEast"} else {"spawnWest"}));
  private _enemyId=if (side _group==west) then {CTI_EAST_ID} else {CTI_WEST_ID};
  private _rank=[];
  {private _airportPos=_x#1;if (count _airportPos>=2 && {_airportPos distance2D _base<_airportPos distance2D _enemyBase} && {CTI_Towns findIf {_x getVariable ["cti_town_sideID",2]==_enemyId && {_x distance2D _airportPos<2500}}<0}) then {_rank pushBack [_v distance2D _airportPos,_x#0,_airportPos];};} forEach _airports;
  _rank sort true;
  if (count _rank>0) then {_landing=(_rank#0)#1;_airfield=(_rank#0)#2;};
 };
 _v setVariable ["WA_BECTI_landingAirport",_landing];
 ["RETURN",_airfield,if (_v isKindOf "Plane" && {_landing<0}) then {"LOITER"} else {"MOVE"},objNull,_height]
};
private _aa=getArray(missionConfigFile >> "CfgWarArchitectDoctrine" >> "aaClasses");
private _range=switch (_role) do {case "AirIntercept": {16000};case "AirBomber": {40000};case "AirHeli": {5500};default {8000};};
private _targets=if (_role=="AirIntercept") then {
 _reports select {(_x#2) isKindOf "Air" && {(_x#1) distance2D _townPos<_range}}
} else {
 _reports select {
  !((_x#2) isKindOf "Air") && {(_x#1) distance2D _townPos<_range} &&
  {_role!="AirBomber" || {(_x#2) isKindOf "Tank" || {(_x#2) isKindOf "Car"} || {(_x#2) isKindOf "Man"} || {(_x#2) isKindOf "StaticWeapon"} || {(_x#2) in _aa}}}
 }
};
// Choose the most relevant known contact: AA first for suppression, then
// armor/static threats, then other reported ground targets. This keeps SEAD
// aircraft from refusing every sortie merely because a SAM was detected.
private _ranked=[];
{
 private _class=_x#2;
 private _priority=if ([side _group,netId (_x#0),"AIR"] call NeroOP_fnc_bectiNeroNominated) then {-1} else {if (_class in _aa) then {0} else {if (_class isKindOf "Tank" || {_class isKindOf "StaticWeapon"}) then {1} else {2}}};
 private _from=if (_role=="AirIntercept") then {getPosATL _v} else {_townPos};
 _ranked pushBack [_priority,(_x#1) distance2D _from,_forEachIndex];
} forEach _targets;
_ranked sort true;
private _target=if (count _ranked>0) then {_targets#((_ranked#0)#2)} else {[]};
if (_role=="AirBomber" && {count _target==0} && {serverTime>(_v getVariable ["WA_BECTI_noTargetLogAt",0])}) then {
 _v setVariable ["WA_BECTI_noTargetLogAt",serverTime+60];
 diag_log format ["[WA BECTI AIR] NO_REPORTED_TARGET group=%1 town=%2 contacts=%3 eligible=%4 range=%5",_group,_town,count _reports,count _targets,_range];
};
if (_role=="AirIntercept") exitWith {
 if (count _target>0) then {["INTERCEPT",_target#1,"SAD",_target#0,_height]} else {["CAP",_standby,"LOITER",objNull,_height]}
};
private _aaDanger=_reports findIf {(_x#2) in _aa && {(_x#1) distance2D _townPos<(if (_role=="AirHeli") then {4500} else {6500})}}>=0;
if (count _target==0 && {_aaDanger}) exitWith {["WAIT_AA_SUPPRESSION",_standby,"LOITER",objNull,_height]};
if (count _target==0) exitWith {["SUPPORT_STANDBY",_standby,"LOITER",objNull,_height]};
[if (_role=="AirBomber") then {"STRIKE"} else {"CAS"},_target#1,"SAD",_target#0,_height]
