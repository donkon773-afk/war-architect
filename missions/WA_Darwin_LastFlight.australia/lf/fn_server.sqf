if (!isServer || {LF_setupError != ""}) exitWith {};
[1] call LF_fnc_stage;
private _portSpoken = false;
private _lastMortar = -90;
private _lastMedPos = getPosATL LF_medical;
private _lastMedProgress = time;
private _lastReport = -30;
private _medicalDisabledAt = -1;
private _medicalAbandoned = false;
while {!LF_ended} do {
 private _actors = allPlayers select {alive _x && {side group _x isEqualTo west}};
 if (getMissionConfigValue ["LF_QAMode",0] isEqualTo 1 && {_actors isEqualTo []}) then {_actors = [missionNamespace getVariable ["LF_QAActor",LF_player1]];};
 private _aliveNear = {
  params ["_ids","_point","_radius"];
  private _n = 0;
  {private _g = LF_enemyGroups get _x; _n = _n + ({alive _x && {_x distance2D _point < _radius}} count units _g);} forEach _ids;
  _n
 };
 private _convoyClear = [["ambush"],LF_points get "CONVOY",230] call _aliveNear <= 1;
 private _portClear = [["port1","port2"],LF_points get "PORT",260] call _aliveNear <= 2;
 private _survivors = LF_wounded select {alive _x && {_x getVariable ["LF_rescued",false]}};
 private _convoyDone = _convoyClear && {LF_sergeantRescued || {!alive LF_sergeant}};
 private _escortDone = count _survivors isEqualTo 0 || {({(_x distance2D LF_loadingPos) < 140} count _survivors) isEqualTo count _survivors};
 private _observerClear = [["observer"],LF_points get "OBSERVER",180] call _aliveNear <= 1;
 private _mortarClear = !alive LF_mortar || {!alive gunner LF_mortar};
 private _atBase = ({_x distance2D LF_plane < 250} count _actors) > 0;
 private _airborne = alive LF_plane && {(getPosATL LF_plane # 2) > 20} && {speed LF_plane > 130} && {LF_plane distance2D LF_runwayStart > 300};
 LF_observedState = [_convoyClear,_portClear,LF_intelRead,_escortDone,_observerClear,_mortarClear,_atBase,_airborne];
 if (!_portSpoken && {LF_stage isEqualTo 2} && {({_x distance2D LF_intel < 320} count _actors) > 0}) then {_portSpoken = true; ["portally"] call LF_fnc_radio;};
 if (LF_stage >= 3 && {alive LF_medical}) then {
  if (LF_medical distance2D _lastMedPos > 8) then {_lastMedProgress = time; _lastMedPos = getPosATL LF_medical;};
  if (LF_route != "" && {time-_lastMedProgress > 80} && {!_escortDone} && {alive driver LF_medical}) then {
   (driver LF_medical) doMove LF_loadingPos;
   _lastMedProgress = time;
   diag_log "[LF RECOVERY] Medical driver route retried; no teleport";
  };
 };
 if (LF_stage >= 3 && {(!canMove LF_medical) || {!alive driver LF_medical}}) then {
  if (_medicalDisabledAt < 0) then {_medicalDisabledAt = time;};
 } else {_medicalDisabledAt = -1;};
 if (LF_stage >= 3 && {!_medicalAbandoned} && {(!alive LF_medical) || {_medicalDisabledAt > 0 && {time-_medicalDisabledAt > 30}}}) then {
  _medicalAbandoned = true;
  {
   if (alive _x) then {
    if (vehicle _x isEqualTo LF_medical) then {unassignVehicle _x; moveOut _x;};
    [_x] joinSilent LF_team; _x enableAI "PATH"; _x setUnitPos "AUTO";
   };
  } forEach _survivors;
  ["dynamic","Медицинская машина выведена из строя. Выжившие присоединены к вашему отделению. Выводите их к C-17 своим транспортом или пешком.","RAAF — штаб Дарвина"] call LF_fnc_radio;
 };
 if (LF_stage >= 3 && {LF_stage <= 4} && {!_mortarClear} && {time-_lastMortar > 55}) then {
  private _observer = leader (LF_enemyGroups get "observer");
  private _known = _actors select {(_observer knowsAbout _x) > 1.5};
  if (alive _observer && {count _known > 0}) then {
   private _target = _known # 0;
   private _knowledge = _observer targetKnowledge _target;
   private _perceived = _observer getHideFrom _target;
   private _recent = count _knowledge > 2 && {time-(_knowledge # 2) < 45};
   private _friendlyClear = ({alive _x && {side group _x isEqualTo independent} && {_x distance2D _perceived < 80}} count allUnits) isEqualTo 0;
   private _mag = (magazines LF_mortar) param [0,""];
   if (_recent && {_friendlyClear} && {_mag != ""} && {LF_plane distance2D _perceived > 130}) then {
    LF_mortar doArtilleryFire [_perceived,_mag,1]; _lastMortar = time;
    diag_log format ["[LF MORTAR] observed target=%1",_perceived];
   };
  };
 };
 if (LF_stage isEqualTo 5 && {!LF_departureStarted}) then {
  {
   if (alive _x && {vehicle _x != LF_plane} && {_x distance2D LF_plane < 180}) then {
    if (vehicle _x != _x) then {unassignVehicle _x; moveOut _x;};
    _x enableAI "PATH"; _x setUnitPos "AUTO";
    _x doMove (LF_plane modelToWorld [0,-25,0]);
    if (_x distance2D LF_plane < 28 && {LF_plane emptyPositions "cargo" > 0}) then {_x assignAsCargo LF_plane; _x moveInCargo LF_plane;};
   };
  } forEach _survivors;
  LF_loaded = {alive _x && {vehicle _x isEqualTo LF_plane}} count LF_wounded;
  publicVariable "LF_loaded";
  if (time >= LF_departureAt && {LF_loaded >= count _survivors}) then {
   LF_departureStarted = true;
   LF_takeoffAt = time;
   LF_plane animate ["back_ramp",0]; LF_plane animate ["back_ramp_st",0];
   ["taxi"] call LF_fnc_radio;
   LF_plane engineOn true;
   private _pilot = driver LF_plane;
   _pilot enableAI "PATH";
   LF_planeGroup setSpeedMode "FULL";
   LF_plane flyInHeight 160;
   private _destination = LF_runwayStart getPos [6500,LF_runwayDir];
   _destination set [2,400];
   private _wp = LF_planeGroup addWaypoint [_destination,0]; _wp setWaypointType "MOVE"; _wp setWaypointSpeed "FULL";
   _pilot doMove _destination;
   diag_log format ["[LF TAKEOFF] start=%1 direction=%2 passengers=%3",getPosATL LF_plane,LF_runwayDir,LF_loaded];
  };
 };
 if (LF_departureStarted && {!_airborne} && {time-LF_takeoffAt > 240}) then {["LF_Failure"] call LF_fnc_finish;};
 private _next = [LF_stage,_convoyDone,_portClear,LF_intelRead,_escortDone,_observerClear && {_mortarClear},_atBase,time>=LF_departureAt,_airborne,alive LF_plane] call LF_fnc_progress;
 if (_next isEqualTo -1) then {["LF_Failure"] call LF_fnc_finish;};
 if (_next > LF_stage && {_next < 6}) then {[_next] call LF_fnc_stage;};
 if (_next isEqualTo 6) then {
  diag_log format ["[LF AIRBORNE] pos=%1 speed=%2 saved=%3",getPosATL LF_plane,speed LF_plane,LF_loaded];
  [if (LF_loaded >= 4 && {alive LF_sergeant} && {vehicle LF_sergeant isEqualTo LF_plane}) then {"LF_Success"} else {"LF_Partial"}] call LF_fnc_finish;
 };
 if (time-_lastReport > 30) then {diag_log format ["[LF STATE] stage=%1 flags=%2 medical=%3 plane=%4",LF_stage,LF_observedState,getPosATL LF_medical,getPosATL LF_plane]; _lastReport = time;};
 sleep 3;
};
