/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    TODO

  Parameters:
    0: OBJECT - TODO

  Returns:
    BOOL - true 
*/
if (!isServer) exitWith {false};
if (!canSuspend) exitWith {_this spawn DCW_fnc_triggerSupport;false};
params [["_type","",[""]],["_price",0,[0]]];
private _leader = leader GROUP_PLAYERS;
if (isNull _leader || {!alive _leader}) exitWith {false};

// The vanilla support framework has no UAV provider. Issue a real drone with
// a side-compatible terminal. No payment is committed until control works.
if (_type == "UAV") exitWith {
	if (missionNamespace getVariable ["DCW_supportUAVBusy",false]) exitWith {false};
	DCW_supportUAVBusy = true;
	private _success = false;
	private _message = call {
		private _cost = 1000;
		if (!local _leader) exitWith {"Вызов БПЛА доступен локальному командиру одиночной кампании."};
		if (DCW_SCORE < _cost) exitWith {"Для вызова БПЛА нужно 1000 очков."};
		private _friendly = side group _leader;
		private _sideNumber = switch (_friendly) do {case west:{1};case east:{0};default{2}};
		private _prefix = switch (_friendly) do {case west:{"B"};case east:{"O"};default{"I"}};
		private _class = missionNamespace getVariable ["SUPPORT_DRONE_CLASS",_prefix + "_UAV_02_dynamicLoadout_F"];
		if (!isClass (configFile >> "CfgVehicles" >> _class) || {getNumber (configFile >> "CfgVehicles" >> _class >> "side") != _sideNumber}) then {
			_class = _prefix + "_UAV_02_dynamicLoadout_F";
		};
		private _terminal = _prefix + "_UavTerminal";
		if (!isClass (configFile >> "CfgVehicles" >> _class) || {!isClass (configFile >> "CfgWeapons" >> _terminal)}) exitWith {"Разведывательный БПЛА недоступен в загруженной конфигурации. Очки сохранены."};
		private _target = getPosATL _leader;
		private _pos = _target getPos [2500,random 360];
		_pos set [2,500];
		private _drone = createVehicle [_class,_pos,[],0,"FLY"];
		if (isNull _drone) exitWith {"Не удалось создать БПЛА. Очки сохранены."};
		private _heading = _pos getDir _target;
		_drone setDir _heading;
		_drone setPosATL _pos;
		_drone setVelocity [sin _heading * 85,cos _heading * 85,0];
		_drone setVariable ["DCW_disable_cache",true,true];
		_drone setVariable ["DCW_supportUAV",true,true];
		createVehicleCrew _drone;
		private _crew = crew _drone;
		private _group = group driver _drone;
		if (isNull driver _drone || {isNull _group}) exitWith {
			{deleteVehicle _x;} forEach _crew;
			deleteVehicle _drone;
			if (!isNull _group) then {deleteGroup _group;};
			"Не удалось подготовить экипаж БПЛА. Очки сохранены."
		};
		{_x setVariable ["DCW_disable_cache",true,true];} forEach _crew;
		_drone flyInHeight 500;
		_group setCombatMode "BLUE";
		_group setBehaviourStrong "AWARE";
		private _wp = _group addWaypoint [_target,0];
		_wp setWaypointType "LOITER";
		_wp setWaypointLoiterType "CIRCLE_L";
		_wp setWaypointLoiterRadius 600;
		_wp setWaypointLoiterAltitude 500;
		private _previousTerminal = _leader getSlotItemName 612;
		private _previousUAV = getConnectedUAV _leader;
		_leader linkItem _terminal;
		private _connected = false;
		for "_attempt" from 1 to 10 do {
			_connected = _leader connectTerminalToUAV _drone;
			if (_connected) exitWith {};
			sleep 0.1;
		};
		if (!_connected || {!alive _leader} || {!alive _drone} || {DCW_SCORE < _cost}) exitWith {
			_leader connectTerminalToUAV objNull;
			if (_previousTerminal != _terminal) then {
				_leader unlinkItem _terminal;
				if (_previousTerminal != "") then {_leader linkItem _previousTerminal;};
			};
			if (!isNull _previousUAV) then {_leader connectTerminalToUAV _previousUAV;};
			{deleteVehicle _x;} forEach _crew;
			deleteVehicle _drone;
			deleteGroup _group;
			"Не удалось передать управление БПЛА или изменился баланс. Очки сохранены."
		};
		[GROUP_PLAYERS,-_cost] call DCW_fnc_updateScore;
		// linkItem replaces the GPS-slot item. Keep the old item in inventory,
		// or in the drone's cargo when the player's inventory is full.
		if (_previousTerminal != "" && {_previousTerminal != _terminal}) then {
			if (_leader canAdd _previousTerminal) then {_leader addItem _previousTerminal;} else {_drone addItemCargoGlobal [_previousTerminal,1];};
		};
		DCW_supportUAVs = (missionNamespace getVariable ["DCW_supportUAVs",[]]) select {!isNull _x && {alive _x}};
		DCW_supportUAVs pushBack _drone;
		DCW_supportUAVSerial = (missionNamespace getVariable ["DCW_supportUAVSerial",0]) + 1;
		private _marker = createMarker [format ["DCW_supportUAV_%1",DCW_supportUAVSerial],getPosATL _drone];
		_marker setMarkerType "mil_triangle";
		_marker setMarkerColor (switch (_friendly) do {case west:{"ColorWEST"};case east:{"ColorEAST"};default{"ColorGUER"}});
		_marker setMarkerText "БПЛА — разведывательная поддержка";
		[_drone,_marker] spawn {
			params ["_drone","_marker"];
			while {!isNull _drone && {alive _drone}} do {_marker setMarkerPos getPosATL _drone;sleep 5;};
			deleteMarker _marker;
		};
		if (!isNil "ACW_fnc_zeusSync") then {[] call ACW_fnc_zeusSync;};
		diag_log format ["[ACW][SUPPORT] UAV_READY class=%1 connected=%2 cost=%3",_class,_connected,_cost];
		_success = true;
		"БПЛА направляется к месту вызова и будет патрулировать район. Терминал выдан и подключён. Откройте «Терминал БПЛА» в меню действий, чтобы управлять камерой, полётом и маршрутами. Стоимость: 1000 очков."
	};
	DCW_supportUAVBusy = false;
	_message remoteExec ["hint",owner _leader];
	_success
};

if((DCW_SCORE - _price) >= 0)then {
	
	//Fermeture plus MAJ score 
	closeDialog 0;
	
	[GROUP_PLAYERS,-_price] remoteExec ["DCW_fnc_updateScore",2];   
	
		if (_type=="vehicle") then {
			[HQ,"Поддержка предоставлена",true] remoteExec ["DCW_fnc_talk"];
			[_leader,{
				if (COMMENU_TRANSPORT_ID != 0) then { 
					[_this, COMMENU_TRANSPORT_ID] call BIS_fnc_removeCommMenuItem; 
				};
				COMMENU_TRANSPORT_ID = [_this, "TransportParadrop"] call BIS_fnc_addCommMenuItem;
			}] remoteExec ["spawn",owner _leader];
		} else {
			if (_type == "buildingKit") then {
				[HQ,"Поддержка предоставлена",true] remoteExec ["DCW_fnc_talk"];
				[_leader,{
					  if (COMMENU_OUTPOST_ID != 0) then { 
						[_this, COMMENU_OUTPOST_ID] call BIS_fnc_removeCommMenuItem; 
					  };
					COMMENU_OUTPOST_ID = [_this, "OutpostBuildingKit"] call BIS_fnc_addCommMenuItem;
				}] remoteExec ["spawn",owner _leader];
			} else {
				[HQ,"Поддержка предоставлена",true] remoteExec ["DCW_fnc_talk"];
				_nb = (SUPPORT_REQUESTER getVariable [format ["BIS_SUPP_limit_%1", _type], 0]) + 1;
				[SUPPORT_REQUESTER, _type,_nb] remoteExec ["BIS_fnc_limitSupport"];

			}; 
		};
	sleep 1; 
	BIS_supp_refresh = TRUE; 
	publicVariable "BIS_supp_refresh";
}else{
	"Вы не можете себе этого позволить, не хватает баллов... Попробуйте позже." remoteExec["hint",owner _leader];
};






