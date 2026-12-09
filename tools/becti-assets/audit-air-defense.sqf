/* Private server-side acceptance: mobile AntiAir classes for both BECTI armies
   keep their native spawn class and physically redeploy behind ground units. */
if (!isServer || {!canSuspend}) exitWith {};
private _aaClasses=getArray(missionConfigFile >> "CfgWarArchitectDoctrine" >> "aaClasses");
private _failedEast=["UK3CB_O_2S6M_Tunguska_VPV","CUP_O_UAZ_AA_RU","OFP_O_2S6M_RU","rhs_gaz66_zu23_vmf","CUP_O_Ural_ZU23_RU"];
private _findClass={
 params ["_side"];
 private _id=if (_side==west) then {1} else {0};
 private _eligible=_aaClasses select {
  isClass(configFile >> "CfgVehicles" >> _x) &&
  {getNumber(configFile >> "CfgVehicles" >> _x >> "side")==_id} &&
  {_x isKindOf "LandVehicle"} &&
  {getNumber(configFile >> "CfgVehicles" >> _x >> "hasDriver")==1} &&
  {getNumber(configFile >> "CfgVehicles" >> _x >> "maxSpeed")>10} &&
  {getNumber(configFile >> "CfgVehicles" >> _x >> "isUav")==0}
 };
 if (_side==east) then {private _known=_eligible select {_x in _failedEast};if (count _known>0) then {_eligible=_known;};};
 _eligible param [0,""]
};
private _runMobileAA={
 params ["_side","_class"];
 private _name=if (_side==west) then {"WEST"} else {"EAST"};
 if (_class=="") exitWith {["mobile AA class available "+_name,false,_aaClasses] call WA_QA_check;};
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> (if (_side==west) then {"spawnWest"} else {"spawnEast"}));
 private _origin=[_base,2200,3200,10,0,.35,0,[],_base] call BIS_fnc_findSafePos;
 private _start=[_origin,850,1100,10,0,.35,0,[],_origin] call BIS_fnc_findSafePos;
 if (count _origin<2 || {count _start<2} || {surfaceIsWater _origin} || {surfaceIsWater _start}) exitWith {["mobile AA safe road test positions "+_name,false,[_origin,_start]] call WA_QA_check;};
 private _spawnClass=getText(configFile >> "CfgNeroAirDefense" >> _class >> "spawnClass");if (_spawnClass=="") then {_spawnClass=_class;};
 ["mobile AA remains native AI-creatable class "+_name,_spawnClass==_class && {isClass(configFile >> "CfgVehicles" >> _spawnClass)},[_class,_spawnClass,getText(configFile >> "CfgVehicles" >> _spawnClass >> "simulation")]] call WA_QA_check;
 private _rows=[["Armored",_origin,true],["Infantry",_start getPos [250,90],false],["AirIntercept",_start getPos [20,180],true]];
 private _cover=[_rows,_start,1800,_base] call NeroOP_fnc_bectiAICoverTarget;
 private _heading=_origin getDir _base;private _goal=(_cover#0) getPos [350,_heading];
 ["mobile AA chooses nearest ready armor or infantry "+_name,(_cover#1)=="Armored",[_cover,_origin,_start]] call WA_QA_check;
 ["mobile AA stages behind friendly force "+_name,(_goal distance2D _base)>500 && {_goal distance2D _origin<400},_goal] call WA_QA_check;
 private _vehicle=createVehicle [_spawnClass,_start,[],0,"NONE"];
 if (isNull _vehicle) exitWith {["mobile AA vehicle created "+_name,false,[_class,_spawnClass]] call WA_QA_check;};
 _vehicle setDir (_start getDir _goal);_vehicle setFuel 1;createVehicleCrew _vehicle;
 private _driver=driver _vehicle;
 if (isNull _driver) exitWith {["mobile AA has AI driver "+_name,false,[_class,_spawnClass]] call WA_QA_check;deleteVehicle _vehicle;};
 private _group=group _driver;_group allowFleeing 0;_group setSpeedMode "FULL";_vehicle engineOn true;
 private _initial=getPosATL _vehicle;_group move _goal;_driver doMove _goal;
 private _deadline=serverTime+55;
 waitUntil {sleep 1;!alive _vehicle || {_vehicle distance2D _initial>15} || {serverTime>_deadline}};
 ["mobile AA physically redeploys "+_name,alive _vehicle && {_vehicle distance2D _initial>15},[typeOf _vehicle,_vehicle distance2D _initial,_vehicle distance2D _goal,driver _vehicle checkAIFeature "MOVE",driver _vehicle checkAIFeature "PATH"]] call WA_QA_check;
 {deleteVehicle _x;} forEach crew _vehicle;deleteVehicle _vehicle;deleteGroup _group;
};
{private _side=_x;[_side,[_side] call _findClass] call _runMobileAA;} forEach [west,east];
