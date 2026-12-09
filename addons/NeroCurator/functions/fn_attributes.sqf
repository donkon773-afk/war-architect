/* BI accepts the entity directly, including logic modules. Never gate this on
   !dialog: the curator interface may already be a dialog. */
private _entity=_this;
uiSleep .02;
if (isNull getAssignedCuratorLogic player) exitWith {false};
private _info=switch (typeName _entity) do {
 case "OBJECT": {getText(configFile >> "CfgVehicles" >> typeOf _entity >> (if (isNull group _entity && {side _entity!=sideLogic}) then {"curatorInfoTypeEmpty"} else {"curatorInfoType"}))};
 case "GROUP": {getText(configFile >> "CfgCurator" >> "groupInfoType")};
 case "ARRAY": {getText(configFile >> "CfgCurator" >> "waypointInfoType")};
 case "STRING": {getText(configFile >> "CfgCurator" >> "markerInfoType")};
 default {""};
};
// ZEN or a mission handler may already have opened the native attributes.
if (_info!="" && {isClass(configFile >> _info)} && {!isNull findDisplay getNumber(configFile >> _info >> "idd")}) exitWith {true};
private _opened=_entity call BIS_fnc_showCuratorAttributes;
diag_log format ["[WA CURATOR] attributes opened=%1 entity=%2 display=%3",_opened,_entity,_info];
_opened
