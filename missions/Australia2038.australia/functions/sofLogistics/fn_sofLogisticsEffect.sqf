/* Client-local access to equipment. Supply requests only issue a terminal from the server. */
params [["_effect", "", [""]], ["_unit", objNull, [objNull]]];
if (!hasInterface || {!alive _unit} || {_unit != player}) exitWith {};
if (_effect == "CONTACT_KIT") exitWith {
    if (isRemoteExecuted || {side group _unit != west} || {vehicle _unit != _unit}) exitWith {};
    private _bases = missionNamespace getVariable ["A38_BUILT_PUBLIC", []];
    if ((_bases findIf { (_x select 1) == "BASE" && {_unit distance2D (_x select 2) <= 25} }) < 0) exitWith {};
    private _cfg = configFile >> "CfgWeapons";
    private _device = "hgun_esd_01_F";
    private _antennas = ["muzzle_antenna_01_f", "muzzle_antenna_02_f", "muzzle_antenna_03_f"] select { isClass (_cfg >> _x) };
    if (!isClass (_cfg >> _device) || {_antennas isEqualTo []}) exitWith {
        ["В текущей конфигурации нет анализатора спектра Contact."] call A38_fnc_playerMessage;
    };
    private _handgun = handgunWeapon _unit;
    if (_handgun != "" && {!(_handgun isKindOf [_device, _cfg])}) exitWith {
        ["Освободите слот пистолета в арсенале перед выдачей анализатора."] call A38_fnc_playerMessage;
    };
    if (_handgun == "") then { _unit addWeapon _device; };
    if ((handgunWeapon _unit) == "") exitWith { ["Выдача анализатора не удалась."] call A38_fnc_playerMessage; };
    if ((handgunItems _unit findIf { _x in _antennas }) < 0) then { _unit addHandgunItem (_antennas select 0); };
    {
        if (!(_x in handgunItems _unit) && {!(_x in items _unit)} && {_unit canAdd _x}) then { _unit addItem _x; };
    } forEach _antennas;
    ["Анализатор Contact выдан. Запасные антенны добавлены при наличии места в снаряжении."] call A38_fnc_playerMessage;
};
if (isMultiplayer && {remoteExecutedOwner != 2}) exitWith {};
if (_effect == "UAV_TERMINAL" && {isClass (configFile >> "CfgWeapons" >> "B_UavTerminal")}) then {
    _unit linkItem "B_UavTerminal";
};
