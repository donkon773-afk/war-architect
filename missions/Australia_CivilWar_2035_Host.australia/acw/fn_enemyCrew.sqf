params["_vehicle"];
if(isNull _vehicle)exitWith{grpNull};
createVehicleCrew _vehicle;
private _crew=crew _vehicle;
private _group=createGroup[SIDE_ENEMY,true];
_crew joinSilent _group;
{_x setVariable["DCW_disable_cache",true];_x setSkill 0.45;}forEach _crew;
_group
