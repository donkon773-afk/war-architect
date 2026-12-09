/*
	Author: 
		Bidass

  Version:
    0.9.3

	Description:
		This process is executed when the group leader press the "start mission button"
		All the class list are set up from the main CONFIG_VEHICLES array that is an all vehicle className cache.
		When the process is finished, the DCW_STARTED is set to true => The mission is allowed to start

*/



if (!isServer) exitWith {};

diag_log "[MissionSetup] Starting";
diag_log format["[MissionSetup] nbVehicles %1",str count CONFIG_VEHICLES];

_units = units GROUP_PLAYERS;
GROUP_PLAYERS = createGroup SIDE_FRIENDLY;
_units joinSilent GROUP_PLAYERS;
if (!isNull (missionNamespace getVariable ["DCW_SETUP_HOST",objNull])) then {GROUP_PLAYERS selectLeader DCW_SETUP_HOST;};
// The setup preview freezes all enabled lobby AI; release every soldier after the selection.
{[_x,""] remoteExec ["switchMove"];_x enableAI "MOVE";_x enableAI "FSM";} forEach _units;
// On a ground start the original setup changes the base marker but never moves
// the host or lobby AI. Place them once, after faction selection, at that base.
if(!(missionNamespace getVariable["DCW_STARTED",false]) && {!(missionNamespace getVariable["DCW_HELI_INTRO",false])})then{
 {
  private _unit=_x;private _offset=START_POSITION getPos[3+2*_forEachIndex,(_forEachIndex*137)mod 360];
  private _at=_offset findEmptyPosition[0,18,typeOf _unit];
  if(count _at<2)then{_at=+START_POSITION;};
  if(local _unit)then{_unit setPosATL _at;}else{[_unit,_at]remoteExec["setPosATL",owner _unit];};
 }forEach units GROUP_PLAYERS;
};
publicVariable "GROUP_PLAYERS";
SIDE_FRIENDLY setFriend [SIDE_ENEMY,0];
SIDE_ENEMY setFriend [SIDE_FRIENDLY,0];
SIDE_FRIENDLY setFriend [civilian,1];
civilian setFriend [SIDE_FRIENDLY,1];


FRIENDLY_LIST_UNITS = [FRIENDLY_LIST_UNITS,[FACTION_PLAYER,["Man"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
_choppers = [FRIENDLY_CHOPPER_CLASS,[FACTION_PLAYER,["Helicopter"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
_tmpChoppers = [];
{
 if (getNumber(configfile >> "CfgVehicles" >> _x >> "transportSoldier") >= count(units(GROUP_PLAYERS)) ) then {
	 _tmpChoppers pushback _x;
 };
} foreach _choppers;
if (count _tmpChoppers > 0) then {
	FRIENDLY_CHOPPER_CLASS = _tmpChoppers;
};


// FRIENDLY_LIST_TURRETS = [FRIENDLY_LIST_TURRETS, [FACTION_PLAYER,["StaticMGWeapon","StaticMortar"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;;


ALLIED_LIST_UNITS = [ALLIED_LIST_UNITS,[FACTION_FRIENDLY,["Man"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ALLIED_LIST_CARS = [ALLIED_LIST_CARS,[FACTION_FRIENDLY,["Car"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;

// Civilian mods may provide people only. Keep a usable default for each absent
// role, just as for military/support lists; selectRandom [] would break ambient spawns.
CIV_LIST_UNITS = [CIV_LIST_UNITS,[FACTION_CIV,["Man"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
CIV_LIST_CARS = [CIV_LIST_CARS,[FACTION_CIV,["Car"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
CIV_LIST_AIRCRAFTS = [CIV_LIST_AIRCRAFTS,[FACTION_CIV,["Plane"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;

ENEMY_LIST_UNITS = [ENEMY_LIST_UNITS,[FACTION_ENEMY,["Man"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ENEMY_LIST_CARS = [ENEMY_LIST_CARS,[FACTION_ENEMY,["Car"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;

// Filter the cars classes without turrets
_removedClasses = [];
{
 if (count([_x, false] call BIS_fnc_allTurrets) == 0) then {
	 _removedClasses pushback _x;
 };
}foreach ENEMY_LIST_CARS;
ENEMY_LIST_CARS = ENEMY_LIST_CARS - _removedClasses;
if (count ENEMY_LIST_CARS == 0) then {
 ENEMY_LIST_CARS = [FACTION_ENEMY,["Car"],[]] call DCW_fnc_factiongetunits;
 if (count ENEMY_LIST_CARS == 0) then {ENEMY_LIST_CARS = [switch SIDE_ENEMY do {case west:{"B_MRAP_01_hmg_F"};case resistance:{"I_MRAP_03_hmg_F"};default{"O_MRAP_02_hmg_F"};}];};
};

ENEMY_CHOPPERS =  [ENEMY_CHOPPERS,[FACTION_ENEMY,["Helicopter"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ENEMY_LIST_TANKS = [ENEMY_LIST_TANKS,[FACTION_ENEMY,["Tank"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ENEMY_SNIPER_UNITS =  [ENEMY_SNIPER_UNITS,[FACTION_ENEMY,["Man"], ["sniper"]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ENEMY_CONVOY_CAR_CLASS = ENEMY_LIST_CARS select 0;
ENEMY_CONVOY_TRUCK_CLASS = [ENEMY_CONVOY_TRUCK_CLASS,[FACTION_ENEMY,["Truck_F"],[]] call DCW_fnc_factiongetunits] call DCW_fnc_fillSupportParam;
ENEMY_COMMANDER_CLASS = ENEMY_LIST_UNITS select 0; 
ENEMY_OFFICER_LIST_CARS = ENEMY_LIST_CARS; 

_mortars = [FACTION_ENEMY,["StaticMortar"],[]] call DCW_fnc_factiongetunits;
if (count _mortars > 0) then {
	ENEMY_MORTAR_CLASS = _mortars select 0;
};

SUPPORT_ARTILLERY_CLASS = [SUPPORT_ARTILLERY_CLASS,[FACTION_PLAYER, ["StaticWeapon"], "Artillery"] call DCW_fnc_factionGetSupportUnits] call DCW_fnc_fillSupportParam;
SUPPORT_TRANSPORT_CHOPPER_CLASS = FRIENDLY_CHOPPER_CLASS;
SUPPORT_DROP_AIRCRAFT_CLASS = [SUPPORT_DROP_AIRCRAFT_CLASS,[FACTION_PLAYER, ["Air"], "Drop"] call DCW_fnc_factionGetSupportUnits] call DCW_fnc_fillSupportParam;
SUPPORT_MEDEVAC_CHOPPER_CLASS = FRIENDLY_CHOPPER_CLASS;
SUPPORT_BOMBING_AIRCRAFT_CLASS = [SUPPORT_BOMBING_AIRCRAFT_CLASS,[FACTION_PLAYER, ["Plane"], "CAS_Bombing"] call DCW_fnc_factionGetSupportUnits] call DCW_fnc_fillSupportParam;
SUPPORT_CAS_HELI_CLASS = [SUPPORT_CAS_HELI_CLASS,[FACTION_PLAYER, ["Helicopter"], "CAS_Heli"] call DCW_fnc_factionGetSupportUnits] call DCW_fnc_fillSupportParam;
_choppers = [SUPPORT_HEAVY_TRANSPORT_CLASS,[FACTION_PLAYER, ["Helicopter"], "Drop"] call DCW_fnc_factionGetSupportUnits] call DCW_fnc_fillSupportParam;
_tmpChoppers = [];
{
 if (getNumber(configfile >> "CfgVehicles" >> _x >> "slingLoadMaxCargoMass") >= 11500) then {
	 _tmpChoppers pushback _x;
 };
}foreach _choppers; 
if (count _tmpChoppers > 0) then {
	SUPPORT_HEAVY_TRANSPORT_CLASS = _tmpChoppers;
};

SUPPORT_DRONE_CLASS = switch SIDE_FRIENDLY do {case west:{"B_UAV_02_dynamicLoadout_F"};case resistance:{"I_UAV_02_dynamicLoadout_F"};default{"O_UAV_02_dynamicLoadout_F"};};
SUPPORT_MEDEVAC_CREW_CLASS = ALLIED_LIST_UNITS call BIS_fnc_selectrandom;
_cars = [FACTION_PLAYER,["Car"],"slingload"] call DCW_fnc_factionGetSupportUnits;
if (count _cars > 0) then {
	SUPPORT_CAR_PARADROP_CLASS = _cars;
};

// EMpty the array for memory saving purposes...
CONFIG_VEHICLES = []; 
publicVariable "CONFIG_VEHICLES";

// When Everything is done => Let's start the mission !
DCW_STARTED = true;
publicVariable "DCW_STARTED";

diag_log "[MissionSetup] Done, DCW_STARTED = true";

true;
