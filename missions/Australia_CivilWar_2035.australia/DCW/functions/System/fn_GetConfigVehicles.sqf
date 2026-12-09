/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    TODO

  Parameters:
    0: OBJECT - TODO

  Returns:
    BOOL - true 
*/

_output = [];
_CfgVehicles = configFile >> "CfgVehicles";
_CfgVehicleClass = configFile >> "CfgVehicleClass";

for "_i" from 1 to ((count _CfgVehicles) - 1) do 
{
	_Vehicle = _CfgVehicles select _i;

	// CfgVehicles can contain non-class properties. Lazy guards prevent querying
	// their scope/classname (which opens an engine warning before mission time starts).
	if (isClass _Vehicle && {getNumber (_Vehicle >> "scope") == 2} && {!((configName _Vehicle) isKindOf "Building")} && {!((configName _Vehicle) isKindOf "Thing")}) then
	{
		_output pushback _Vehicle;
	};
};
_output;
