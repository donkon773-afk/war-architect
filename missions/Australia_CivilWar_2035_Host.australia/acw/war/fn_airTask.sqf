/* The one target worth an automatic sortie for this side right now: [] or [role, target].
   A side flies only against something it has really located:
     sead       an enemy radar or battery that is emitting now
     intercept  a hostile aircraft held on radar or data link
     cas        enemy armour in a running battle that own troops see
   Everything stays within 15 km of the player, where the war is physical. */
params["_owner"];
private _side=[SIDE_FRIENDLY,SIDE_ENEMY]select _owner;
private _near={alive _this && {player distance2D _this<15000}};
// Known to the side through its troops, or through a radar track kept by fn_radarSweep.
private _known={(_side knowsAbout _this)>=1.5 || {((_this getVariable["ACW_knownTo",[0,0]])select _owner)>time}};
private _hostile={count crew _this>0 && {(_side getFriend(side group effectiveCommander _this))<0.6}};
private _busy=((ACW_war get "airFlights")apply{_x getOrDefault["target",objNull]})select{!isNull _x};
private _free={!(_this in _busy)};

private _emitters=vehicles select{_x call _near && {_x call _free} && {_x isKindOf "LandVehicle"} && {isVehicleRadarOn _x} && {(([typeOf _x]call ACW_fnc_defenceProfile)select 0)!=""} && {_x call _hostile} && {_x call _known}};
if(count _emitters>0 && {([_owner,"sead"]call ACW_fnc_warAssetClass)!=""})exitWith{["sead",_emitters select 0]};

private _aircraft=vehicles select{_x call _near && {_x call _free} && {_x isKindOf "Air"} && {(getPosATL _x select 2)>30} && {_x call _hostile} && {_x call _known}};
if(count _aircraft>0)exitWith{["intercept",_aircraft select 0]};

private _armour=[];
{
 _armour append(((_x get "attack")+(_x get "defence"))select{_x call _near && {_x call _free} && {_x isKindOf "LandVehicle"} && {_x call _hostile} && {_x call _known}});
}forEach(ACW_war get "battles");
if(count _armour>0)exitWith{["cas",_armour select 0]};
[]
