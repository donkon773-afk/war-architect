/* Naval layer upkeep, every 10 s: create a planned ship when the player comes within 14 km of its
   anchorage, remove it beyond 22 km, and give the crews their two jobs:
     - air cover: enemy aircraft within 12 km and in line of sight are handed to the ship's crew and data link
     - shore support: enemy forces in a coastal sector within 6 km are revealed to the ship's gunners
   The ships stay at anchor; their weapons do the work.                                               */
if(!isServer || {isNil "ACW_naval"} || {time<(missionNamespace getVariable["ACW_navalNext",0])})exitWith{};
ACW_navalNext=time+10;
private _sectors=ACW_war get "sectors";
private _aircraft=vehicles select{alive _x && {_x isKindOf "Air"} && {count crew _x>0}};
{
 private _slot=_x;private _ship=_slot get "ship";private _pos=_slot get "pos";private _owner=_slot get "owner";
 private _side=[SIDE_FRIENDLY,SIDE_ENEMY]select _owner;
 if(!(_slot get "lost"))then{
  private _range=player distance2D _pos;
  if(isNull _ship)then{
   if(_range<14000 && {count allUnits<170})then{
    private _v=createVehicle[_slot get "class",[_pos select 0,_pos select 1,0],[],0,"NONE"];
    if(!isNull _v)then{
     _v setPosASL[_pos select 0,_pos select 1,0];_v setDir random 360;
     createVehicleCrew _v;
     private _group=createGroup[_side,true];
     (crew _v)joinSilent _group;
     {_x setSkill 0.7;_x setVariable["DCW_disable_cache",true];_x setVariable["ACW_directorEntity",true];}forEach crew _v;
     if(!isNull driver _v)then{(driver _v)disableAI "PATH";};
     _group setCombatMode "RED";_group setBehaviourStrong "COMBAT";
     _v setVariable["ACW_ship",true];_v setVariable["ACW_directorEntity",true];_v setVariable["DCW_disable_cache",true];
     _v setVehicleReportRemoteTargets true;_v setVehicleReceiveRemoteTargets true;_v setVehicleRadar 1;_v setVariable["ACWG_radarRestore",1];
     [_v,_owner,2]call ACW_fnc_warTrack;
     _slot set["ship",_v];
     if(_owner==0)then{
      private _marker=createMarker[format["ACW_naval_%1",_forEachIndex],_pos];
      _marker setMarkerType "b_naval";_marker setMarkerColor "ColorWEST";_marker setMarkerText getText(configOf _v>>"displayName");
      _slot set["marker",_marker];
     };
     diag_log format["[ACW][NAVAL] spawned owner=%1 class=%2 off=%3 crew=%4",_owner,typeOf _v,_slot get "title",count crew _v];
    };
   };
  }else{
   if(!alive _ship)then{
    _slot set["lost",true];_slot set["ship",objNull];deleteMarker(_slot get "marker");
    [format["%1 у побережья (%2) потерян.",if(_owner==0)then{"Союзный корабль"}else{"Корабль противника"},_slot get "title"],true]call ACW_fnc_warLog;
   }else{
    if(_range>22000)then{
     {_ship deleteVehicleCrew _x;}forEach crew _ship;deleteVehicle _ship;_slot set["ship",objNull];deleteMarker(_slot get "marker");_slot set["marker",""];
    }else{
     private _from=(getPosASL _ship)vectorAdd[0,0,15];
     // air cover
     {
      private _air=_x;
      if((_side getFriend(side group effectiveCommander _air))<0.6 && {_ship distance _air<12000} && {((getPosATL _air)select 2)>20} && {!terrainIntersectASL[_from,getPosASL _air]})then{
       {_x reveal[_air,4];}forEach crew _ship;
       _side reportRemoteTarget[_air,12];_air confirmSensorTarget[_side,true];
      };
     }forEach _aircraft;
     // shore support for the nearest coastal sector that is fought over or held by the other side
     private _near=_sectors select{(_x get "pos")distance2D _ship<6000 && {(_x get "contested") || {_x get "owner"!=_owner}}};
     if(count _near>0)then{
      private _at=(_near select 0)get "pos";
      private _hostiles=(_at nearEntities[["LandVehicle","CAManBase"],450])select{alive _x && {(_side getFriend(side group _x))<0.6} && {!captive _x}};
      _hostiles=(_hostiles select{_x isKindOf "LandVehicle"})+(_hostiles select{!(_x isKindOf "LandVehicle")});
      {if(_forEachIndex<8)then{private _t=_x;{_x reveal[_t,3.5];}forEach crew _ship;};}forEach _hostiles;
     };
    };
   };
  };
 };
}forEach ACW_naval;
