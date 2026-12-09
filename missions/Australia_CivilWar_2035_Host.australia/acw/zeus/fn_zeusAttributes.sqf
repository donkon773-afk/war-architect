/* Fallback for scripted/loaded curators. Do not stack dialogs opened by native Zeus or ZEN. */
private _entity = _this;
if (!hasInterface || {!isServer}) exitWith {false};
uiSleep 0.03;
// ZEN replaces BIS_fnc_showCuratorAttributes and owns its display. A second
// fallback here would put our prop/native window on top of its attribute editor.
if(!isNil "zen_attributes_fnc_open")exitWith{true};
if (isNull getAssignedCuratorLogic player || {isNull findDisplay 312}) exitWith {false};
private _info = switch (typeName _entity) do {
    case "OBJECT": {
        getText (configFile >> "CfgVehicles" >> typeOf _entity >> (if (isNull group _entity && {side _entity != sideLogic}) then {"curatorInfoTypeEmpty"} else {"curatorInfoType"}))
    };
    case "GROUP": {getText (configFile >> "CfgCurator" >> "groupInfoType")};
    case "ARRAY": {getText (configFile >> "CfgCurator" >> "waypointInfoType")};
    case "STRING": {getText (configFile >> "CfgCurator" >> "markerInfoType")};
    default {""};
};
if (_info != "" && {isClass (configFile >> _info)} && {!isNull findDisplay getNumber (configFile >> _info >> "idd")}) exitWith {true};
if (_entity isEqualType objNull && {_info == "" || {!isClass (configFile >> _info)}}) exitWith {
    private _opened = ["OPEN",_entity] call ACW_fnc_zeusPropDialog;
    diag_log format ["[ACW][ZEUS] Prop attributes opened=%1 entity=%2",_opened,_entity];
    _opened
};
private _opened = _entity call BIS_fnc_showCuratorAttributes;
diag_log format ["[ACW][ZEUS] Attributes opened=%1 entity=%2 display=%3", _opened, _entity, _info];
_opened
