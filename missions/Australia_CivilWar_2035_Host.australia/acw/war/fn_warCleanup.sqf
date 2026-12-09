params ["_objects",["_groups",[]]];
private _all=+_objects;
{_all append crew _x;}forEach _objects;
{_all append units _x;}forEach _groups;
_all=_all arrayIntersect _all;
// Delete crews first. Preserve a vehicle edited/adopted through Zeus together with its crew.
_all=(_all select{_x isKindOf "CAManBase"})+(_all select{!(_x isKindOf "CAManBase")});
{
 if(!isNull _x && {!isPlayer _x} && {!(_x getVariable["ACW_owned",false])} && {!(_x getVariable["ACW_persistZeus",false])} && {group _x!=group player} && {!(vehicle _x getVariable["ACW_owned",false])} && {!(vehicle _x getVariable["ACW_persistZeus",false])} && {{isPlayer _x || {_x getVariable["ACW_owned",false]}}count crew _x==0})then{
  // Occupied units require the crew command; plain deleteVehicle can leave a ghost seat.
  if(_x isKindOf "CAManBase" && {vehicle _x!=_x})then{(vehicle _x)deleteVehicleCrew _x;}else{deleteVehicle _x;};
 };
}forEach _all;
{if(!isNull _x && {count units _x==0})then{deleteGroup _x;};}forEach _groups;
