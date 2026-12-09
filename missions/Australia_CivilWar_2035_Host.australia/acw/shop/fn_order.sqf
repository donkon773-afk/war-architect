/* Owned support groups only. MOVE takes optional third argument position ATL. */
params [["_group",grpNull,[grpNull]],["_action","",[""]],["_position",[],[[]]]];
if (isNull _group || {!(_group in (missionNamespace getVariable ["ACW_groups",[]]))} || {isNull player} || {!alive player}) exitWith {false};
if (!local leader _group) exitWith {hint "Группа недоступна на этом компьютере.";systemChat format ["%1: приказ не передан, группа недоступна на этом компьютере.",groupId _group];false};
_action = toUpper _action;
if (!(_action in ["MOVE","FOLLOW","HOLD","RETURN"])) exitWith {false};
if (_action == "MOVE" && {count _position < 2}) exitWith {
 closeDialog 0;
 ACW_mapGroup = _group;
 if (!isNil "ACW_mapOrderEH") then {removeMissionEventHandler ["MapSingleClick",ACW_mapOrderEH];};
 ACW_mapOrderEH = addMissionEventHandler ["MapSingleClick",{
  params ["_units","_pos","_alt","_shift"];
  private _target = missionNamespace getVariable ["ACW_mapGroup",grpNull];
  removeMissionEventHandler ["MapSingleClick",ACW_mapOrderEH];
  ACW_mapOrderEH = nil;
  ACW_mapGroup = grpNull;
  openMap false;
  [_target,"MOVE",_pos] call ACW_fnc_order;
 }];
 openMap true;
 hint "Щёлкните на карте: выбранный отряд получит приказ двигаться к этой точке. Закройте карту для отмены.";
 [] spawn {
  waitUntil {sleep 0.2;!visibleMap};
  if (!isNil "ACW_mapOrderEH") then {removeMissionEventHandler ["MapSingleClick",ACW_mapOrderEH];ACW_mapOrderEH = nil;ACW_mapGroup = grpNull;};
 };
 true
};
if (_action == "MOVE" && {surfaceIsWater _position}) exitWith {hint "Выберите точку на суше.";false};
private _token = (_group getVariable ["ACW_orderToken",0]) + 1;
_group setVariable ["ACW_orderToken",_token];
_group setVariable ["ACW_order",_action,true];
while {count waypoints _group > 0} do {deleteWaypoint ((waypoints _group) select 0);};
{_x enableAI "PATH";_x enableAI "MOVE";_x forceSpeed -1;_x setUnitPos "AUTO";_x doFollow leader _group;} forEach units _group;
_group setSpeedMode "NORMAL";
_group setBehaviourStrong "AWARE";
switch (_action) do {
 case "HOLD": {
  // No doStop here: a leader stopped that way ignores every later High Command or Zeus waypoint
  // until he is released, which is why bought squads stood still after Ctrl+Space orders.
  private _wp = _group addWaypoint [getPosATL leader _group,0];
  _wp setWaypointType "MOVE";
  _wp setWaypointCompletionRadius 30;
  _group setCurrentWaypoint _wp;
 };
 case "MOVE": {
  private _wp = _group addWaypoint [_position,0];
  _wp setWaypointType "MOVE";
  _wp setWaypointCompletionRadius 20;
 };
 case "RETURN": {
  private _wp = _group addWaypoint [ACW_basePos,30];
  _wp setWaypointType "MOVE";
  _wp setWaypointCompletionRadius 35;
 };
 case "FOLLOW": {
  // A serializable snapshot lets a native HC/Zeus waypoint edit take precedence,
  // including after a saved FOLLOW script is restored. Do not edit its waypoints.
  private _waypointSnapshot = (waypoints _group) apply {[_x select 1,+waypointPosition _x,waypointType _x]};
  [_group,player,_token,_waypointSnapshot] spawn {
   params ["_group","_commander","_token","_waypointSnapshot"];
   private _nextMove = time;
   while {!isNull _group && {alive _commander} && {(_group getVariable ["ACW_orderToken",-1]) == _token} && {{alive _x} count units _group > 0}} do {
    private _currentSnapshot = (waypoints _group) apply {[_x select 1,+waypointPosition _x,waypointType _x]};
    if !(_currentSnapshot isEqualTo _waypointSnapshot) exitWith {
     if ((_group getVariable ["ACW_orderToken",-1]) == _token) then {
      _group setVariable ["ACW_orderToken",_token+1];
      _group setVariable ["ACW_order","HC",true];
      private _nativeWaypoints = waypoints _group;
      if (count _nativeWaypoints > 0) then {
       private _current = currentWaypoint _group;
       private _at = _nativeWaypoints findIf {(_x select 1) == _current};
       // Reissue the selected native waypoint to cancel the previous doMove.
       _group setCurrentWaypoint (_nativeWaypoints select (_at max 0));
      };
     };
    };
    if (time >= _nextMove) then {
     private _destination = _commander getPos [35,(getDir _commander)+180];
     if ((leader _group) distance2D _destination > 45) then {(leader _group) doMove _destination;};
     _nextMove = time + 8;
    };
    sleep 0.5;
   };
  };
 };
};
// Remember the waypoints this order left, so the loop can tell a later High Command order from it.
private _left = count waypoints _group;
_group setVariable ["ACW_wpSig",[_left,if (_left > 0) then {waypointPosition [_group,_left-1]} else {[]}]];
private _accepted = format ["%1: приказ принят — %2",groupId _group,switch (_action) do {case "MOVE":{"движение к точке"};case "FOLLOW":{"следовать за игроком"};case "HOLD":{"удерживать позицию"};default {"вернуться на базу"}}];
hint _accepted;
// The map handler of the population layer clears hints while the map is open; the chat line stays.
systemChat _accepted;
if (!isNil "ACW_fnc_refreshUI") then {[] call ACW_fnc_refreshUI;};
true
