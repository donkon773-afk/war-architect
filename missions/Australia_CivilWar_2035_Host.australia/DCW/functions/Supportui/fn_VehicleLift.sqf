
params["_pos","_dist","_type","_chopperClass"];


if (isNil '_type') then {_type = "vehicle";};
_cargoClass=switch _type do{case "crate":{"CargoNet_01_box_F"};case "ammo":{"B_CargoNet_01_ammo_F"};case "buildingKit":{"B_Slingload_01_Repair_F"};default{_type}};
if (isNil '_chopperClass') then { _chopperClass =  SUPPORT_HEAVY_TRANSPORT_CLASS call BIS_fnc_selectRandom; };

// Correct the destination position
_pos = [_pos, 0, 50, 7, 0, 1, 0] call BIS_fnc_findSafePos;

//Custom variable
if (_type != "crate") then {
	MARKER_PARADROP_VEHICLE = createMarker [format["vehicle-drop-%1",str random 10],_pos];
	MARKER_PARADROP_VEHICLE setMarkerShape "ICON";
	MARKER_PARADROP_VEHICLE setMarkerColor "ColorBlack";
	MARKER_PARADROP_VEHICLE setMarkerText "Vehicle paradrop";
	MARKER_PARADROP_VEHICLE setMarkerType "mil_warning";
};

// Spawn CH47
_startPos = [_pos, _dist, _dist + 1, 0, 0, 20, 0] call BIS_fnc_findSafePos;
_spawnpos = [_startPos select 0, _startPos select 1, 200];

_heli_spawn = [_spawnpos, 0, _chopperClass, SIDE_FRIENDLY] call BIS_fnc_spawnVehicle;
_chopper = _heli_spawn select 0;
_spawnpos set [2,400];
_chopper setposatl _spawnpos;
// BIS_fnc_spawnVehicle already creates the crew.
_spawnpos set [2,300]; 
_cargo =  _cargoClass createVehicle _spawnpos;
if (_type == "ammo")  then {
	_cargo call DCW_fnc_spawnCrate;
} else {
	if (_type == "buildingKit") then {
		[_cargo,["<t color='#cd8700'>Нанять охранника</t>", { [] call DCW_fnc_recruitDialog; },nil,2.5,false,true,"","true",20,false,""]] remoteExec ["addAction",0,true];
		[_cargo,["<t color='#cd8700'>Купить</t>", { [] call DCW_fnc_buildingDialog; },nil,2.5,false,true,"","true",20,false,""]] remoteExec ["addAction",0,true];
	};
};

_cargo setMass [((getMass _cargo) min 11400),0];
sleep 1;
_cargo setposatl _spawnpos;
_success = _chopper setSlingLoad _cargo;
if (!_success) exitWith { 
	//[HQ,"Извини, парень, мы не можем десантировать такую машину... Попробуйте более легкий автомобиль"] remoteExec ["DCW_fnc_talk"];
    [GROUP_PLAYERS,150] remoteExec ["DCW_fnc_updateScore",2];   
	{deleteVehicle _x} foreach crew _chopper; 
	deleteVehicle _chopper; 
	deleteVehicle _cargo;
	hint "Не удалось подвесить груз: вертолёт не подходит. Очки возвращены; попробуйте другую машину.";
};

[HQ,format["%1 прицеплен !",
if (_type == "crate") then {"supply transport"}else{
	if (_type=="buildingKit") then{
		"building kit"
	} else{
		"vehicle transport"
	};
}]] remoteExec ["DCW_fnc_talk"];

_pilot = driver _chopper;
_chopper setCaptive true;
_pilot setCaptive true;

_chopper setCollisionLight true;
_chopper setPilotLight true;
_pilot setSkill 1;
{_pilot disableAI _x} forEach ["TARGET", "AUTOTARGET","AUTOCOMBAT"];
group _pilot setBehaviour "CARELESS";
(group (_pilot)) allowFleeing 0;
_helipad_obj = "Land_HelipadEmpty_F" createVehicle _pos;

_waypoint = (group (_pilot)) addWaypoint [_pos, 0];
_waypoint setWaypointType "UNHOOK";
_waypoint setWaypointBehaviour "CARELESS";
//_Waypoint waypointAttachVehicle _cargo;
_waypoint setWaypointSpeed "LIMITED";

_waypoint2 = (group (_pilot)) addWaypoint [_startPos, 1];
_waypoint2 setWaypointType "MOVE";
_waypoint2 setWaypointSpeed "FULL";
_waypoint2 setWaypointStatements ["true", "{deleteVehicle _x} foreach crew this; deleteVehicle this; deleteMarker MARKER_PARADROP_VEHICLE;"];

_chopper;