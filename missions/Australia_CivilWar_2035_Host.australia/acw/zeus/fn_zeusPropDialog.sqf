/* Fallback for props whose CfgVehicles class does not provide native curator attributes. */
disableSerialization;
params [["_mode","OPEN",[""]],["_value",objNull]];
if (!hasInterface || {!isServer} || {isNull getAssignedCuratorLogic player}) exitWith {false};
if (_mode == "OPEN") exitWith {
    if !(_value isEqualType objNull) exitWith {false};
    if (isNull _value || {isPlayer _value} || {!(_value in curatorEditableObjects getAssignedCuratorLogic player)}) exitWith {false};
    if (!isNull findDisplay 8950) exitWith {true};
    uiNamespace setVariable ["ACW_zeusPropTarget",_value];
    createDialog "ACW_ZeusProp"
};
private _display = _value;
if (isNull _display) exitWith {false};
if (_mode == "LOAD") then {
    private _entity = uiNamespace getVariable ["ACW_zeusPropTarget",objNull];
    _display setVariable ["ACW_entity",_entity];
    if (!isNull _entity) then {
        private _position = getPosATL _entity;
        {(_display displayCtrl (8951+_forEachIndex)) ctrlSetText (_x toFixed 3);} forEach [_position select 0,_position select 1,_position select 2,getDir _entity,damage _entity];
        private _name = getText (configFile >> "CfgVehicles" >> typeOf _entity >> "displayName");
        (_display displayCtrl 8960) ctrlSetText ("ZEUS / " + (if (_name == "") then {typeOf _entity} else {_name}));
        _display setVariable ["ACW_simulation",simulationEnabled _entity];
        _display setVariable ["ACW_invulnerable",!isDamageAllowed _entity];
    };
};
if (_mode == "SIM") then {_display setVariable ["ACW_simulation",!(_display getVariable ["ACW_simulation",true])];};
if (_mode == "INVUL") then {_display setVariable ["ACW_invulnerable",!(_display getVariable ["ACW_invulnerable",false])];};
(_display displayCtrl 8956) ctrlSetText (if (_display getVariable ["ACW_simulation",true]) then {"Симуляция: включена"} else {"Симуляция: выключена"});
(_display displayCtrl 8957) ctrlSetText (if (_display getVariable ["ACW_invulnerable",false]) then {"Неуязвимость: да"} else {"Неуязвимость: нет"});
true
