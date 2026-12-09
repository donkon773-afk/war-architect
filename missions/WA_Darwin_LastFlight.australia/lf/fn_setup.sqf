if (!isServer) exitWith {};
LF_stage = 0; publicVariable "LF_stage";
LF_ended = false;
LF_enemyGroups = createHashMap;
LF_sergeantRescued = false; LF_intelRead = false; LF_route = "";
LF_departureStarted = false; LF_loaded = 0; LF_departureAt = -1;
LF_llmStatus = "Штаб противника: подключение"; publicVariable "LF_llmStatus";
LF_setupError = "";
private _required = LF_enemyClasses + LF_marineClasses + ["USAF_C17","rhsusf_usmc_marpat_wd_squadleader","rhsusf_navy_marpat_wd_medic","rhsusf_M1083A1P2_WD_fmtv_usarmy"];
private _missing = _required select {!isClass (configFile >> "CfgVehicles" >> _x)};
if (count _missing > 0) exitWith {
 LF_setupError = "Не загружены классы модов: " + (_missing joinString ", "); publicVariable "LF_setupError";
 diag_log ("[LF FATAL] " + LF_setupError);
};
west setFriend [independent,0]; independent setFriend [west,0];
east setFriend [independent,1]; independent setFriend [east,1];
setViewDistance 2200;
setTimeMultiplier 1;
0 setFog 0.04;
LF_session = format ["LF_%1_%2",floor (diag_tickTime*1000),floor random 1000000];
publicVariable "LF_session";
private _markerInfo = [
 ["CONVOY","Разбитая колонна","ColorWEST"], ["PORT","Darwin Port — командный пункт","ColorOPFOR"],
 ["ROAD","Stuart Highway — заслон","ColorOPFOR"], ["BASE","RAAF Base Darwin — медицинский пункт","ColorWEST"],
 ["OBSERVER","Наблюдательный пост ВМС НОАК","ColorOPFOR"], ["MORTAR","Вероятный район миномёта","ColorOPFOR"]
];
{
 _x params ["_key","_name","_color"];
 private _m = createMarker ["LF_"+_key,LF_points get _key];
 _m setMarkerType "mil_dot"; _m setMarkerColor _color; _m setMarkerText _name;
 if (_key in ["OBSERVER","MORTAR"]) then {_m setMarkerAlpha 0;};
} forEach _markerInfo;
private _respawn = createMarker ["respawn_west",LF_points get "START"];
_respawn setMarkerType "respawn_inf"; _respawn setMarkerText "USMC — сбор";
LF_team = group LF_player1;
LF_team setGroupIdGlobal ["USMC — отделение эвакуации"];
private _truckPos = [LF_points get "START",60,6] call LF_fnc_safePos;
private _roads = _truckPos nearRoads 100;
if (count _roads > 0) then {_truckPos = getPosATL (_roads # 0);};
LF_transport = createVehicle ["rhsusf_M1083A1P2_WD_fmtv_usarmy",_truckPos,[],0,"NONE"];
LF_transport setDir 310; LF_transport setVariable ["LF_service",true,true];
LF_transport setVehicleAmmo 1;
publicVariable "LF_transport";
private _convoyPos = [LF_points get "CONVOY",40,7] call LF_fnc_safePos;
private _wreck = createVehicle ["B_Truck_01_transport_F",[(_convoyPos # 0)-15,(_convoyPos # 1)+12,0],[],0,"NONE"];
_wreck setDamage 1;
private _radar = createVehicle ["Land_Radar_Small_F",[(_convoyPos # 0)-12,(_convoyPos # 1)+21,0],[],0,"NONE"];
_radar setDamage 1;
LF_medical = createVehicle ["B_Truck_01_medical_F",_convoyPos,[],0,"NONE"];
LF_medical setDir 320; LF_medical setVariable ["LF_service",true,true];
publicVariable "LF_medical";
LF_medGroup = createGroup [west,true];
LF_medGroup setGroupIdGlobal ["Медицинская колонна США"];
LF_medDriver = LF_medGroup createUnit ["rhsusf_navy_marpat_wd_medic",_convoyPos,[],0,"NONE"];
LF_medDriver moveInDriver LF_medical;
removeAllWeapons LF_medDriver;
LF_medDriver setCaptive true;
LF_medDriver disableAI "PATH";
LF_medGroup setBehaviourStrong "CARELESS"; LF_medGroup setCombatMode "BLUE"; LF_medGroup enableAttack false;
LF_wounded = [];
for "_i" from 0 to 4 do {
 private _unit = LF_medGroup createUnit ["rhsusf_usmc_marpat_wd_rifleman",[(_convoyPos # 0)+7+_i*2,(_convoyPos # 1)-5,0],[],0,"NONE"];
 removeAllWeapons _unit;
 _unit setDamage 0.55;
 _unit disableAI "PATH";
 _unit setUnitPos "DOWN";
 _unit setVariable ["LF_rescued",false,true];
 _unit setVariable ["LF_wounded",true,true];
 _unit setCaptive true;
 _unit setName (if (_i isEqualTo 0) then {"Сержант USMC"} else {format ["Раненый морпех %1",_i]});
 LF_wounded pushBack _unit;
};
LF_sergeant = LF_wounded # 0; publicVariable "LF_sergeant"; publicVariable "LF_wounded";
LF_intel = createVehicle ["Land_Laptop_unfolded_F",[LF_points get "PORT",30,2] call LF_fnc_safePos,[],0,"NONE"];
LF_intel allowDamage false; publicVariable "LF_intel";
private _command = createVehicle ["O_Truck_03_device_F",[LF_points get "PORT",45,6] call LF_fnc_safePos,[],0,"NONE"];
private _ammo = createVehicle ["B_supplyCrate_F",[LF_points get "PORT",65,2] call LF_fnc_safePos,[],0,"NONE"];
_ammo setVariable ["LF_service",true,true]; _ammo allowDamage false;
private _baseAmmo = createVehicle ["B_supplyCrate_F",[LF_points get "BASE",30,2] call LF_fnc_safePos,[],0,"NONE"];
_baseAmmo setVariable ["LF_service",true,true]; _baseAmmo allowDamage false;
LF_baseAmmo = _baseAmmo; publicVariable "LF_baseAmmo";
{
 _x params ["_id","_point","_count","_lock"];
 private _center = LF_points get _point;
 if (_id isEqualTo "ambush") then {_center = _center getPos [150,70];};
 if (_id isEqualTo "port2") then {_center = _center getPos [80,280];};
 [_id,independent,_center,_count,[],_lock] call LF_fnc_group;
} forEach [["ambush","CONVOY",8,false],["port1","PORT",10,false],["port2","PORT",10,false],["road","ROAD",12,false],["observer","OBSERVER",6,false],["mortar","MORTAR",6,false],["reserve1","RALLY",6,true],["reserve2","RALLY",6,true]];
{
 private _id = _x;
 private _target = switch _id do {case "ambush":{"CONVOY"};case "port1":{"PORT"};case "port2":{"PORT"};case "road":{"ROAD"};case "observer":{"OBSERVER"};case "mortar":{"MORTAR"};default {"RALLY"};};
 if (!(_id in ["reserve1","reserve2"])) then {[_id,"DEFEND",_target] call LF_fnc_order;};
} forEach keys LF_enemyGroups;
LF_mortar = createVehicle ["I_Mortar_01_F",[LF_points get "MORTAR",25,2] call LF_fnc_safePos,[],0,"NONE"];
private _mortarGroup = LF_enemyGroups get "mortar";
(units _mortarGroup # 0) moveInGunner LF_mortar;
LF_mortar setVehicleAmmo 0.25;
publicVariable "LF_mortar";
LF_portAllies = ["порт",west,(LF_points get "PORT") getPos [150,110],5] call LF_fnc_group;
LF_baseAllies = ["аэродром",west,LF_points get "BASE",6] call LF_fnc_group;
private _world = configFile >> "CfgWorlds" >> worldName;
private _airports = [_world];
{_airports pushBack _x;} forEach ("true" configClasses (_world >> "SecondaryAirports"));
private _best = _world; private _distance = 1e9;
{
 private _p = getArray (_x >> "ilsPosition");
 if (count _p >= 2) then {
  private _d = _p distance2D (LF_points get "AIRFIELD");
  if (_d < _distance) then {_distance = _d; _best = _x;};
 };
} forEach _airports;
private _ils = getArray (_best >> "ilsPosition");
private _axis = getArray (_best >> "ilsDirection");
if (count _ils < 2) then {_ils = LF_points get "AIRFIELD";};
LF_runwayDir = if (count _axis >= 3) then {((_axis # 0) atan2 (_axis # 2)) + 180} else {90};
LF_runwayStart = [_ils # 0,_ils # 1,0];
LF_plane = createVehicle ["USAF_C17",LF_runwayStart,[],0,"NONE"];
LF_plane setDir LF_runwayDir;
LF_plane setPosATL LF_runwayStart;
LF_plane allowDamage false;
LF_plane setFuel 1;
LF_planeGroup = createGroup [west,true];
private _pilot = LF_planeGroup createUnit ["B_Pilot_F",LF_runwayStart,[],0,"NONE"];
_pilot moveInDriver LF_plane;
_pilot disableAI "PATH";
_pilot disableAI "TARGET";
_pilot disableAI "AUTOTARGET";
LF_planeGroup setBehaviourStrong "CARELESS"; LF_planeGroup setCombatMode "BLUE";
LF_plane animate ["back_ramp",1]; LF_plane animate ["back_ramp_st",1];
LF_loadingPos = LF_runwayStart getPos [85,LF_runwayDir+90];
LF_points set ["LOADING",LF_loadingPos];
publicVariable "LF_plane"; publicVariable "LF_loadingPos";
private _pm = createMarker ["LF_PLANE",LF_runwayStart];
_pm setMarkerType "mil_pickup"; _pm setMarkerColor "ColorWEST"; _pm setMarkerText "C-17 — эвакуационный борт США";
private _flagClass = ["FlagCarrierAustralia_F","Flag_Australia_F"] select {isClass (configFile >> "CfgVehicles" >> _x)};
if (count _flagClass > 0) then {createVehicle [_flagClass # 0,[LF_points get "BASE",15,1] call LF_fnc_safePos,[],0,"NONE"];};
LF_ready = true; publicVariable "LF_ready";
[] spawn {
 sleep 2;
 {
  if (!isPlayer _x && {_x distance LF_transport < 160}) then {
   if (_x isEqualTo LF_player1 && {isNull driver LF_transport}) then {_x moveInDriver LF_transport;} else {_x moveInCargo LF_transport;};
   };
  } forEach units LF_team;
};
diag_log format ["[LF READY] session=%1 groups=%2 plane=%3 runway=%4 dir=%5 wounded=%6",LF_session,count keys LF_enemyGroups,typeOf LF_plane,LF_runwayStart,LF_runwayDir,count LF_wounded];
