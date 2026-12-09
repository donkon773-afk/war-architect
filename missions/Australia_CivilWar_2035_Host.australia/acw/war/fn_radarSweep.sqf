/* Bounded scenario radar acquisition for legacy mod sensors at long range, shaped by the radar's role
   (see fn_radarRole.sqf). Actual emitters only; no observer-independent all-map reveal. */
params["_radar",["_airborne",[]]];
if(!local _radar || {!alive _radar} || {damage _radar>=0.8} || {!isVehicleRadarOn _radar} || {count crew _radar==0})exitWith{};
private _role=[typeOf _radar]call ACW_fnc_radarRole;
_role params["_kind","_range","_revisit","_confirmLarge","_confirmSmall","_smallFactor","_low","_roleSector"];
if(_range<=0 || {time<(_radar getVariable["ACW_sweepAt",0])})exitWith{};
_radar setVariable["ACW_sweepAt",time+_revisit];
private _side=side group effectiveCommander _radar;
private _sector=getNumber(configOf _radar>>"ACW_scanSector");
if(_sector<=0)then{_sector=if(_roleSector>0)then{_roleSector}else{360};};
private _old=_radar getVariable["ACW_radarTracks",createHashMap];private _tracks=createHashMap;
{
 private _target=_x;private _signature=getNumber(configOf _target>>"radarTargetSize");
 private _large=(sizeOf typeOf _target)>28;
 private _distance=_radar distance _target;
 private _azimuth=_radar getRelDir _target;_azimuth=_azimuth min(360-_azimuth);
 private _limit=_range*(((_signature max 0.01)min 1)^0.25)*(if(_large)then{1}else{_smallFactor});
 private _from=(getPosASL _radar)vectorAdd[0,0,5];private _to=getPosASL _target;
 private _height=(_to select 2)-getTerrainHeightASL _to;
 // Only low-altitude sets follow a target that hugs the ground beyond 12 km.
 private _masked=!_low && {_height<60} && {_distance>12000};
 if(alive _target && {count crew _target>0} && {getNumber(configOf _target>>"radarTarget")>0} && {(_side getFriend(side group effectiveCommander _target))<0.6} && {_distance<_limit} && {_azimuth<=_sector/2} && {_height>5} && {!_masked} && {!terrainIntersectASL[_from,_to]} && {!lineIntersects[_from,_to,_radar,_target]})then{
  private _key=str _target;private _since=_old getOrDefault[_key,time];_tracks set[_key,_since];
  if(time-_since>=(if(_large)then{_confirmLarge}else{_confirmSmall}))then{
   _side reportRemoteTarget[_target,(_revisit+3)max 6];_target confirmSensorTarget[_side,true];
   _radar reveal[_target,3];
   // The radar's side holds this aircraft for half a minute; the aircraft's side has found the emitter that
   // paints it and remembers it for five minutes. Automatic sorties are flown only against such contacts.
   private _sides=[SIDE_FRIENDLY,SIDE_ENEMY];
   private _own=_sides find _side;
   if(_own>=0)then{private _k=+(_target getVariable["ACW_knownTo",[0,0]]);_k set[_own,time+30];_target setVariable["ACW_knownTo",_k];};
   private _other=_sides find(side group effectiveCommander _target);
   if(_other>=0)then{private _k=+(_radar getVariable["ACW_knownTo",[0,0]]);_k set[_other,time+300];_radar setVariable["ACW_knownTo",_k];};
   // An early-warning set calls out heavy aircraft once, long before they reach a launch line.
   if(_kind=="ew" && {_large} && {_side==SIDE_FRIENDLY} && {!(_target getVariable["ACW_ewCalled",false])})then{
    _target setVariable["ACW_ewCalled",true];
    [format["РЛС дальнего обнаружения: крупная воздушная цель (%1), дальность %2 км, азимут %3°.",getText(configOf _target>>"displayName"),round(_distance/1000),round(_radar getDir _target)],true]call ACW_fnc_warLog;
   };
  };
 };
}forEach(_airborne select{_x distance _radar<_range});
_radar setVariable["ACW_radarTracks",_tracks];
