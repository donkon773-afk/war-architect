/*
	Author: 
		Bidass
  Version:
    0.9.3
	Description:
		Functions library for the config dialog
*/



DCW_fnc_getValue = {
	private _ctrlId = _this;
	private _display = findDisplay 8841;
	private _ctrl =  _display displayCtrl _ctrlId;
	_ctrl lbValue (lbCurSel _ctrl);
};

DCW_fnc_getValueChkBx = {
	private _ctrlId = _this;
	private _display = findDisplay 8841;
	private _ctrl =  _display displayCtrl _ctrlId;
	cbChecked  _ctrl;
};


//Faction render
DCW_fnc_rendersideselect = {
	params["_side","_ctrlId","_dependentFactionCtrlIds"];
    _display = findDisplay 8841;
	_factions = [_side] call DCW_fnc_factionlist;
	private _ctrlLoadout = _display displayCtrl _ctrlId;
	
	// Clear the select
	lbClear _ctrlLoadout;

	{
		_ctrlLoadout lbAdd  (_x call BIS_fnc_sideName);
		_ctrlLoadout lbSetValue [_forEachIndex ,_x call BIS_fnc_sideID];
		_ctrlLoadout lbSetColor [_forEachIndex,_x call BIS_fnc_sideColor];
		if (_x == _side) then { _ctrlLoadout lbSetCurSel _forEachIndex; };
	}foreach [west,east,resistance];

	{
		_ctrlLoadout ctrlAddEventHandler ["LBSelChanged",format["[(lbValue[ctrlIDC(_this select 0),_this select 1]) call BIS_fnc_sideType, %1] spawn DCW_fnc_renderfactionselect",_x]];
	} foreach _dependentFactionCtrlIds;
	_ctrlLoadout;
};


DCW_fnc_replaceAllCutsceneSoldiers = {
	params["_units","_cars"];
	// REPLACE LOADOUT OF ALL CUTSCENE SOLDIERS
	{  
		if (str _x find "DCW_cutscene_soldier" == 0  ) then {
			_x setUnitLoadout (getUnitLoadout(_units call BIS_fnc_selectRandom)); 
			[_x] joinSilent createGroup ((2111 call DCW_fnc_getValue) call BIS_fnc_sideType);
		}; 
	} foreach allUnits; 

    // REPLACE LOADOUT OF ALL CUTSCENE SOLDIERS
	{  
		if (str _x find "DCW_cutscene_car" == 0  ) then {
			_name = str _x ;
			hideObject _x;
			_pos = getPos _x;
			_objects =[_x,"ModuleRespawnVehicle_F"] call BIS_fnc_allSynchronizedObjects;
			waitUntil {isHidden _x};
			_vehicle = (_cars call BIS_fnc_selectRandom) createVehicle (getPos _x) ;
			_vehicle setDir (getDir _x);
			_vehicle setPos _pos;
			if (count _objects > 0 ) then {
				_respawnModule = _objects select 0;
				_respawnModule synchronizeObjectsAdd [_vehicle];
			};
			deleteVehicle _x;
			_vehicle setVehicleVarName _name;
		}; 
	} foreach allMissionObjects "Car"; 

};

//Faction render
DCW_fnc_renderfactionselect = {
	params["_side","_ctrlId"];
	disableSerialization;
    private _display = findDisplay 8841;
	private _factions = [_side] call DCW_fnc_factionlist;
	private _populated = (CONFIG_VEHICLES select {[configName _x]call ACW_fnc_unitClassAllowed}) apply {getText (_x >> "faction")};
	_factions = _factions select {(_x select 1) in _populated};
	private _ctrlLoadout = _display displayCtrl _ctrlId;
	_ctrlLoadout setVariable ["ACW_populating",true];

	// Clear the select
	lbClear _ctrlLoadout;

	{
		_ctrlLoadout lbAdd (_x select 0);
		_ctrlLoadout lbSetValue [_forEachIndex ,_forEachIndex];
		_ctrlLoadout lbSetData [_forEachIndex, _x select 1];
		_ctrlLoadout lbSetPicture [_forEachIndex,_x select 2];
	}foreach _factions;
	_ctrlLoadout lbSetCurSel 0;

	// Select the actual vanilla faction by class; never label an unrelated first entry NATO.
	private _preferred = switch _side do {case west:{"BLU_F"};case east:{"OPF_F"};case resistance:{"IND_F"};default{"CIV_F"};};
	private _preferredIndex = _factions findIf {(_x select 1) == _preferred};
	if (_preferredIndex >= 0) then {_ctrlLoadout lbSetCurSel _preferredIndex;};
	_ctrlLoadout setVariable ["ACW_populating",false];
	if (_ctrlId == 2103 && {_display getVariable ["ACW_setupReady",false]}) then {[_ctrlId,lbCurSel _ctrlLoadout] spawn DCW_fnc_switchFaction;};

	_ctrlLoadout
};


DCW_fnc_fillSupportParam = {
	params["_param", "_array"];
	if (count _array > 0) then {
		_param = _array;
	};
	_param;
};


DCW_fnc_pointTo = {
	params["_cam","_unit"];
	_cam camSetPos (_unit modelToWorld[1,3,.6]);
	_cam camSetTarget (_unit modelToWorld[.3,0,1.3]); 
	_cam camCommit 0.5;
};

DCW_fnc_save = {
	if (missionNamespace getVariable ["ACW_setupFactionBusy",false]) exitWith {false};
	private _display = findDisplay 8841;
	if (isNull _display || {_display getVariable ["ACW_setupChoosingLocation",false]}) exitWith {false};
	if (([2103,2113,2108,2110] findIf {lbCurSel (_display displayCtrl _x) < 0 || {(_display displayCtrl _x) lbData (lbCurSel (_display displayCtrl _x)) == ""}}) >= 0) exitWith {hint "Выберите все четыре фракции.";false};
	// Validate before publishing anything. Keep every control and loadout selection
	// intact when the user accidentally assigns both armies to the same side.
	private _friendlySide = (2111 call DCW_fnc_getValue) call BIS_fnc_sideType;
	private _enemySide = (2107 call DCW_fnc_getValue) call BIS_fnc_sideType;
	if (_friendlySide == _enemySide) exitWith {hint "Выберите разные стороны для своего отряда и противника. Фракции одной стороны не смогут воевать друг с другом.";false};
	//Time of the day;
	TIME_OF_DAYS = 2100 call DCW_fnc_getValue;
	publicVariable "TIME_OF_DAYS";

	//Weather
	WEATHER = (2101 call DCW_fnc_getValue) / 100;
	publicVariable "WEATHER";

	//Time_selected;
	PERCENTAGE_OF_ENEMY_COMPOUND = (2102 call DCW_fnc_getValue);
	publicVariable "PERCENTAGE_OF_ENEMY_COMPOUND";

	//Revive
	MEDEVAC_ENABLED =  2104 call DCW_fnc_getValueChkBx;
	publicVariable "MEDEVAC_ENABLED";

	//Respawn
	RESPAWN_ENABLED =  2105 call DCW_fnc_getValueChkBx;
	publicVariable "RESPAWN_ENABLED";

	// Ammobox restricted
	RESTRICTED_AMMOBOX =  2106 call DCW_fnc_getValueChkBx;
	publicVariable "RESTRICTED_AMMOBOX";
	
	SIDE_FRIENDLY = _friendlySide;
	publicVariable "SIDE_FRIENDLY";

	FACTION_FRIENDLY =  lbData [2113, (2113 call DCW_fnc_getValue)];
	publicVariable "FACTION_FRIENDLY";

	FACTION_PLAYER = lbData [2103, (2103 call DCW_fnc_getValue)];
	publicVariable "FACTION_PLAYER";

	FACTION_ENEMY = lbData [2108, (2108 call DCW_fnc_getValue)];
	publicVariable "FACTION_ENEMY";

	SIDE_ENEMY = _enemySide;
	publicVariable "SIDE_ENEMY";

	// Civilian faction
	FACTION_CIV = lbData [2110, (2110 call DCW_fnc_getValue)];
	publicVariable "FACTION_CIV";

	// Number of respawn
	NUMBER_RESPAWN = (2112 call DCW_fnc_getValue);
	publicVariable "NUMBER_RESPAWN";

	SHOW_SECTOR = 2122 call DCW_fnc_getValueChkBx;
	publicVariable "SHOW_SECTOR";

	true;
};

//Saving and close method;
DCW_fnc_saveAndGoToLoadoutDialog = {

	_result = [] call DCW_fnc_save;
	if (_result) then {
		//kill camera
		closeDialog 0;

		[] call DCW_fnc_openLoadoutDialog;
	};
   
};

DCW_fnc_chooseLocation = {
	 disableSerialization;
	 private _display = findDisplay 8841;
	 if (isNull _display || {_display getVariable ["ACW_setupChoosingLocation",false]}) exitWith {};
	 _display setVariable ["ACW_setupChoosingLocation",true];
	 private _ctrlMap = _display displayCtrl 122;
	 _ctrlMap ctrlShow true;
	 ctrlSetFocus _ctrlMap;
	 (_display displayCtrl 2222) ctrlEnable false;
	 ACW_setupMapClick = [];
	 ACW_setupMapEH=addMissionEventHandler["MapSingleClick",{
        params["_units","_pos","_alt","_shift"];
		 if (surfaceIsWater _pos || {!(_pos inArea "GAME_ZONE")}) then {
			 hint localize "STR_DCW_configDialogFunctions_selectPos";
		 } else {ACW_setupMapClick = +_pos;};
		 true
	 }];
	 private _confirmed = false;
	 while {!isNull _display && {!_confirmed}} do {
		 waitUntil {uiSleep 0.1;isNull _display || {count ACW_setupMapClick >= 2}};
		 if (!isNull _display) then {
			 private _requested = +ACW_setupMapClick;
			 ACW_setupMapClick = [];
			 // An explicit empty failure result prevents accepting the map centre.
			 private _candidate = [_requested,0,250,17,0,0.4,0,[],[[],[]]] call BIS_fnc_findSafePos;
			 if (count _candidate >= 2 && {_candidate distance2D _requested <= 250} && {!surfaceIsWater _candidate} && {_candidate inArea "GAME_ZONE"}) then {
				 START_POSITION = [_candidate select 0,_candidate select 1,0];
				 "marker_base" setMarkerPos START_POSITION;
				 publicVariable "START_POSITION";
				 _confirmed = true;
			 } else {hint "Рядом нет свободной ровной площадки для базы. Выберите другую точку на суше.";};
		 };
	 };
	 if(!isNil "ACW_setupMapEH")then{removeMissionEventHandler["MapSingleClick",ACW_setupMapEH];ACW_setupMapEH=nil;};
	 ACW_setupMapClick = [];
	 _display setVariable ["ACW_setupChoosingLocation",false];
	 _ctrlMap ctrlShow false;
	 (_display displayCtrl 2222) ctrlEnable !(missionNamespace getVariable ["ACW_setupFactionBusy",false]);
};

DCW_fnc_openLoadoutDialog = {
  	_ok = createDialog "LOADOUT_DIALOG"; 
    _display = findDisplay 8842;
	_noesckey = _display displayAddEventHandler ["KeyDown", "if ((_this select 1) == 1) then { true }"];
	[] call DCW_fnc_displayUnitName;
};

DCW_fnc_saveAndCloseConfigDialog = {
 if(missionNamespace getVariable["ACW_setupCommitted",false])exitWith{};
 ACW_setupCommitted=true;
 ACW_bootState="STARTING";
 diag_log "[ACW][SETUP] COMMIT";

	//kill camera
	closeDialog 0;

	// The host never switches player identity while previewing or editing an AI loadout.
	GROUP_PLAYERS selectLeader DCW_SETUP_HOST;

	//Sound back in
	2 fadeSound 1;

	[] spawn {

		// Delete the chopper
		if(!isNull CHOPPER_DEMO) then { { CHOPPER_DEMO deleteVehicleCrew _x; } foreach crew CHOPPER_DEMO; deleteVehicle CHOPPER_DEMO};

		titleCut [localize "STR_DCW_configDialogFunctions_preparing", "BLACK OUT", .5];
			
		uiSleep .5;

		titleCut [localize "STR_DCW_configDialogFunctions_preparing", "BLACK FADED", 999];

		// Execute mission setup on server
		if(isServer)then{[] call DCW_fnc_missionSetup;}else{[] remoteExec ["DCW_fnc_missionSetup",2];};
		
		CONFIG_CAMERA cameraeffect ["terminate", "back"];
		camDestroy CONFIG_CAMERA;
		//deleteVehicle UNIT_SHOWCASE;

	};
};  

CHOPPER_DEMO = objNull;
CHOPPER_DEMO_POS = (player modelToWorld[0,-21,0]);
DCW_fnc_displayChopper = {
	0 fadeSound 0;
	uiSleep .3;
	if(!isNull CHOPPER_DEMO) then { { CHOPPER_DEMO deleteVehicleCrew _x; } foreach crew CHOPPER_DEMO; deleteVehicle CHOPPER_DEMO;};
	uiSleep .3;
	_choppers = [lbData [2103, (2103 call DCW_fnc_getValue)], ["Helicopter"], "Transport"] call DCW_fnc_factionGetSupportUnits;
	if (count _choppers > 0) then {
		SUPPORT_MEDEVAC_CHOPPER_CLASS = _choppers;
		SUPPORT_TRANSPORT_CHOPPER_CLASS = _choppers;
		FRIENDLY_CHOPPER_CLASS = _choppers;
		// A preview is scenery, never a live aircraft next to the unarmed setup squad.
		isNil {
			CHOPPER_DEMO=createVehicle[selectRandom SUPPORT_MEDEVAC_CHOPPER_CLASS,CHOPPER_DEMO_POS,[],0,"CAN_COLLIDE"];
			CHOPPER_DEMO allowDamage false;
			CHOPPER_DEMO enableSimulationGlobal false;
			CHOPPER_DEMO setPosATL[CHOPPER_DEMO_POS select 0,CHOPPER_DEMO_POS select 1,0];
		};
	};
};

DCW_fnc_switchUnit = {
	params["_dir"];
	private _units = (units GROUP_PLAYERS) select {alive _x && {local _x} && {!isPlayer _x || {_x == player}}};
	private _len = count _units;
	if (_len == 0) exitWith {};
	private _currentIndex = _units find UNIT_SHOWCASE;
	private _offset = if (_dir == "next") then {1} else {-1};
	UNIT_SHOWCASE = _units select ((_currentIndex + _offset + _len) mod _len);
	[] call DCW_fnc_displayUnitName;
	[CONFIG_CAMERA,UNIT_SHOWCASE] call DCW_fnc_pointTo;
};

DCW_fnc_editLoadout = {
 if(missionNamespace getVariable ["DCW_LOADOUT",false])exitWith{};
 private _target=UNIT_SHOWCASE;
 if(isNull _target || {!local _target})exitWith{};
 DCW_LOADOUT=true;
 if(!isNull CONFIG_CAMERA)then{CONFIG_CAMERA cameraEffect["terminate","back"];camDestroy CONFIG_CAMERA;};
 closeDialog 0;
 [_target]spawn{
  params["_target"];
  ["Open",[true,objNull,_target]]spawn BIS_fnc_arsenal;
  private _deadline=diag_tickTime+120;
  waitUntil{uiSleep 0.1;!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]) || {diag_tickTime>_deadline}};
  if(!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]))then{waitUntil{uiSleep 0.1;isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull])};};
  DCW_LOADOUT=false;
  if(!(missionNamespace getVariable["DCW_STARTED",false]))then{
   []call DCW_fnc_initCamera;
   []call DCW_fnc_openLoadoutDialog;
  };
 };
};

//Saving and close method;
DCW_fnc_switchFaction = {
	params["_ctrl","_val"];
	disableSerialization;
	if (missionNamespace getVariable ["ACW_setupFactionBusy",false]) exitWith {};
	ACW_setupFactionBusy = true;
	private _factionName =  lbData [_ctrl,_val];
	private _display = (findDisplay 8841);
	if (_val < 0 || {_factionName == ""}) exitWith {ACW_setupFactionBusy = false;};

	// Set the allied selector to the same faction by default
	private _allied = _display displayCtrl 2113;
	for "_i" from 0 to (lbSize _allied - 1) do {if (_allied lbData _i == _factionName) exitWith {_allied lbSetCurSel _i;};};
	
	{(_display displayCtrl _x) ctrlEnable false;} forEach [2111,2103,2113,2222];
	

	titleCut ["", "BLACK OUT", .3];

	//Weather
	private _unitClasses = [_factionName,["Man"],[]] call DCW_fnc_factionGetUnits;
	private _carClasses = [_factionName,["Car"],[]] call DCW_fnc_factionGetUnits;

	// If nothing found, take the default units
	if (count _unitClasses == 0) then {
		_unitClasses = FRIENDLY_LIST_UNITS
	};
	
	private _setupUnits = +(units GROUP_PLAYERS);
	private _applied=0;
	{
		private _class=selectRandom _unitClasses;
		private _loadout=[getUnitLoadout(configFile >> "CfgVehicles" >> _class)]call ACW_fnc_sanitizeLoadout;
		if(count _loadout==10)then{_x setUnitLoadout _loadout;[_x,_class]call ACW_fnc_ensureAmmo;_applied=_applied+1;};
	}forEach _setupUnits;
	diag_log format["[ACW][SETUP] FACTION_PREVIEW faction=%1 equipped=%2 helperUnits=0",_factionName,_applied];

	[] call DCW_fnc_displayChopper;
	[_unitClasses,_carClasses] call DCW_fnc_replaceAllCutsceneSoldiers;
 
	titleCut ["", "BLACK IN", 2];

	uiSleep .3;

	{(_display displayCtrl _x) ctrlEnable true;} forEach [2111,2103,2113,2222];
	ACW_setupFactionBusy = false;

	disableSerialization;

};

DCW_fnc_displayUnitName ={
	private _ctrl = ((findDisplay 8842) displayCtrl 4444) ;
	 //getText(configfile >> "CfgVehicles" >> typeOf UNIT_SHOWCASE >> "displayName")
	private _text = format["%1 %2", name UNIT_SHOWCASE,if ( UNIT_SHOWCASE == player ) then {localize "STR_DCW_configDialogFunctions_player"} else { "" }];
    _ctrl ctrlSetText _text;
};

DCW_fnc_initcamera = {
	CONFIG_CAMERA = "camera" camcreate (getPos UNIT_SHOWCASE);
	CONFIG_CAMERA cameraeffect ["internal", "back"];
	showCinemaBorder false;
	[CONFIG_CAMERA, UNIT_SHOWCASE] call DCW_fnc_pointTo;
};



DCW_fnc_openConfigDialog = {
	_ok = createDialog "PARAMETERS_DIALOG"; 
	_display = findDisplay 8841;
	_noesckey = _display displayAddEventHandler ["KeyDown", "if ((_this select 1) == 1) then { true }"];
	
	// Hide the map by default
	_ctrlMap = (_display displayCtrl 122);
	_ctrlMap ctrlShow false;

	//Time
	private _ctrlListTime = _display displayCtrl 2100;
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_earlyMorning";
	_ctrlListTime lbSetValue  [0,4];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_sunRise";
	_ctrlListTime lbSetValue  [1,6];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_morning";
	_ctrlListTime lbSetValue  [2,8];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_morningAdvanced";
	_ctrlListTime lbSetValue  [3,10];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_noon";
	_ctrlListTime lbSetValue  [4,12];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_startAfternoon";
	_ctrlListTime lbSetValue  [5,14];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_afternoon";
	_ctrlListTime lbSetValue  [6,16];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_endAfternoon";
	_ctrlListTime lbSetValue  [7,18];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_sunset";
	_ctrlListTime lbSetValue  [8,20];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_evening";
	_ctrlListTime lbSetValue  [9,22];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_midnight";
	_ctrlListTime lbSetValue  [10,0];
	_ctrlListTime lbAdd localize "STR_DCW_missionParameters_darknight";
	_ctrlListTime lbSetValue  [11,2];
	_ctrlListTime lbSetCurSel  4;
	


	//Weather
	private _ctrlListWeather = _display displayCtrl 2101;
	_ctrlListWeather lbAdd localize "STR_DCW_configDialogFunctions_weatherBeautiful";
	_ctrlListWeather lbSetValue  [0,0];
	_ctrlListWeather lbAdd localize "STR_DCW_configDialogFunctions_weatherClouds";
	_ctrlListWeather lbSetValue  [1,25];
	_ctrlListWeather lbAdd localize "STR_DCW_configDialogFunctions_weatherAverage";
	_ctrlListWeather lbSetValue  [2,50];
	_ctrlListWeather lbAdd localize "STR_DCW_configDialogFunctions_weatherStorm";
	_ctrlListWeather lbSetValue  [3,70];
	_ctrlListWeather lbAdd localize "STR_DCW_configDialogFunctions_weatherRain";
	_ctrlListWeather lbSetValue  [4,100];
	_ctrlListWeather lbSetCurSel  2;

	//Population
	private _ctrlListPopulation = _display displayCtrl 2102;

	_ctrlListPopulation lbAdd localize "STR_DCW_configDialogFunctions_populationHighest";
	_ctrlListPopulation lbSetValue  [0,50];
	_ctrlListPopulation lbAdd localize "STR_DCW_configDialogFunctions_populationHigh";
	_ctrlListPopulation lbSetValue  [1,25];
	_ctrlListPopulation lbAdd localize "STR_DCW_configDialogFunctions_populationStandard";
	_ctrlListPopulation lbSetValue  [2,5];
	_ctrlListPopulation lbAdd localize "STR_DCW_configDialogFunctions_populationLow";
	_ctrlListPopulation lbSetValue  [3,3];
	_ctrlListPopulation lbSetCurSel  2;


	//RespawnNumber
	private _ctrlListResp = _display displayCtrl 2112;
	_ctrlListResp lbAdd localize "STR_DCW_configDialogFunctions_respawnNone";
	_ctrlListResp lbSetValue  [0,0];
	_ctrlListResp lbAdd  "1";
	_ctrlListResp lbSetValue  [1,1];
	_ctrlListResp lbAdd "2";
	_ctrlListResp lbSetValue  [2,2];
	_ctrlListResp lbAdd "3";
	_ctrlListResp lbSetValue  [3,3];
	_ctrlListResp lbAdd "4";
	_ctrlListResp lbSetValue  [4,4];
	_ctrlListResp lbAdd "5";
	_ctrlListResp lbSetValue  [5,5];
	_ctrlListResp lbAdd "10";
	_ctrlListResp lbSetValue  [6,10];
	_ctrlListResp lbAdd "50";
	_ctrlListResp lbSetValue  [7,50];	
	_ctrlListResp lbAdd localize "STR_DCW_missionParameters_unlimited";
	_ctrlListResp lbSetValue  [8,-1];
	_ctrlListResp lbSetCurSel  4;

	//Data
	private _ctrlReviveOn = _display displayCtrl 2104;
	_ctrlReviveOn cbSetChecked true;

	//Respawn
	private _ctrlRespawnOn = _display displayCtrl 2105;
	_ctrlRespawnOn cbSetChecked true;

	//Respawn
	private _ctrlAmmoOn = _display displayCtrl 2106;
	_ctrlAmmoOn cbSetChecked true;

	//Respawn
	private _ctrlShowSector = _display displayCtrl 2122;
	_ctrlShowSector cbSetChecked true;

	

	[SIDE_FRIENDLY,2111,[2103,2113]] call DCW_fnc_rendersideselect;

	[SIDE_ENEMY,2107,[2108]] call DCW_fnc_rendersideselect;

	[SIDE_ENEMY,2108] call DCW_fnc_renderfactionselect ;

	_factionSelect = [SIDE_FRIENDLY,2103] call DCW_fnc_renderfactionselect ;
	_factionSelect ctrlAddEventHandler ["LBSelChanged",{params ["_control","_index"];if (_index >= 0 && {!(_control getVariable ["ACW_populating",false])}) then {[ctrlIDC _control,_index] spawn DCW_fnc_switchFaction;};}];

	_factionSelectFr = [SIDE_FRIENDLY,2113] call DCW_fnc_renderfactionselect;
	private _fiaIndex = -1;
	for "_i" from 0 to (lbSize _factionSelectFr - 1) do {if (_factionSelectFr lbData _i == "BLU_G_F") exitWith {_fiaIndex = _i;};};
	if (SIDE_FRIENDLY == west && {_fiaIndex >= 0}) then {_factionSelectFr lbSetCurSel _fiaIndex;};

	[SIDE_CIV,2110] call DCW_fnc_renderfactionselect ;
	_display setVariable ["ACW_setupReady",true];

	[] call DCW_fnc_displayChopper;
};
