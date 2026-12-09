/* Own only automatic town orders. Explicit player orders retain native handling.
   One seed owns one waypoint; cancellation removes that waypoint only. */
params ["_group","_town","_seed","_side","_reload","_order"];
if (!isServer || {isRemoteExecuted} || {!local _group} || {isNull _town} || {[_group] call NeroOP_fnc_campaignPlayerControl}) exitWith {};
if (_group getVariable ["WA_BECTI_directorSeed",-1]==_seed) exitWith {};
_group setVariable ["WA_BECTI_directorSeed",_seed];
private _token="WA_BECTI_"+str _seed;
private _valid={!(missionNamespace getVariable ["CTI_GameOver",false]) && {local _group} && {alive leader _group} && {!([_group] call NeroOP_fnc_campaignPlayerControl)} && {_group getVariable ["cti_order_seed",-1]==_seed} && {_group getVariable ["cti_order",-1] in [CTI_ORDER_TAKETOWN_AUTO,CTI_ORDER_TAKEHOLDTOWN_AUTO]} && {(_group getVariable ["cti_order_pos",objNull]) isEqualTo _town}};
private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> (if (_side==west) then {"spawnWest"} else {"spawnEast"}));
private _id=_side call CTI_CO_FNC_GetSideID;
private _heading=(getPosATL _town) getDir _base;
private _raw=(getPosATL _town) getPos [650,_heading];
private _stage=[_raw,0,70,8,0,.35,0,[],[_raw,_raw]] call BIS_fnc_findSafePos;
if (surfaceIsWater _stage) then {_stage=(getPosATL _town) getPos [300,_heading];};
private _lastPhase="";private _lastPoint=[-10000,-10000];private _lastType="";private _wp=[];
 private _road=[];private _roadIndex=0;private _roadTarget=[];private _roadRetry=0;private _roadVehicle=objNull;private _roadPartial=false;
private _finished=false;private _retarget=false;
private _motion=getPosATL leader _group;private _motionAt=serverTime;private _motionGoal=[];private _motionPhase="";private _lastContact=false;private _recoveries=0;private _routeSkips=0;private _routeReplans=0;private _telemetryAt=0;
while {call _valid} do {
 if (_town getVariable ["cti_town_sideID",-1]==_id) exitWith {_finished=true;};
 if (missionNamespace getVariable ["CTI_SM_STRATEGIC",0]==1) then {
  private _logic=_side call CTI_CO_FNC_GetSideLogic;
  if (!(_town in ((_logic getVariable ["CTI_ACTIVE",[]])+(_logic getVariable ["CTI_AVAILLABLE",[]])))) then {_retarget=true;};
 };
 if (_retarget) exitWith {};
  private _state=[_group] call NeroOP_fnc_bectiAIState;
  _state params ["_ready","_role","_v","_live","_reason","_power"];
  // Infantry readiness intentionally ignores vehicles, but an infantry group
  // riding in its own truck still needs the road router and its driver.
  private _moveVehicle=_v;
  if (isNull _moveVehicle) then {
   private _carriers=((units _group select {alive _x}) apply {vehicle _x});
   _carriers=_carriers arrayIntersect _carriers;
   _carriers=_carriers select {!(_x isKindOf "Man") && {alive _x} && {local _x} && {alive driver _x} && {(group (driver _x)) isEqualTo _group}};
   _moveVehicle=_carriers param [0,objNull];
  };
 private _reports=([_group] call NeroOP_fnc_bectiAIContacts) select {[_x] call NeroOP_fnc_bectiAIContactFresh};
 private _threat=0;
 {if ((_x#1) distance2D _town<1100) then {_threat=_threat+(if ((_x#2) isKindOf "Tank") then {8} else {if ((_x#2) isKindOf "Car") then {3} else {1}});};} forEach _reports;
 private _infantry=0;private _armor=0;private _groundReady=0;private _coverGroups=[];
 {
  if (_x!=_group && {(_x getVariable ["cti_order_pos",objNull]) isEqualTo _town} && {!([_x] call NeroOP_fnc_campaignPlayerControl)}) then {
   private _mate=[_x] call NeroOP_fnc_bectiAIState;
   if (_mate#0) then {
    if ((_mate#1) in ["Infantry","InfantryAT","InfantryAA","Mechanized"] && {leader _x distance2D leader _group<1400}) then {_infantry=_infantry+1;};
    if ((_mate#1) in ["Armored","Mechanized"] && {leader _x distance2D leader _group<1400}) then {_armor=_armor+1;};
    if ((_mate#1) in ["Infantry","InfantryAT","InfantryAA","Mechanized","Armored","Motorized"]) then {private _asset=if (isNull (_mate#2)) then {leader _x} else {_mate#2};_coverGroups pushBack [_mate#1,getPosATL _asset,_mate#0];};
    if (_x getVariable ["WA_BECTI_phase",""] in ["ADVANCE","ASSAULT","COVER"]) then {_groundReady=_groundReady+1;};
   };
  };
 } forEach (_side call CTI_CO_FNC_GetSideGroups);
 if (isNil {_group getVariable "WA_BECTI_stageTown"} || {!((_group getVariable "WA_BECTI_stageTown") isEqualTo _town)}) then {_group setVariable ["WA_BECTI_stageTown",_town];_group setVariable ["WA_BECTI_stageAt",-1];};
 if (_ready && {leader _group distance2D _stage<180} && {_group getVariable ["WA_BECTI_stageAt",-1]<0}) then {_group setVariable ["WA_BECTI_stageAt",serverTime];};
 private _waited=if (_group getVariable ["WA_BECTI_stageAt",-1]<0) then {0} else {serverTime-(_group getVariable "WA_BECTI_stageAt")};
 private _phase=[_ready,_role,_reason,_power,_threat,_infantry,_armor,leader _group distance2D _stage,_waited,leader _group distance2D _town] call NeroOP_fnc_bectiAIPolicy;
 private _point=+_stage;private _type="MOVE";private _target=objNull;private _height=1200;
  private _air=!isNull _v && {_v isKindOf "Air"};
 if (_phase=="PREPARE") then {
  private _template=missionNamespace getVariable [format ["CTI_SQUAD_%1_%2",_side,_role],[]];
  if (count _template>3) then {
   private _structures=_side call CTI_CO_FNC_GetSideStructures;
   private _factory=[_template#3,leader _group,_structures] call CTI_CO_FNC_GetClosestStructure;
   _point=if (alive _factory) then {getPosATL _factory} else {+_base};
    // This director already owns an automatic town order and has excluded all
    // player-controlled groups. Do not also require cti_independent: native
    // BECTI leaves that flag false for some commander-owned AI squads, which
    // silently prevented them from ever filling their assigned air/ground role.
    if (serverTime>(_group getVariable ["WA_BECTI_requestAt",0]) && {serverTime>(_group getVariable ["WA_BECTI_serviceRequisitionAt",0])} && {alive _factory}) then {_group setVariable ["WA_BECTI_requestAt",serverTime+30];[_group,_side,_template#2,_factory] call NeroOP_fnc_bectiAIRequest;};
   if (!isNull _v && {_reason=="BOARDING"}) then {
    private _foot=units _group select {alive _x && {local _x} && {vehicle _x==_x}};
    {if (_v emptyPositions "cargo">0) then {_x assignAsCargo _v;[_x] orderGetIn true;};} forEach _foot;
    _point=getPosATL _v;
   };
  };
  if (_live<3 && {leader _group distance2D _base>800} && {_threat>0}) then {_phase="WITHDRAW";};
 };
 if (_phase in ["ADVANCE","ASSAULT"]) then {
  private _offset=if (_role=="Armored") then {550} else {if (_role=="Motorized") then {400} else {0}};
  _point=(getPosATL _town) getPos [_offset,_heading];
  if (_role=="Mechanized" && {leader _group distance2D _town<700} && {!isNull _v}) then {
   {private _u=_x#0;if (_u in units _group && {local _u}) then {unassignVehicle _u;[_u] orderGetIn false;};} forEach fullCrew [_v,"cargo",false];
   _group setVariable ["WA_BECTI_dismountedFor",_town];
   _point=(getPosATL _town) getPos [350,_heading];
  };
 };
 // Artillery stands off at 60% of its loaded shell reach (8 km when unknown or
 // longer) so the town stays inside real weapon range; mortars reach ~4 km.
 if (_phase=="COVER") then {_point=if (_role=="Artillery") then {private _reach=if (isNull _v) then {0} else {[_v] call NeroOP_fnc_bectiAIArtyRange};private _p=(getPosATL _town) getPos [if (_reach>0) then {(_reach*.6) max 1200 min 8000} else {8000},_heading];if (surfaceIsWater _p || {(_p#0)<500} || {(_p#1)<500} || {(_p#0)>worldSize-500} || {(_p#1)>worldSize-500}) then {+_base} else {_p}} else {private _cover=[_coverGroups,getPosATL leader _group,1800,_stage] call NeroOP_fnc_bectiAICoverTarget;if ((_cover#1)!="") then {(_cover#0) getPos [350,_heading]} else {+_stage}};};
 if (!isNull _v && {getNumber(configFile >> "CfgVehicles" >> typeOf _v >> "maxSpeed")<=0}) then {_point=getPosATL _v;};
 if (_phase=="RETARGET") exitWith {_retarget=true;};
 if (_phase=="WITHDRAW") then {
  _point=+_base;
  if (!isNull _v) then {
   if (!canMove _v || {_reason=="DAMAGED"}) then {
    [_v,_group,_seed] spawn NeroOP_fnc_bectiAIRepair;
    {if (local _x && {alive _x} && {count _reports>0}) then {_x doTarget ((_reports#0)#0);};} forEach units _group;
   };
  };
 };
 if (_air && {_phase!="PREPARE"}) then {
  private _task=[_group,_town,_state,_reports,_groundReady,_base] call NeroOP_fnc_bectiAIAir;
  _phase=_task#0;_point=_task#1;_type=_task#2;_target=_task#3;_height=_task#4;
  if (toLower typeOf _v find "tu95">=0) then {_height=_height max 2800;_v setVariable ["WA_BECTI_strikePos",+_point];if (!isTouchingGround _v && {(getPosATL _v)#2<900}) then {_height=3200;_v flyInHeight _height;};};
  _v flyInHeight _height;
   if (!isNull _target) then {
    _group setCombatMode "RED";_group setBehaviourStrong "AWARE";
    {if (local _x && {alive _x}) then {_x reveal [_target,4];_x doTarget _target;};} forEach crew _v;
   } else {_group setCombatMode "YELLOW";_group setBehaviourStrong "AWARE";};
  if (_phase=="STRIKE" && {toLower typeOf _v find "tu95">=0} && {!isNull _target} && {_v distance2D _point>=10000} && {_v distance2D _point<=40000} && {serverTime-(_v getVariable ["WA_BECTI_cruiseAt",-120])>=90} && {serverTime-(_v getVariable ["WA_BECTI_cruiseTryAt",-10])>=8}) then {
   _v setVariable ["WA_BECTI_cruiseTryAt",serverTime];private _bearing=abs (((((getDir _v)-(_v getDir _point))+540) mod 360)-180);
   if (_bearing<25) then {private _weapons=weapons _v;{_weapons append (_v weaponsTurret _x);} forEach allTurrets _v;private _launchers=(_weapons arrayIntersect _weapons) select {toLower _x find "kh55">=0};private _operator=_v turretUnit [4];
    if (count _launchers>0 && {alive _operator} && {local _operator}) then {_operator reveal [_target,4];_operator doTarget _target;_operator doWatch _point;_v selectWeaponTurret [_launchers#0,[4]];private _state=weaponState [_v,[4]];if (count _state>=3 && {toLower (_state#0) find "kh55">=0}) then {_operator forceWeaponFire [_state#1,_state#2];_v setVariable ["WA_BECTI_cruiseAt",serverTime];diag_log format ["[WA BECTI AIR] KH55 order vehicle=%1 target=%2 range=%3",typeOf _v,_point,_v distance2D _point];};};
   };
  };
  if (_phase=="RETURN" && {serverTime>(_v getVariable ["WA_BECTI_landAt",0])}) then {
   _v setVariable ["WA_BECTI_landAt",serverTime+45];
   if (_v isKindOf "Plane" && {_v getVariable ["WA_BECTI_landingAirport",-1]>=0}) then {_v landAt (_v getVariable "WA_BECTI_landingAirport");};
   if (_v isKindOf "Helicopter" && {_v distance2D _base<700}) then {_v landAt [ATLToASL _base,"Land",-1,true];};
  };
  // A landed aircraft out of ammunition/fuel gets native paid service; without
  // it the group kept the spent airframe forever and never flew or re-bought.
  // Remember the loadout the aircraft was bought with; the native server rearm
  // only restores config magazines, not pylons.
  if (_ready && {isNil {_v getVariable "WA_BECTI_pylonLoadout"}}) then {_v setVariable ["WA_BECTI_pylonLoadout",(getAllPylonsInfo _v select {(_x#3)!=""}) apply {[_x#0,_x#3,_x#2]}];};
  if (_phase=="RETURN" && {_reason in ["AMMO","FUEL"]} && {isTouchingGround _v} && {abs speed _v<5} && {!(_v getVariable ["WA_BECTI_serviceUnrecoverable",false])} && {serverTime>(_v getVariable ["WA_BECTI_serviceAt",0])}) then {
   _v setVariable ["WA_BECTI_serviceAt",serverTime+60];[_v,_group,_seed] spawn NeroOP_fnc_bectiAIService;
  };
 };
 // Ground support vehicles also use only paid native BECTI service. Call it
 // once parked near the base; the service function itself enforces source,
 // native range/height, funds, and service duration.
 if (!_air && {_reason in ["AMMO","FUEL"]} && {_phase=="WITHDRAW"} && {_v distance2D _base<350} && {speed _v<1} && {!(_v getVariable ["WA_BECTI_serviceUnrecoverable",false])} && {serverTime>(_v getVariable ["WA_BECTI_serviceAt",0])}) then {
  _v setVariable ["WA_BECTI_serviceAt",serverTime+60];[_v,_group,_seed] spawn NeroOP_fnc_bectiAIService;
 };
 // After one exhausted native service attempt, release the parked unit so
 // normal paid requisition can replace it. Do not repeatedly release/retry it.
 if (!isNull _v && {_v getVariable ["WA_BECTI_serviceUnrecoverable",false]} && {(!_air || {isTouchingGround _v})} && {speed _v<1} && {!(_v getVariable ["WA_BECTI_serviceBusy",false])}) then {
  _group setVariable ["WA_BECTI_vehicle",objNull,true];_group leaveVehicle _v;
  {if (local _x && {alive _x} && {vehicle _x==_v}) then {unassignVehicle _x;moveOut _x;};} forEach units _group;
  diag_log format ["[WA BECTI SERVICE] RELEASE group=%1 class=%2 reason=SERVICE_EXHAUSTED",_group,typeOf _v];
 };
 // Side reports are shared across every group. A spotter's fresh contact must
 // not suppress this group's route unless this group has a fresh local sighting
 // too; otherwise an unrelated report could leave an unseen vehicle stalled.
 private _contact=_reports findIf {
  (_x#1) distance2D leader _group<650 && {
   private _knowledge=leader _group targetKnowledge (_x#0);private _seenAt=_knowledge param [2,-1000];
   _seenAt>=0 && {time-_seenAt>=0} && {time-_seenAt<=30}
  }
 }>=0;
 private _destination=+_point;
 private _groundVehicle=!isNull _moveVehicle && {_moveVehicle isKindOf "LandVehicle"};
 private _footColumn=isNull _moveVehicle && {_role in ["Infantry","InfantryAT","InfantryAA"]};
 private _routeMover=if (_groundVehicle) then {_moveVehicle} else {leader _group};
 if (!_air && {_groundVehicle || {_footColumn}} && {!_contact} && {_routeMover distance2D _point>350} && {_phase in ["ASSEMBLE","ADVANCE","WITHDRAW","PREPARE","COVER"]}) then {
  if (_roadPartial && {count _road>0} && {_roadIndex>=count _road-1} && {_routeMover distance2D (_road#_roadIndex)<110}) then {_road=[];_roadRetry=serverTime-1;_roadTarget=[];};
   // isEqualTo, not !=: objNull != objNull is true, so a foot column (no vehicle) re-planned its whole route every 5 s loop.
   if (!(_roadVehicle isEqualTo _moveVehicle) || {count _roadTarget==0} || {_roadTarget distance2D _point>200} || {count _road==0 && {serverTime>_roadRetry}}) then {
   _roadVehicle=_moveVehicle;_roadTarget=+_point;private _routeResult=[getPosATL _routeMover,_point,_side] call NeroOP_fnc_bectiAIRoad;_road=_routeResult param [0,[]];_roadPartial=!(_routeResult param [1,false]);_roadIndex=0;_roadRetry=serverTime+(if (count _road==0) then {25} else {120});
  };
  if (!call _valid) exitWith {};
   if (count _road==0) then {
    // Do not send a long-range direct waypoint across uncharted mountainous
    // terrain when neither the road graph nor the safe terrain planner found a path.
    if (!surfaceIsWater _point && {_routeMover distance2D _point<=800}) then {_destination=+_point;_group setVariable ["WA_BECTI_routeMode","NATIVE_LAST_LEG"];}
    else {_destination=getPosATL _routeMover;_phase="WAIT_ROAD";_type="HOLD";_group setVariable ["WA_BECTI_routeMode","WAIT_SAFE_ROUTE"];diag_log format ["[WA BECTI MOVE] WAIT_SAFE_ROUTE group=%1 phase=%2 from=%3 to=%4",_group,_phase,getPosATL _routeMover,_point];};
   } else {_group setVariable ["WA_BECTI_routeMode",if (_roadPartial) then {"SAFE_FRONTIER"} else {"ROAD"}];
    while {_roadIndex<count _road-1 && {_routeMover distance2D (_road#_roadIndex)<90}} do {_roadIndex=_roadIndex+1;};
   _destination=_road#_roadIndex;
  };
 };
 if (!call _valid) exitWith {};
 // Track progress against the order goal, not each short road waypoint. A
 // changing route node is not evidence that the squad has moved. Contacts and
 // genuine order/phase changes start a fresh observation window.
 private _progress=_routeMover distance2D _motion;
 private _newIntent=(count _motionGoal==0) || {_motionGoal distance2D _point>250} || {_motionPhase!=_phase} || {_lastContact!=_contact};
 if (_progress>=6 || {_newIntent}) then {
  _motion=getPosATL _routeMover;_motionAt=serverTime;_motionGoal=+_point;_motionPhase=_phase;_recoveries=0;_routeSkips=0;_routeReplans=0;
 };
 _lastContact=_contact;
 // Waypoints complete at 50 m. Start recovery just outside that radius so
 // there is no dead band where Arma stops short but the watchdog stays idle.
 private _recoveryDistance=60;
 if (_ready && {!_air} && {!_contact} && {_phase in ["ASSEMBLE","ADVANCE","WITHDRAW"]} && {_routeMover distance2D _destination>_recoveryDistance} && {serverTime-_motionAt>=35} && {_recoveries<2} && {simulationEnabled leader _group} && {leader _group checkAIFeature "MOVE"} && {leader _group checkAIFeature "PATH"}) then {
   _recoveries=_recoveries+1;private _stuckFor=round(serverTime-_motionAt);_motionAt=serverTime;
  _group move _destination;
   private _mover=if (isNull _moveVehicle) then {leader _group} else {driver _moveVehicle};
  if (!isNull _mover && {local _mover}) then {_mover doMove _destination;};
  {if (_x!=leader _group && {alive _x} && {local _x} && {vehicle _x==_x}) then {_x doFollow leader _group;};} forEach units _group;
   diag_log format ["[WA BECTI MOVE] RECOVER group=%1 seed=%2 phase=%3 attempt=%4 stuckFor=%5 distance=%6 pos=%7 target=%8",_group,_seed,_phase,_recoveries,_stuckFor,round(_routeMover distance2D _destination),getPosATL _routeMover,_destination];
 };
 // Two failed move reissues trigger recovery of the route itself. First try a
 // later point in the already-safe road/terrain route, up to three skips; then
 // rebuild from the mover's actual position. If that route is empty, wait and
 // retry through the normal safe-route planner instead of issuing a blind move.
 if (_recoveries>=2 && {_ready} && {!_air} && {!_contact} && {_phase in ["ASSEMBLE","ADVANCE","WITHDRAW"]} && {serverTime-_motionAt>=35} && {_routeMover distance2D _destination>_recoveryDistance} && {simulationEnabled leader _group} && {leader _group checkAIFeature "MOVE"} && {leader _group checkAIFeature "PATH"}) then {
  _motion=getPosATL _routeMover;_motionAt=serverTime;_recoveries=0;
  if (count _road>0 && {_roadIndex<count _road-1} && {_routeSkips<3}) then {
   _roadIndex=_roadIndex+1;_routeSkips=_routeSkips+1;_destination=+(_road#_roadIndex);
   _group move _destination;
   private _mover=if (isNull _moveVehicle) then {leader _group} else {driver _moveVehicle};
   if (!isNull _mover && {local _mover}) then {_mover doMove _destination;};
   diag_log format ["[WA BECTI MOVE] ROUTE_SKIP group=%1 seed=%2 mode=%3 skip=%4 index=%5 pos=%6 target=%7",_group,_seed,_group getVariable ["WA_BECTI_routeMode",""],_routeSkips,_roadIndex,getPosATL _routeMover,_destination];
  } else {
   _routeReplans=_routeReplans+1;_routeSkips=0;
   private _routeResult=[getPosATL _routeMover,_point,_side] call NeroOP_fnc_bectiAIRoad;
   private _newRoad=_routeResult param [0,[]];
   _roadPartial=!(_routeResult param [1,false]);
   _road=_newRoad;_roadIndex=0;_roadTarget=+_point;_roadVehicle=_moveVehicle;
   if (count _road>0) then {
    while {_roadIndex<count _road-1 && {_routeMover distance2D (_road#_roadIndex)<90}} do {_roadIndex=_roadIndex+1;};
    _destination=+(_road#_roadIndex);_roadRetry=serverTime+120;
    _group move _destination;
    private _mover=if (isNull _moveVehicle) then {leader _group} else {driver _moveVehicle};
    if (!isNull _mover && {local _mover}) then {_mover doMove _destination;};
    diag_log format ["[WA BECTI MOVE] ROUTE_REPLAN group=%1 seed=%2 attempt=%3 mode=%4 partial=%5 pos=%6 point=%7 next=%8",_group,_seed,_routeReplans,_group getVariable ["WA_BECTI_routeMode",""],_roadPartial,getPosATL _routeMover,_point,_destination];
   } else {
    _road=[];_roadRetry=serverTime+30;
    _group setVariable ["WA_BECTI_routeMode","WAIT_SAFE_ROUTE"];
    diag_log format ["[WA BECTI MOVE] WAIT_SAFE_ROUTE group=%1 seed=%2 attempts=%3 pos=%4 point=%5 retryIn=30",_group,_seed,_routeReplans,getPosATL _routeMover,_point];
   };
  };
 };
 if (serverTime>=_telemetryAt) then {
  _telemetryAt=serverTime+30;
  diag_log format ["[WA BECTI STATE] group=%1 seed=%2 role=%3 phase=%4 ready=%5 reason=%6 pos=%7 target=%8 currentWP=%9 move=%10 path=%11 simulation=%12 vehicle=%13",_group,_seed,_role,_phase,_ready,_reason,getPosATL leader _group,_destination,currentWaypoint _group,leader _group checkAIFeature "MOVE",leader _group checkAIFeature "PATH",simulationEnabled leader _group,typeOf vehicle leader _group];
 };
 if (_phase!=_lastPhase || {_destination distance2D _lastPoint>80} || {_type!=_lastType} || {count _wp==0}) then {
  {if (waypointDescription _x==_token) then {deleteWaypoint _x;};} forEach +(waypoints _group);
  _wp=_group addWaypoint [_destination,20];_wp setWaypointDescription _token;_wp setWaypointType _type;
  _wp setWaypointCompletionRadius (if (_air) then {200} else {50});
  _wp setWaypointSpeed (if (_air || {!_contact && {_phase in ["ASSEMBLE","ADVANCE","WITHDRAW","PREPARE"]}}) then {"FULL"} else {"NORMAL"});_wp setWaypointBehaviour "AWARE";
  if (_type=="LOITER") then {_wp setWaypointLoiterRadius 1400;};
  _group setCurrentWaypoint _wp;
  _group setVariable ["WA_BECTI_phase",_phase,true];_group setVariable ["WA_BECTI_destination",_destination];
   diag_log format ["[WA BECTI ATTACK] group=%1 role=%2 phase=%3 town=%4 crew=%5 ready=%6 reason=%7 target=%8",_group,_role,_phase,_town,_live,_ready,_reason,_destination];
   if (_air) then {diag_log format ["[WA BECTI AIR] TASK group=%1 role=%2 phase=%3 targetClass=%4 fuel=%5 ammo=%6",_group,_role,_phase,if (isNull _target) then {"NONE"} else {typeOf _target},fuel _v,someAmmo _v];};
  _lastPoint=+_destination;_lastType=_type;_lastPhase=_phase;
 };
 sleep 5;
};
{if (waypointDescription _x==_token) then {deleteWaypoint _x;};} forEach +(waypoints _group);
if (_group getVariable ["WA_BECTI_directorSeed",-1]==_seed) then {_group setVariable ["WA_BECTI_directorSeed",-1];_group setVariable ["WA_BECTI_phase","",true];};
if (call _valid && {_finished || {_retarget}}) then {
 if (_retarget) then {_group setVariable ["WA_BECTI_avoidTown",[_town,serverTime+180]];};
 _group setVariable ["cti_order",if (_order==CTI_ORDER_TAKEHOLDTOWN_AUTO) then {CTI_ORDER_TAKEHOLDTOWNS} else {CTI_ORDER_TAKETOWNS},true];
 _group setVariable ["cti_team_reload",true];
};
