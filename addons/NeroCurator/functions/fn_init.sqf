/* Applies to already assigned and manually created curator modules in any mode.
   Assignment/administrator rights stay with the mission's existing authority. */
if (missionNamespace getVariable ["NeroCurator_started",false]) exitWith {};
NeroCurator_started=true;
diag_log format ["[WA CURATOR] service started owner=%1 interface=%2",clientOwner,hasInterface];
if (isServer) then {
 [] spawn {
  while {true} do {
   private _objects=allUnits+vehicles+allDead+allMissionObjects "Thing"+allMissionObjects "Building"+allMissionObjects "Logic";
   _objects=_objects arrayIntersect _objects;
   {private _curator=_x;if (!isNull getAssignedCuratorUnit _curator) then {
    private _new=(_objects-[_curator])-(curatorEditableObjects _curator);
    if (count _new>0) then {_curator addCuratorEditableObjects [_new,false];};
   };} forEach allCurators;
   sleep 5;
  };
 };
};
if (!hasInterface) exitWith {};
[] spawn {
 while {true} do {
  private _logic=getAssignedCuratorLogic player;
  if (!isNull _logic && {!(_logic getVariable ["NeroCurator_attributesReady",false])}) then {
   _logic setVariable ["NeroCurator_attributesReady",true];
   {[_logic,_x,["%ALL"]] call BIS_fnc_setCuratorAttributes;} forEach ["object","player","group","waypoint","marker"];
   {_logic addEventHandler [_x,{(_this#1) spawn NeroCurator_fnc_attributes;}];} forEach ["CuratorObjectDoubleClicked","CuratorGroupDoubleClicked","CuratorWaypointDoubleClicked","CuratorMarkerDoubleClicked"];
   diag_log format ["[WA CURATOR] attributes attached curator=%1 owner=%2",_logic,clientOwner];
  };
  uiSleep 1;
 };
};
