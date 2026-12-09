/* Side-level picture for the NeroAI BECTI adviser (v2). Only perceived contacts
   (NeroOP_fnc_bectiAIContacts), never live positions of unseen enemies; enemy
   displacement is derived from the perceived positions of two snapshots.
   params: side, how many towns, how many contacts (the runtime shrinks both to
   fit the 8 KB INIDBI2 value limit); the trigger lists why the adviser is asked now. */
params ["_side",["_townLimit",24],["_contactLimit",10],["_trigger",[]]];
private _index=[west,east] find _side;
private _id=_side call CTI_CO_FNC_GetSideID;private _enemyId=(if (_side==west) then {east} else {west}) call CTI_CO_FNC_GetSideID;
private _logic=_side call CTI_CO_FNC_GetSideLogic;private _strategic=missionNamespace getVariable ["CTI_SM_STRATEGIC",0]==1;
private _reachable=if (_strategic) then {(_logic getVariable ["CTI_ACTIVE",[]])+(_logic getVariable ["CTI_AVAILLABLE",[]])} else {+CTI_Towns};
private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> (if (_side==west) then {"spawnWest"} else {"spawnEast"}));
private _teams=(_side call CTI_CO_FNC_GetSideGroups) select {!isNull _x && {count units _x>0}};
private _reports=if (count _teams>0) then {[_teams#0] call NeroOP_fnc_bectiAIContacts} else {[]};
// Keep stale contacts in the payload with their age for strategic context, but
// only current sightings contribute to near-town pressure / massed-contact value.
private _freshReports=_reports select {[_x] call NeroOP_fnc_bectiAIContactFresh};
private _kindOf={
 params ["_object"];
 if (_object isKindOf "StaticWeapon") exitWith {"Static"};
 if (_object isKindOf "Tank") exitWith {"Tank"};
 if (_object isKindOf "Car") exitWith {"Car"};
 if (_object isKindOf "Air") exitWith {"Air"};
 if (_object isKindOf "Man") exitWith {"Man"};
 "Other"
};
// Towns, nearest to our base first.
private _rows=[];private _order=[];
{
 private _town=_x;private _owner=_town getVariable ["cti_town_sideID",-1];
 private _relation=if (_owner==_id) then {"OWN"} else {if (_owner==_enemyId) then {"ENEMY"} else {"NEUTRAL"}};
 private _assigned={(_x getVariable ["cti_order_pos",objNull]) isEqualTo _town} count _teams;
 private _contacts={(_x#1) distance2D _town<1000} count _freshReports;
 _order pushBack [_town distance2D _base,count _rows];
 _rows pushBack [vehicleVarName _town,_town getVariable ["cti_town_name",vehicleVarName _town],_relation,_town getVariable ["cti_town_value",0],round (_town distance2D _base),_town in _reachable,_contacts,_assigned];
} forEach (CTI_Towns select {!isNull _x && {vehicleVarName _x!=""}});
_order sort true;private _towns=(_order select [0,_townLimit]) apply {_rows#(_x#1)};
private _ownTowns=CTI_Towns select {!isNull _x && {_x getVariable ["cti_town_sideID",-1]==_id}};
// Perceived contacts with displacement against the previous snapshot of this side.
private _previous=missionNamespace getVariable ["WA_NERO_track_"+str _side,[[],-1]];
private _previousRows=_previous#0;private _elapsed=if ((_previous#1)<0) then {-1} else {serverTime-(_previous#1)};
private _ranked=[];private _track=[];
{
 _x params ["_object","_position","_type",["_seen",-1000]];
 private _kind=[_object] call _kindOf;
 private _value=if (_object isKindOf "StaticWeapon" || {isVehicleRadarOn _object}) then {4} else {if (_object isKindOf "Tank") then {3} else {if (_object isKindOf "Car") then {2} else {if (_object isKindOf "Man" && {({((_x#1) distance2D _position)<60} count _freshReports)>=3}) then {2} else {if (_object isKindOf "Air") then {2} else {1}}}}};
 private _netId=netId _object;
 private _speed=-1;private _bearing=-1;
 private _was=_previousRows findIf {(_x#0)==_netId};
 if (_was>=0 && {_elapsed>5}) then {
  private _from=(_previousRows#_was)#1;
  _speed=round ((_from distance2D _position)/_elapsed);
  if (_speed>=1) then {_bearing=round (_from getDir _position);} else {_speed=0;};
 };
 private _nearTown=0;
 if (count _ownTowns>0) then {_nearTown=1e9;{_nearTown=_nearTown min (_x distance2D _position);} forEach _ownTowns;_nearTown=round _nearTown;};
 _ranked pushBack [-_value*100000+(_position distance2D _base),count _track];
 _track pushBack [_netId,+_position,_kind,typeOf _object,round (time-_seen),_speed,_bearing,_value,_nearTown];
} forEach _reports;
_ranked sort true;
private _contactRows=(_ranked select [0,_contactLimit]) apply {
 private _t=_track#(_x#1);[_t#0,_t#2,_t#3,[round ((_t#1)#0),round ((_t#1)#1)],_t#4,_t#5,_t#6,_t#7,_t#8]
};
private _seenIds=_track apply {_x#0};private _lostIds=_previousRows select {!((_x#0) in _seenIds)};
private _newCount={private _netId=_x#0;(_previousRows findIf {(_x#0)==_netId})<0} count _track;
missionNamespace setVariable ["WA_NERO_track_"+str _side,[_track apply {[_x#0,_x#1]},serverTime]];
// Own losses over the configured window (runtime keeps the log; see nero-runtime.sqf).
private _window=missionNamespace getVariable ["WA_NERO_lossWindow",300];
private _log=(missionNamespace getVariable ["WA_NERO_losses",[]]) select {(_x#1)==_index};
private _recent=_log select {serverTime-(_x#0)<=_window};
private _losses=["Man","Car","Tank","Air","Static"] apply {private _k=_x;[_k,{(_x#2)==_k} count _recent,{(_x#2)==_k} count _log]};
private _roles=missionNamespace getVariable [format ["CTI_SQUADS_%1",_side],[]];
private _squads=_roles apply {private _name=_x;private _members=_teams select {_x getVariable ["cti_role",""]==_name};[_name,count _members,{([_x] call NeroOP_fnc_bectiAIState)#0} count _members]};
// Support assets that exist right now. Whether a shot is allowed is the owners' decision.
private _artillery=0;private _artilleryRounds=0;private _missileCarriers=0;private _missileRounds=0;
{
 private _v=_x;
 if (alive _v && {side group effectiveCommander _v==_side}) then {
  if (getNumber(configFile >> "CfgVehicles" >> typeOf _v >> "artilleryScanner")==1 && {!(_v isKindOf "Air")}) then {
   private _rounds=0;{if ((_x#0) in getArtilleryAmmo [_v]) then {_rounds=_rounds+(_x#2);};} forEach magazinesAllTurrets [_v,true];
   if (_rounds>0) then {_artillery=_artillery+1;_artilleryRounds=_artilleryRounds+_rounds;};
  };
  private _missiles=0;
  {
   private _ammo=getText(configFile >> "CfgMagazines" >> (_x#0) >> "ammo");
   if ((_x#2)>0 && {isClass(configFile >> "CfgNeroMissileProfiles" >> _ammo) || {_ammo=="Flamingo_CruiseMissile"}}) then {_missiles=_missiles+(_x#2);};
  } forEach magazinesAllTurrets [_v,true];
  if (_missiles>0) then {_missileCarriers=_missileCarriers+1;_missileRounds=_missileRounds+_missiles;};
 };
} forEach vehicles;
// Who fires the artillery: "WA" (War Architect), "VCOM", or "NONE" while it is not confirmed (same rule as artillery-owner.sqf).
private _flag=missionNamespace getVariable ["VCM_ARTYENABLE","<unset>"];
private _artilleryOwner=[missionNamespace getVariable ["WA_BECTI_vcomPolicyReady",false],isClass(configFile >> "CfgPatches" >> "VCOM_AI"),_flag,_flag] call NeroOP_fnc_bectiArtilleryOwner;
private _strikes={serverTime-_x<600} count ((missionNamespace getVariable ["WA_BECTI_strikeHistory",[[],[]]]) param [_index,[]]);
private _state=missionNamespace getVariable ["WA_NERO_"+str _side,[]];
private _active=[];
if (count _state>=4) then {
 {if (serverTime<(_x#2)) then {_active pushBack ["PRIORITY_TOWN",vehicleVarName (_x#0),_x#1,"",0,round ((_x#2)-serverTime)];};} forEach (_state#1);
 {if (serverTime<(_x#1)) then {_active pushBack ["AVOID_TOWN",vehicleVarName (_x#0),0,"",0,round ((_x#1)-serverTime)];};} forEach (_state#2);
 {if (serverTime<(_x#2)) then {_active pushBack ["ROLE_MIX","",0,_x#0,_x#1,round ((_x#2)-serverTime)];};} forEach (_state#3);
};
if (count _state>=6) then {
 {if (serverTime<(_x#2)) then {_active pushBack [["FIRE_SUPPORT","AIR_SUPPORT","MISSILE_STRIKE"]#(["ARTILLERY","AIR","MISSILE"] find (_x#0)),_x#1,0,"",0,round ((_x#2)-serverTime)];};} forEach (_state#5);
};
["v",2,"side",str _side,"time",round serverTime,"trigger",_trigger,"strategic",_strategic,"towns",_towns,"roles",_roles,"squads",_squads,
 "contacts",_contactRows,"detection",[count _track,_newCount,count _lostIds,if (_elapsed<0) then {0} else {round _elapsed}],
 "losses",_losses,"lossWindow",_window,
 "assets",["ARTILLERY",_artillery,_artilleryRounds,"MISSILE",_missileCarriers,_missileRounds,_strikes,"OWNER",_artilleryOwner],
 "directives",_active]
